defmodule Mix.Tasks.LlmDb.Snapshot.Fetch do
  use Mix.Task

  alias LLMDB.{MixTask, Snapshot, Snapshot.ReleaseStore}

  @shortdoc "Fetch a published snapshot from GitHub Releases"

  @moduledoc """
  Fetches a published snapshot from GitHub Releases into a local output directory.

  ## Usage

      mix llm_db.snapshot.fetch
      mix llm_db.snapshot.fetch --ref <snapshot_id> --output-dir tmp/snapshots
  """

  @impl Mix.Task
  def run(args) do
    MixTask.ensure_checkout_project!("llm_db.snapshot.fetch")
    opts = MixTask.release_options!(args, ref: :string, output_dir: :string)

    ref =
      case opts[:ref] do
        ref when ref in [nil, "latest"] -> :latest
        snapshot_id -> snapshot_id
      end

    store_overrides = MixTask.release_overrides(opts)

    case ReleaseStore.fetch_snapshot(ref, store_overrides) do
      {:ok, %{snapshot: snapshot, snapshot_id: snapshot_id}} ->
        output_dir = Path.expand(opts[:output_dir] || Snapshot.build_dir())
        snapshot_path = Path.join(output_dir, Snapshot.snapshot_filename())
        metadata_path = Path.join(output_dir, Snapshot.snapshot_meta_filename())
        metadata = Snapshot.metadata(snapshot)

        Snapshot.write!(snapshot_path, snapshot)
        Snapshot.write!(metadata_path, metadata)

        Mix.shell().info("✓ Snapshot #{snapshot_id} fetched")
        Mix.shell().info("  snapshot: #{snapshot_path}")
        Mix.shell().info("  metadata: #{metadata_path}")

      {:error, reason} ->
        Mix.raise("Snapshot fetch failed: #{inspect(reason)}")
    end
  end
end
