defmodule LLMDB.Refresh do
  @moduledoc false

  alias LLMDB.{Engine, Loader, Merge, Normalize, Snapshot, Source}
  alias LLMDB.Generated.ProviderRegistry
  alias LLMDB.Sources.{ModelsDev, OpenRouter}

  @default_sources [{ModelsDev, %{}}, {OpenRouter, %{}}]

  def run(directory) do
    sources = Application.get_env(:llm_db, :refresh_sources, @default_sources)
    path = snapshot_path(directory)

    with {:ok, baseline} <- Snapshot.read(packaged_path()),
         {:ok, layers, deferred} <- collect(sources, directory, baseline["providers"]),
         {:ok, discovered} <- Engine.run(sources: layers),
         candidate <- build_snapshot(baseline, Snapshot.from_engine_snapshot(discovered)),
         {:ok, status} <- publish(path, candidate) do
      {:ok,
       %{status: status, snapshot_id: candidate["snapshot_id"], deferred_providers: deferred}}
    end
  end

  def snapshot_path(directory), do: Path.join(directory, Snapshot.snapshot_filename())

  # Engine inputs have already been pulled and checked. A failed load aborts
  # the refresh before entering Engine, where a missing layer is optional.
  def load(%{data: data}), do: {:ok, data}

  defp collect([_ | _] = sources, directory, baseline) do
    Enum.reduce_while(sources, {:ok, [], MapSet.new()}, fn {source, opts},
                                                           {:ok, layers, deferred} ->
      opts = Map.put(opts, :cache_dir, Path.join(directory, "cache"))

      case fetch(source, opts) do
        {:ok, data} ->
          :ok = Source.assert_canonical!(data)
          {known, unknown} = partition(data, baseline)
          layer = {__MODULE__, %{data: known}}
          {:cont, {:ok, [layer | layers], MapSet.union(deferred, unknown)}}

        {:error, reason} ->
          {:halt, {:error, {:source, source, reason}}}
      end
    end)
    |> case do
      {:ok, layers, deferred} -> {:ok, Enum.reverse(layers), Enum.sort(deferred)}
      error -> error
    end
  end

  defp collect([], _directory, _baseline), do: {:error, :no_refresh_sources}

  defp fetch(source, opts) do
    case source.pull(opts) do
      :noop -> source.load(opts)
      {:ok, _path} -> source.load(opts)
      {:error, _reason} = error -> error
    end
  end

  defp partition(data, baseline) do
    Enum.reduce(data, {%{}, MapSet.new()}, fn {id, provider}, {known, deferred} ->
      with {:ok, normalized} <- Normalize.normalize_provider_id(id),
           key = Atom.to_string(normalized),
           {:ok, ^normalized} <- ProviderRegistry.fetch(key),
           true <- Map.has_key?(baseline, key) do
        models = Enum.map(provider.models, &Map.put(&1, :provider, normalized))
        {Map.put(known, id, %{provider | id: normalized, models: models}), deferred}
      else
        _ -> {known, MapSet.put(deferred, id)}
      end
    end)
  end

  defp build_snapshot(baseline, discovered) do
    providers =
      Map.new(baseline["providers"], fn {provider_id, provider} ->
        models = get_in(discovered, ["providers", provider_id, "models"]) || %{}
        {provider_id, Map.update!(provider, "models", &append_models(&1, models, provider))}
      end)

    baseline
    |> Map.put("providers", providers)
    |> Map.put("generated_at", discovered["generated_at"])
    |> then(&Map.put(&1, "snapshot_id", Snapshot.snapshot_id(&1)))
  end

  defp append_models(bundled, discovered, provider) do
    reserved =
      Enum.reduce(bundled, MapSet.new(), fn {id, model}, names ->
        names |> MapSet.put(id) |> MapSet.union(MapSet.new(model["aliases"] || []))
      end)

    excluded = %{"provider" => provider["exclude_models"] || []}
    patterns = Merge.compile_excludes(excluded)["provider"]

    Enum.reduce(discovered, bundled, fn {id, model}, models ->
      if MapSet.member?(reserved, id) or Merge.matches_exclude?(id, patterns) do
        models
      else
        aliases =
          Enum.reject(model["aliases"] || [], fn name ->
            MapSet.member?(reserved, name) or Merge.matches_exclude?(name, patterns)
          end)

        Map.put(models, id, %{model | "aliases" => aliases})
      end
    end)
  end

  defp publish(path, %{"snapshot_id" => id} = snapshot) do
    case Snapshot.read(path) do
      {:ok, %{"snapshot_id" => ^id}} -> {:ok, :unchanged}
      _ -> write_snapshot(path, snapshot)
    end
  end

  defp write_snapshot(path, snapshot) do
    temporary = path <> "." <> Base.url_encode64(:crypto.strong_rand_bytes(12), padding: false)

    try do
      with :ok <- File.mkdir_p(Path.dirname(path)),
           :ok <- File.write(temporary, Snapshot.encode(snapshot), [:exclusive]),
           {:ok, _snapshot} <-
             Loader.load(
               snapshot_source: {:file, temporary},
               integrity_policy: :strict,
               allow: :all,
               deny: %{},
               custom: %{}
             ),
           :ok <- File.rename(temporary, path) do
        {:ok, :published}
      end
    after
      File.rm(temporary)
    end
  end

  defp packaged_path, do: Application.app_dir(:llm_db, "priv/llm_db/snapshot.json")
end
