defmodule LLMDB.Snapshot.BuildReportTest do
  use ExUnit.Case, async: true

  alias LLMDB.Snapshot
  alias LLMDB.Snapshot.Builder

  defmodule FixtureSource do
    @behaviour LLMDB.Source

    @impl true
    def load(%{rows: rows}), do: {:ok, %{"openai" => %{id: :openai, models: rows}}}
    def load(%{error: error}), do: {:error, error}
  end

  setup do
    dir = Path.join(System.tmp_dir!(), "llmdb-build-report-#{System.unique_integer([:positive])}")
    File.mkdir_p!(dir)
    on_exit(fn -> File.rm_rf!(dir) end)

    rows = [
      model("absent", %{aliases: ["old"]}),
      model("retired", %{retired: true}),
      model("replaced", %{lifecycle: %{replacement: "new"}})
    ]

    {:ok, baseline} = Builder.build(sources: [{FixtureSource, %{rows: rows}}], output_dir: dir)
    Builder.write!(baseline)

    %{
      baseline: baseline,
      options: [
        output_dir: dir,
        baseline_path: baseline.snapshot_path,
        report_path: Path.join(dir, "report.json")
      ]
    }
  end

  test "a partial preview cannot pass a complete build without a report" do
    sources = [
      {FixtureSource, %{rows: [model("available")]}},
      {FixtureSource, %{error: :no_cache}}
    ]

    assert {:ok, preview} = Builder.build(sources: sources)
    assert preview.metadata["model_count"] == 1

    assert {:error, {:incomplete_catalog, report}} =
             Builder.build(sources: sources, require_complete: true)

    assert [%{load_error: nil}, %{load_error: ":no_cache"}] = report.sources
  end

  test "source failure reports the source and leaves the verified baseline in place", context do
    sources = [{FixtureSource, %{error: :no_cache}}]
    assert {:error, :incomplete_catalog} = Builder.build([{:sources, sources} | context.options])

    assert %{"status" => "blocked", "sources" => [source]} = read_report(context.options)
    assert source["name"] == inspect(FixtureSource)
    assert source["load_error"] == ":no_cache"
    assert {:ok, snapshot} = Snapshot.read(context.baseline.snapshot_path)
    assert snapshot["snapshot_id"] == context.baseline.snapshot_id
  end

  test "invalid required row reports the exact provider and ID", context do
    rows = [model("kept"), model("invalid", %{limits: %{context: -42}})]
    sources = [{FixtureSource, %{rows: rows}}]

    assert {:error, :incomplete_catalog} = Builder.build([{:sources, sources} | context.options])
    assert %{"sources" => [source]} = read_report(context.options)
    assert [%{"id" => "invalid", "provider" => "openai"}] = source["rejected_rows"]
  end

  test "audited build blocks orphaned offers and duplicate identities within a source", context do
    orphan_rows = [model("orphan", %{provider: :anthropic})]
    sources = [{FixtureSource, %{rows: orphan_rows}}]

    assert {:error, :incomplete_catalog} = Builder.build([{:sources, sources} | context.options])

    assert %{
             "status" => "blocked",
             "orphaned_offers" => [%{"provider" => "anthropic", "id" => "orphan"}]
           } =
             read_report(context.options)

    duplicate_rows = [model("dup"), model("dup", %{name: "Duplicate"})]
    dup_sources = [{FixtureSource, %{rows: duplicate_rows}}]

    assert {:error, :incomplete_catalog} =
             Builder.build([{:sources, dup_sources} | context.options])

    assert %{
             "status" => "blocked",
             "sources" => [
               %{
                 "duplicate_identities" => [
                   %{"kind" => "model", "provider" => "openai", "id" => "dup"}
                 ]
               }
             ]
           } = read_report(context.options)
  end

  test "an ordinary feed removal has a distinct reason and cache age is reported", context do
    sources = [{FixtureSource, %{rows: [model("new")]}}]
    assert {:ok, candidate} = Builder.build([{:sources, sources} | context.options])

    report = read_report(context.options)
    assert report["status"] == "verified"
    assert report["snapshot_id"] == candidate.snapshot_id
    assert report["baseline_snapshot_id"] == context.baseline.snapshot_id
    assert [%{"provider" => "openai", "id" => "new"}] = report["changes"]["additions"]

    assert [
             %{"id" => "absent", "reason" => "source_absence", "aliases" => ["old"]},
             %{"id" => "replaced", "reason" => "replacement", "replacement" => %{"id" => "new"}},
             %{"id" => "retired", "reason" => "confirmed_retirement"}
           ] = report["changes"]["removals"]

    assert Enum.any?(report["caches"], fn cache ->
             cache["status"] == "verified_cache" and cache["age_seconds"] > 86_400
           end)
  end

  defp model(id, extra \\ %{}), do: Map.merge(%{id: id, provider: :openai}, extra)
  defp read_report(opts), do: opts[:report_path] |> File.read!() |> Jason.decode!()
end
