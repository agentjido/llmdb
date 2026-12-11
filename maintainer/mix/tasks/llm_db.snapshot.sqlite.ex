defmodule Mix.Tasks.LlmDb.Snapshot.Sqlite do
  use Mix.Task

  @shortdoc "Build a read-only SQLite catalog from a verified snapshot and checkpoint"
  @moduledoc """
  Builds an SQLite artifact from a full snapshot and matching installed history.

      mix llm_db.snapshot.sqlite --snapshot path/to/snapshot.json \
        --history-dir path/to/history --output path/to/catalog.sqlite

  Requires `sqlite3` with JSON functions. The task reads only local inputs and
  prints a JSON manifest with the schema, source and history revisions, file
  SHA-256 digest, byte count, and row counts. It replaces the output only after
  verification. Open the artifact with `sqlite3 -readonly path/to/catalog.sqlite`.
  """

  alias LLMDB.{Snapshot, Snapshot.SQLite}

  @impl Mix.Task
  def run(args) do
    LLMDB.MixTask.ensure_checkout_project!("llm_db.snapshot.sqlite")

    Mix.Task.run("app.start")

    {opts, rest, invalid} =
      OptionParser.parse(args, strict: [snapshot: :string, history_dir: :string, output: :string])

    case {opts[:snapshot], opts[:history_dir], opts[:output], rest, invalid} do
      {snapshot, history, output, [], []}
      when is_binary(snapshot) and is_binary(history) and is_binary(output) ->
        case SQLite.build(snapshot, history, output) do
          {:ok, manifest} -> Mix.shell().info(Snapshot.encode(manifest))
          {:error, reason} -> Mix.raise("SQLite catalog build failed: #{inspect(reason)}")
        end

      _ ->
        Mix.raise(
          "Use --snapshot PATH --history-dir DIR --output PATH to build the SQLite catalog"
        )
    end
  end
end
