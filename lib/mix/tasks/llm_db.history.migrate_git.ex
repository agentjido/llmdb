defmodule Mix.Tasks.LlmDb.History.MigrateGit do
  use Mix.Task

  @shortdoc "One-time reachable Git migration into snapshot-store history artifacts"

  @moduledoc """
  Performs the one-time migration from legacy Git-tracked metadata commits into
  content-addressed snapshots plus snapshot-based history artifacts.

  By default this writes local artifacts only. With `--publish`, it also seeds
  GitHub Releases with all discovered immutable snapshots and uploads a rebuilt
  compact catalog index and latest history bundle as immutable generations.
  """

  @impl Mix.Task
  def run(args),
    do:
      LLMDB.MixTask.run_checkout!(
        "llm_db.history.migrate_git",
        LLMDB.Maintenance.Commands.HistoryMigrateGit,
        args
      )
end
