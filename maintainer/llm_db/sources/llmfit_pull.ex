defmodule LLMDB.Sources.Llmfit.Pull do
  @moduledoc false

  alias LLMDB.Sources.{Llmfit, Remote}

  def pull(opts) do
    {url, cache_opts} = Llmfit.cache_options(opts)
    Remote.pull(url, Keyword.put(cache_opts, :req_opts, Map.get(opts, :req_opts, [])))
  end
end
