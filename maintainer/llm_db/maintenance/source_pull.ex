defmodule LLMDB.Maintenance.SourcePull do
  @moduledoc false

  @pull_modules %{
    LLMDB.Enrich.AzureWireProtocol => LLMDB.Enrich.AzureWireProtocol.Pull,
    LLMDB.Sources.Llmfit => LLMDB.Sources.Llmfit.Pull
  }

  # Pull from all sources and return list of {module, result} tuples
  @doc "Call each available source adapter and retain the outcome for every source in order."
  @spec pull([{module(), map()}]) :: [
          {module(), :not_modified | :no_callback | {:ok, Path.t()} | {:error, term()}}
        ]
  def pull(sources) do
    Enum.map(sources, fn {module, opts} ->
      {module, pull_source(Map.get(@pull_modules, module, module), opts)}
    end)
  end

  # Pull from a single source
  defp pull_source(module, opts) do
    if has_pull_callback?(module) do
      case module.pull(opts) do
        :noop -> :not_modified
        {:ok, path} -> {:ok, path}
        {:error, reason} -> {:error, reason}
      end
    else
      :no_callback
    end
  end

  # Check if module implements pull/1 callback
  defp has_pull_callback?(module) do
    Code.ensure_loaded?(module) && function_exported?(module, :pull, 1)
  end

  # Clean up old cache files, keeping only the most recent version per URL hash
  @doc "Retain the newest cache and manifest pair for each URL key in the upstream directory."
  @spec cleanup_old_cache_files() :: :ok | nil
  def cleanup_old_cache_files do
    upstream_dir = Application.get_env(:llm_db, :upstream_cache_dir, "priv/llm_db/upstream")

    if File.dir?(upstream_dir) do
      # Group files by hash prefix (before .json or .manifest.json)
      upstream_dir
      |> File.ls!()
      |> Enum.filter(&String.ends_with?(&1, [".json", ".manifest.json"]))
      |> Enum.group_by(&extract_hash/1)
      |> Enum.each(fn {_hash, files} ->
        # Keep only the most recent cache + manifest pair
        keep_most_recent_only(upstream_dir, files)
      end)
    end
  end

  # Extract hash from filename (e.g., "models-dev-abc123.json" -> "models-dev-abc123")
  defp extract_hash(filename) do
    filename
    |> String.replace_suffix(".manifest.json", "")
    |> String.replace_suffix(".json", "")
  end

  # Keep only the most recent cache file and its manifest
  defp keep_most_recent_only(dir, files) do
    files_with_mtime =
      files
      |> Enum.map(fn file ->
        path = Path.join(dir, file)

        mtime =
          case File.stat(path) do
            {:ok, %{mtime: mtime}} -> mtime
            _ -> {{1970, 1, 1}, {0, 0, 0}}
          end

        {file, path, mtime}
      end)
      |> Enum.sort_by(fn {_, _, mtime} -> mtime end, :desc)

    # If we have more than 2 files (cache + manifest), remove older ones
    if length(files_with_mtime) > 2 do
      files_with_mtime
      |> Enum.drop(2)
      |> Enum.each(fn {_, path, _} ->
        File.rm(path)
      end)
    end
  end
end
