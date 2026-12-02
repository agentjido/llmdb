defmodule LLMDB.Packaged do
  @moduledoc """
  Provides access to the packaged base snapshot.

  This is NOT a Source - it returns the pre-processed, version-stable snapshot
  that ships with each release. The snapshot has already been normalized,
  validated, merged, and enriched by the build-time ETL pipeline. Consumer
  filters and runtime indexes are applied later by `LLMDB.load/1`.

  Build-time sources produce future packaged snapshots through `LLMDB.Engine`.
  They are not contacted or merged automatically when consumers load this
  packaged snapshot at runtime.

  ## Loading Strategy

  Behavior controlled by `:compile_embed` configuration option:
  - `true` - Snapshot embedded at compile-time (zero runtime IO, recommended for production)
  - `false` - Snapshot loaded at runtime from the package with integrity checking

  ## Integrity and atom safety

  Production deployments can use `compile_embed: true` to eliminate runtime file
  I/O. Embedded and file-based documents pass through the same checksum,
  migration, structural-validation, and bounded atom-decoding contract.

  Snapshot IDs detect accidental corruption or content mismatch. They do not
  authenticate the snapshot or its publisher.

  ### Integrity Policy

  The `:integrity_policy` config option controls integrity check behavior:
  - `:strict` (default) - Fail on snapshot ID mismatch
  - `:warn` - Log warning and continue, useful in dev when snapshot regenerates frequently
  - `:off` - Skip mismatch warnings entirely

  In development, use `:warn` mode. The snapshot file is marked as an `@external_resource`,
  so Mix automatically recompiles the module when it changes, refreshing the hash.
  """

  require Logger
  alias LLMDB.Snapshot

  @snapshot_compile_path Application.app_dir(:llm_db, "priv/llm_db/snapshot.json")
  @catalog_compile_path Application.app_dir(:llm_db, "priv/llm_db/catalog.cdb")
  @external_resource @snapshot_compile_path
  @external_resource @catalog_compile_path
  @embed Application.compile_env(:llm_db, :compile_embed, false)

  @doc "Returns the configured path for a packaged or replacement JSON snapshot."
  @spec snapshot_path() :: Path.t()
  def snapshot_path, do: Snapshot.packaged_path()

  @doc false
  @spec cdb_source() :: {:embedded, binary()} | {:file, Path.t()} | nil
  if @embed do
    @embedded if File.regular?(@catalog_compile_path) and
                   not File.regular?(@snapshot_compile_path),
                 do: File.read!(@catalog_compile_path)

    if @embedded do
      def cdb_source do
        if is_nil(Application.get_env(:llm_db, :snapshot_path)), do: {:embedded, @embedded}
      end

      defp load_json, do: Snapshot.read(snapshot_path(), integrity_policy: integrity_policy())
    else
      def cdb_source, do: nil

      @snapshot if File.regular?(@snapshot_compile_path),
                  do: Jason.decode!(File.read!(@snapshot_compile_path))

      defp load_json do
        case @snapshot do
          nil -> {:error, :no_snapshot}
          snapshot -> Snapshot.prepare(snapshot, integrity_policy: integrity_policy())
        end
      end
    end
  else
    def cdb_source do
      path = Application.app_dir(:llm_db, "priv/llm_db/catalog.cdb")

      if is_nil(Application.get_env(:llm_db, :snapshot_path)) and
           not File.regular?(snapshot_path()) and File.regular?(path),
         do: {:file, path}
    end

    defp load_json, do: Snapshot.read(snapshot_path(), integrity_policy: integrity_policy())
  end

  @doc false
  @spec load() :: {:ok, map()} | {:error, term()}
  def load do
    case cdb_source() do
      nil ->
        load_json()

      source ->
        with {:ok, snapshot} <- LLMDB.CDB.with_open(source, &LLMDB.CDB.snapshot/1) do
          Snapshot.prepare(snapshot, integrity_policy: integrity_policy())
        end
    end
  end

  @doc "Returns the verified packaged base snapshot, or nil if it is unavailable."
  @spec snapshot() :: map() | nil
  def snapshot do
    case load() do
      {:ok, snapshot} ->
        snapshot

      {:error, reason} when reason in [:enoent, :no_snapshot] ->
        nil

      {:error, reason} ->
        Logger.error("llm_db: refusing to load packaged snapshot: #{inspect(reason)}")
        nil
    end
  end

  defp integrity_policy, do: Application.get_env(:llm_db, :integrity_policy, :strict)
end
