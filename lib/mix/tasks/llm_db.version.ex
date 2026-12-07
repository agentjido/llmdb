defmodule Mix.Tasks.LlmDb.Version do
  @moduledoc """
  Updates the version in mix.exs to CalVer format (YYYY.M.PATCH).

  - If current version is from a different month, resets to YYYY.M.0
  - If current version is from the same month, increments PATCH

  ## Usage

      mix llm_db.version

  ## Examples

      # Current: 2025.11.5, Today: December 2025
      # Result:  2025.12.0

      # Current: 2025.12.0, Today: December 2025  
      # Result:  2025.12.1
  """

  use Mix.Task

  @shortdoc "Bump version using CalVer (YYYY.M.PATCH)"

  @impl Mix.Task
  def run(args),
    do: LLMDB.MixTask.run_checkout!("llm_db.version", LLMDB.Maintenance.Commands.Version, args)
end
