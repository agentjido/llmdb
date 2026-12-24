defmodule LLMDB.MixProject do
  use Mix.Project

  @version "2026.12.3"
  @source_url "https://github.com/agentjido/llmdb"
  @description "LLM model metadata catalog with fast, capability-aware lookups."

  def project do
    [
      app: :llm_db,
      version: @version,
      elixir: "~> 1.18",
      start_permanent: Mix.env() == :prod,
      deps: deps(),
      aliases: aliases(),
      compilers: List.insert_at(Mix.compilers(), -2, :llm_db_catalog),
      description: @description,
      package: package(),
      elixirc_paths: elixirc_paths(Mix.env()),
      test_ignore_filters: [
        "test/plumbline/standard.exs",
        "test/plumbline/evals/model_selector/reference.ex"
      ],
      test_coverage: [summary: [threshold: 50]],

      # Dialyzer configuration
      dialyzer: [
        plt_add_apps: [:mix]
      ],

      # Documentation
      name: "LLM DB",
      source_url: @source_url,
      homepage_url: @source_url,
      source_ref: @version,
      docs: [
        main: "readme",
        extras: [
          "README.md",
          "guides/api-and-support-policy.md",
          "guides/consumer-integration.md",
          "guides/model-spec-formats.md",
          "guides/model-struct-evolution-proposal.md",
          "guides/package-footprint.md",
          "guides/npm-package-spike.md",
          "guides/openai-devday-rollout.md",
          "guides/snapshot-formats.md",
          "guides/sqlite-catalog.md",
          "guides/pricing-and-billing.md",
          "guides/anthropic-pricing-audit.md",
          "guides/runtime-and-maintainer-boundaries.md",
          "guides/snapshot-ownership.md",
          "guides/schema-system.md",
          "guides/sources-and-engine.md",
          "guides/runtime-filters.md",
          "guides/using-the-data.md",
          "guides/release-process.md",
          "CHANGELOG.md"
        ],
        groups_for_extras: [
          Guides: ~r/guides\/.+\.md/
        ],
        groups_for_modules: [
          "Stable Runtime API": [
            LLMDB,
            LLMDB.History,
            LLMDB.LoadError,
            LLMDB.Model,
            LLMDB.Provider,
            LLMDB.Pricing,
            LLMDB.Spec
          ],
          "Supported Build Extensions": [
            LLMDB.Snapshot,
            LLMDB.Source
          ],
          "Supported Mix Tasks": [
            ~r/^Mix\.Tasks\.LlmDb\./
          ],
          "Maintainer Internals": [
            LLMDB.Archive,
            LLMDB.Engine,
            LLMDB.ExecutionContract,
            LLMDB.Snapshot.Builder,
            ~r/^LLMDB\.(Enrich|History|Validate)(\.|$)/,
            ~r/^LLMDB\.Sources\./
          ],
          "Internal Runtime Implementation": [
            LLMDB.Snapshot.ReleaseStore,
            ~r/^LLMDB\.(Catalog|Config|Generated|Loader|Merge|ModelResolver|Normalize|Packaged|Query|Runtime|Schema)(\.|$)/
          ]
        ]
      ]
    ]
  end

  defp elixirc_paths(env) do
    paths =
      if env in [:dev, :test] and File.dir?("maintainer"),
        do: ["lib", "maintainer"],
        else: ["lib"]

    if env == :test, do: paths ++ ["test/support"], else: paths
  end

  def application do
    [
      extra_applications: [:logger, :crypto],
      mod: {LLMDB.Application, []},
      env: Mix.Tasks.Compile.LlmDbCatalog.metadata()
    ]
  end

  defp deps do
    [
      {:zoi, "~> 0.19.0 or ~> 0.20.0"},
      {:jason, "~> 1.4"},
      {:msgpax, "~> 2.4"},
      {:finch, "~> 0.24"},
      {:mint, ">= 1.12.1 and < 2.0.0"},
      {:dotenvy, "~> 1.2", only: [:dev, :test]},
      {:plug, "~> 1.20", only: :test},
      {:meck, "~> 1.0", only: :test},
      {:ex_doc, "~> 0.40", only: :dev, runtime: false},
      {:git_ops, "~> 2.12", only: :dev, runtime: false},
      {:git_hooks, "~> 0.9", only: :dev, runtime: false},
      # Use the scenario runner until it is available in a Hex release.
      {:plumbline,
       github: "agentjido/plumbline",
       ref: "5ef1b46e3881bac8a7b28c1e62602f2ec1e6f1f2",
       only: if(Version.match?(System.version(), "~> 1.20"), do: [:dev, :test], else: []),
       runtime: false},
      {:dialyxir, "~> 1.4", only: [:dev, :test], runtime: false},
      {:ex_slop, "~> 0.4.5", only: [:dev, :test], runtime: false},
      {:ex_dna, "~> 1.6", only: [:dev, :test], runtime: false},
      {:reach, "~> 2.8", only: [:dev, :test], runtime: false},
      {:credo, "~> 1.7", only: [:dev, :test], runtime: false},
      {:usage_rules, "~> 1.3", only: :dev, runtime: false}
    ] ++ source_deps()
  end

  # Only a full checkout (including Git/path dependencies) needs the offline
  # source adapters. A Hex package already contains the compiled catalog.
  defp source_deps do
    if File.dir?(Path.join(__DIR__, "maintainer")) do
      opts = if Mix.env() == :prod, do: [runtime: false], else: [only: [:dev, :test]]
      [{:toml, "~> 0.7", opts}, {:req, "~> 0.7", opts}]
    else
      []
    end
  end

  defp package do
    [
      description: @description,
      licenses: ["Apache-2.0"],
      maintainers: ["Mike Hostetler"],
      links: %{
        "Changelog" => "https://hexdocs.pm/llm_db/changelog.html",
        "Discord" => "https://agentjido.xyz/discord",
        "Documentation" => "https://hexdocs.pm/llm_db",
        "GitHub" => @source_url,
        "Website" => "https://agentjido.xyz"
      },
      files:
        ~w(config guides lib priv/llm_db/catalog.cdb mix.exs LICENSE README.md usage-rules.md CHANGELOG.md)
    ]
  end

  defp aliases do
    [
      setup: ["deps.get"],
      "hex.build": ["compile --no-prune-code-paths", "hex.build"],
      "hex.publish": ["compile --no-prune-code-paths", "hex.publish"],
      "catalog.verify": [
        "llm_db.build --verify --output-dir _build/llm_db/catalog-verification"
      ],
      quality: [
        "format --check-formatted",
        "compile --warnings-as-errors",
        "credo --min-priority higher",
        "dialyzer"
      ],
      q: ["quality"]
    ]
  end
