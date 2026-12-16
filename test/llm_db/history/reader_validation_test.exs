defmodule LLMDB.History.ReaderValidationTest do
  use ExUnit.Case, async: true

  alias LLMDB.History.Reader

  @moduletag :tmp_dir

  @event %{
    "event_id" => "one",
    "snapshot_id" => "s",
    "type" => "model_added",
    "provider" => "openai",
    "model_id" => "vendor/model:v2",
    "captured_at" => "2026-12-01T10:00:00Z"
  }

  setup %{tmp_dir: dir} do
    File.mkdir_p!(Path.join(dir, "events"))
    meta = Path.join(dir, "meta.json")
    events = Path.join(dir, "events/2026.ndjson")
    File.write!(meta, ~s({"event_count":1}))
    File.write!(events, Jason.encode!(@event))
    %{meta: meta, events: events}
  end

  test "event keys retain the full ID and reject conflicting provider or lineage fields", %{
    tmp_dir: dir,
    events: events
  } do
    assert {:ok, %{events: [row]}} = Reader.read(dir)
    assert row["model_key"] == "openai:vendor/model:v2"
    assert row["lineage_key"] == row["model_key"]

    for changes <- [
          %{"model_key" => "other:vendor/model:v2"},
          %{"lineage_key" => "missing-provider"},
          %{"model_id" => nil},
          %{"captured_at" => 7},
          %{"changes" => [nil]}
        ] do
      File.write!(events, Jason.encode!(Map.merge(@event, changes)))
      assert {:error, {:invalid_history_record, ^events, 1, :invalid_event}} = Reader.read(dir)
    end
  end

  test "a stale signature cannot return rows from a different checkpoint", %{
    tmp_dir: dir,
    meta: meta
  } do
    assert {:ok, signature} = Reader.signature(dir)
    File.write!(meta, ~s({"event_count":1,"to_snapshot_id":"new"}))
    assert {:error, :history_changed_during_read} = Reader.read(dir, signature)
    assert {:ok, %{meta: %{"to_snapshot_id" => "new"}}} = Reader.read(dir)
    File.mkdir!(Path.join(dir, ".incremental-transaction"))
    assert {:error, :history_update_in_progress} = Reader.read(dir)
  end

  test "missing observations and unsupported metadata are distinct errors", %{
    tmp_dir: dir,
    meta: meta,
    events: events
  } do
    for {json, error} <- [
          {"[]", :invalid_history_shape},
          {~s({"schema_version":9}), :unsupported_history_schema},
          {~s({"snapshot_index_path":"index.json"}), :history_snapshots_missing}
        ] do
      File.write!(meta, json)
      assert {:error, ^error} = Reader.read(dir)
    end

    File.write!(meta, "{}")
    File.rm!(events)
    File.mkdir!(events)
    assert {:error, {:invalid_history_file, ^events}} = Reader.read(dir)
  end
end
