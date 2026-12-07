defmodule LLMDB.MixTask do
  @moduledoc false

  @release_options [repo: :string, index_tag: :string, cache_dir: :string]

  def run_checkout!(task, module, args) do
    ensure_checkout_project!(task)

    unless Code.ensure_loaded?(module) do
      Mix.raise("mix #{task} requires an LLMDB source checkout.")
    end

    apply(module, :run, [args])
  end

  def ensure_checkout_project!(task) do
    if Mix.Project.config()[:app] != :llm_db do
      Mix.raise("mix #{task} can only be run inside the llm_db project itself.\n")
    end
  end

  def options!(args, switches) do
    {opts, _, invalid} = OptionParser.parse(args, strict: switches)

    if invalid != [] do
      Mix.raise("Invalid options: #{inspect(invalid)}")
    end

    opts
  end

  def release_options!(args, switches), do: options!(args, switches ++ @release_options)

  def release_overrides(opts), do: Keyword.take(opts, Keyword.keys(@release_options))
end
