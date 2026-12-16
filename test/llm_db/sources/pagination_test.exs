defmodule LLMDB.Sources.PaginationTest do
  use ExUnit.Case, async: false

  alias LLMDB.Sources.{Anthropic, Google}

  @moduletag :tmp_dir

  setup %{tmp_dir: dir} do
    for key <- [:anthropic_cache_dir, :google_cache_dir] do
      previous = Application.fetch_env(:llm_db, key)
      Application.put_env(:llm_db, key, dir)

      on_exit(fn ->
        case previous do
          {:ok, value} -> Application.put_env(:llm_db, key, value)
          :error -> Application.delete_env(:llm_db, key)
        end
      end)
    end

    :ok
  end

  test "Google uses each page token once and keeps the original page size" do
    opts =
      options(fn page, opts ->
        assert opts[:params][:pageSize] == 1
        assert opts[:params][:pageToken] == Enum.at([nil, "a", "b"], page - 1)

        %{
          "models" => [
            %{
              "name" => "models/m#{page}",
              "displayName" => "Model #{page}",
              "inputTokenLimit" => 1024
            }
          ],
          "nextPageToken" => Enum.at(["a", "b"], page - 1)
        }
      end)

    assert {:ok, _} = Google.pull(opts)
    assert {:ok, %{"google" => %{models: models}}} = Google.load(opts)
    assert Enum.map(models, & &1.id) == ~w(m1 m2 m3)
  end

  test "Anthropic advances past the last model on each page" do
    opts =
      options(fn page, opts ->
        assert opts[:params][:limit] == 2
        assert opts[:params][:after_id] == Enum.at([nil, "m2", "m4"], page - 1)
        assert {"anthropic-beta", "one,two"} in opts[:headers]

        %{
          "data" => [%{"id" => "m#{page * 2 - 1}"}, %{"id" => "m#{page * 2}"}],
          "has_more" => page < 3
        }
      end)

    assert {:ok, _} = Anthropic.pull(opts)
    assert {:ok, %{"anthropic" => %{models: models}}} = Anthropic.load(opts)
    assert Enum.map(models, & &1.id) == ~w(m1 m2 m3 m4 m5 m6)
  end

  test "a repeated cursor stops the request before replacing the cache", %{tmp_dir: dir} do
    google =
      options(fn _, _ ->
        %{"models" => [%{"name" => "models/one"}], "nextPageToken" => "again"}
      end)

    anthropic = options(fn _, _ -> %{"data" => [%{"id" => "one"}], "has_more" => true} end)
    assert {:error, :repeated_cursor} = Google.pull(google)
    assert {:error, :repeated_cursor} = Anthropic.pull(anthropic)
    assert File.ls!(dir) == []
  end

  test "a bad response or missing key cannot replace cached models" do
    for mod <- [Google, Anthropic] do
      assert {:error, :no_api_key} = mod.pull(%{api_key: ""})
      assert {:error, :invalid_shape} = mod.pull(options(fn _, _ -> [] end))

      assert {:error, :offline} =
               mod.pull(%{
                 api_key: "test",
                 req_opts: [request: fn _, _ -> {:error, :offline} end]
               })
    end
  end

  test "an incomplete continuation page cannot silently end a pull" do
    for rows <- [[], [%{"id" => nil}], [%{}]] do
      opts = options(fn _, _ -> %{"data" => rows, "has_more" => true} end)
      assert {:error, :invalid_shape} = Anthropic.pull(opts)
    end
  end

  defp options(response) do
    pages = :atomics.new(1, [])

    request = fn _url, opts ->
      page = :atomics.add_get(pages, 1, 1)
      assert page <= 3
      {:ok, Req.Response.new(status: 200, body: Jason.encode!(response.(page, opts)))}
    end

    %{
      url: "https://example.test/models",
      api_key: "test",
      limit: 2,
      page_size: 1,
      beta: ["one", "two"],
      req_opts: [request: request]
    }
  end
end
