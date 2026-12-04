defmodule LLMDB.MixProject do
  use Mix.Project

  @version "2026.11.6"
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
          "Compatibility Facades": [
            LLMDB.Application,
            LLMDB.Dotenv,
            LLMDB.Store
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

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_), do: ["lib"]

  def application do
    [
      extra_applications: [:logger]
    ]
  end

  defp deps do
    [
      {:zoi, "~> 0.20.0"},
      {:jason, "~> 1.4"},
      {:toml, "~> 0.7"},
      {:req, "~> 0.7"},
      {:dotenvy, "~> 1.2"},
      {:plug, "~> 1.20", only: :test},
      {:meck, "~> 1.0", only: :test},
      {:ex_doc, "~> 0.40", only: :dev, runtime: false},
      {:git_ops, "~> 2.12", only: :dev, runtime: false},
      {:git_hooks, "~> 0.9", only: :dev, runtime: false},
      {:dialyxir, "~> 1.4", only: [:dev, :test], runtime: false},
      {:credo, "~> 1.7", only: [:dev, :test], runtime: false},
      {:usage_rules, "~> 1.3", only: :dev, runtime: false},
      {:igniter, "~> 0.8", optional: true}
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
      "hex.build": [&prepare_hex_catalog/1, "hex.build"],
      "hex.publish": [&prepare_hex_catalog/1, "hex.publish"],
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

  defp prepare_hex_catalog(_args) do
    if File.regular?("priv/llm_db/snapshot.json") do
      {output, status} =
        System.cmd(
          "node",
          [
            "scripts/build-cdb.mjs",
            "priv/llm_db/snapshot.json",
            "priv/llm_db/catalog.cdb"
          ],
          stderr_to_stdout: true
        )

      Mix.shell().info(String.trim(output))
      if status != 0, do: Mix.raise("could not build the packaged catalog")
    end
  end
end
