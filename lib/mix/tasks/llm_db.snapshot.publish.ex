defmodule Mix.Tasks.LlmDb.Snapshot.Publish do
  use Mix.Task

  alias LLMDB.{Snapshot, Snapshot.Builder, Snapshot.ReleaseStore}
  alias LLMDB.Snapshot.BuildReport

  @shortdoc "Publish a canonical snapshot to GitHub Releases"
  @source_paths ~w(config lib mix.exs mix.lock priv/llm_db/local priv/llm_db/remote priv/llm_db/upstream priv/llm_db/snapshot.json)

  @moduledoc """
  Builds and publishes a canonical snapshot to GitHub Releases.

  This creates or repairs the immutable snapshot release for the current
  `snapshot_id`. It also publishes `latest.json` and `snapshot-index.json` to
  one immutable `catalog-index-<generation>` release.

  Use `--report PATH` to set the location of the publication report. The
  default is `publication-report.json` in the snapshot build directory.
  """

  @impl Mix.Task
  def run(args) do
    ensure_llm_db_project!()

    {opts, _, invalid} =
      OptionParser.parse(args,
        strict: [
          output_dir: :string,
          repo: :string,
          index_tag: :string,
          cache_dir: :string,
          report: :string
        ]
      )

    if invalid != [] do
      Mix.raise("Invalid options: #{inspect(invalid)}")
    end

    Mix.Task.run("app.start")

    report_path = opts[:report] || Path.join(Snapshot.build_dir(), "publication-report.json")

    store_overrides =
      []
      |> maybe_put(:repo, opts[:repo])
      |> maybe_put(:index_tag, opts[:index_tag])
      |> maybe_put(:cache_dir, opts[:cache_dir])

    existing_snapshots =
      case ReleaseStore.fetch_snapshot_index(store_overrides) do
        {:ok, snapshots} -> snapshots
        {:error, :not_found} -> []
        {:error, reason} -> reject!(report_path, {:snapshot_index_fetch_failed, reason})
      end

    store_overrides = Keyword.put(store_overrides, :snapshot_index, existing_snapshots)
    latest_entry = List.last(existing_snapshots)
    baseline = publication_baseline!(existing_snapshots, store_overrides, report_path)
    latest_snapshot_id = baseline[:parent_snapshot_id]

    build_opts =
      baseline
      |> Keyword.put(:report_path, report_path)
      |> maybe_put(:output_dir, opts[:output_dir])

    with {:ok, artifact} <- Builder.build(build_opts) do
      unless Builder.up_to_date?(artifact, install_source: true) do
        Mix.raise("The verified build does not match the committed packaged snapshot")
      end

      artifact = put_in(artifact, [:metadata, "source_commit"], source_commit!())
      artifact = Builder.write!(artifact)

      known_snapshot? =
        Enum.any?(existing_snapshots, fn snapshot ->
          snapshot["snapshot_id"] == artifact.snapshot_id
        end)

      if known_snapshot? do
        Mix.shell().info(
          "Snapshot #{artifact.snapshot_id} already published; verifying release..."
        )
      end

      {:ok, snapshot_tag} =
        ReleaseStore.ensure_snapshot_release(
          artifact.snapshot_path,
          artifact.metadata_path,
          artifact.snapshot_id,
          store_overrides
        )

      published_at = DateTime.utc_now() |> DateTime.to_iso8601()

      entry =
        artifact.metadata
        |> Map.put("published_at", published_at)
        |> Map.put("parent_snapshot_id", latest_snapshot_id)
        |> Map.put("tag", snapshot_tag)
        |> Map.put(
          "snapshot_url",
          ReleaseStore.asset_url(snapshot_tag, Snapshot.snapshot_filename(), store_overrides)
        )
        |> Map.put(
          "snapshot_meta_url",
          ReleaseStore.asset_url(snapshot_tag, Snapshot.snapshot_meta_filename(), store_overrides)
        )

      {latest_to_publish, snapshots} =
        if latest_snapshot_id == artifact.snapshot_id do
          {latest_entry || entry, existing_snapshots}
        else
          {entry, existing_snapshots ++ [entry]}
        end

      latest_path = Path.join(artifact.output_dir, Snapshot.latest_filename())
      index_path = Path.join(artifact.output_dir, Snapshot.snapshot_index_filename())

      Snapshot.write!(latest_path, latest_to_publish)

      Snapshot.write!(index_path, %{
        "schema_version" => Snapshot.schema_version(),
        "snapshots" => snapshots
      })

      {:ok, index_tag} =
        ReleaseStore.publish_snapshot_index([index_path, latest_path], store_overrides)

      Mix.shell().info("✓ Snapshot #{artifact.snapshot_id} published")
      Mix.shell().info("  snapshot release: #{snapshot_tag}")
      Mix.shell().info("  catalog index:    #{index_tag}")
      Mix.shell().info("  latest index:     #{latest_path}")
      Mix.shell().info("  snapshot index:   #{index_path}")
    else
      {:error, reason} ->
        Mix.raise("Snapshot publish failed: #{inspect(reason)}")
    end
  end

  defp publication_baseline!([], _store_overrides, _report_path), do: []

  defp publication_baseline!(snapshots, store_overrides, report_path) do
    case List.last(snapshots) do
      %{"snapshot_id" => id} when is_binary(id) and id != "" ->
        case ReleaseStore.fetch_snapshot(id, store_overrides) do
          {:ok, %{path: path}} ->
            [parent_snapshot_id: id, baseline_path: path]

          {:error, reason} ->
            reject!(report_path, {:publication_baseline_fetch_failed, id, reason})
        end

      _other ->
        reject!(report_path, :invalid_publication_baseline)
    end
  end

  @spec reject!(Path.t(), term()) :: no_return()
  defp reject!(report_path, reason) do
    BuildReport.reject(report_path, %{}, reason)
    Mix.raise("Snapshot publish failed: #{inspect(reason)}")
  end

  defp maybe_put(opts, _key, nil), do: opts
  defp maybe_put(opts, key, value), do: Keyword.put(opts, key, value)

  defp source_commit! do
    case System.cmd("git", ["status", "--porcelain", "--" | @source_paths],
           stderr_to_stdout: true
         ) do
      {"", 0} ->
        case System.cmd("git", ["rev-parse", "HEAD"], stderr_to_stdout: true) do
          {commit, 0} ->
            String.trim(commit)

          {output, status} ->
            Mix.raise("Could not resolve snapshot source commit (#{status}): #{output}")
        end

      {changes, 0} ->
        Mix.raise("Snapshot publication requires committed source inputs:\n#{changes}")

      {output, status} ->
        Mix.raise("Could not inspect snapshot source inputs (#{status}): #{output}")
    end
  end

  defp ensure_llm_db_project! do
    app = Mix.Project.config()[:app]

    if app != :llm_db do
      Mix.raise("""
      mix llm_db.snapshot.publish can only be run inside the llm_db project itself.
      """)
    end
  end
end
