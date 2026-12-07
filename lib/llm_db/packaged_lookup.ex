defmodule LLMDB.PackagedLookup do
  @moduledoc false

  alias LLMDB.{Catalog, CDB, Config, InstalledModels, ModelResolver, Normalize, Pricing, Spec}
  alias LLMDB.Generated.ProviderRegistry, as: Registry

  @cache {__MODULE__, :catalog}
  @installed_cache {__MODULE__, :installed}
  @filename "priv/llm_db/catalog.cdb"

  def clear do
    :persistent_term.erase(@cache)
    :persistent_term.erase(@installed_cache)
  end

  def load do
    with_base(fn db ->
      providers = Enum.map(db.providers, &read_provider(db, &1))
      models = Enum.flat_map(db.providers, &read_models(db, &1))

      {:ok, {providers, models, db.generated_at, db.revision},
       fn ->
         CDB.value(db, "original-pricing")
       end}
    end)
  end

  def with_base_offers(fun) do
    with_base(fn db -> fun.(db.providers, &bundled?(db, &1)) end)
  end

  def resolve(spec, opts) do
    indexed(fn db ->
      with {:ok, {provider, id}} <- Spec.parse_spec(spec, opts, &resolve_provider_atom/1),
           {:ok, ^provider} <- resolve_provider_atom(provider) do
        resolve_model(db, provider, id, opts)
      end
    end)
  end

  def resolve_provider(input) do
    indexed(fn db ->
      case resolve_provider_atom(input) do
        {:ok, provider} -> {:ok, routed_provider(db, provider)}
        _error -> {:error, :not_found}
      end
    end)
  end

  def providers do
    indexed(fn db -> {:ok, Enum.map(db.providers, &routed_provider(db, &1))} end)
  end

  def with_models(fun) do
    indexed(fn db ->
      {:ok, fun.(db.providers, &listed_models(db, &1))}
    end)
  end

  def provider_exists?(provider) do
    indexed(fn _db -> match?({:ok, ^provider}, resolve_provider_atom(provider)) end)
  end

  def exact_model(provider, id, with_revision?) do
    indexed(fn db ->
      case lookup_model(db, provider, id, :canonical) do
        nil -> {:error, :not_found}
        model when with_revision? -> {:ok, model, revision(db, provider, id)}
        model -> {:ok, model}
      end
    end)
  end

  defp indexed(fun) do
    with :ok <- check_gates() do
      with_base(fn db -> fun.(Map.put(db, :installed, installed(db))) end)
    end
  end

  defp with_base(fun) do
    with {:ok, db} <- base(), do: fun.(db)
  catch
    {CDB, reason} -> {:error, {:invalid_cdb, reason}}
  end

  defp check_gates do
    with :indexed <- Application.get_env(:llm_db, :catalog_lookup, :indexed),
         nil <- Catalog.snapshot(),
         nil <- Application.get_env(:llm_db, :snapshot_path),
         false <- Application.get_env(:llm_db, :skip_packaged_load, false),
         %{allow: :all, deny: deny, custom: custom, snapshot_source: :packaged} <- Config.get(),
         true <- deny in [%{}, []] and custom == %{} do
      :ok
    else
      _other -> {:error, :requires_catalog}
    end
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
          db = Map.merge(CDB.prepare(db), %{providers: providers, generated_at: generated_at})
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
              by_key: Catalog.index_models(models),
              aliases: Catalog.index_aliases(models),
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

  defp resolve_provider_atom(provider) when is_atom(provider),
    do: resolve_provider_atom(Atom.to_string(provider))

  defp resolve_provider_atom(input) do
    with {:ok, key} <- Normalize.normalize_provider_key(input),
         {:ok, provider} <- Registry.fetch(key) do
      {:ok, provider}
    else
      :error -> {:error, :unknown_provider}
      error -> error
    end
  end

  defp read_provider(db, provider),
    do: CDB.value(db, CDB.key("p", Atom.to_string(provider)))

  defp routed_provider(db, id) do
    provider = read_provider(db, id)
    %{provider | alias_of: Catalog.provider_alias_of(id, provider.alias_of)}
  end

  defp resolve_model(db, provider, id, opts) do
    {providers, prefixes} = db.routing
    prefixes = Map.get(prefixes, provider, [])

    lookup = fn lookup_id, mode ->
      Enum.find_value(Map.fetch!(providers, provider), fn actual ->
        case lookup_model(db, actual, lookup_id, mode) do
          nil -> nil
          model -> {actual, model.id, model}
        end
      end)
    end

    case ModelResolver.resolve_model(id, prefixes, lookup) do
      {:ok, {_actual, routed_id, model}} ->
        model = %{model | provider: provider}

        if Keyword.get(opts, :request, false),
          do: {:ok, ModelResolver.route_model(model, routed_id, prefixes)},
          else: {:ok, model}

      {:error, :not_found} ->
        {:error, {:not_found, provider, id}}
    end
  end

  defp listed_models(db, provider) do
    db.routing
    |> elem(0)
    |> Map.get(provider, [])
    |> Enum.flat_map(fn actual ->
      read_models(db, actual) ++ (get_in(db.installed || %{}, [:by_provider, actual]) || [])
    end)
    |> Enum.uniq_by(& &1.id)
  end

  defp read_models(db, provider) do
    name = Atom.to_string(provider)

    for id <- CDB.value(db, CDB.key("l", name)),
        do: CDB.value(db, CDB.key("m", name, id))
  end

  defp lookup_model(db, provider, id, :alias) do
    installed = db.installed || %{}
    name = Atom.to_string(provider)

    case get_in(installed, [:aliases, {provider, id}]) do
      nil ->
        case CDB.value(db, CDB.key("a", name, id)) do
          nil -> lookup_model(db, provider, id, :canonical)
          alias_id -> CDB.value(db, CDB.key("m", name, alias_id))
        end

      alias_id ->
        get_in(installed, [:by_key, {provider, alias_id}])
    end
  end

  defp lookup_model(db, provider, id, :canonical) do
    CDB.value(db, CDB.key("m", Atom.to_string(provider), id)) ||
      get_in(db.installed || %{}, [:by_key, {provider, id}])
  end

  defp revision(db, provider, id) do
    case get_in(db.installed || %{}, [:revisions, {provider, id}]) do
      nil -> %{snapshot_id: db.revision, generated_at: db.generated_at}
      id -> %{snapshot_id: id, generated_at: nil}
    end
  end
end
