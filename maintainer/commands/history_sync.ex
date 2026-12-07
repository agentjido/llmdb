defmodule LLMDB.Maintenance.Commands.HistorySync do
  @moduledoc false

  alias LLMDB.MixTask
  alias LLMDB.{History.Bundle, Snapshot.ReleaseStore}

  def run(args) do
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
