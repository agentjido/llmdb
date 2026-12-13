defmodule LLMDB.PackagedLookup do
  @moduledoc false

  alias LLMDB.{CDB, InstalledModels, ModelResolver, Normalize, Pricing, Spec}
  alias LLMDB.Generated.ProviderRegistry, as: Registry
  alias LLMDB.ReqLLMCompat.Catalog

  @cache {__MODULE__, :catalog}
  @installed_cache {__MODULE__, :installed}
  @filename "priv/llm_db/catalog.cdb"

  def clear do
    :persistent_term.erase(@cache)
    :persistent_term.erase(@installed_cache)
    :ok
  end

  def with_base_offers(fun) do
    with_base(fn db -> fun.(db.providers, &bundled?(db, &1)) end)
  end

  def resolve(spec, opts) do
    indexed(fn db ->
      with {:ok, {provider, id}} <- Spec.parse_spec(spec, opts, &resolve_provider_atom(db, &1)),
           {:ok, ^provider} <- resolve_provider_atom(db, provider) do
        resolve_model(db, provider, id, opts)
      end
    end)
  end

  def resolve_provider(input) do
    indexed(fn db ->
      case resolve_provider_atom(db, input) do
        {:ok, provider} -> {:ok, routed_provider(db, provider)}
        _error -> {:error, :not_found}
      end
    end)
  end

  def providers do
    indexed(fn db -> {:ok, Enum.map(db.providers, &routed_provider(db, &1))} end)
  end

  def with_models(fun) when is_function(fun, 2) do
    with_models(fn providers, models, _prefer -> fun.(providers, models) end)
  end

  def with_models(fun) when is_function(fun, 3) do
    indexed(fn db ->
      prefer = get_in(db, [:legacy, :prefer]) || []
      {:ok, fun.(db.providers, &listed_models(db, &1), prefer)}
    end)
  end

  def compat_catalog do
    with_base(fn base ->
      db = Map.put(base, :installed, installed(base))
      models = Enum.flat_map(db.providers, &local_models(db, &1))
      revision = %{snapshot_id: db.revision, generated_at: db.generated_at}
      {:ok, {Enum.map(db.providers, &routed_provider(db, &1)), models, revision}}
    end)
  end

  def revision, do: with_base(&{:ok, %{snapshot_id: &1.revision, generated_at: &1.generated_at}})

  def exact_model(provider, id, opts) do
    read = if opts[:catalog] == :base, do: &with_base/1, else: &indexed/1

    with_revision? = opts[:with_revision]

    read.(fn db ->
      case lookup_model(db, provider, id, :canonical) do
        nil -> {:error, :not_found}
        model when with_revision? -> {:ok, model, revision(db, provider, id)}
        model -> {:ok, model}
      end
    end)
  end

  def resolve_bare(id) do
    indexed(fn db ->
      direct =
        Enum.flat_map(db.providers, fn provider ->
          case lookup_model(db, provider, id, :alias) do
            nil -> []
            model -> [{provider, model.id, model}]
          end
        end)

      ModelResolver.resolve_bare(id, direct, elem(db.routing, 1), &routed_lookup(db, &1, &2, &3))
    end)
  end

  def strip_prefix(provider, id) do
    indexed(fn db ->
      ModelResolver.strip_prefix(id, Map.get(elem(db.routing, 1), provider, []))
    end)
  end

  defp indexed(fun) do
    with_base(fn db ->
      case Catalog.runtime_view() do
        nil ->
          fun.(Map.put(db, :installed, installed(db)))

        legacy ->
          fun.(
            Map.merge(db, %{
              providers: legacy.provider_ids,
              provider_ids: legacy.provider_set,
              routing: legacy.routing,
              legacy: legacy
            })
          )
      end
    end)
  end

  defp with_base(fun) do
    with {:ok, db} <- base(), do: fun.(db)
  catch
    {CDB, reason} -> {:error, {:invalid_cdb, reason}}
  end

  defp base do
    case :persistent_term.get(@cache, nil) do
      nil -> with_lock(@cache, &open/0)
      db -> {:ok, db}
    end
  end

  defp open do
    case :persistent_term.get(@cache, nil) do
      nil ->
        Application.load(:llm_db)
        path = Application.app_dir(:llm_db, @filename)
        digest = Application.get_env(:llm_db, :catalog_sha256)

        with {:ok, db} <- CDB.read_verified(path, digest),
             true <- db.revision == Registry.revision() do
          {names, _, generated_at} = db |> CDB.get("providers") |> :erlang.binary_to_term([:safe])
          providers = Enum.map(names, &String.to_existing_atom/1)

          db =
            Map.merge(CDB.prepare(db), %{
              providers: providers,
              provider_ids: MapSet.new(providers),
              generated_at: generated_at
            })

          :persistent_term.put(@cache, db)
          {:ok, db}
        else
          false -> {:error, :catalog_revision}
          {:error, _reason} = error -> error
        end

      db ->
        {:ok, db}
    end
  end

  defp installed(db) do
    case InstalledModels.configured_app() do
      nil -> nil
      app -> installed(db, app)
    end
  end

  defp installed(db, app) do
    key = {db.revision, app}

    case :persistent_term.get(@installed_cache, nil) do
      {^key, models} -> models
      _other -> with_lock(@installed_cache, fn -> load_installed(key, db, app) end)
    end
  end

  defp with_lock(resource, fun), do: :global.trans({resource, self()}, fun, [node()])

  defp load_installed(key, db, app) do
    case :persistent_term.get(@installed_cache, nil) do
      {^key, models} ->
        models

      _other ->
        case InstalledModels.load_indexed(app, db.providers, &bundled?(db, &1)) do
          {:ok, models, revisions} ->
            models = Enum.map(models, &Pricing.apply_offer_pricing(&1, nil))

            indexed = %{
              by_key: ModelResolver.index_models(models),
              aliases: ModelResolver.index_aliases(models),
              by_provider: Enum.group_by(models, & &1.provider),
              revisions: revisions
            }

            :persistent_term.put(@installed_cache, {key, indexed})
            indexed

          {:error, reason} ->
            raise LLMDB.LoadError, reason: reason
        end
    end
  end

  defp bundled?(db, {provider, id}),
    do: not is_nil(CDB.get(db, CDB.key("m", Atom.to_string(provider), id)))

  defp resolve_provider_atom(db, provider) when is_atom(provider) do
    if MapSet.member?(db.provider_ids, provider),
      do: {:ok, provider},
      else: {:error, :unknown_provider}
  end

  defp resolve_provider_atom(%{legacy: legacy} = db, input) when is_binary(input) do
    case Enum.find(legacy.providers, &(Atom.to_string(&1.id) == input)) do
      nil -> {:error, :unknown_provider}
      provider -> resolve_provider_atom(db, provider.id)
    end
  end

  defp resolve_provider_atom(db, input) do
    with {:ok, key} <- Normalize.normalize_provider_id(input),
         do: resolve_provider_atom(db, key)
  end

  defp read_provider(%{legacy: legacy}, provider), do: legacy.providers_by_id[provider]

  defp read_provider(db, provider),
    do: CDB.value(db, CDB.key("p", Atom.to_string(provider)))

  defp routed_provider(db, id) do
    provider = read_provider(db, id)
    %{provider | alias_of: ModelResolver.provider_alias_of(id, provider.alias_of)}
  end

  defp resolve_model(db, provider, id, opts) do
    prefixes = Map.get(elem(db.routing, 1), provider, [])
    lookup = &routed_lookup(db, provider, &1, &2)

    case ModelResolver.resolve_model(id, prefixes, lookup) do
      {:ok, {_actual, routed_id, model}} ->
        model = %{model | provider: provider}

        cond do
          opts[:resolution] -> {:ok, {provider, routed_id, model}}
          opts[:request] -> {:ok, ModelResolver.route_model(model, routed_id, prefixes)}
          true -> {:ok, model}
        end

      {:error, :not_found} ->
        {:error, {:not_found, provider, id}}
    end
  end

  defp routed_lookup(db, provider, id, mode) do
    db.routing
    |> elem(0)
    |> Map.get(provider, [])
    |> Enum.find_value(fn actual ->
      case lookup_model(db, actual, id, mode) do
        nil -> nil
        model -> {actual, model.id, model}
      end
    end)
  end

  defp listed_models(%{legacy: legacy} = db, provider) do
    db.routing
    |> elem(0)
    |> Map.get(provider, [])
    |> Enum.flat_map(&Map.get(legacy.models, &1, []))
    |> Enum.uniq_by(& &1.id)
  end

  defp listed_models(db, provider) do
    db.routing
    |> elem(0)
    |> Map.get(provider, [])
    |> Enum.flat_map(&local_models(db, &1))
    |> Enum.uniq_by(& &1.id)
  end

  defp local_models(db, provider) do
    installed = get_in(Map.get(db, :installed) || %{}, [:by_provider, provider]) || []
    Enum.uniq_by(installed ++ read_models(db, provider), & &1.id)
  end

  defp read_models(db, provider) do
    name = Atom.to_string(provider)

    for id <- CDB.value(db, CDB.key("l", name)),
        do: CDB.value(db, CDB.key("m", name, id))
  end

  defp lookup_model(%{legacy: legacy}, provider, id, :alias) do
    canonical = Map.get(legacy.aliases_by_key, {provider, id}, id)
    legacy.models_by_key[{provider, canonical}]
  end

  defp lookup_model(db, provider, id, :alias) do
    installed = Map.get(db, :installed) || %{}
    name = Atom.to_string(provider)

    case get_in(installed, [:aliases, {provider, id}]) do
      nil ->
        case CDB.value(db, CDB.key("a", name, id)) do
          nil -> lookup_model(db, provider, id, :canonical)
          alias_id -> lookup_model(db, provider, alias_id, :canonical)
        end

      alias_id ->
        get_in(installed, [:by_key, {provider, alias_id}])
    end
  end

  defp lookup_model(%{legacy: legacy}, provider, id, :canonical) do
    legacy.models_by_key[{provider, id}]
  end

  defp lookup_model(db, provider, id, :canonical) do
    get_in(Map.get(db, :installed) || %{}, [:by_key, {provider, id}]) ||
      CDB.value(db, CDB.key("m", Atom.to_string(provider), id))
  end

  defp revision(db, provider, id) do
    case get_in(Map.get(db, :installed) || %{}, [:revisions, {provider, id}]) do
      nil -> %{snapshot_id: db.revision, generated_at: db.generated_at}
      id -> %{snapshot_id: id, generated_at: nil}
    end
  end
end
