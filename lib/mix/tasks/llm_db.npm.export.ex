defmodule Mix.Tasks.LlmDb.Npm.Export do
  use Mix.Task

  @shortdoc "Export the canonical snapshot as NPM provider shards"

  @moduledoc """
  Exports the canonical packaged snapshot into provider shards for the NPM
  workspace.

      mix llm_db.npm.export
      mix llm_db.npm.export --output packages/llmdb/generated
  """

  @impl Mix.Task
  def run(args),
    do:
      LLMDB.MixTask.run_checkout!("llm_db.npm.export", LLMDB.Maintenance.Commands.NpmExport, args)
end
