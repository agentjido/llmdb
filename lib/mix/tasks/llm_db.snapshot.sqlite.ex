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

  @impl Mix.Task
  def run(args),
    do:
      LLMDB.MixTask.run_checkout!(
        "llm_db.snapshot.sqlite",
        LLMDB.Maintenance.Commands.SnapshotSqlite,
        args
      )
end
