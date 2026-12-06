defmodule LLMDB.History.Rebuilder do
  @moduledoc """
  Rebuilds snapshot-based history artifacts from an ordered snapshot observation chain.

  The observation chain is typically sourced from `snapshot-index.json` and contains
  entries keyed by immutable `snapshot_id`, with optional provenance such as
  `captured_at`, `source_commit`, and `parent_snapshot_id`.

  Direct use is documentation-deprecated in favor of
  `mix llm_db.history.rebuild`.
  """

  alias LLMDB.Maintenance.History.Rebuilder

  @type observation :: Rebuilder.observation()
  @type summary :: Rebuilder.summary()

  @spec rebuild(keyword()) :: {:ok, summary()} | {:error, term()}
  defdelegate rebuild(opts), to: Rebuilder
end
