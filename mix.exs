defmodule LLMDB.MixProject do
  use Mix.Project

  @version "2026.12.1"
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
            LLMDB.Engine,
            LLMDB.Snapshot.Builder,
            ~r/^LLMDB\.(Enrich|History|Validate)(\.|$)/,
            ~r/^LLMDB\.Sources\./
          ],
          "Internal Runtime Implementation": [
            LLMDB.Snapshot.ReleaseStore,
            ~r/^LLMDB\.(Catalog|Config|Generated|Loader|Merge|ModelResolver|Normalize|Packaged|Pricing|Query|Runtime)(\.|$)/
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
      env: [catalog_sha256: Mix.Tasks.Compile.LlmDbCatalog.digest()]
    ]
  end

  defp deps do
    [
      {:zoi, "~> 0.19.0 or ~> 0.20.0"},
      {:jason, "~> 1.4"},
      {:finch, "~> 0.24"},
      {:mint, ">= 1.12.1 and < 2.0.0"},
      {:toml, "~> 0.7", only: [:dev, :test]},
      {:req, "~> 0.7", only: [:dev, :test]},
      {:dotenvy, "~> 1.2", only: [:dev, :test]},
      {:plug, "~> 1.20", only: :test},
      {:meck, "~> 1.0", only: :test},
      {:ex_doc, "~> 0.40", only: :dev, runtime: false},
      {:git_ops, "~> 2.12", only: :dev, runtime: false},
      {:git_hooks, "~> 0.9", only: :dev, runtime: false},
      {:dialyxir, "~> 1.4", only: [:dev, :test], runtime: false},
      {:credo, "~> 1.7", only: [:dev, :test], runtime: false},
      {:usage_rules, "~> 1.3", only: :dev, runtime: false}
    ]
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
      files: ~w(config guides lib priv/llm_db/catalog.cdb mix.exs LICENSE README.md CHANGELOG.md)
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

  @source "priv/llm_db/snapshot.json"
  @catalog "priv/llm_db/catalog.cdb"
  @builder "maintainer/build_catalog.exs"

  def digest do
    case File.read(@catalog) do
      {:ok, bytes} -> :crypto.hash(:sha256, bytes)
      {:error, :enoent} -> nil
    end
  end

  @impl true
  def run(_args) do
    if File.regular?(@source) do
      files = [
        @source,
        "mix.lock"
        | Path.wildcard("lib/**/*.ex") ++
            Enum.map(snapshot_sources(), &"maintainer/llm_db/#{&1}.ex") ++
            Path.wildcard("maintainer/{*catalog*,shared_etf.exs,historical_providers.json}")
      ]

      fingerprint = :crypto.hash(:sha256, Enum.map(files, &File.read!/1))
      manifest = Path.join(Mix.Project.manifest_path(), "compile.llm_db_catalog")
      previous = File.read(manifest)
      expected = fingerprint <> (digest() || <<>>)

      if previous != {:ok, expected} do
        build_catalog!()
        File.mkdir_p!(Path.dirname(manifest))
        File.write!(manifest, fingerprint <> digest())
        Mix.Task.run("compile.app", ["--force"])
        {:ok, []}
      else
        {:noop, []}
      end
    else
      {:noop, []}
    end
  end

  defp build_catalog! do
    if "maintainer" in Mix.Project.config()[:elixirc_paths] do
      Code.require_file(@builder)
      apply(LLMDB.Build.Catalog, :build!, [@source, @catalog])
    else
      build_dependency_catalog!()
    end
  end

  defp build_dependency_catalog! do
    paths =
      :code.get_path()
      |> Enum.reverse()
      |> Enum.map(&List.to_string/1)

    sources =
      Enum.map(snapshot_sources(), &"maintainer/llm_db/#{&1}.ex")

    args =
      Enum.flat_map(paths, &["-pa", &1]) ++
        Enum.flat_map(sources ++ [@builder], &["-r", &1]) ++
        ["-e", "LLMDB.Build.Catalog.build!(#{inspect(@source)}, #{inspect(@catalog)})"]

    case System.cmd("elixir", args, stderr_to_stdout: true) do
      {"", 0} -> :ok
      {output, 0} -> Mix.shell().info(output)
      {output, _status} -> Mix.raise("LLMDB catalog build failed\n#{output}")
    end
  end

  defp snapshot_sources, do: ~w(digest snapshot/sparse snapshot archive)
end
