defmodule LLMDB.Sources.Cache do
  @moduledoc false

  def load(url, opts) do
    case File.read(path(url, opts)) do
      {:ok, content} -> decode(content)
      {:error, :enoent} -> {:error, :no_cache}
      {:error, reason} -> {:error, reason}
    end
  end

  def path(url, opts) do
    cache_dir = Keyword.fetch!(opts, :cache_dir)
    cache_key = Keyword.fetch!(opts, :cache_key)
    hash = :crypto.hash(:sha256, url) |> Base.encode16(case: :lower) |> binary_part(0, 8)
    Path.join(cache_dir, "#{cache_key}-#{hash}.json")
  end

  def decode(content) do
    case Jason.decode(content) do
      {:ok, decoded} -> {:ok, decoded}
      {:error, reason} -> {:error, {:json_error, reason}}
    end
  end
end
