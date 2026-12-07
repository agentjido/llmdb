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

  @impl Mix.Task
  def run(args),
    do:
      LLMDB.MixTask.run_checkout!(
        "llm_db.history.sync",
        LLMDB.Maintenance.Commands.HistorySync,
        args
      )
end
