defmodule LLMDB.Snapshot.Builder do
  @moduledoc """
  Prepares the validated catalog and its publication exports from the same inputs.

  Used by the source checkout's `mix llm_db.build` and
  `mix llm_db.snapshot.publish` tasks.
  """

  alias LLMDB.{Engine, Snapshot}
  alias LLMDB.Snapshot.BuildReport

  @type artifact :: %{
          catalog: map(),
          catalog_path: String.t(),
          snapshot: map(),
          snapshot_id: String.t(),
          schema_version: pos_integer(),
          metadata: map(),
          output_dir: String.t(),
          snapshot_path: String.t(),
          metadata_path: String.t()
        }

  @doc "Build a snapshot and its metadata in memory. If a report path is set, verify the candidate against the baseline."
  @spec build(keyword()) :: {:ok, artifact()} | {:error, term()}
  def build(opts \\ []) do
    # Local previews can use partial sources. Publication always requires a complete catalog.
    strict = opts[:require_complete] == true or not is_nil(opts[:report_path])

    case Engine.build_catalog(Keyword.put(opts, :require_complete, strict)) do
      {:ok, catalog, inputs} ->
        artifact = artifact(catalog, opts)
        baseline = Keyword.get_lazy(opts, :baseline_path, &Snapshot.source_packaged_path/0)

        with :ok <- BuildReport.verify(artifact, inputs, opts[:report_path], baseline),
             do: {:ok, artifact}

      {:error, {:incomplete_catalog, inputs}} ->
        BuildReport.reject(opts[:report_path], inputs, :incomplete_catalog)

      {:error, reason} ->
        BuildReport.reject(opts[:report_path], %{}, reason)
    end
  end

  defp artifact(engine_snapshot, opts) do
    schema_version = Keyword.get(opts, :schema_version, Snapshot.schema_version())
    output_dir = output_dir(opts, schema_version)
    snapshot = Snapshot.from_engine_snapshot(engine_snapshot, schema_version: schema_version)
    snapshot_id = snapshot["snapshot_id"]

    metadata =
      snapshot
      |> Snapshot.metadata(%{
        "generated_at" => DateTime.utc_now() |> DateTime.to_iso8601()
      })
      |> maybe_put_parent_snapshot_id(opts)

    %{
      catalog:
        Map.merge(engine_snapshot, %{schema_version: schema_version, snapshot_id: snapshot_id}),
      catalog_path: Path.join(output_dir, "catalog.cdb"),
      snapshot: snapshot,
      snapshot_id: snapshot_id,
      schema_version: schema_version,
      metadata: metadata,
      output_dir: output_dir,
      snapshot_path: Path.join(output_dir, Snapshot.snapshot_filename()),
      metadata_path: Path.join(output_dir, Snapshot.snapshot_meta_filename())
    }
  end

  @doc "Write the snapshot and metadata to the output directory and optionally install the source snapshot."
  @spec write!(artifact(), keyword()) :: artifact()
  def write!(artifact, opts \\ []) do
    ensure_installable!(artifact, opts)

    Snapshot.write!(artifact.snapshot_path, artifact.snapshot)
    Snapshot.write!(artifact.metadata_path, artifact.metadata)

    if opts[:install_source] && artifact.snapshot_path != Snapshot.source_packaged_path() do
      unless opts[:report_path] && up_to_date?(artifact, opts) do
        File.cp!(artifact.snapshot_path, Snapshot.source_packaged_path())
      end
    end

    artifact
  end

  @doc "Check the snapshot ID and local build metadata, or just the source ID for an installation."
  @spec up_to_date?(artifact(), keyword()) :: boolean()
  def up_to_date?(artifact, opts \\ []) do
    if Keyword.get(opts, :install_source, false) do
      same_snapshot?(Snapshot.source_packaged_path(), artifact.snapshot_id)
    else
      same_snapshot?(artifact.snapshot_path, artifact.snapshot_id) and
        same_metadata?(artifact.metadata_path, artifact.snapshot_id)
    end
  end

  defp same_snapshot?(path, expected_id) do
    match?(
      {:ok, %{"snapshot_id" => ^expected_id}},
      Snapshot.read(path, integrity_policy: :strict)
    )
  end

  defp same_metadata?(path, id) do
    with {:ok, bytes} <- File.read(path),
         {:ok, %{"snapshot_id" => ^id}} <- Jason.decode(bytes) do
      true
    else
      _ -> false
    end
  end

  defp output_dir(opts, schema_version) do
    suffix = if schema_version == Snapshot.schema_version(), do: "", else: "-v#{schema_version}"
    Path.expand(opts[:output_dir] || Snapshot.build_dir() <> suffix)
  end

  defp ensure_installable!(artifact, opts) do
    if opts[:install_source] &&
         artifact.schema_version != Snapshot.schema_version() do
      raise ArgumentError,
            "sparse schema v#{artifact.schema_version} is opt-in and cannot replace the packaged v1 snapshot in this minor release"
    end
  end

  defp maybe_put_parent_snapshot_id(metadata, opts) do
    case Keyword.get(opts, :parent_snapshot_id) do
      nil -> metadata
      parent_snapshot_id -> Map.put(metadata, "parent_snapshot_id", parent_snapshot_id)
    end
  end
end
