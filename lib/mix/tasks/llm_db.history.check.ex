defmodule Mix.Tasks.LlmDb.History.Check do
  use Mix.Task

  @shortdoc "Checks whether local history matches the published history bundle"

  @moduledoc """
  Checks whether the local installed history bundle matches the published
  history metadata in the snapshot store.

  ## Usage

      mix llm_db.history.check
      mix llm_db.history.check --allow-missing
      mix llm_db.history.check --allow-outdated
      mix llm_db.history.check --output-dir priv/llm_db/history

  ## Options

  - `--allow-missing` - Treat missing history output as success (default: `false`)
  - `--allow-outdated` - Treat an older local history bundle as success (default: `false`)
  - `--output-dir` - History directory (default: `priv/llm_db/history`)
  - `--repo` - GitHub repository slug (default: `agentjido/llmdb`)
  - `--index-tag` - Shared snapshot-store compatibility option
  - `--cache-dir` - Local snapshot cache directory
  """

  @impl Mix.Task
  def run(args),
    do:
      LLMDB.MixTask.run_checkout!(
        "llm_db.history.check",
        LLMDB.Maintenance.Commands.HistoryCheck,
        args
      )
end
