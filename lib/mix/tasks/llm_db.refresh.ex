defmodule Mix.Tasks.LlmDb.Refresh do
  use Mix.Task

  @shortdoc "Refresh a downstream application's local LLMDB catalog"
  @moduledoc """
  Pulls configured upstream catalogs and writes a local snapshot for
  `LLMDB.CatalogWatcher`. Run it from the consuming Mix project.

      mix llm_db.refresh --dir /var/lib/my_app/llmdb

  Models.dev and OpenRouter are the default sources. Configure
  `:llm_db, :refresh_sources` to select other source adapters and options.
  """

  @impl Mix.Task
  def run(args) do
    case OptionParser.parse!(args, strict: [dir: :string]) do
      {[dir: directory], []} ->
        Mix.Task.run("app.start", ["--no-start"])

        case Application.ensure_all_started(:llm_db) do
          {:ok, _apps} -> refresh(Path.expand(directory))
          {:error, reason} -> Mix.raise("Could not start LLMDB: #{inspect(reason)}")
        end

      _ ->
        Mix.raise("Usage: mix llm_db.refresh --dir DIRECTORY")
    end
  end

  defp refresh(directory) do
    case LLMDB.Refresh.run(directory) do
      {:ok, result} ->
        Mix.shell().info("Catalog #{result.status}: #{result.snapshot_id}")

        if result.deferred_providers != [] do
          Mix.shell().info("Deferred provider IDs: #{Enum.join(result.deferred_providers, ", ")}")
        end

      {:error, reason} ->
        Mix.raise("Catalog refresh failed: #{inspect(reason)}")
    end
  end
end
