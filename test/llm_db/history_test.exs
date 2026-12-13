defmodule LLMDB.HistoryTest do
  use ExUnit.Case, async: false

  alias LLMDB.History
  alias LLMDB.History.Reader

  setup do
    previous_history_dir = Application.get_env(:llm_db, :history_dir)

    on_exit(fn ->
      clear_history_cache()

      if previous_history_dir == nil do
        Application.delete_env(:llm_db, :history_dir)
      else
        Application.put_env(:llm_db, :history_dir, previous_history_dir)
      end
    end)

    :ok
  end

  test "available?/0 is false when history files are missing" do
    dir = temp_history_dir()
    File.rm_rf!(dir)

    Application.put_env(:llm_db, :history_dir, dir)
    clear_history_cache()

    refute History.available?()
    assert {:error, :history_unavailable} = History.meta()
  end

  test "corrupt metadata preserves the last verified index" do
    dir = temp_history_dir()
    write_meta(dir, 1)
    write_events(dir, "2026", [event("a:1")])

    Application.put_env(:llm_db, :history_dir, dir)
    clear_history_cache()

    assert History.available?()
    File.write!(Path.join(dir, "meta.json"), "not-json")

    assert {:error, _reason} = History.reload()
    assert History.available?()
    assert {:ok, %{"events_written" => 1}} = History.meta()
    assert {:ok, [%{"event_id" => "a:1"}]} = History.recent(1)

    clear_history_cache()
    refute History.available?()
    assert {:error, :history_unavailable} = History.meta()
  end

  test "a different history directory must have its own verified generation" do
    dir = temp_history_dir()
    other = temp_history_dir()
    write_meta(dir, 1)
    write_events(dir, "2026", [event("a:1")])
    Application.put_env(:llm_db, :history_dir, dir)

    assert {:ok, [%{"event_id" => "a:1"}]} = History.recent(1)

    Application.put_env(:llm_db, :history_dir, other)
    assert {:error, :history_unavailable} = History.recent(1)

    write_meta(other, 1)
    refute History.available?()
    assert {:error, :history_unavailable} = History.meta()

    write_events(other, "2026", [event("b:1")])
    assert {:ok, [%{"event_id" => "b:1"}]} = History.recent(1)
  end

  test "readers retain the last generation throughout an incremental update" do
    dir = temp_history_dir()
    write_meta(dir, 1, %{"to_snapshot_id" => "a"})
    write_events(dir, "2026", [event("a:1")])
    Application.put_env(:llm_db, :history_dir, dir)

    assert {:ok, [%{"event_id" => "a:1"}]} = History.recent(1)

    transaction = Path.join(dir, ".incremental-transaction")
    File.mkdir_p!(transaction)
    write_meta(dir, 1, %{"to_snapshot_id" => "b"})
    write_events(dir, "2026", [event("b:1")])

    assert {:error, :history_update_in_progress} = History.reload()
    assert {:ok, [%{"event_id" => "a:1"}]} = History.recent(1)

    File.rmdir!(transaction)
    assert {:ok, [%{"event_id" => "b:1"}]} = History.recent(1)
  end

  @tag :tmp_dir
  test "a cold reader can use the previous checkpoint during bundle promotion", %{tmp_dir: root} do
    dir = Path.join(root, "history")
    symlink = Path.join(root, "configured-history")
    lock = dir <> ".installing"
    previous = Path.join(lock, "previous")

    write_meta(dir, 1, %{"to_snapshot_id" => "a"})
    write_events(dir, "2026", [event("a:1")])
    File.ln_s!("history", symlink)
    File.mkdir!(lock)
    File.rename!(dir, previous)

    for path <- [dir, symlink] do
      clear_history_cache()
      Application.put_env(:llm_db, :history_dir, path)

      assert {:ok, [%{"event_id" => "a:1"}], %{"to_snapshot_id" => "a"}} =
               History.recent_with_meta(1)

      assert {:ok, %{"to_snapshot_id" => "a"}} = History.Bundle.read_meta(path)
    end

    write_meta(dir, 1, %{"to_snapshot_id" => "b"})
    write_events(dir, "2026", [event("b:1")])

    assert {:ok, [%{"event_id" => "b:1"}], %{"to_snapshot_id" => "b"}} =
             History.recent_with_meta(1)
  end

  @tag :tmp_dir
  test "a cold reader retries when the checkpoint moves after inspection", %{tmp_dir: root} do
    dir = Path.join(root, "history")
    lock = dir <> ".installing"
    previous = Path.join(lock, "previous")

    write_meta(dir, 1, %{"to_snapshot_id" => "a"})
    write_events(dir, "2026", [event("a:1")])
    Application.put_env(:llm_db, :history_dir, dir)

    :meck.new(Reader, [:passthrough, :no_link])
    on_exit(fn -> :meck.unload(Reader) end)

    :meck.expect(Reader, :read, fn
      ^dir, signature ->
        File.mkdir!(lock)
        File.rename!(dir, previous)
        :meck.passthrough([dir, signature])

      path, signature ->
        :meck.passthrough([path, signature])
    end)

    assert {:ok, [%{"event_id" => "a:1"}], %{"to_snapshot_id" => "a"}} =
             History.recent_with_meta(1)
  end

  test "a malformed or incomplete generation leaves verified events and metadata available" do
    dir = temp_history_dir()
    write_meta(dir, 1, %{"to_snapshot_id" => "a"})
    write_events(dir, "2026", [event("a:1")])
    Application.put_env(:llm_db, :history_dir, dir)

    assert {:ok, [%{"event_id" => "a:1"}], %{"to_snapshot_id" => "a"}} =
             History.recent_with_meta(1)

    path = Path.join([dir, "events", "2026.ndjson"])
    write_meta(dir, 2, %{"to_snapshot_id" => "b"})
    write_events(dir, "2026", [event("b:1")])
    File.write!(path, "bad-json\n", [:append])

    assert {:error, {:invalid_history_record, ^path, 2, _}} = History.reload()

    assert {:ok, [%{"event_id" => "a:1"}], %{"to_snapshot_id" => "a"}} =
             History.timeline_with_meta(:openai, "gpt-4o")

    write_events(dir, "2026", [event("b:1")])

    assert {:error, {:history_metadata_mismatch, "events_written", 2, 1}} = History.reload()
    assert {:ok, [%{"event_id" => "a:1"}]} = History.recent(1)

    write_meta(dir, 1, %{"to_snapshot_id" => "b"})
    assert {:ok, :loaded} = History.reload()

    assert {:ok, [%{"event_id" => "b:1"}], %{"to_snapshot_id" => "b"}} =
             History.recent_with_meta(1)
  end

  test "rejects duplicate event IDs and events outside the recorded observations" do
    dir = temp_history_dir()
    write_meta(dir, 2)
    write_events(dir, "2026", [event("a:1"), event("a:1")])
    Application.put_env(:llm_db, :history_dir, dir)

    assert {:error, :duplicate_history_event_id} = History.reload()
    refute History.available?()

    a = event("a:1")

    write_meta(dir, 2, %{
      "snapshots_written" => 1,
      "unique_snapshots_written" => 1,
      "from_snapshot_id" => "a:1",
      "to_snapshot_id" => "a:1"
    })

    write_events(dir, "2026", [a, event("b:1")])

    snapshot = Map.take(a, ["snapshot_id", "source_commit", "captured_at"])

    File.write!(
      Path.join(dir, "snapshots.ndjson"),
      Jason.encode!(Map.put(snapshot, "event_count", 2)) <> "\n"
    )

    assert {:error, :history_snapshot_event_count_mismatch} = History.reload()
    refute History.available?()
  end

  test "rejects a generated history with missing snapshot observations" do
    dir = temp_history_dir()
    write_meta(dir, 1, %{"snapshot_index_path" => "snapshot-index.json"})
    write_events(dir, "2026", [event("a:1")])
    Application.put_env(:llm_db, :history_dir, dir)

    assert {:error, :history_snapshots_missing} = History.reload()
    refute History.available?()
  end

  test "timeline/2 follows lineage_key and returns deterministic ordering" do
    dir = temp_history_dir()
    write_meta(dir, 3)

    events = [
      %{
        "schema_version" => 1,
        "event_id" => "c:2",
        "snapshot_id" => "c",
        "source_commit" => "c",
        "captured_at" => "2026-01-03T00:00:00Z",
        "type" => "changed",
        "model_key" => "openai:gpt-4.1",
        "lineage_key" => "openai:gpt-4o",
        "provider" => "openai",
        "model_id" => "gpt-4.1",
        "changes" => [
          %{
            "path" => "limits.context",
            "op" => "replace",
            "before" => 128_000,
            "after" => 256_000
          }
        ]
      },
      %{
        "schema_version" => 1,
        "event_id" => "a:1",
        "snapshot_id" => "a",
        "source_commit" => "a",
        "captured_at" => "2026-01-01T00:00:00Z",
        "type" => "introduced",
        "model_key" => "openai:gpt-4o",
        "lineage_key" => "openai:gpt-4o",
        "provider" => "openai",
        "model_id" => "gpt-4o",
        "changes" => []
      },
      %{
        "schema_version" => 1,
        "event_id" => "b:1",
        "snapshot_id" => "b",
        "source_commit" => "b",
        "captured_at" => "2026-01-02T00:00:00Z",
        "type" => "introduced",
        "model_key" => "openai:gpt-4.1",
        "lineage_key" => "openai:gpt-4o",
        "provider" => "openai",
        "model_id" => "gpt-4.1",
        "changes" => []
      }
    ]

    write_events(dir, "2026", events)

    Application.put_env(:llm_db, :history_dir, dir)
    clear_history_cache()

    assert {:ok, timeline} = History.timeline(:openai, "gpt-4.1")
    assert Enum.map(timeline, & &1["event_id"]) == ["a:1", "b:1", "c:2"]

    assert {:ok, old_timeline} = History.timeline("openai", "gpt-4o")
    assert Enum.map(old_timeline, & &1["event_id"]) == ["a:1", "b:1", "c:2"]

    assert {:ok, []} = History.timeline(:openai, "does-not-exist")
  end

  test "recent/1 caps at 500 and sorts newest first" do
    dir = temp_history_dir()
    write_meta(dir, 510)

    events =
      Enum.map(1..510, fn i ->
        id = String.pad_leading(Integer.to_string(i), 4, "0")

        %{
          "schema_version" => 1,
          "event_id" => "e#{id}",
          "snapshot_id" => "s#{id}",
          "source_commit" => "s#{id}",
          "captured_at" => "2026-01-01T00:00:00Z",
          "type" => "changed",
          "model_key" => "openai:gpt-4o",
          "lineage_key" => "openai:gpt-4o",
          "provider" => "openai",
          "model_id" => "gpt-4o",
          "changes" => []
        }
      end)

    write_events(dir, "2026", events)

    Application.put_env(:llm_db, :history_dir, dir)
    clear_history_cache()

    assert {:ok, recent} = History.recent(600)
    assert length(recent) == 500
    assert hd(recent)["event_id"] == "e0510"
    assert List.last(recent)["event_id"] == "e0011"

    assert {:error, :invalid_limit} = History.recent(0)
  end

  test "available?/0 is safe under concurrent first-load calls" do
    dir = temp_history_dir()
    write_meta(dir, 1)

    write_events(dir, "2026", [
      %{
        "schema_version" => 1,
        "event_id" => "a:1",
        "snapshot_id" => "a",
        "source_commit" => "a",
        "captured_at" => "2026-01-01T00:00:00Z",
        "type" => "introduced",
        "model_key" => "openai:gpt-4o",
        "lineage_key" => "openai:gpt-4o",
        "provider" => "openai",
        "model_id" => "gpt-4o",
        "changes" => []
      }
    ])

    Application.put_env(:llm_db, :history_dir, dir)
    clear_history_cache()

    results =
      1..100
      |> Task.async_stream(
        fn _ -> History.available?() end,
        max_concurrency: 100,
        ordered: false,
        timeout: 15_000,
        on_timeout: :kill_task
      )
      |> Enum.to_list()

    refute Enum.any?(results, &match?({:exit, _}, &1))

    assert Enum.all?(results, fn
             {:ok, true} -> true
             _ -> false
           end)

    assert :ets.whereis(:llm_db_history) == :undefined
  end

  test "concurrent first readers verify one generation once" do
    dir = temp_history_dir()
    write_meta(dir, 1)
    write_events(dir, "2026", [event("a:1")])
    Application.put_env(:llm_db, :history_dir, dir)

    :meck.new(Reader, [:passthrough, :no_link])
    on_exit(fn -> :meck.unload(Reader) end)
    test = self()

    :meck.expect(Reader, :signature, fn path ->
      send(test, {:signature, self()})
      :meck.passthrough([path])
    end)

    :meck.expect(Reader, :read, fn dir, signature ->
      send(test, {:read, self()})

      receive do
        :verify -> :meck.passthrough([dir, signature])
      after
        5_000 -> {:error, :test_timeout}
      end
    end)

    first = Task.async(fn -> History.recent(1) end)
    assert_receive {:read, first_pid}

    next = Task.async(fn -> History.recent(1) end)
    next_pid = next.pid
    assert_receive {:signature, ^next_pid}
    refute_receive {:read, ^next_pid}
    send(first_pid, :verify)

    assert {:ok, [%{"event_id" => "a:1"}]} = Task.await(first)
    assert {:ok, [%{"event_id" => "a:1"}]} = Task.await(next)
    refute_receive {:read, _pid}
  end

  test "reload and clear replace one immutable cache entry deterministically" do
    dir = temp_history_dir()
    write_meta(dir, 1)
    write_events(dir, "2026", [event("a:1")])

    Application.put_env(:llm_db, :history_dir, dir)
    clear_history_cache()

    assert {:ok, [%{"event_id" => "a:1"}]} = History.recent(1)

    write_events(dir, "2026", [event("b:1")])
    assert {:ok, :loaded} = History.reload()
    assert {:ok, [%{"event_id" => "b:1"}]} = History.recent(1)

    assert :ok = History.clear_cache()
    assert :ok = History.clear_cache()
    assert {:ok, [%{"event_id" => "b:1"}]} = History.recent(1)
    assert :ets.whereis(:llm_db_history) == :undefined
  end

  defp write_meta(dir, event_count, overrides \\ %{}) do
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

  defp write_events(dir, year, events) do
    path = Path.join([dir, "events", "#{year}.ndjson"])

    lines =
      events
      |> Enum.map(&Jason.encode!/1)
      |> Enum.map_join("\n", & &1)

    File.write!(path, lines <> "\n")
  end

  defp temp_history_dir do
    suffix = :crypto.strong_rand_bytes(12) |> Base.url_encode64(padding: false)
    path = Path.join(System.tmp_dir!(), "llm_db_history_test_#{suffix}")

    File.mkdir!(path)
    on_exit(fn -> File.rm_rf!(path) end)
    path
  end

  defp event(event_id) do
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

  defp clear_history_cache, do: History.clear_cache()
end
