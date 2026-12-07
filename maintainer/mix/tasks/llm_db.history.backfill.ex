defmodule Mix.Tasks.LlmDb.History.Backfill do
  use Mix.Task
  @dialyzer {:nowarn_function, run: 1}

  @shortdoc "Deprecated: legacy Git-to-NDJSON history backfill"

  @deprecation """
  warning: mix llm_db.history.backfill is deprecated and retained only for compatibility.
  Seed history once with `mix llm_db.history.migrate_git --publish`, then use
  `mix llm_db.history.rebuild --publish`. The legacy task may be removed no
  earlier than v2027.0.0.
  """

  @moduledoc """
  > #### Deprecated {: .warning}
  >
  > This legacy task remains callable for compatibility. Seed snapshot-based
  > history once with `mix llm_db.history.migrate_git --publish`, then use
  > `mix llm_db.history.rebuild --publish`. Removal may occur no earlier than
  > `v2027.0.0`, after at least one minor release deprecation window.

  Backfills model history from committed provider snapshots using the legacy
  Git-to-NDJSON implementation.

  The task walks git history for `priv/llm_db/providers/*.json`, computes model
  deltas per commit, and writes append-only history artifacts:

  - `priv/llm_db/history/events/YYYY.ndjson`
  - `priv/llm_db/history/snapshots.ndjson`
  - `priv/llm_db/history/meta.json`

  ## Usage

      mix llm_db.history.backfill
      mix llm_db.history.backfill --force
      mix llm_db.history.backfill --from <sha>
      mix llm_db.history.backfill --to <ref>
      mix llm_db.history.backfill --output-dir priv/llm_db/history

  ## Options

  - `--force` - Remove existing generated history files first
  - `--from` - Start commit SHA/ref (inclusive)
  - `--to` - End commit SHA/ref (default: `HEAD`)
  - `--output-dir` - Directory for generated history files (default: `priv/llm_db/history`)
  """

  @impl Mix.Task
  @deprecated "use mix llm_db.history.migrate_git --publish once, then mix llm_db.history.rebuild --publish; may be removed in v2027.0.0"
  def run(args) do
    LLMDB.MixTask.ensure_checkout_project!("llm_db.history.backfill")
    Mix.shell().error(@deprecation)

    {opts, _, invalid} =
      OptionParser.parse(args,
        strict: [
          force: :boolean,
          from: :string,
          to: :string,
          output_dir: :string
        ]
      )

    if invalid != [] do
      Mix.raise("Invalid options: #{inspect(invalid)}")
    end

    runtime_opts =
      []
      |> maybe_put(:force, opts[:force] == true)
      |> maybe_put(:from, opts[:from])
      |> maybe_put(:to, opts[:to])
      |> maybe_put(:output_dir, opts[:output_dir])

    Mix.shell().info("Backfilling model history from git...")

    case apply(LLMDB.History.Backfill, :run, [runtime_opts]) do
      {:ok, summary} ->
        Mix.shell().info("✓ History backfill complete")
        Mix.shell().info("  commits scanned:   #{summary.commits_scanned}")
        Mix.shell().info("  commits processed: #{summary.commits_processed}")
        Mix.shell().info("  snapshots written: #{summary.snapshots_written}")
        Mix.shell().info("  events written:    #{summary.events_written}")
        Mix.shell().info("  output dir:        #{summary.output_dir}")
        Mix.shell().info("  from commit:       #{summary.from_commit}")
        Mix.shell().info("  to commit:         #{summary.to_commit}")

      {:error, reason} ->
        Mix.raise("History backfill failed: #{inspect(reason)}")
    end
  end

  defp maybe_put(opts, _key, nil), do: opts
  defp maybe_put(opts, _key, false), do: opts
  defp maybe_put(opts, key, value), do: Keyword.put(opts, key, value)
end
