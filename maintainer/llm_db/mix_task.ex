defmodule LLMDB.MixTask do
  @moduledoc false

  @release_options [repo: :string, index_tag: :string, cache_dir: :string]

  @doc "Raise when a maintainer task runs outside the LLMDB project."
  @spec ensure_checkout_project!(String.t()) :: :ok | nil
  def ensure_checkout_project!(task) do
    if Mix.Project.config()[:app] != :llm_db do
      Mix.raise("mix #{task} can only be run inside the llm_db project itself.\n")
    end
  end

  @doc "Parse task switches and raise on invalid options."
  @spec options!([String.t()], keyword()) :: keyword()
  def options!(args, switches) do
    {opts, _, invalid} = OptionParser.parse(args, strict: switches)

    if invalid != [] do
      Mix.raise("Invalid options: #{inspect(invalid)}")
    end

    opts
  end

  @doc "Parse the shared release options and task-specific switches."
  @spec release_options!([String.t()], keyword()) :: keyword()
  def release_options!(args, switches), do: options!(args, switches ++ @release_options)

  @doc "Keep only the repository, index tag and cache directory overrides."
  @spec release_overrides(keyword()) :: keyword()
  def release_overrides(opts), do: Keyword.take(opts, Keyword.keys(@release_options))
end
