defmodule Mix.Tasks.LlmDb.History.Sync do
  use Mix.Task

  @shortdoc "Installs the published history bundle into priv/llm_db/history"

  @moduledoc """
  Downloads the published history bundle from the snapshot store and extracts it
  into the local history directory.

  ## Usage

      mix llm_db.history.sync
      mix llm_db.history.sync --output-dir priv/llm_db/history
      mix llm_db.history.sync --repo agentjido/llmdb

  ## Options

  - `--output-dir` - Directory for generated history files (default: `priv/llm_db/history`)
  - `--repo` - GitHub repository slug (default: `agentjido/llmdb`)
  - `--index-tag` - Shared snapshot-store compatibility option
  - `--cache-dir` - Local snapshot cache directory
  """

  alias LLMDB.MixTask
  alias LLMDB.{History.Bundle, Snapshot.ReleaseStore}

  @impl Mix.Task
  def run(args) do
    LLMDB.MixTask.ensure_checkout_project!("llm_db.history.sync")

    opts = MixTask.release_options!(args, output_dir: :string)

    output_dir = Bundle.history_dir(opts[:output_dir])

    store_overrides = MixTask.release_overrides(opts)

    Mix.shell().info("Syncing published history bundle...")

    sync!(output_dir, store_overrides)
  end

  defp sync!(output_dir, store_overrides) do
    suffix = :crypto.strong_rand_bytes(12) |> Base.url_encode64(padding: false)
    archive_path = Path.join(System.tmp_dir!(), "llm_db-history-#{suffix}.tar.gz")

    try do
      case ReleaseStore.download_history_archive(archive_path, store_overrides) do
        :ok ->
          install!(archive_path, output_dir)

        {:error, :not_found} ->
          Mix.raise("""
          History sync failed: no published history bundle was found.

          Seed the snapshot store first with:

              mix llm_db.history.migrate_git --publish
          """)

        {:error, reason} ->
          Mix.raise("History sync failed: #{inspect(reason)}")
      end
    after
      File.rm(archive_path)
    end
  end

  defp install!(archive_path, output_dir) do
    with :ok <- Bundle.install_archive(archive_path, output_dir) do
      meta =
        case Bundle.read_meta(output_dir) do
          {:ok, meta} -> meta
          _ -> %{}
        end

      Mix.shell().info("✓ History sync complete")
      Mix.shell().info("  output dir:      #{output_dir}")
      Mix.shell().info("  to snapshot:     #{meta["to_snapshot_id"] || "unknown"}")
      Mix.shell().info("  generated at:    #{meta["generated_at"] || "unknown"}")
    else
      {:error, reason} ->
        Mix.raise("History sync failed while extracting archive: #{inspect(reason)}")
    end
  end
end
