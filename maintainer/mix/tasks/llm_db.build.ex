defmodule Mix.Tasks.LlmDb.Build do
  use Mix.Task

  @shortdoc "Build the MessagePack CDB and snapshot exports from configured sources"

  @moduledoc """
  Builds `catalog.cdb` and the JSON publication files from one validated catalog.

  The snapshot is always written to a local build output directory.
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

  @dialyzer {:nowarn_function, run: 1}

  alias LLMDB.{Build.Catalog, CDB, MixTask, Snapshot.Builder}

  @impl Mix.Task
  def run(args) do
    LLMDB.MixTask.ensure_checkout_project!("llm_db.build")

    opts =
      MixTask.options!(args,
        check: :boolean,
        install_source: :boolean,
        verify: :boolean,
        report: :string,
        output_dir: :string,
        schema_version: :integer
      )

    schema_version = opts[:schema_version] || LLMDB.Snapshot.schema_version()
    validate_schema_version!(schema_version, opts)
    validate_mode!(opts)

    Mix.Task.run("app.start")

    build_opts =
      [require_complete: true]
      |> maybe_put(:output_dir, opts[:output_dir])
      |> maybe_put(:report_path, opts[:report])
      |> Keyword.put(:schema_version, schema_version)

    Mix.shell().info("Building the catalog from configured sources...\n")

    case Builder.build(build_opts) do
      {:ok, artifact} ->
        if opts[:verify] do
          verify!(artifact, build_opts)
        else
          maybe_check_or_write(artifact, opts)
        end

      {:error, reason} ->
        report = if opts[:report], do: " See #{opts[:report]} for the build report.", else: ""
        Mix.raise("Snapshot build failed: #{inspect(reason)}.#{report}")
    end
  end

  defp maybe_check_or_write(artifact, opts) do
    if opts[:check] do
      if Builder.up_to_date?(artifact, install_opts(opts)) and catalog_current?(artifact, opts) do
        Mix.shell().info("✓ Snapshot artifacts are up to date.")
      else
        expected_paths = expected_paths(artifact, opts)
        install_suffix = if opts[:install_source], do: " --install-source", else: ""

        Mix.raise("""
        Snapshot artifacts are out of date.

        Expected:
        #{Enum.map_join(expected_paths, "\n", &"  - #{&1}")}

        To fix this:
          mix llm_db.build#{install_suffix}
        """)
      end
    else
      Catalog.build!(artifact.snapshot, catalog_path(artifact))
      install_opts = install_opts(opts)

      artifact =
        if opts[:report] && opts[:install_source] && Builder.up_to_date?(artifact, install_opts) do
          Mix.shell().info("✓ Source snapshot already matches the verified build.")
          Builder.write!(artifact)
        else
          Builder.write!(artifact, install_opts)
        end

      print_summary(artifact, opts)
    end
  end

  defp print_summary(artifact, opts) do
    counts = LLMDB.Snapshot.counts(artifact.snapshot)

    Mix.shell().info("✓ MessagePack catalog written to #{catalog_path(artifact)}")
    Mix.shell().info("✓ Snapshot written to #{artifact.snapshot_path}")
    Mix.shell().info("✓ Metadata written to #{artifact.metadata_path}")

    if opts[:install_source] do
      Mix.shell().info("✓ Source snapshot installed to #{LLMDB.Snapshot.source_packaged_path()}")
    end

    Mix.shell().info("")
    Mix.shell().info("Summary:")
    Mix.shell().info("  Snapshot ID: #{artifact.snapshot_id}")
    Mix.shell().info("  Schema:      v#{artifact.schema_version}")
    Mix.shell().info("  Providers:   #{counts.provider_count}")
    Mix.shell().info("  Models:      #{counts.model_count}")
  end

  defp maybe_put(opts, _key, nil), do: opts
  defp maybe_put(opts, key, value), do: Keyword.put(opts, key, value)

  defp install_opts(opts) do
    [install_source: opts[:install_source] == true]
  end

  defp expected_paths(artifact, opts) do
    if opts[:install_source] do
      ["priv/llm_db/catalog.cdb", LLMDB.Snapshot.source_packaged_path()]
    else
      [catalog_path(artifact), artifact.snapshot_path, artifact.metadata_path]
    end
  end

  defp catalog_path(artifact), do: Path.join(artifact.output_dir, "catalog.cdb")

  defp catalog_current?(artifact, opts) do
    path = if opts[:install_source], do: "priv/llm_db/catalog.cdb", else: catalog_path(artifact)
    CDB.with_open(path, & &1.revision) == {:ok, artifact.snapshot_id}
  end

  defp verify!(artifact, build_opts) do
    Catalog.build!(artifact.snapshot, catalog_path(artifact))
    artifact = Builder.write!(artifact)

    with {:ok, strict_snapshot} <-
           LLMDB.Snapshot.read(artifact.snapshot_path, integrity_policy: :strict),
         true <- strict_snapshot["snapshot_id"] == artifact.snapshot_id,
         true <- catalog_current?(artifact, []),
         {:ok, rebuilt} <- Builder.build(build_opts),
         true <- rebuilt.snapshot_id == artifact.snapshot_id do
      Mix.shell().info("✓ Catalog is strict and semantically reproducible.")
      Mix.shell().info("  Snapshot ID: #{artifact.snapshot_id}")
    else
      false -> Mix.raise("Catalog verification produced a different semantic snapshot ID")
      {:error, reason} -> Mix.raise("Catalog verification failed: #{inspect(reason)}")
    end
  end

  defp validate_mode!(opts) do
    if opts[:verify] == true and (opts[:check] == true or opts[:install_source] == true) do
      Mix.raise("--verify cannot be combined with --check or --install-source")
    end
  end

  defp validate_schema_version!(schema_version, opts) do
    unless schema_version in LLMDB.Snapshot.supported_schema_versions() do
      Mix.raise(
        "Unsupported snapshot schema version #{inspect(schema_version)}; expected one of #{inspect(LLMDB.Snapshot.supported_schema_versions())}"
      )
    end

    if schema_version == LLMDB.Snapshot.sparse_schema_version() and
         opts[:install_source] == true do
      Mix.raise(
        "Sparse snapshot schema v#{schema_version} is opt-in and cannot be installed as the packaged default in this minor release"
      )
    end
  end
end
