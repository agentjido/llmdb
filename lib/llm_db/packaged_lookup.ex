defmodule LLMDB.PackagedLookup do
  @moduledoc false

  alias LLMDB.{CDB, InstalledModels, Model, ModelResolver, Normalize, Pricing, Spec}
  alias LLMDB.Generated.ProviderRegistry, as: Registry
  alias LLMDB.Runtime.Catalog

  @typep catalog_revision :: %{snapshot_id: String.t(), generated_at: String.t() | nil}

  @cache {__MODULE__, :catalog}
  @installed_cache {__MODULE__, :installed}
  @filename "priv/llm_db/catalog.cdb"

  # The application owns this fixed-size cache. Before application startup,
  # lookups work without it. A new handle cannot reuse data from an old CDB.
  @doc "Create the application-owned cache for catalog reads."
  @spec start_cache() :: atom()
  def start_cache do
    :ets.new(__MODULE__, [:set, :public, :named_table, read_concurrency: true])
  end

  @doc "Discard cached catalog and installed model indexes."
  @spec clear() :: :ok
  def clear do
    :persistent_term.erase(@cache)
    :persistent_term.erase(@installed_cache)
    :ok
  end

  @doc "Pass bundled provider IDs and an exact membership predicate to a reader."
  @spec with_base_offers(([atom()], ({atom(), String.t()} -> boolean()) -> result)) ::
          result | {:error, term()}
        when result: term()
  def with_base_offers(fun) do
    with_base(fn db -> fun.(db.providers, &bundled?(db, &1)) end)
  end

  @doc "Resolve a qualified offer, optionally returning the request row or full resolution."
  @spec resolve(String.t() | {atom() | String.t(), String.t()}, keyword()) ::
          {:ok, Model.t() | ModelResolver.resolution()} | {:error, term()}
  def resolve(spec, opts) do
    indexed(fn db ->
      with {:ok, {provider, id}} <- Spec.parse_spec(spec, opts, &resolve_provider_atom(db, &1)),
           {:ok, ^provider} <- resolve_provider_atom(db, provider) do
        resolve_model(db, provider, id, opts)
      end
    end)
  end

  @doc "Find the provider and apply its routing alias."
  @spec resolve_provider(atom() | String.t()) :: {:ok, LLMDB.Provider.t()} | {:error, term()}
  def resolve_provider(input) do
    indexed(fn db ->
      case resolve_provider_atom(db, input) do
        {:ok, provider} -> {:ok, routed_provider(db, provider)}
        _error -> {:error, :not_found}
      end
    end)
  end

  @doc "List the provider records visible in the active catalog."
  @spec providers() :: {:ok, [LLMDB.Provider.t()]} | {:error, term()}
  def providers do
    indexed(fn db -> {:ok, Enum.map(db.providers, &routed_provider(db, &1))} end)
  end

  @doc "Pass providers, a model reader and optional provider preferences to a query."
  @spec with_models(
          ([atom()], (atom() -> [Model.t()]) -> result)
          | ([atom()], (atom() -> [Model.t()]), [atom()] -> result)
        ) :: {:ok, result} | {:error, term()}
        when result: term()
  def with_models(fun) when is_function(fun, 2) do
    with_models(fn providers, models, _prefer -> fun.(providers, models) end)
  end

  def with_models(fun) when is_function(fun, 3) do
    indexed(fn db ->
      prefer = get_in(db, [:legacy, :prefer]) || []
      {:ok, fun.(db.providers, &listed_models(db, &1), prefer)}
    end)
  end

  @doc "Materialize providers, bundled and installed models, and the base revision for a compatibility view."
  @spec compat_catalog() ::
          {:ok, {[LLMDB.Provider.t()], [Model.t()], catalog_revision()}} | {:error, term()}
  def compat_catalog do
    with_base(fn base ->
      db = Map.put(base, :installed, installed(base))
      models = Enum.flat_map(db.providers, &local_models(db, &1))
      revision = %{snapshot_id: db.revision, generated_at: db.generated_at}
      {:ok, {Enum.map(db.providers, &routed_provider(db, &1)), models, revision}}
    end)
  end

  @doc "Read the revision and generation time from the bundled index."
  @spec revision() :: {:ok, catalog_revision()} | {:error, term()}
  def revision, do: with_base(&{:ok, %{snapshot_id: &1.revision, generated_at: &1.generated_at}})

  @doc "Read a canonical row from the selected catalog and optionally return its source revision."
  @spec exact_model(atom(), String.t(), keyword()) ::
          {:ok, Model.t()} | {:ok, Model.t(), catalog_revision()} | {:error, term()}
  def exact_model(provider, id, opts) do
    read = if opts[:catalog] == :base, do: &with_base/1, else: &indexed/1

    with_revision? = opts[:with_revision]

    read.(fn db ->
      case lookup_model(db, provider, id, :canonical) do
        nil -> missing_row(db, provider)
        model when with_revision? -> {:ok, model, revision(db, provider, id)}
        model -> {:ok, model}
      end
    end)
  end

  defp missing_row(db, provider) do
    if MapSet.member?(db.provider_ids, provider),
      do: {:error, :not_found},
      else: {:error, :unknown_provider}
  end

  @doc "Resolve an unqualified model ID across the visible providers."
  @spec resolve_bare(String.t()) :: {:ok, ModelResolver.resolution()} | {:error, term()}
  def resolve_bare(id) do
    indexed(fn db ->
      direct =
        for provider <- db.providers,
            model = lookup_model(db, provider, id, :alias),
            do: {provider, model.id, model}

      ModelResolver.resolve_bare(id, direct, elem(db.routing, 1), &routed_lookup(db, &1, &2, &3))
    end)
  end

  @doc "Split a provider routing prefix from a model ID using the active index."
  @spec strip_prefix(atom(), String.t()) :: {String.t(), String.t() | nil} | {:error, term()}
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
        digest = Application.get_env(:llm_db, :catalog_sha256)

        with {:ok, db} <- read_catalog(digest),
             true <- db.revision == Registry.revision() do
          [names, _, generated_at] = CDB.providers(db)
          providers = provider_ids(names)

          db =
            Map.merge(CDB.prepare(db), %{
              generation: make_ref(),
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

  defp provider_ids(names) do
    Enum.map(by_id(names), fn {_, id} -> String.to_existing_atom(id) end)
  end

  catalog_path = Path.expand("../../" <> @filename, __DIR__)

  # A source dependency builds the first CDB after Elixir compilation. The
  # catalog compiler then recompiles this module with the finished file.
  if Application.compile_env(:llm_db, :compile_embed, false) and File.regular?(catalog_path) do
    @external_resource catalog_path
    @embedded File.read!(catalog_path)
    defp read_catalog(digest), do: CDB.verify(@embedded, digest)
  else
    defp read_catalog(digest) do
      with {:ok, bytes} <- File.read(Application.app_dir(:llm_db, @filename)),
           do: CDB.verify(bytes, digest)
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

  defp resolve_provider_atom(db, input) do
    with {:ok, key} <- Normalize.normalize_provider_id(input),
         do: resolve_provider_atom(db, key)
  end

  defp read_provider(%{legacy: legacy}, provider), do: legacy.providers_by_id[provider]

  defp read_provider(db, provider),
    do: point_read(db, CDB.key("p", Atom.to_string(provider)))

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

    ids = CDB.value(db, CDB.key("l", name))

    Enum.reduce(by_id(ids), [], fn {id, _}, models ->
      [CDB.value(db, CDB.key("m", name, id)) | models]
    end)
  end

  # The 1.x loader walked string-keyed maps on the consumer VM and prepended
  # each provider's models. Map iteration order can differ across OTP releases.
  defp by_id(ids), do: Map.new(ids, &{&1, &1})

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
      point_read(db, CDB.key("m", Atom.to_string(provider), id))
  end

  # Cache only successful point reads. Lists and preloads bypass the cache.
  defp point_read(%{generation: generation} = db, key) do
    slot = :erlang.phash2(key, 128)

    case :ets.lookup(__MODULE__, slot) do
      [{_, ^generation, ^key, value}] ->
        value

      _ ->
        value = CDB.value(db, key)
        if value, do: :ets.insert(__MODULE__, {slot, generation, key, value})
        value
    end
  rescue
    ArgumentError -> CDB.value(db, key)
  end

  defp revision(db, provider, id) do
    case get_in(Map.get(db, :installed) || %{}, [:revisions, {provider, id}]) do
      nil -> %{snapshot_id: db.revision, generated_at: db.generated_at}
      id -> %{snapshot_id: id, generated_at: nil}
    end
  end
end
