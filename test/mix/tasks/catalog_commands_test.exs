defmodule LLMDB.CatalogCommandsTest do
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias LLMDB.Maintenance.ReleasePublisher
  alias LLMDB.Snapshot
  alias LLMDB.Snapshot.ReleaseStore
  alias LLMDB.Test.GitHistoryFixture
  alias Mix.Tasks.LlmDb.Build
  alias Mix.Tasks.LlmDb.History.{Check, MigrateGit, Rebuild}
  alias Mix.Tasks.LlmDb.Snapshot.{Fetch, Publish}
  alias Mix.Tasks.LlmDb.Version, as: BumpVersion

  @moduletag :tmp_dir

  defmodule Source do
    @behaviour LLMDB.Source

    @impl true
    def load(%{id: id}) do
      {:ok, %{"openai" => %{id: :openai, models: [%{provider: :openai, id: id}]}}}
    end
  end

  # Replacing a covered module for each test purges the previous cover data.
  # Load each double once and clear both its calls and its stubs for every test.
  @release_modules [ReleaseStore, ReleasePublisher]

  setup_all do
    for mod <- @release_modules do
      :ok = :meck.new(mod, [:no_link])
      on_exit(fn -> :meck.unload(mod) end)
    end

    :ok
  end

  setup do
    :ok = :meck.reset(@release_modules)

    for {mod, function, arity} <- :meck.expects(@release_modules) do
      :ok = :meck.delete(mod, function, arity)
    end

    :meck.expect(ReleaseStore, :asset_url, fn tag, file, _ ->
      "https://example.test/#{tag}/#{file}"
    end)

    :meck.expect(ReleasePublisher, :ensure_snapshot_release, fn path, meta, id, _ ->
      assert read_json(path)["snapshot_id"] == id
      assert read_json(meta)["snapshot_id"] == id
      {:ok, "snapshot-" <> id}
    end)

    :meck.expect(ReleasePublisher, :publish_snapshot_index, fn paths, _ ->
      assert Enum.all?(paths, &File.regular?/1)
      {:ok, "catalog-index-1"}
    end)

    :meck.expect(ReleasePublisher, :publish_history_release, fn [archive, meta], id, _ ->
      assert File.stat!(archive).size > 0
      assert read_json(meta)["to_snapshot_id"] == id
      {:ok, "history-" <> id}
    end)

    :ok
  end

  describe "local snapshot build and publication" do
    setup %{tmp_dir: dir} do
      previous = Application.fetch_env(:llm_db, :sources)
      Application.put_env(:llm_db, :sources, [{Source, %{id: "original"}}])

      on_exit(fn ->
        case previous do
          :error -> Application.delete_env(:llm_db, :sources)
          {:ok, value} -> Application.put_env(:llm_db, :sources, value)
        end
      end)

      args = ["--output-dir", Path.join(dir, "build")]
      report = Path.join(dir, "report.json")
      %{args: args, report: report, publish: ["--report", report | args]}
    end

    test "only matching local artifacts and installed snapshots pass the build check", %{
      tmp_dir: dir,
      args: args,
      report: report
    } do
      File.cd!(dir, fn ->
        write_policy()

        out =
          capture_io(fn ->
            assert_raise Mix.Error, ~r/out of date/, fn -> Build.run(["--check" | args]) end
            Build.run(["--install-source" | args])
            Build.run(["--check" | args])

            # Mix compiles the runtime CDB separately from the JSON export.
            assert_raise Mix.Error, ~r/catalog.cdb/, fn ->
              Build.run(["--check", "--install-source" | args])
            end

            File.cp!(Path.join([dir, "build", "catalog.cdb"]), "priv/llm_db/catalog.cdb")
            Build.run(["--check", "--install-source" | args])
            Build.run(["--install-source", "--report", report | args])
            Build.run(["--verify" | args])
          end)

        assert out =~ "Snapshot artifacts are up to date"
        assert out =~ "strict and semantically reproducible"
        assert read_json(report)["status"] == "verified"
        original = File.read!(Snapshot.source_packaged_path())
        Application.put_env(:llm_db, :sources, [{Source, %{id: "different"}}])

        capture_io(fn ->
          assert_raise Mix.Error, ~r/Snapshot artifacts are out of date/, fn ->
            Build.run(["--check", "--install-source" | args])
          end
        end)

        assert File.read!(Snapshot.source_packaged_path()) == original
      end)
    end

    test "invalid modes and bad source policy cannot write a snapshot", %{
      tmp_dir: dir,
      args: args,
      report: report
    } do
      File.cd!(dir, fn ->
        assert_raise Mix.Error, ~r/Unsupported snapshot schema/, fn ->
          Build.run(["--schema-version", "7" | args])
        end

        assert_raise Mix.Error, ~r/--verify cannot/, fn ->
          Build.run(["--verify", "--install-source" | args])
        end

        capture_io(fn ->
          assert_raise Mix.Error, ~r/See .*report.json/, fn ->
            Build.run(["--report", report | args])
          end
        end)

        assert read_json(report)["status"] == "blocked"
        refute File.exists?(Snapshot.source_packaged_path())
      end)
    end

    test "an unusable index or parent records the failure before uploading anything", %{
      publish: args,
      report: report
    } do
      :meck.expect(ReleaseStore, :fetch_snapshot, fn "missing", _ -> {:error, :not_found} end)

      for {response, reason} <- [
            {{:error, :offline}, "snapshot_index_fetch_failed"},
            {{:ok, [%{}]}, "invalid_publication_baseline"},
            {{:ok, [%{"snapshot_id" => "missing"}]}, "publication_baseline_fetch_failed"}
          ] do
        :meck.expect(ReleaseStore, :fetch_snapshot_index, fn _ -> response end)
        assert_raise Mix.Error, ~r/Snapshot publish failed/, fn -> Publish.run(args) end
        assert read_json(report)["error"] =~ reason
      end

      assert :meck.num_calls(ReleasePublisher, :ensure_snapshot_release, 4) == 0
    end

    test "new, repeated, changed and uncommitted snapshots have distinct publication outcomes", %{
      publish: args,
      tmp_dir: dir
    } do
      {:ok, artifact} =
        Snapshot.Builder.build(sources: LLMDB.Source.configured(), output_dir: dir)

      fixture = GitHistoryFixture.create!(snapshot: artifact.snapshot)
      on_exit(fn -> GitHistoryFixture.cleanup(fixture) end)
      index = Path.join([dir, "build", Snapshot.snapshot_index_filename()])
      latest = Path.join([dir, "build", Snapshot.latest_filename()])
      :meck.expect(ReleaseStore, :fetch_snapshot_index, fn _ -> {:error, :not_found} end)

      GitHistoryFixture.in_repo(fixture.repo, fn ->
        assert capture_io(fn -> Publish.run(args) end) =~ "catalog-index-1"
        entry = read_json(latest)
        assert entry["source_commit"] == List.last(fixture.commits)
        assert read_json(index)["snapshots"] == [entry]

        :meck.expect(ReleaseStore, :fetch_snapshot_index, fn _ -> {:ok, [entry]} end)

        :meck.expect(ReleaseStore, :fetch_snapshot, fn id, _ ->
          assert id == entry["snapshot_id"]
          {:ok, %{path: Snapshot.source_packaged_path()}}
        end)

        assert capture_io(fn -> Publish.run(args) end) =~ "already published"
        assert read_json(index)["snapshots"] == [entry]

        Application.put_env(:llm_db, :sources, [{Source, %{id: "unverified"}}])
        assert_raise Mix.Error, ~r/does not match/, fn -> Publish.run(args) end

        Application.put_env(:llm_db, :sources, [{Source, %{id: "original"}}])
        File.write!("mix.exs", "uncommitted")
        assert_raise Mix.Error, ~r/requires committed source/, fn -> Publish.run(args) end
        assert :meck.num_calls(ReleasePublisher, :publish_snapshot_index, 2) == 2
      end)
    end
  end

  test "migrated history can rebuild from the published index and can resume from a checkpoint",
       %{tmp_dir: dir} do
    fixture = GitHistoryFixture.create!()
    on_exit(fn -> GitHistoryFixture.cleanup(fixture) end)
    snapshots = Path.join(dir, "snapshots")
    output = Path.join(dir, "output")
    history = Path.join(dir, "history")
    bundle = Path.join(dir, "bundle")
    index = Path.join(output, "snapshot-index.json")
    latest = Path.join(output, "latest.json")
    :meck.expect(ReleaseStore, :fetch_snapshot_index, fn _ -> {:error, :not_found} end)

    args = [
      "--from",
      hd(fixture.commits),
      "--to",
      List.last(fixture.commits),
      "--output-dir",
      output,
      "--snapshots-dir",
      snapshots,
      "--bundle-output-dir",
      bundle,
      "--snapshot-index-path",
      index,
      "--latest-path",
      latest,
      "--publish"
    ]

    GitHistoryFixture.in_repo(fixture.repo, fn ->
      assert capture_io(fn -> MigrateGit.run(args) end) =~ "Git history migration complete"
    end)

    entries = read_json(index)["snapshots"]
    assert length(entries) == 3
    assert List.last(entries) == read_json(latest)
    assert Enum.all?(entries, &String.starts_with?(&1["snapshot_url"], "https://example.test/"))
    :meck.expect(ReleaseStore, :fetch_snapshot_index, fn _ -> {:ok, entries} end)

    :meck.expect(ReleaseStore, :fetch_snapshot, fn id, opts ->
      assert opts[:snapshot_index] == entries
      {:ok, %{snapshot: read_json(Path.join([snapshots, id, Snapshot.snapshot_filename()]))}}
    end)

    args = ["--history-dir", history, "--output-dir", bundle]

    assert capture_io(fn -> Rebuild.run(["--publish", "--full" | args]) end) =~
             "published history release"

    assert read_json(Path.join(history, "meta.json"))["to_snapshot_id"] ==
             read_json(latest)["snapshot_id"]

    :meck.expect(ReleaseStore, :download_history_archive, fn destination, _ ->
      File.cp(Path.join(bundle, Snapshot.history_archive_filename()), destination)
    end)

    assert capture_io(fn -> Rebuild.run(args) end) =~ "already current"
    assert :meck.num_calls(ReleasePublisher, :publish_history_release, 3) == 2
  end

  test "a missing remote index or broken checkpoint stops a rebuild without publication", %{
    tmp_dir: dir
  } do
    args = ["--history-dir", dir]
    :meck.expect(ReleaseStore, :fetch_snapshot_index, fn _ -> {:error, :not_found} end)
    assert_raise Mix.Error, ~r/no published snapshot index/, fn -> Rebuild.run(args) end
    :meck.expect(ReleaseStore, :fetch_snapshot_index, fn _ -> {:error, :offline} end)
    assert_raise Mix.Error, ~r/:offline/, fn -> Rebuild.run(args) end
    :meck.expect(ReleaseStore, :fetch_snapshot_index, fn _ -> {:ok, []} end)
    :meck.expect(ReleaseStore, :download_history_archive, fn _, _ -> {:error, :denied} end)
    assert_raise Mix.Error, ~r/checkpoint download failed/, fn -> Rebuild.run(args) end
    assert :meck.num_calls(ReleasePublisher, :publish_history_release, 3) == 0
  end

  test "history check distinguishes missing, outdated, and matching event counts", %{tmp_dir: dir} do
    args = ["--output-dir", dir]
    :meck.expect(ReleaseStore, :fetch_history_meta, fn _ -> {:error, :not_found} end)
    assert_raise Mix.Error, ~r/no published history metadata/, fn -> Check.run(args) end
    assert capture_io(fn -> Check.run(["--allow-missing" | args]) end) =~ "metadata unavailable"
    :meck.expect(ReleaseStore, :fetch_history_meta, fn _ -> {:error, :denied} end)
    assert_raise Mix.Error, ~r/:denied/, fn -> Check.run(args) end
    assert capture_io(fn -> Check.run(["--allow-missing" | args]) end) =~ "metadata unavailable"
    meta = %{"to_snapshot_id" => "latest", "event_count" => 2}
    :meck.expect(ReleaseStore, :fetch_history_meta, fn _ -> {:ok, meta} end)
    assert_raise Mix.Error, ~r/history output is unavailable/, fn -> Check.run(args) end
    assert capture_io(fn -> Check.run(["--allow-missing" | args]) end) =~ "output unavailable"
    path = Path.join(dir, "meta.json")
    Snapshot.write!(path, %{"to_snapshot_id" => "latest", "events_written" => 1})
    assert_raise Mix.Error, ~r/local history bundle is outdated/, fn -> Check.run(args) end
    assert capture_io(fn -> Check.run(["--allow-outdated" | args]) end) =~ "older than"
    Snapshot.write!(path, meta)
    assert capture_io(fn -> Check.run(args) end) =~ "up to date"
  end

  test "fetch writes a matching snapshot and metadata and reports unknown IDs", %{tmp_dir: dir} do
    source = %{
      "schema_version" => 1,
      "version" => 2,
      "generated_at" => "2026-01-01T00:00:00Z",
      "providers" => %{}
    }

    id = Snapshot.snapshot_id(source)
    snapshot = Map.put(source, "snapshot_id", id)

    :meck.expect(ReleaseStore, :fetch_snapshot, fn
      :latest, _ -> {:ok, %{snapshot: snapshot, snapshot_id: id}}
      "unknown", _ -> {:error, :not_found}
    end)

    args = ["--output-dir", dir]
    assert capture_io(fn -> Fetch.run(args) end) =~ id

    assert_raise Mix.Error, ~r/Snapshot fetch failed/, fn ->
      Fetch.run(["--ref", "unknown" | args])
    end

    assert read_json(Path.join(dir, Snapshot.snapshot_filename())) == snapshot
    assert read_json(Path.join(dir, Snapshot.snapshot_meta_filename()))["snapshot_id"] == id
  end

  test "version increments the patch in the same month and resets it for other months", %{
    tmp_dir: dir
  } do
    date = Date.utc_today()
    month = "#{date.year}.#{date.month}"

    File.cd!(dir, fn ->
      for {before, patch} <- [{"#{month}.4-preview", 5}, {"2001.1.9", 0}, {"dev", 0}] do
        File.write!("mix.exs", ~s(@version "#{before}"))
        assert capture_io(fn -> BumpVersion.run([]) end) =~ before
        assert File.read!("mix.exs") == ~s(@version "#{month}.#{patch}")
      end
    end)
  end

  defp write_policy do
    File.mkdir_p!("priv/llm_db/local")
    File.write!("priv/llm_db/local/deprecated-families.toml", "[families]\n")
  end

  defp read_json(path), do: path |> File.read!() |> Jason.decode!()
end
