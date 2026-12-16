defmodule LLMDB.SourcePullTest do
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias LLMDB.Enrich.AzureWireProtocol
  alias LLMDB.Maintenance.SourcePull
  alias LLMDB.Sources.{Local, OpenAI, XAI}
  alias Mix.Tasks.LlmDb.Pull

  @moduletag :tmp_dir

  setup %{tmp_dir: dir} do
    for key <- [:openai_cache_dir, :xai_cache_dir, :upstream_cache_dir, :azure_foundry_cache_dir] do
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

  test "the task distinguishes updates, unchanged data, skips and failures in its report", %{
    tmp_dir: dir
  } do
    :ok = :meck.new(SourcePull, [:no_link])
    on_exit(fn -> :meck.unload(SourcePull) end)
    :meck.expect(SourcePull, :cleanup_old_cache_files, fn -> :ok end)
    cache = Path.join(dir, "cache.json")
    report = Path.join(dir, "report.json")
    File.write!(cache, "{}")

    :meck.expect(SourcePull, :pull, fn
      [{OpenAI, %{}}] ->
        [{OpenAI, {:ok, cache}}]

      sources when length(sources) > 1 ->
        [
          {OpenAI, {:ok, cache}},
          {XAI, :not_modified},
          {Local, :no_callback},
          {LLMDB.Sources.Anthropic, {:error, :no_api_key}},
          {AzureWireProtocol, {:error, {:http_status, 503}}}
        ]
    end)

    File.cd!(dir, fn ->
      assert capture_io(fn -> Pull.run(["--source", "openai"]) end) =~ "1 updated, 0 unchanged"

      stderr =
        capture_io(:stderr, fn ->
          stdout =
            capture_io(fn ->
              assert_raise Mix.Error, ~r/HTTP 503/, fn -> Pull.run(["--report", report]) end

              assert_raise Mix.Error, ~r/Invalid source/, fn ->
                Pull.run(["--source", "not-a-source"])
              end
            end)

          assert stdout =~ "1 updated, 1 unchanged, 2 skipped, 1 failed"
        end)

      assert stderr =~ "HTTP 503"
      assert stderr =~ "Unknown source"
    end)

    assert %{"report_version" => 1, "outcomes" => outcomes} = read_json(report)

    assert Enum.map(outcomes, & &1["status"]) ==
             ~w(cache_available not_modified no_callback no_api_key failed)

    assert List.last(outcomes)["error"] == "HTTP 503"
    assert hd(outcomes)["path"] == cache
  end

  test "OpenAI and xAI validate credentials, cache responses and send conditional requests", %{
    tmp_dir: dir
  } do
    for {source, name, opts} <- [
          {OpenAI, "openai", %{organization: "organization", project: "project"}},
          {XAI, "xai", %{region: "eu_west_1"}}
        ] do
      assert {:error, :no_api_key} = source.pull(%{api_key: ""})
      assert {:error, _} = source.load(opts)

      request = fn conn ->
        assert Plug.Conn.get_req_header(conn, "authorization") == ["Bearer test"]
        check_request(source, conn)

        if Plug.Conn.get_req_header(conn, "if-none-match") == ["v1"] do
          Plug.Conn.send_resp(conn, 304, "")
        else
          conn
          |> Plug.Conn.put_resp_header("etag", "v1")
          |> Req.Test.json(%{"data" => [%{"id" => "test-model", "owned_by" => name}]})
        end
      end

      options = Map.merge(opts, %{api_key: "test", req_opts: [plug: request, retry: false]})
      assert [{^source, {:ok, path}}] = SourcePull.pull([{source, options}])
      assert Path.dirname(path) == dir
      assert [{^source, :not_modified}] = SourcePull.pull([{source, options}])
      assert {:ok, %{^name => %{models: [%{id: "test-model"}]}}} = source.load(opts)
      assert File.exists?(Path.rootname(path) <> ".manifest.json")
    end

    assert [{Local, :no_callback}] = SourcePull.pull([{Local, %{}}])
    before = File.ls!(dir)
    SourcePull.cleanup_old_cache_files()
    assert Enum.sort(File.ls!(dir)) == Enum.sort(before)
  end

  test "Azure follows the continuation token and records the digest of the combined cache" do
    plug = fn conn ->
      {:ok, body, conn} = Plug.Conn.read_body(conn)
      request = Jason.decode!(body)["indexEntitiesRequest"]
      assert request["pageSize"] == 200

      {ids, token} =
        case request["continuationToken"] do
          nil -> {["one", "two"], "next"}
          "next" -> {["three"], ""}
        end

      Req.Test.json(conn, %{
        "indexEntitiesResponse" => %{"value" => ids, "continuationToken" => token}
      })
    end

    assert [{AzureWireProtocol, {:ok, path}}] =
             SourcePull.pull([{AzureWireProtocol, %{req_opts: [plug: plug, retry: false]}}])

    assert read_json(path) == ["one", "two", "three"]
    manifest = read_json(Path.rootname(path) <> ".manifest.json")

    assert manifest["sha256"] ==
             Base.encode16(:crypto.hash(:sha256, File.read!(path)), case: :lower)

    denied = fn conn -> Plug.Conn.send_resp(conn, 403, "denied") end

    assert {:error, {:http_status, 403}} =
             AzureWireProtocol.Pull.pull(%{req_opts: [plug: denied, retry: false]})

    assert read_json(path) == ["one", "two", "three"]
  end

  defp check_request(OpenAI, conn) do
    assert Plug.Conn.get_req_header(conn, "openai-project") == ["project"]
    assert Plug.Conn.get_req_header(conn, "openai-organization") == ["organization"]
  end

  defp check_request(XAI, conn), do: assert(conn.host == "eu-west-1.api.x.ai")
  defp read_json(path), do: path |> File.read!() |> Jason.decode!()
end
