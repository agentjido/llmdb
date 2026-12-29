defmodule LLMDB.CatalogPerformanceTest do
  use ExUnit.Case, async: false

  @id "gpt-6.2-sol"
  @opts [match: :exact, with_revision: true]

  @tag :load
  test "eight readers see the same offer and revision across 512 indexed lookups" do
    assert {:ok, %{id: @id}, _} = expected = LLMDB.model(:openai, @id, @opts)

    1..8
    |> Task.async_stream(
      fn _ ->
        Enum.all?(1..64, fn _ -> LLMDB.model(:openai, @id, @opts) == expected end)
      end,
      max_concurrency: 8
    )
    |> Enum.each(fn result -> assert result == {:ok, true} end)
  end

  test "loading the catalog view keeps the exact row and revision for single and concurrent readers" do
    on_exit(&LLMDB.Store.clear!/0)
    LLMDB.Store.clear!()
    assert {:ok, %{id: @id}, _} = expected = LLMDB.model(:openai, @id, @opts)

    assert {:ok, _} = LLMDB.load([])
    assert LLMDB.model(:openai, @id, @opts) == expected

    1..8
    |> Task.async_stream(fn _ -> LLMDB.model(:openai, @id, @opts) end, max_concurrency: 8)
    |> Enum.each(fn result -> assert result == {:ok, expected} end)
  end

  @tag :bench
  test "eight warm exact lookups cost less BEAM work than a single provider scan" do
    lookup = fn -> LLMDB.model(:openai, @id, @opts) end
    scan = fn -> Enum.find(LLMDB.models(:openai), &(&1.id == @id)) end
    assert {:ok, row, _} = lookup.()
    assert scan.() == row

    # Compare process reductions in the same VM. Elapsed time depends on CI load.
    indexed = reductions(fn -> Enum.each(1..8, fn _ -> lookup.() end) end)
    scanned = reductions(scan)
    # .agents/benchmark runs `--only bench` and reads this line to report both counts.
    report = "8 exact reads used #{indexed} reductions, one scan used #{scanned}"

    if Enum.any?(
         ExUnit.configuration()[:include],
         &(match?(:bench, &1) or match?({:bench, _}, &1))
       ),
       do: IO.puts(report)

    assert indexed < scanned, report
  end

  defp reductions(work) do
    {:reductions, before} = Process.info(self(), :reductions)
    work.()
    {:reductions, total} = Process.info(self(), :reductions)
    total - before
  end
end