end

defmodule Mix.Tasks.Compile.LlmDbCatalog do
  use Mix.Task.Compiler

  @catalog "priv/llm_db/catalog.cdb"
  @builder "maintainer/compile_catalog.exs"

  def metadata do
    # Mix can inspect the project before compiling its modules.
    with true <- Code.ensure_loaded?(Msgpax),
         true <- Code.ensure_loaded?(LLMDB.Generated.ProviderRegistry.Source),
         true <- function_exported?(LLMDB.Generated.ProviderRegistry.Source, :from_catalog, 1),
         {:ok, registry} <-
           apply(LLMDB.Generated.ProviderRegistry.Source, :from_catalog, [@catalog]) do
      [catalog_sha256: digest(), provider_registry: registry]
    else
      _ -> []
    end
  end

  defp digest do
    case File.read(@catalog) do
      {:ok, bytes} -> :crypto.hash(:sha256, bytes)
      {:error, :enoent} -> nil
    end
  end

  @impl true
  def run(_args) do
    cond do
      File.regular?(@builder) ->
        compile_sources()

      File.regular?(@catalog) ->
        if metadata() == [], do: Mix.raise("Invalid packaged catalog: #{@catalog}")
        {:noop, []}

      true ->
        Mix.raise("Missing packaged catalog: #{@catalog}")
    end
  end

  defp compile_sources do
    files = [
      "mix.exs",
      "mix.lock"
      | ~w(lib maintainer priv/llm_db/local priv/llm_db/remote priv/llm_db/upstream)
        |> Enum.flat_map(&Path.wildcard(&1 <> "/**/*"))
        |> Enum.filter(&File.regular?/1)
    ]

    fingerprint =
      :crypto.hash(:sha256, Enum.map(files, &[&1, 0, :crypto.hash(:sha256, File.read!(&1))]))

    manifest = Path.join(Mix.Project.manifest_path(), "compile.llm_db_catalog")
    # All Mix environments share the CDB in priv. Reuse it only when both
    # its source fingerprint and its bytes match a successful build.
    shared = "_build/llm_db/compile.llm_db_catalog"
    current = digest()

    if current && File.read(manifest) == {:ok, fingerprint <> current} do
      {:noop, []}
    else
      unless current && File.read(shared) == {:ok, fingerprint <> current} do
        build_catalog!()
        File.mkdir_p!(Path.dirname(shared))
        File.write!(shared, fingerprint <> digest())
      end

      # A Git or path dependency builds the CDB from the compiled adapters.
      # Refresh its external resource before Mix writes the application.
      if Application.get_env(:llm_db, :compile_embed, false) do
        Mix.Task.rerun("compile.elixir", ["--force"])
      end

      File.mkdir_p!(Path.dirname(manifest))
      File.write!(manifest, fingerprint <> digest())
      Mix.Task.run("compile.app", ["--force"])
      {:ok, []}
    end
  end

  defp build_catalog! do
    # Isolate source configuration and build-time atom creation from the consumer.
    paths = :code.get_path() |> Enum.reverse() |> Enum.flat_map(&["-pa", List.to_string(&1)])
    args = paths ++ [@builder, @catalog]

    case System.cmd("elixir", args, stderr_to_stdout: true) do
      {_output, 0} -> :ok
      {output, _status} -> Mix.raise("LLMDB catalog build failed:\n#{output}")
    end
  end
end
