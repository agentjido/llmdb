defmodule LLMDB.History.BundleTest do
  use ExUnit.Case, async: true

  alias LLMDB.History.Bundle
  alias LLMDB.History.Reader
  alias LLMDB.Maintenance.History.BundleWriter
  alias LLMDB.Snapshot

  @tag :tmp_dir
  test "installs a checkpoint without stale generated files", %{tmp_dir: dir} do
    source_dir = Path.join(dir, "source")
    destination_dir = Path.join(dir, "destination")
    bundle_dir = Path.join(dir, "bundle")

    write_ndjson(source_dir, "events/2026.ndjson", event("new"))

    write_ndjson(source_dir, "snapshots.ndjson", %{
      "snapshot_id" => "new",
      "captured_at" => event("new")["captured_at"],
      "event_count" => 1
    })

    write_json(source_dir, "meta.json", %{"to_snapshot_id" => "new", "event_count" => 1})
    write_json(source_dir, Snapshot.history_state_filename(), %{"to_snapshot_id" => "new"})
    write_json(source_dir, Snapshot.snapshot_index_filename(), %{"snapshots" => []})
    write_json(source_dir, Snapshot.latest_filename(), %{"snapshot_id" => "new"})

    write_file(destination_dir, "events/2025.ndjson", ~s({"event_id":"stale"}\n))
    write_file(destination_dir, ".incremental-transaction/manifest.json", "stale")
    write_json(destination_dir, Snapshot.history_state_filename(), %{"to_snapshot_id" => "old"})
    write_json(destination_dir, "lineage_overrides.json", %{"lineage" => %{}})
    File.chmod!(destination_dir, 0o750)

    assert {:ok, bundle} =
             BundleWriter.bundle(history_dir: source_dir, output_dir: bundle_dir)

    assert :ok = Bundle.install_archive(bundle.archive_path, destination_dir)

    refute File.exists?(Path.join(destination_dir, "events/2025.ndjson"))
    refute File.exists?(Path.join(destination_dir, ".incremental-transaction"))
    assert File.exists?(Path.join(destination_dir, "events/2026.ndjson"))

    assert read_json(destination_dir, Snapshot.history_state_filename())["to_snapshot_id"] ==
             "new"

    assert File.exists?(Path.join(destination_dir, "lineage_overrides.json"))
    assert Bitwise.band(File.stat!(destination_dir).mode, 0o777) == 0o750
  end

  @tag :tmp_dir
  test "a damaged archive cannot replace history on disk", %{tmp_dir: dir} do
    source_dir = Path.join(dir, "source")
    destination_dir = Path.join(dir, "destination")
    bundle_dir = Path.join(dir, "bundle")

    write_json(destination_dir, "meta.json", %{
      "to_snapshot_id" => "last-good",
      "event_count" => 1
    })

    write_ndjson(destination_dir, "events/2026.ndjson", event("last-good"))
    assert {:ok, expected} = Reader.read(destination_dir)

    write_json(source_dir, "meta.json", %{"to_snapshot_id" => "new", "event_count" => 2})
    write_file(source_dir, "events/2026.ndjson", Jason.encode!(event("new")) <> "\n{truncated\n")
    assert {:ok, bundle} = BundleWriter.bundle(history_dir: source_dir, output_dir: bundle_dir)

    assert {:error, {:invalid_history_record, _path, 2, _reason}} =
             Bundle.install_archive(bundle.archive_path, destination_dir)

    assert {:ok, ^expected} = Reader.read(destination_dir)
  end

  @tag :tmp_dir
  test "an incomplete archive with empty meta.json cannot replace history on disk", %{
    tmp_dir: dir
  } do
    source_dir = Path.join(dir, "source")
    destination_dir = Path.join(dir, "destination")
    bundle_dir = Path.join(dir, "bundle")

    write_json(destination_dir, "meta.json", %{
      "to_snapshot_id" => "last-good",
      "event_count" => 1
    })

    write_ndjson(destination_dir, "events/2026.ndjson", event("last-good"))
    assert {:ok, expected} = Reader.read(destination_dir)

    write_json(source_dir, "meta.json", %{})
    assert {:ok, bundle} = BundleWriter.bundle(history_dir: source_dir, output_dir: bundle_dir)

    assert {:error, :incomplete_history_bundle} =
             Bundle.install_archive(bundle.archive_path, destination_dir)

    assert {:ok, ^expected} = Reader.read(destination_dir)
  end

  @tag :tmp_dir
  test "recovers a stale install lock and restores an interrupted swap", %{tmp_dir: dir} do
    source_dir = Path.join(dir, "source")
    destination_dir = Path.join(dir, "destination")
    bundle_dir = Path.join(dir, "bundle")
    lock_dir = destination_dir <> ".installing"
    backup_dir = Path.join(lock_dir, "previous")

    write_json(backup_dir, "lineage_overrides.json", %{"lineage" => %{"a" => "b"}})
    write_json(lock_dir, "lock.json", %{"os_pid" => "999999", "started_at" => 1})

    write_ndjson(source_dir, "events/2026.ndjson", event("recovered"))
    write_json(source_dir, "meta.json", %{"to_snapshot_id" => "recovered", "event_count" => 1})
    assert {:ok, bundle} = BundleWriter.bundle(history_dir: source_dir, output_dir: bundle_dir)

    assert :ok = Bundle.install_archive(bundle.archive_path, destination_dir)
    assert read_json(destination_dir, "meta.json")["to_snapshot_id"] == "recovered"
    assert read_json(destination_dir, "lineage_overrides.json") == %{"lineage" => %{"a" => "b"}}
    refute File.exists?(lock_dir)
  end

  defp event(revision) do
    %{
      "event_id" => revision,
      "type" => "model_added",
      "snapshot_id" => revision,
      "captured_at" => "2026-12-05T12:00:00Z",
      "model_key" => "openai:model"
    }
  end

  defp write_ndjson(dir, path, value), do: write_file(dir, path, Jason.encode!(value) <> "\n")

  defp write_json(dir, path, value), do: write_file(dir, path, Jason.encode!(value))

  defp write_file(dir, path, value) do
    full_path = Path.join(dir, path)
    File.mkdir_p!(Path.dirname(full_path))
    File.write!(full_path, value)
  end

  defp read_json(dir, path) do
    dir
    |> Path.join(path)
    |> File.read!()
    |> Jason.decode!()
  end
end
