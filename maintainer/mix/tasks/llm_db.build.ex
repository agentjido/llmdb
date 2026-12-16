defmodule Mix.Tasks.LlmDb.Build do
  use Mix.Task

  @shortdoc "Build the MessagePack CDB and snapshot exports from configured sources"

  @moduledoc """
  Builds `catalog.cdb` and the JSON publication files from one validated catalog.

  The default build writes all three files to the local build directory.
  The serialized integration and release workflows use
  `--install-source` to also update the tracked source snapshot.

  ## Usage

      mix llm_db.build
      mix llm_db.build --install-source
      mix llm_db.build --check
      mix llm_db.build --verify
      mix llm_db.build --output-dir tmp/llm_db/build
      mix llm_db.build --schema-version 2

  ## Options

    * `--check` - Verify the generated snapshot artifacts already match the
      expected output.
    * `--install-source` - Also install the built snapshot into the tracked
      source snapshot. This option is for serialized integration and release
      automation.
    * `--verify` - Write a local build artifact, read it with strict integrity,
      rebuild from the same inputs, and require the same semantic snapshot ID.
    * `--report` - Write a publication report to this path. Require valid source
      layers and compare the candidate to the verified packaged snapshot.
    * `--output-dir` - Directory for local snapshot build artifacts.
    * `--schema-version` - Snapshot wire schema to build (`1` by default; `2`
      opts into a side-by-side sparse artifact). Sparse v2 cannot be installed as
      the packaged default in this minor release.
  """

  alias LLMDB.{Build.Catalog, CDB, MixTask, Snapshot, Snapshot.Builder}

  @impl Mix.Task
  def run(args) do
    MixTask.ensure_checkout_project!("llm_db.build")

    opts =
      MixTask.options!(args,
        check: :boolean,
        install_source: :boolean,
        verify: :boolean,
        report: :string,
        output_dir: :string,
        schema_version: :integer
      )

    schema_version = opts[:schema_version] || Snapshot.schema_version()
    validate_schema_version!(schema_version, opts)
    validate_mode!(opts)

    Mix.Task.run("app.start")

    Mix.shell().info("Building the catalog from configured sources...")

    build_opts =
      Keyword.take(opts, [:output_dir, :schema_version])
      |> Keyword.merge(require_complete: true, report_path: opts[:report])

    artifact = build!(build_opts)

    unless opts[:check] do
      Catalog.build!(artifact.catalog, artifact.catalog_path)
      Builder.write!(artifact, install_source: opts[:install_source], report_path: opts[:report])
      print_summary(artifact, opts)
    end

    if opts[:check] || opts[:verify], do: check!(artifact, opts)

    if opts[:verify] do
      if build!(build_opts).snapshot_id != artifact.snapshot_id,
        do: Mix.raise("Catalog verification produced a different semantic snapshot ID")

      Mix.shell().info("✓ Catalog is strict and semantically reproducible.")
    end
  end

  defp build!(opts) do
    case Builder.build(opts) do
      {:ok, artifact} ->
        artifact

      {:error, reason} ->
        report = if path = opts[:report_path], do: " See #{path} for the build report.", else: ""
        Mix.raise("Snapshot build failed: #{inspect(reason)}.#{report}")
    end
  end

  defp check!(artifact, opts) do
    {catalog, exports} =
      if opts[:install_source] do
        {"priv/llm_db/catalog.cdb", [Snapshot.source_packaged_path()]}
      else
        {artifact.catalog_path, [artifact.snapshot_path, artifact.metadata_path]}
      end

    unless Builder.up_to_date?(artifact, opts) and
             CDB.with_open(catalog, & &1.revision) == {:ok, artifact.snapshot_id} do
      Mix.raise("""
      Snapshot artifacts are out of date. Rebuild with mix llm_db.build using the same output options.
      #{Enum.map_join([catalog | exports], "\n", &"  - #{&1}")}
      """)
    end

    Mix.shell().info("✓ Snapshot artifacts are up to date.")
  end

  defp print_summary(artifact, opts) do
    Mix.shell().info("""
    ✓ MessagePack catalog written to #{artifact.catalog_path}
    ✓ Snapshot written to #{artifact.snapshot_path}
    ✓ Metadata written to #{artifact.metadata_path}
    Snapshot ID: #{artifact.snapshot_id}
    Schema:      v#{artifact.schema_version}
    Providers:   #{artifact.metadata["provider_count"]}
    Models:      #{artifact.metadata["model_count"]}
    """)

    if opts[:install_source],
      do: Mix.shell().info("✓ Source snapshot: #{Snapshot.source_packaged_path()}")
  end

  defp validate_mode!(opts) do
    if opts[:verify] == true and (opts[:check] == true or opts[:install_source] == true) do
      Mix.raise("--verify cannot be combined with --check or --install-source")
    end
  end

  defp validate_schema_version!(schema_version, opts) do
    unless schema_version in Snapshot.supported_schema_versions() do
      Mix.raise(
        "Unsupported snapshot schema version #{inspect(schema_version)}; expected one of #{inspect(Snapshot.supported_schema_versions())}"
      )
    end

    if schema_version == Snapshot.sparse_schema_version() and
         opts[:install_source] == true do
      Mix.raise(
        "Sparse snapshot schema v#{schema_version} is opt-in and cannot be installed as the packaged default in this minor release"
      )
    end
  end
end
