defmodule LLMDB.Maintenance.Commands.SnapshotSqlite do
  @moduledoc false

  alias LLMDB.{Snapshot, Snapshot.SQLite}

  def run(args) do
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
