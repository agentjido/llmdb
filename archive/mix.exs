defmodule LLMDB.Archive.MixProject do
  use Mix.Project

  def project do
    [
      app: :llm_db_archive,
      version: "2027.0.0",
      elixir: "~> 1.18",
      description: "Full LLMDB catalog and history release readers",
      deps: [{:llm_db, "~> 2027.0"}, {:jason, "~> 1.4"}, {:req, "~> 0.7"}],
      package: [
        licenses: ["Apache-2.0"],
        links: %{"GitHub" => "https://github.com/agentjido/llmdb"},
        files: ~w(lib mix.exs LICENSE)
      ]
    ]
  end

  def application, do: [extra_applications: [:crypto, :logger]]
end
