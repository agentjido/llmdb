import Config

# LLM Models configuration
config :llm_db,
  # Default sources for loading model metadata (first = lowest precedence, last = highest)
  sources: [
    {LLMDB.Sources.ModelsDev, %{}},
    {LLMDB.Sources.OpenRouter, %{}},
    {LLMDB.Sources.OpenAI, %{}},
    {LLMDB.Sources.Anthropic, %{}},
    {LLMDB.Sources.Google, %{}},
    {LLMDB.Sources.Meta, %{}},
    {LLMDB.Sources.XAI, %{}},
    {LLMDB.Sources.Zenmux, %{}},
    {LLMDB.Sources.LLMAPI, %{}},
    {LLMDB.Sources.InferenceNet, %{}},
    {LLMDB.Sources.Superlinked, %{}},
    {LLMDB.Sources.Local, %{dir: "priv/llm_db/local"}}
  ],

  # Cache directory for remote sources
  models_dev_cache_dir: "priv/llm_db/upstream",
  openrouter_cache_dir: "priv/llm_db/upstream",
  llmfit_cache_dir: "priv/llm_db/upstream",
  upstream_cache_dir: "priv/llm_db/upstream",
  openai_cache_dir: "priv/llm_db/remote",
  anthropic_cache_dir: "priv/llm_db/remote",
  google_cache_dir: "priv/llm_db/remote",
  meta_cache_dir: "priv/llm_db/remote",
  xai_cache_dir: "priv/llm_db/remote",
  zenmux_cache_dir: "priv/llm_db/remote",
  llmapi_cache_dir: "priv/llm_db/remote",
  inference_net_cache_dir: "priv/llm_db/remote",
  superlinked_cache_dir: "priv/llm_db/remote",
  llmfit_enrichment: true,
  azure_foundry_cache_dir: "priv/llm_db/remote"

if config_env() == :dev do
  config :git_ops,
    mix_project: LLMDB.MixProject,
    changelog_file: "CHANGELOG.md",
    repository_url: "https://github.com/agentjido/llmdb",
    manage_mix_version?: false,
    manage_readme_version: false,
    version_source: {:file, "CHANGELOG.md", ~r/^## \[(\d{4}\.\d+\.\d+)\]/m},
    version_tag_prefix: ""

  config :git_hooks,
    auto_install: true,
    verbose: true,
    hooks: [
      commit_msg: [
        tasks: [
          {:cmd, "MIX_ENV=dev mix git_ops.check_message", include_hook_args: true}
        ]
      ],
      pre_commit: [
        tasks: [
          {:mix_task, :format, ["--check-formatted"]},
          {:mix_task, :"catalog.verify", []}
        ]
      ],
      pre_push: [
        tasks: [
          {:mix_task, :test},
          {:mix_task, :quality}
        ]
      ]
    ]
end

if config_env() in [:dev, :test] do
  config :covenant,
    root: ".",
    contracts_dir: "test/contracts",
    test_paths: ["test/contracts/proofs"]
end
