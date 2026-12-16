defmodule LLMDB.Catalog do
  @moduledoc false

  alias LLMDB.{Model, Provider}

  @store_key :llm_db_store
  @load_resource {__MODULE__, :load}
  @provider_aliases %{google_vertex_anthropic: :google_vertex}

  @doc false
  @spec provider_alias_of(atom(), atom() | String.t() | nil) :: atom() | String.t() | nil
  def provider_alias_of(provider, default), do: Map.get(@provider_aliases, provider, default)

  @typedoc false
  @type t :: map()

  @doc "Build provider, model and alias indexes while retaining the unfiltered rows."
  @spec build(list(), list(), list(), keyword()) :: t()
  def build(providers, filtered_models, base_models, opts)
      when is_list(providers) and is_list(filtered_models) and is_list(base_models) and
             is_list(opts) do
    providers = apply_provider_aliases(providers)

    %{
      providers_by_id: index_providers(providers),
      models_by_key: index_models(filtered_models),
      aliases_by_key: index_aliases(filtered_models),
      providers: providers,
      models: Enum.group_by(filtered_models, & &1.provider),
      base_models: base_models,
      filters: Keyword.fetch!(opts, :filters),
      prefer: Keyword.get(opts, :prefer, []),
      meta: %{
        epoch: nil,
        source_generated_at: Keyword.get(opts, :source_generated_at),
        source_snapshot_id: Keyword.get(opts, :source_snapshot_id),
        loaded_at: Keyword.fetch!(opts, :loaded_at),
        digest: Keyword.fetch!(opts, :digest)
      }
    }
    |> put_resolution_indexes(filtered_models)
  end

  @doc "Create an empty catalog with the supplied filters and metadata."
  @spec empty(keyword()) :: t()
  def empty(opts) when is_list(opts) do
    build([], [], [], opts)
  end

  @doc "Rebuild lookup indexes for the visible rows and keep the original base models."
  @spec with_runtime_view(t(), list(), map()) :: t()
  def with_runtime_view(catalog, filtered_models, filters)
      when is_map(catalog) and is_list(filtered_models) and is_map(filters) do
    catalog
    |> Map.merge(%{
      filters: filters,
      models_by_key: index_models(filtered_models),
      aliases_by_key: index_aliases(filtered_models),
      models: Enum.group_by(filtered_models, & &1.provider)
    })
    |> put_resolution_indexes(filtered_models)
  end

  # Persistent storage belongs to the catalog boundary. Store remains a
  # compatibility facade, while Spec and Query can depend on Catalog directly
  # without forming Model -> Spec -> Store -> Model.
  @doc "Return the stored snapshot, options and epoch, or nil before the first load."
  @spec get() :: map() | nil
  def get, do: :persistent_term.get(@store_key, nil)

  @doc "Return the current snapshot without starting a load."
  @spec snapshot() :: t() | nil
  def snapshot do
    case get() do
      %{snapshot: snapshot} -> snapshot
      _ -> nil
    end
  end

  @doc "Return the version of the stored view, or zero before the first load."
  @spec epoch() :: non_neg_integer()
  def epoch do
    case get() do
      %{epoch: epoch} -> epoch
      _ -> 0
    end
  end

  @doc "Return the options used to store the current catalog."
  @spec last_opts() :: keyword()
  def last_opts do
    case get() do
      %{opts: opts} -> opts
      _ -> []
    end
  end

  @doc "Publish a catalog and its options under a new epoch."
  @spec put!(t(), keyword()) :: :ok
  def put!(catalog, opts) when is_map(catalog) and is_list(opts) do
    epoch = :erlang.unique_integer([:monotonic, :positive])
    :persistent_term.put(@store_key, %{snapshot: catalog, epoch: epoch, opts: opts})
    :ok
  end

  @doc "Discard the stored view and the cached package index."
  @spec clear!() :: :ok
  def clear! do
    :persistent_term.erase(@store_key)
    LLMDB.PackagedLookup.clear()
    :ok
  end

  @doc "Serialize a catalog update on the local node and return its result."
  @spec load((-> result)) :: result when result: term()
  def load(fun) when is_function(fun, 0), do: with_load_lock(fun)

  @doc "Load the configured catalog once unless automatic loading is disabled."
  @spec ensure_loaded() :: :ok | {:error, term()}
  def ensure_loaded do
    cond do
      not is_nil(snapshot()) ->
        :ok

      skip_packaged_load?() ->
        :ok

      true ->
        with_load_lock(fn ->
          cond do
            not is_nil(snapshot()) -> :ok
            skip_packaged_load?() -> :ok
            true -> lazy_load()
          end
        end)
    end
  end

  @doc "Ensure the catalog can load or raise a catalog load error."
  @spec ensure_loaded!() :: :ok
  def ensure_loaded! do
    case ensure_loaded() do
      :ok -> :ok
      {:error, reason} -> raise LLMDB.LoadError, reason: reason
    end
  end

  @doc "Read the current snapshot and attempt a lazy load when it is absent."
  @spec read_snapshot!() :: t() | nil
  def read_snapshot! do
    case snapshot() do
      nil ->
        ensure_loaded!()
        snapshot()

      catalog ->
        catalog
    end
  end

  @doc "List the providers in a snapshot, or return an empty list for a missing catalog."
  @spec providers(t() | nil) :: list()
  def providers(%{providers: providers}) when is_list(providers), do: providers
  def providers(_catalog), do: []

  @doc "Look up a provider row by ID in a given snapshot."
  @spec provider(t() | nil, atom()) :: {:ok, map()} | {:error, :not_found}
  def provider(%{providers_by_id: providers}, provider_id)
      when is_map(providers) and is_atom(provider_id) do
    case Map.fetch(providers, provider_id) do
      {:ok, provider} -> {:ok, provider}
      :error -> {:error, :not_found}
    end
  end

  def provider(_catalog, _provider_id), do: {:error, :not_found}

  @doc "Look up a provider row by ID in the active catalog."
  @spec provider(atom()) :: {:ok, map()} | {:error, :not_found}
  def provider(provider_id) do
    ensure_loaded!()
    provider(snapshot(), provider_id)
  end

  @doc "Return the active provider as a validated provider struct."
  @spec provider_struct(atom()) :: {:ok, Provider.t()} | {:error, :not_found}
  def provider_struct(provider_id) when is_atom(provider_id) do
    case provider(provider_id) do
      {:ok, %Provider{} = provider} -> {:ok, provider}
      {:ok, provider} -> {:ok, Provider.new!(provider)}
      {:error, :not_found} = error -> error
    end
  end

  @doc "Convert the providers in a snapshot to provider structs."
  @spec provider_structs(t() | nil) :: [Provider.t()]
  def provider_structs(catalog) do
    providers(catalog)
    |> Enum.map(fn
      %Provider{} = provider -> provider
      provider -> Provider.new!(provider)
    end)
  end

  @doc "List provider structs for the active catalog."
  @spec provider_structs() :: [Provider.t()]
  def provider_structs, do: provider_structs(read_snapshot!())

  @doc "Convert a provider's visible model rows to structs in a given snapshot."
  @spec model_structs(t() | nil, atom()) :: [Model.t()]
  def model_structs(catalog, provider_id) do
    models(catalog, provider_id)
    |> Enum.map(fn
      %Model{} = model -> model
      model -> Model.new!(model)
    end)
  end

  @doc "List model structs for a provider in the active catalog."
  @spec model_structs(atom()) :: [Model.t()]
  def model_structs(provider_id) when is_atom(provider_id),
    do: model_structs(read_snapshot!(), provider_id)

  @doc "Resolve an ID or alias to a model struct in a given snapshot."
  @spec model_struct(t() | nil, atom(), String.t()) :: {:ok, Model.t()} | {:error, term()}
  def model_struct(catalog, provider_id, model_id) do
    case model(catalog, provider_id, model_id) do
      {:ok, %Model{} = model} -> {:ok, model}
      {:ok, model} -> Model.new(model)
      {:error, :not_found} = error -> error
    end
  end

  @doc "Resolve an ID or alias to a model struct in the active catalog."
  @spec model_struct(atom(), String.t()) :: {:ok, Model.t()} | {:error, term()}
  def model_struct(provider_id, model_id) when is_atom(provider_id) and is_binary(model_id),
    do: model_struct(read_snapshot!(), provider_id, model_id)

  @doc "Check whether a snapshot contains the provider ID."
  @spec provider_exists?(t() | nil, atom()) :: boolean()
  def provider_exists?(%{providers_by_id: providers}, provider_id)
      when is_map(providers) and is_atom(provider_id) do
    Map.has_key?(providers, provider_id)
  end

  def provider_exists?(_catalog, _provider_id), do: false

  @doc "Check whether the active catalog contains the provider ID."
  @spec provider_exists?(atom()) :: boolean()
  def provider_exists?(provider_id) do
    ensure_loaded!()
    provider_exists?(snapshot(), provider_id)
  end

  @doc "Return the visible model rows for a provider in a snapshot."
  @spec models(t() | nil, atom()) :: list()
  def models(catalog, provider_id) when is_map(catalog) and is_atom(provider_id) do
    models = Map.get(catalog, :models) || Map.get(catalog, :models_by_provider) || %{}

    if is_map(models) do
      catalog
      |> provider_lookup_ids(provider_id)
      |> Enum.flat_map(&Map.get(models, &1, []))
      |> Enum.uniq_by(&field(&1, :id))
    else
      []
    end
  end

  def models(_catalog, _provider_id), do: []

  @doc "Look up one model row in a snapshot by provider and model ID."
  @spec model(t() | nil, atom(), String.t()) :: {:ok, map()} | {:error, :not_found}
  def model(catalog, provider_id, model_id)
      when is_atom(provider_id) and is_binary(model_id) do
    case resolve_model(catalog, provider_id, model_id) do
      {:ok, {_provider, _canonical_id, model}} -> {:ok, model}
      {:error, :not_found} = error -> error
    end
  end

  @doc "Look up one model row in the active catalog."
  @spec model(atom(), String.t()) :: {:ok, map()} | {:error, :not_found}
  def model(provider_id, model_id) do
    ensure_loaded!()
    model(snapshot(), provider_id, model_id)
  end

  @doc "Resolve a provider and ID against the active catalog and return the canonical row."
  @spec resolve_model(atom(), String.t()) ::
          {:ok, {atom(), String.t(), map()}} | {:error, :not_found}
  def resolve_model(provider_id, model_id) do
    ensure_loaded!()
    resolve_model(snapshot(), provider_id, model_id)
  end

  @doc "Resolve aliases and routing prefixes within the supplied snapshot."
  @spec resolve_model(t() | nil, atom(), String.t()) ::
          {:ok, {atom(), String.t(), map()}} | {:error, :not_found}
  def resolve_model(nil, _provider_id, _model_id), do: {:error, :not_found}

  def resolve_model(catalog, provider_id, model_id)
      when is_map(catalog) and is_atom(provider_id) and is_binary(model_id) do
    prefixes = Map.get(prefix_rules(catalog), provider_id, [])

    result =
      LLMDB.ModelResolver.resolve_model(model_id, prefixes, fn lookup_id, mode ->
        lookup_model(catalog, provider_id, lookup_id, mode)
      end)

    case result do
      {:ok, {actual_provider, canonical_id, model}} ->
        {:ok,
         {provider_id, canonical_id, normalize_provider(model, actual_provider, provider_id)}}

      {:error, :not_found} = error ->
        error
    end
  end

  defp lookup_model(catalog, provider_id, lookup_id, mode) do
    catalog
    |> provider_lookup_ids(provider_id)
    |> Enum.find_value(fn actual_provider ->
      case fetch_model(catalog, actual_provider, lookup_id, mode) do
        nil ->
          nil

        {canonical_id, model} ->
          {actual_provider, canonical_id, model}
      end
    end)
  end

  @doc "Resolve an unqualified ID in a snapshot and reject ambiguous matches."
  @spec resolve_bare(t() | nil, String.t()) ::
          {:ok, {atom(), String.t(), map()}} | {:error, :not_found | :ambiguous}
  def resolve_bare(nil, _model_id), do: {:error, :not_found}

  def resolve_bare(catalog, model_id) when is_map(catalog) and is_binary(model_id) do
    direct = direct_resolutions(catalog, model_id)

    lookup = fn provider_id, lookup_id, mode ->
      lookup_model(catalog, provider_id, lookup_id, mode)
    end

    LLMDB.ModelResolver.resolve_bare(model_id, direct, prefix_rules(catalog), lookup)
  end

  @doc "Resolve an unqualified ID across the active providers."
  @spec resolve_bare(String.t()) ::
          {:ok, {atom(), String.t(), map()}} | {:error, :not_found | :ambiguous}
  def resolve_bare(model_id) do
    ensure_loaded!()
    resolve_bare(snapshot(), model_id)
  end

  @doc "Resolve a row and apply the provider's routing prefix to its request ID."
  @spec request_model(t() | nil, atom(), String.t()) ::
          {:ok, map()} | {:error, {:not_found, atom(), String.t()}}
  def request_model(catalog, provider, id) do
    case resolve_model(catalog, provider, id) do
      {:ok, {^provider, routed_id, model}} ->
        prefixes = Map.get(prefix_rules(catalog), provider, [])
        {:ok, LLMDB.ModelResolver.route_model(model, routed_id, prefixes)}

      {:error, :not_found} ->
        {:error, {:not_found, provider, id}}
    end
  end

  @doc "Split a known provider prefix from a model ID in the active view."
  @spec strip_prefix(atom(), String.t()) :: {String.t(), String.t() | nil}
  def strip_prefix(provider_id, model_id) when is_binary(model_id) do
    prefixes = Map.get(prefix_rules(snapshot() || %{}), provider_id, [])
    LLMDB.ModelResolver.strip_prefix(model_id, prefixes)
  end

  defp prefix_rules(%{__llm_db_model_id_prefixes__: rules}) when is_map(rules), do: rules

  defp prefix_rules(catalog) do
    provider_metadata =
      case Map.get(catalog, :providers_by_id) do
        providers when is_map(providers) -> Map.values(providers)
        _other -> providers(catalog)
      end

    LLMDB.ModelResolver.prefix_rules(provider_metadata)
  end

  @doc "Return the preferred provider order for a snapshot."
  @spec prefer(t() | nil) :: [atom()]
  def prefer(%{prefer: prefer}) when is_list(prefer), do: prefer
  def prefer(_catalog), do: []

  defp with_load_lock(fun) do
    :global.trans({@load_resource, self()}, fun, [node()])
  end

  defp lazy_load do
    with {:ok, catalog} <- LLMDB.Loader.load() do
      put!(catalog, [])
    end
  end

  defp skip_packaged_load? do
    Application.get_env(:llm_db, :skip_packaged_load, false)
  end

  defp put_resolution_indexes(catalog, models) do
    Map.merge(catalog, %{
      __llm_db_provider_lookup_ids__: index_provider_lookup_ids(catalog.providers),
      __llm_db_model_keys_by_id__:
        index_resolution_keys(models, catalog.models_by_key, catalog.aliases_by_key),
      __llm_db_model_id_prefixes__: LLMDB.ModelResolver.prefix_rules(catalog.providers)
    })
  end

  defp apply_provider_aliases(providers) do
    Enum.map(providers, fn provider ->
      case Map.get(@provider_aliases, field(provider, :id)) do
        nil -> provider
        primary_id -> Map.put(provider, :alias_of, primary_id)
      end
    end)
  end

  defp index_providers(providers), do: Map.new(providers, &{field(&1, :id), &1})

  defdelegate index_models(models), to: LLMDB.ModelResolver
  defdelegate index_aliases(models), to: LLMDB.ModelResolver
  defdelegate index_provider_lookup_ids(providers), to: LLMDB.ModelResolver

  defp index_resolution_keys(models, models_by_key, aliases_by_key) do
    direct =
      Enum.reduce(models_by_key, %{}, fn {{_provider, id} = key, _model}, acc ->
        # An alias takes precedence over a canonical ID within the same provider.
        if Map.has_key?(aliases_by_key, key) do
          acc
        else
          Map.update(acc, id, [key], &[key | &1])
        end
      end)

    models
    |> alias_resolution_keys(models_by_key, aliases_by_key)
    |> Enum.reduce(direct, fn {{_provider, alias_name}, reference}, acc ->
      Map.update(acc, alias_name, [reference], &[reference | &1])
    end)
    |> Map.new(fn {lookup_id, keys} ->
      {lookup_id, Enum.sort_by(keys, &elem(&1, 0))}
    end)
  end

  defp alias_resolution_keys(models, models_by_key, aliases_by_key) do
    if length(models) == map_size(models_by_key) do
      Map.new(aliases_by_key, fn {{provider, _alias} = key, id} -> {key, {provider, id}} end)
    else
      # Legacy flat snapshots can contain duplicate model IDs. Bare aliases
      # resolve to the row that declared the alias, even if a later row wins
      # the canonical ID. Only those shadowed rows need an inline value.
      Enum.reduce(models, %{}, fn model, index ->
        provider = field(model, :provider)
        id = field(model, :id)
        key = {provider, id}

        reference =
          if Map.fetch!(models_by_key, key) === model, do: key, else: {provider, id, model}

        Enum.reduce(field(model, :aliases) || [], index, fn name, acc ->
          Map.put(acc, {provider, name}, reference)
        end)
      end)
    end
  end

  defp provider_lookup_ids(catalog, provider_id) do
    catalog
    |> provider_lookup_index()
    |> Map.get(provider_id, [provider_id])
  end

  defp provider_lookup_index(%{__llm_db_provider_lookup_ids__: index}) when is_map(index),
    do: index

  defp provider_lookup_index(catalog), do: index_provider_lookup_ids(providers(catalog))

  defp direct_resolutions(%{__llm_db_model_keys_by_id__: index, models_by_key: models}, model_id),
    do: fetch_resolutions(index, models, model_id)

  defp direct_resolutions(
         %{__llm_db_resolutions_by_model_id__: index},
         model_id
       )
       when is_map(index),
       do: Map.get(index, model_id, [])

  defp direct_resolutions(catalog, model_id) do
    models =
      cond do
        is_map(Map.get(catalog, :models)) ->
          catalog |> Map.fetch!(:models) |> Map.values() |> List.flatten()

        is_map(Map.get(catalog, :models_by_provider)) ->
          catalog |> Map.fetch!(:models_by_provider) |> Map.values() |> List.flatten()

        is_map(Map.get(catalog, :models_by_key)) ->
          catalog |> Map.fetch!(:models_by_key) |> Map.values()

        true ->
          []
      end

    models_by_key = index_models(models)
    index = index_resolution_keys(models, models_by_key, index_aliases(models))
    fetch_resolutions(index, models_by_key, model_id)
  end

  defp fetch_resolutions(index, models, model_id) do
    Enum.map(Map.get(index, model_id, []), fn
      {provider, canonical_id} = key -> {provider, canonical_id, Map.fetch!(models, key)}
      {_provider, _canonical_id, _model} = resolution -> resolution
    end)
  end

  defp fetch_model(catalog, provider, lookup_id, mode) do
    key = {provider, lookup_id}

    canonical_id =
      if mode == :canonical, do: lookup_id, else: Map.get(catalog.aliases_by_key, key, lookup_id)

    case Map.get(catalog.models_by_key, {provider, canonical_id}) do
      nil -> nil
      model -> {canonical_id, model}
    end
  end

  defp normalize_provider(model, provider, requested_provider)
       when provider != requested_provider do
    Map.put(model, :provider, requested_provider)
  end

  defp normalize_provider(model, _provider, _requested_provider), do: model

  defp field(map, key) when is_map(map) do
    Map.get(map, key, Map.get(map, Atom.to_string(key)))
  end
end
