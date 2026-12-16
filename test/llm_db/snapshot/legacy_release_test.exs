defmodule LLMDB.LegacyReleaseTest do
  use ExUnit.Case, async: true

  alias LLMDB.Snapshot
  alias LLMDB.Snapshot.ReleaseStore

  @releases "/repos/example/catalog/releases"
  @snapshot %{
    "schema_version" => 1,
    "version" => 2,
    "generated_at" => "2026-08-17T00:00:00Z",
    "providers" => %{}
  }

  test "legacy asset lookup follows the configured repository and matches the full snapshot ID" do
    id = "abcdef123456789"
    tag = ReleaseStore.history_tag(id)
    assert String.starts_with?(tag, "history-abcdef123456-")

    assert ReleaseStore.asset_url(tag, "meta.json", repo: "example/catalog") ==
             "https://github.com/example/catalog/releases/download/#{tag}/meta.json"

    assert Path.type(ReleaseStore.config().cache_dir) == :absolute

    opts = [
      snapshot_index: [
        %{"snapshot_id" => id, "snapshot_url" => "data", "snapshot_meta_url" => "meta"}
      ],
      history_entries: [
        %{"to_snapshot_id" => id, "history_url" => "archive", "history_meta_url" => "details"}
      ]
    ]

    assert ReleaseStore.snapshot_asset_url(id, opts) == "data"
    assert ReleaseStore.snapshot_meta_asset_url(id, opts) == "meta"
    assert ReleaseStore.history_archive_asset_url(id, opts) == "archive"
    assert ReleaseStore.history_meta_asset_url(id, opts) == "details"
    refute ReleaseStore.snapshot_asset_url("other", opts)
    refute ReleaseStore.snapshot_meta_asset_url("other", opts)
    refute ReleaseStore.history_archive_asset_url("other", opts)
    refute ReleaseStore.history_meta_asset_url("other", opts)
  end

  test "empty and malformed indexes cannot select a latest snapshot" do
    assert {:error, :not_found} = ReleaseStore.fetch_latest(snapshot_index: [])

    assert {:error, :invalid_latest_snapshot} =
             ReleaseStore.fetch_snapshot(:latest, snapshot_index: [%{}])

    assert {:error, {:invalid_override_entries, :snapshot_index}} =
             ReleaseStore.fetch_latest(snapshot_index: :bad)

    assert {:error, {:invalid_override_entries, :snapshot_index}} =
             ReleaseStore.fetch_snapshot(:latest, snapshot_index: :bad)
  end

  @tag :tmp_dir
  test "a verified cache survives deletion of the remote release", %{tmp_dir: dir} do
    id = Snapshot.snapshot_id(@snapshot)
    snapshot = Map.put(@snapshot, "snapshot_id", id)
    entry = %{"snapshot_id" => id, "snapshot_url" => "https://example.test/data"}

    opts = [
      cache_dir: dir,
      snapshot_index: [entry],
      req_opts: [plug: &Req.Test.json(&1, snapshot)]
    ]

    assert {:ok, %{path: path}} = ReleaseStore.fetch_snapshot(id, opts)
    assert File.regular?(path)

    assert {:ok, %{snapshot_id: ^id, path: ^path}} =
             ReleaseStore.fetch_snapshot(id, cache_dir: dir, snapshot_index: [])

    File.write!(path, "damaged")

    assert {:error, :not_found} =
             ReleaseStore.fetch_snapshot(id, cache_dir: dir, snapshot_index: [])

    assert {:ok, %{snapshot_id: ^id}} = ReleaseStore.fetch_snapshot(id, opts)
    wrong = String.duplicate("0", 64)

    assert {:error, {:snapshot_id_mismatch, expected: ^wrong, got: ^id}} =
             ReleaseStore.fetch_snapshot(
               wrong,
               Keyword.put(opts, :snapshot_index, [%{entry | "snapshot_id" => wrong}])
             )

    assert {:error, :not_found} =
             ReleaseStore.fetch_snapshot(wrong,
               cache_dir: dir,
               snapshot_index: [%{"snapshot_id" => wrong}]
             )
  end

  test "fallback walks all pages, skips incomplete uploads and selects the newest duplicate" do
    releases = [
      release("snapshot-2", "new", :snapshot),
      release("snapshot-1", "old", :snapshot),
      %{"tag_name" => "snapshot-incomplete"}
    ]

    first = List.duplicate(%{"tag_name" => "other"}, 100)

    opts =
      store(fn
        @releases, "1" -> first
        @releases, "2" -> releases
        "/old/meta", _ -> %{"snapshot_id" => "same", "captured_at" => "2026-01-01"}
        "/new/meta", _ -> %{"snapshot_id" => "same", "captured_at" => "2026-02-01"}
      end)

    assert {:ok, [entry]} = ReleaseStore.fetch_snapshot_index(opts)
    assert entry["tag"] == "snapshot-2"
    assert entry["snapshot_url"] == "https://example.test/new/body"
    assert {:ok, ^entry} = ReleaseStore.fetch_latest(opts)
  end

  @tag :tmp_dir
  test "legacy history metadata and download refer to the same latest checkpoint", %{tmp_dir: dir} do
    releases = [
      release("history-old", "old", :history),
      release("history-new", "new", :history),
      %{"tag_name" => "history-partial"}
    ]

    opts =
      store(fn
        @releases, _ -> releases
        "/old/meta", _ -> %{"to_snapshot_id" => "old", "generated_at" => "2026-01-01"}
        "/new/meta", _ -> %{"to_snapshot_id" => "new", "generated_at" => "2026-02-01"}
        "/new/body", _ -> "archive bytes"
      end)

    path = Path.join(dir, "history/archive")
    assert {:ok, %{"to_snapshot_id" => "new"}} = ReleaseStore.fetch_history_meta(opts)
    assert :ok = ReleaseStore.download_history_archive(path, opts)
    assert File.read!(path) == "archive bytes"
  end

  @tag :tmp_dir
  test "invalid release metadata and failed requests remain distinct from missing assets", %{
    tmp_dir: dir
  } do
    opts =
      store(fn
        @releases, _ ->
          [release("snapshot-bad", "bad", :snapshot), release("history-bad", "bad", :history)]

        "/bad/meta", _ ->
          %{}
      end)

    assert {:error, {:invalid_snapshot_release, "snapshot-bad"}} =
             ReleaseStore.fetch_snapshot_index(opts)

    assert {:error, {:invalid_history_release, "history-bad"}} =
             ReleaseStore.fetch_history_meta(opts)

    empty = store(fn @releases, _ -> [] end)
    assert {:error, :not_found} = ReleaseStore.fetch_history_meta(empty)

    assert {:error, :not_found} =
             ReleaseStore.download_history_archive(Path.join(dir, "absent"), empty)

    denied = store(fn @releases, _ -> :denied end)
    assert {:error, {:http_status, 403, _}} = ReleaseStore.fetch_snapshot_index(denied)
    assert {:error, {:http_status, 403, _}} = ReleaseStore.fetch_history_meta(denied)

    assert {:error, {:http_status, 403, _}} =
             ReleaseStore.download_history_archive(Path.join(dir, "denied"), denied)

    assert File.ls!(dir) == []
  end

  defp release(tag, id, type) do
    {data, meta} =
      case type do
        :snapshot -> {Snapshot.snapshot_filename(), Snapshot.snapshot_meta_filename()}
        :history -> {Snapshot.history_archive_filename(), Snapshot.history_meta_filename()}
      end

    %{
      "tag_name" => tag,
      "assets" => [
        %{"name" => data, "url" => "https://example.test/#{id}/body"},
        %{"name" => meta, "browser_download_url" => "https://example.test/#{id}/meta"}
      ]
    }
  end

  defp store(response) do
    plug = fn conn ->
      conn = Plug.Conn.fetch_query_params(conn)
      reply(conn, response)
    end

    [repo: "example/catalog", req_opts: [plug: plug, retry: false]]
  end

  defp reply(%{request_path: @releases <> "/tags/" <> _} = conn, _response),
    do: Plug.Conn.send_resp(conn, 404, "")

  defp reply(conn, response) do
    case response.(conn.request_path, conn.query_params["page"]) do
      :denied -> Plug.Conn.send_resp(conn, 403, "denied")
      bytes when is_binary(bytes) -> Plug.Conn.send_resp(conn, 200, bytes)
      json -> Req.Test.json(conn, json)
    end
  end
end
