defmodule LLMDB.Maintenance.Commands.NpmExport do
  @moduledoc false

  alias LLMDB.Maintenance.NPMExport

  @switches [output: :string]

  def run(args) do
    {opts, positional, invalid} = OptionParser.parse(args, strict: @switches)

    if positional != [] or invalid != [] do
      Mix.raise("usage: mix llm_db.npm.export [--output DIR]")
    end

    output = Keyword.get(opts, :output, "packages/llmdb/generated")
    manifest = NPMExport.export!(output)

    Mix.shell().info(
      "Exported #{manifest["provider_count"]} provider shards " <>
        "with #{manifest["model_count"]} models to #{Path.expand(output)}"
    )
  end
end
