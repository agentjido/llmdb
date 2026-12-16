defmodule LLMDB.History.ReaderConcurrencyTest do
  use LLMDB.Test.HistoryCase, async: false

  alias LLMDB.History
  alias LLMDB.History.Reader

  # Keep one instrumented reader for the two races. Ordinary history tests
  # run against the original reader without any test hooks.
  setup_all do
    :ok = :meck.new(Reader, [:passthrough, :no_link])
    on_exit(fn -> :meck.unload(Reader) end)
    :ok
  end

  setup do
    :ok = :meck.reset(Reader)

    for {Reader, name, arity} <- :meck.expects(Reader, true) do
      :ok = :meck.delete(Reader, name, arity)
    end

    :ok
  end

  @tag :tmp_dir
  test "a cold reader retries when the checkpoint moves after inspection", %{tmp_dir: root} do
    dir = Path.join(root, "history")
    lock = dir <> ".installing"
    previous = Path.join(lock, "previous")

    write_meta(dir, 1, %{"to_snapshot_id" => "a"})
    write_events(dir, "2026", [event("a:1")])
    Application.put_env(:llm_db, :history_dir, dir)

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

  test "concurrent first readers verify one generation once" do
    dir = temp_history_dir()
    write_meta(dir, 1)
    write_events(dir, "2026", [event("a:1")])
    Application.put_env(:llm_db, :history_dir, dir)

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
end
