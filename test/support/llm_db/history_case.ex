defmodule LLMDB.Test.HistoryCase do
  @moduledoc false
  use ExUnit.CaseTemplate

  alias LLMDB.History

  using do
    quote do
      import LLMDB.Test.HistoryCase
    end
  end

  setup do
    previous_history_dir = Application.fetch_env(:llm_db, :history_dir)

    on_exit(fn ->
      clear_history_cache()

      case previous_history_dir do
        :error -> Application.delete_env(:llm_db, :history_dir)
        {:ok, dir} -> Application.put_env(:llm_db, :history_dir, dir)
      end
    end)

    :ok
  end

  def write_meta(dir, event_count, overrides \\ %{}) do
    File.mkdir_p!(Path.join(dir, "events"))

    meta = %{
      "snapshots_written" => 3,
      "unique_snapshots_written" => 3,
      "events_written" => event_count,
      "from_snapshot_id" => "a",
      "to_snapshot_id" => "c",
      "generated_at" => "2026-02-25T00:00:00Z",
      "source" => "snapshot_store"
    }

    File.write!(
      Path.join(dir, "meta.json"),
      Jason.encode!(Map.merge(meta, overrides), pretty: true)
    )
  end

  def write_events(dir, year, events) do
    path = Path.join([dir, "events", "#{year}.ndjson"])

    lines =
      events
      |> Enum.map(&Jason.encode!/1)
      |> Enum.map_join("\n", & &1)

    File.write!(path, lines <> "\n")
  end

  def temp_history_dir do
    suffix = :crypto.strong_rand_bytes(12) |> Base.url_encode64(padding: false)
    path = Path.join(System.tmp_dir!(), "llm_db_history_test_#{suffix}")

    File.mkdir!(path)
    on_exit(fn -> File.rm_rf!(path) end)
    path
  end

  def event(event_id) do
    %{
      "schema_version" => 1,
      "event_id" => event_id,
      "snapshot_id" => event_id,
      "source_commit" => event_id,
      "captured_at" => "2026-01-01T00:00:00Z",
      "type" => "introduced",
      "model_key" => "openai:gpt-4o",
      "lineage_key" => "openai:gpt-4o",
      "provider" => "openai",
      "model_id" => "gpt-4o",
      "changes" => []
    }
  end

  def clear_history_cache, do: History.clear_cache()
end
