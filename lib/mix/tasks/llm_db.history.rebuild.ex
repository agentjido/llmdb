defmodule Mix.Tasks.LlmDb.History.Rebuild do
  use Mix.Task

  @shortdoc "Rebuild snapshot-based history artifacts from the published snapshot store"

  @moduledoc """
  Rebuilds local history artifacts from the published snapshot observation chain,
  then bundles the result and optionally publishes `history.tar.gz` plus
  `history-meta.json` to one immutable `history-latest-<generation>` release.

  By default, the task installs the latest published checkpoint and processes
  only new snapshots. Use `--full` for an audit or repair rebuild.
  """

  @impl Mix.Task
  def run(args),
    do:
      LLMDB.MixTask.run_checkout!(
        "llm_db.history.rebuild",
        LLMDB.Maintenance.Commands.HistoryRebuild,
        args
      )
end
