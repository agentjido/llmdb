defmodule LLMDB.Snapshot.Builder do
  @moduledoc """
  Builds canonical snapshot artifacts from configured sources.

  Used by the source checkout's `mix llm_db.build` and
  `mix llm_db.snapshot.publish` tasks.
  """

  alias LLMDB.{Config, Engine, Snapshot, Source}
  alias LLMDB.Snapshot.BuildReport

  @lifecycle_policy "priv/llm_db/local/deprecated-families.toml"

  @type artifact :: %{
          snapshot: map(),
          snapshot_id: String.t(),
          schema_version: pos_integer(),
          metadata: map(),
          output_dir: String.t(),
          snapshot_path: String.t(),
          metadata_path: String.t()
        }

  @spec build(keyword()) :: {:ok, artifact()} | {:error, term()}
  def build(opts \\ []) do
    config = Config.get()

    engine_opts = [
      sources: Keyword.get(opts, :sources, Source.configured()),
      lifecycle_policy: Keyword.get(opts, :lifecycle_policy, default_policy(opts)),
      allow: config.allow,
      deny: config.deny,
      prefer: config.prefer
    ]

    with {:ok, engine_snapshot, inputs} <-
           build_inputs(engine_opts, opts[:report_path], opts[:require_complete]) do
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

      artifact = %{
        snapshot: snapshot,
        snapshot_id: snapshot_id,
        schema_version: schema_version,
        metadata: metadata,
        output_dir: output_dir,
        snapshot_path: Path.join(output_dir, Snapshot.snapshot_filename()),
        metadata_path: Path.join(output_dir, Snapshot.snapshot_meta_filename())
      }

      with :ok <- verify_inputs(artifact, inputs, opts), do: {:ok, artifact}
    end
  end

  defp build_inputs(opts, nil, true) do
    with {:ok, snapshot, _inputs} <- Engine.audit_build(opts), do: {:ok, snapshot, nil}
  end

  defp build_inputs(opts, nil, _) do
    with {:ok, snapshot} <- Engine.run(opts), do: {:ok, snapshot, nil}
  end

  defp build_inputs(opts, report_path, _) do
    case Engine.audit_build(opts) do
      {:error, {:incomplete_catalog, inputs}} ->
        BuildReport.reject(report_path, inputs, :incomplete_catalog)

      {:error, reason} ->
        BuildReport.reject(report_path, %{}, reason)

      {:ok, _snapshot, _inputs} = result ->
        result
    end
  end

  defp verify_inputs(_artifact, nil, _opts), do: :ok

  defp verify_inputs(artifact, inputs, opts) do
    baseline = Keyword.get_lazy(opts, :baseline_path, &Snapshot.source_packaged_path/0)
    BuildReport.verify(artifact, inputs, opts[:report_path], baseline)
  end

  @spec write!(artifact(), keyword()) :: artifact()
  def write!(artifact, opts \\ []) do
    ensure_installable!(artifact, opts)

    Snapshot.write!(artifact.snapshot_path, artifact.snapshot)
    Snapshot.write!(artifact.metadata_path, artifact.metadata)

    if Keyword.get(opts, :install_source, false) do
      Snapshot.write!(Snapshot.source_packaged_path(), artifact.snapshot)
    end

    artifact
  end

  @spec up_to_date?(artifact(), keyword()) :: boolean()
  def up_to_date?(artifact, opts \\ []) do
    if Keyword.get(opts, :install_source, false) do
      same_snapshot?(Snapshot.source_packaged_path(), artifact.snapshot_id)
    else
      same_snapshot?(artifact.snapshot_path, artifact.snapshot_id) and
        compare_file(artifact.metadata_path, artifact.metadata)
    end
  end

  defp same_snapshot?(path, expected_id) do
    match?(
      {:ok, %{"snapshot_id" => ^expected_id}},
      Snapshot.read(path, integrity_policy: :strict)
    )
  end

  defp default_policy(opts) do
    if !Keyword.has_key?(opts, :sources), do: @lifecycle_policy
  end

  defp compare_file(path, expected) do
    case File.read(path) do
      {:ok, content} ->
        case Jason.decode(content) do
          {:ok, actual} -> same_document?(actual, expected)
          {:error, _reason} -> false
        end

      {:error, _reason} ->
        false
    end
  end

  defp same_document?(%{"snapshot_id" => actual_id}, %{"snapshot_id" => expected_id})
       when is_binary(actual_id) and is_binary(expected_id) do
    actual_id == expected_id
  end

  defp same_document?(actual, expected) when is_map(actual) and is_map(expected) do
    comparable = fn document ->
      document
      |> Map.drop([
        "generated_at",
        "published_at",
        "snapshot_url",
        "snapshot_meta_url",
        "history_url"
      ])
    end

    comparable.(actual) == comparable.(expected)
  end

  defp output_dir(opts, schema_version) do
    default_dir =
      if schema_version == Snapshot.schema_version() do
        Snapshot.build_dir()
      else
        Snapshot.build_dir() <> "-v#{schema_version}"
      end

    opts
    |> Keyword.get(:output_dir, default_dir)
    |> expand_path()
  end

  defp ensure_installable!(artifact, opts) do
    if Keyword.get(opts, :install_source, false) and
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

  defp expand_path(path) when is_binary(path) do
    if Path.type(path) == :absolute do
      path
    else
      Path.expand(path)
    end
  end
end
