defmodule LLMDB.CatalogRefreshTest do
  use ExUnit.Case, async: false

  import ExUnit.CaptureLog

  alias LLMDB.{CatalogWatcher, Refresh, Snapshot, Store}
  alias LLMDB.Sources.{ModelsDev, OpenRouter}

  setup do
    Store.clear!()
    previous = Application.fetch_env(:llm_db, :refresh_sources)

    on_exit(fn ->
      case previous do
        {:ok, sources} -> Application.put_env(:llm_db, :refresh_sources, sources)
        :error -> Application.delete_env(:llm_db, :refresh_sources)
      end

      Store.clear!()
    end)

    :ok
  end

  @tag :tmp_dir
  test "refresh adds models without rewriting the baseline or dropping it on failures", %{
    tmp_dir: directory
  } do
    assert {:ok, before} = LLMDB.load(deny: %{openai: ["refresh-hidden"]})
    assert {:ok, bundled_model} = LLMDB.model("openai:gpt-4o")
    assert {:error, :not_found} = LLMDB.model("openai:refresh-probe")

    watcher = start_supervised!({CatalogWatcher, directory: directory, interval: 60_000})
    models_dev = feed(ModelsDev, models_dev_payload("refresh-probe"))
    openrouter = feed(OpenRouter, %{"data" => [%{"id" => "partner/refresh-probe"}]})
    configure([models_dev, openrouter])

    assert {:ok,
            %{status: :published, snapshot_id: id, deferred_providers: ["unbundled-refresh"]}} =
             Refresh.run(directory)

    path = Refresh.snapshot_path(directory)
    assert {:ok, %{"snapshot_id" => ^id}} = Snapshot.read(path)
    assert File.dir?(Path.join(directory, "cache"))
    assert LLMDB.snapshot().meta.source_snapshot_id == before.meta.source_snapshot_id

    check_snapshot(watcher)
    assert {:ok, %{id: "refresh-probe"}} = LLMDB.model("openai:refresh-probe")
    assert {:ok, %{id: "partner/refresh-probe"}} = LLMDB.model("openrouter:partner/refresh-probe")
    assert {:error, :not_found} = LLMDB.model("openai:refresh-hidden")
    assert {:ok, ^bundled_model} = LLMDB.model("openai:gpt-4o")
    assert {:error, :not_found} = LLMDB.model("openai:o1-preview")
    assert {:error, :unknown_provider} = LLMDB.Spec.parse_provider("unbundled-refresh")

    epoch = LLMDB.epoch()
    assert {:ok, %{status: :unchanged, snapshot_id: ^id}} = Refresh.run(directory)
    check_snapshot(watcher)
    assert LLMDB.epoch() == epoch

    configure([
      feed(ModelsDev, models_dev_payload("refresh-before-failure")),
      {OpenRouter, %{req_opts: [plug: &Plug.Conn.send_resp(&1, 503, ""), retry: false]}}
    ])

    assert {:error, {:source, OpenRouter, {:http_status, 503}}} = Refresh.run(directory)
    assert {:ok, %{"snapshot_id" => ^id} = accepted} = Snapshot.read(path)
    assert LLMDB.epoch() == epoch
    assert {:error, :not_found} = LLMDB.model("openai:refresh-before-failure")

    temporary = path <> ".invalid"
    Snapshot.write!(temporary, %{accepted | "snapshot_id" => String.duplicate("0", 64)})
    File.rename!(temporary, path)

    assert capture_log(fn -> check_snapshot(watcher) end) =~ "rejected snapshot"
    assert LLMDB.epoch() == epoch
    assert {:ok, %{id: "refresh-probe"}} = LLMDB.model("openai:refresh-probe")
  end

  defp check_snapshot(watcher) do
    send(watcher, :check_snapshot)
    :sys.get_state(watcher, 10_000)
  end

  defp configure(sources), do: Application.put_env(:llm_db, :refresh_sources, sources)

  defp feed(source, payload) do
    {source, %{req_opts: [plug: &Req.Test.json(&1, payload)]}}
  end

  defp models_dev_payload(id) do
    %{
      "openai" => %{
        "id" => "openai",
        "name" => "Feed provider name",
        "models" => %{
          "gpt-4o" => %{"id" => "gpt-4o", "name" => "Feed model name"},
          "o1-preview" => %{"id" => "o1-preview"},
          "refresh-hidden" => %{"id" => "refresh-hidden"},
          id => %{"id" => id, "name" => id}
        }
      },
      "unbundled-refresh" => %{"id" => "unbundled-refresh", "models" => %{}}
    }
  end
end
