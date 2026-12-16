defmodule LLMDB.ReqLLMCompat.Loader do
  @moduledoc false

  alias LLMDB.{Model, ModelResolver, PackagedLookup, Pricing, Provider}
  alias LLMDB.ReqLLMCompat.Catalog

  @doc "Apply custom models and filters to the offline catalog and build a compatibility view."
  @spec load(keyword()) :: {:ok, map()} | {:error, term()}
  def load(opts \\ []) do
    with :ok <- validate_options(opts),
         {:ok, {providers, models, revision}} <- PackagedLookup.compat_catalog() do
      {filters, prefer} = settings(opts)
      allow = provider_patterns(filters.allow)
      deny = provider_patterns(filters.deny)
      custom = Keyword.get(opts, :custom, Application.get_env(:llm_db, :custom, %{}))
      {providers, models} = overlay(providers, models, custom)

      visible =
        Enum.filter(models, fn model ->
          (allow == %{} or matches?(allow, model)) and not matches?(deny, model)
        end)

      if allow not in [:all, %{}] and visible == [] do
        {:error, :legacy_filters_removed_all_models}
      else
        {:ok,
         Catalog.build(providers, visible, models,
           filters: filters,
           prefer: prefer,
           revision: revision
         )}
      end
    end
  end

  @doc "Resolve allow and deny filters and provider preferences from options and application settings."
  @spec settings(keyword()) :: {%{allow: term(), deny: term()}, [atom()]}
  def settings(opts) do
    overrides = Keyword.get(opts, :runtime_overrides) || %{}
    filter = Map.get(overrides, :filter) || %{}
    config = Application.get_env(:llm_db, :filter, %{}) || %{}

    filters =
      for {key, default} <- [allow: :all, deny: %{}], into: %{} do
        base = Application.get_env(:llm_db, key, Map.get(config, key, default))
        value = Keyword.get(opts, key, Map.get(filter, key, base))
        {key, value || default}
      end

    prefer = Map.get(overrides, :prefer, Application.get_env(:llm_db, :prefer, []))
    {filters, Keyword.get(opts, :prefer, prefer) || []}
  end

  defp validate_options(opts) do
    case Keyword.drop(opts, [:allow, :deny, :custom, :prefer, :runtime_overrides]) do
      [] -> :ok
      unknown -> {:error, {:unsupported_legacy_options, Keyword.keys(unknown)}}
    end
  end

  defp provider_patterns(patterns) when patterns in [:all, :none], do: patterns

  defp provider_patterns(providers) when is_list(providers),
    do: provider_patterns(Map.new(providers, &{&1, :all}))

  defp provider_patterns(providers) when is_map(providers),
    do:
      Map.new(providers, fn {provider, patterns} -> {to_string(provider), compile(patterns)} end)

  defp compile(:all), do: :all
  defp compile(patterns), do: patterns |> List.wrap() |> Enum.map(&glob/1)

  defp matches?(:all, _model), do: true
  defp matches?(:none, _model), do: false

  defp matches?(patterns, model) do
    case Map.get(patterns, Atom.to_string(model.provider), []) do
      :all -> true
      patterns -> Enum.any?(patterns, &Regex.match?(&1, model.id))
    end
  end

  defp glob(%Regex{} = pattern), do: pattern

  defp glob(pattern) when is_binary(pattern) do
    regex = pattern |> String.split("*") |> Enum.map_join(".*", &Regex.escape/1)
    Regex.compile!("\\A" <> regex <> "\\z")
  end

  defp overlay(providers, models, custom) when map_size(custom) == 0, do: {providers, models}

  defp overlay(providers, models, custom) do
    providers = Map.new(providers, &{&1.id, &1})
    models = ModelResolver.index_models(models)

    {providers, models} =
      Enum.reduce(custom, {providers, models}, fn {id, fields}, {providers, models} ->
        id = if is_atom(id), do: id, else: String.to_existing_atom(id)
        {offers, fields} = Keyword.pop(fields, :models, %{})
        attrs = merge(Map.get(providers, id), Map.new(fields) |> Map.put(:id, id))
        provider = Provider.new!(attrs)

        models =
          Enum.reduce(offers, models, fn {name, fields}, models ->
            attrs = Map.merge(fields, %{provider: id, id: name})
            key = {id, name}
            offer = models |> Map.get(key) |> merge(attrs) |> Model.new!()
            Map.put(models, key, Pricing.apply_offer_pricing(offer, provider.pricing_defaults))
          end)

        {Map.put(providers, id, provider), models}
      end)

    {Enum.sort_by(Map.values(providers), & &1.id),
     Enum.sort_by(Map.values(models), &{&1.provider, &1.id})}
  end

  defp merge(nil, override), do: override
  defp merge(%_{} = base, override), do: merge(Map.from_struct(base), override)

  defp merge(base, override) do
    Map.merge(base, override, fn
      _, left, right when is_map(left) and is_map(right) ->
        merge(left, right)

      key, left, right when key in [:aliases, :tags] and is_list(left) and is_list(right) ->
        Enum.uniq(left ++ right)

      _, _left, right ->
        right
    end)
  end
end

defmodule LLMDB.ReqLLMCompat.Catalog do
  @moduledoc false

  alias LLMDB.ModelResolver
  alias LLMDB.ReqLLMCompat.Loader

  @key {__MODULE__, :legacy_view}
  @consumer_build "maintainer" not in Mix.Project.config()[:elixirc_paths]

  @doc "Return the stored compatibility view with its load options and epoch."
  @spec get() :: %{snapshot: map(), opts: keyword(), epoch: pos_integer()} | nil
  def get, do: :persistent_term.get(@key, nil)

  @doc "Read the stored snapshot without initializing a view."
  @spec current() :: map() | nil
  def current do
    case get() do
      %{snapshot: snapshot} -> snapshot
      nil -> nil
    end
  end

  @doc "Return the active view and initialize configured filters in a consumer build."
  @spec runtime_view() :: map() | nil
  if @consumer_build do
    def runtime_view do
      current() || if configured?(), do: initialize!()
    end

    defp configured? do
      Application.get_env(:llm_db, :allow, :all) != :all or
        Application.get_env(:llm_db, :deny, %{}) != %{} or
        Application.get_env(:llm_db, :custom, %{}) != %{} or
        Application.get_env(:llm_db, :filter, %{}) != %{} or
        Application.get_env(:llm_db, :prefer, []) != []
    end

    defp initialize! do
      :global.trans(
        {{__MODULE__, :load}, self()},
        fn ->
          current() ||
            case load_and_store([]) do
              {:ok, snapshot} -> snapshot
              {:error, reason} -> raise LLMDB.LoadError, reason: reason
            end
        end,
        [node()]
      )
    end
  else
    def runtime_view, do: current()
  end

  @doc "Read the active view or build an unfiltered preview without storing it."
  @spec snapshot() :: map()
  def snapshot, do: runtime_view() || load_preview!()

  @doc "Open the packaged index and raise if its revision cannot be read."
  @spec ensure_loaded!() :: :ok
  def ensure_loaded! do
    case LLMDB.PackagedLookup.revision() do
      {:ok, _revision} -> :ok
      {:error, reason} -> raise LLMDB.LoadError, reason: reason
    end
  end

  @doc "Forget the stored compatibility view."
  @spec clear!() :: :ok
  def clear! do
    :persistent_term.erase(@key)
    :ok
  end

  @doc "Return the options used for the last stored view."
  @spec last_opts() :: keyword()
  def last_opts do
    case get() do
      %{opts: opts} -> opts
      nil -> []
    end
  end

  @doc "Index the visible rows and retain the base rows, source revision and provider order."
  @spec build([LLMDB.Provider.t()], [LLMDB.Model.t()], [LLMDB.Model.t()], keyword()) :: map()
  def build(providers, models, base_models, opts) do
    providers =
      Enum.map(providers, &%{&1 | alias_of: ModelResolver.provider_alias_of(&1.id, &1.alias_of)})

    revision = Keyword.get(opts, :revision, %{snapshot_id: nil, generated_at: nil})

    digest =
      {providers, base_models, opts}
      |> :erlang.term_to_iovec([:deterministic])
      |> then(&:crypto.hash(:sha256, &1))
      |> Base.encode16(case: :lower)

    catalog = %{
      meta: %{
        epoch: nil,
        source_generated_at: revision.generated_at,
        source_snapshot_id: revision.snapshot_id,
        loaded_at: DateTime.utc_now() |> DateTime.to_iso8601(),
        digest: digest
      },
      providers: providers,
      providers_by_id: Map.new(providers, &{&1.id, &1}),
      provider_ids: Enum.map(providers, & &1.id),
      provider_set: MapSet.new(providers, & &1.id),
      base_models: base_models,
      prefer: Keyword.get(opts, :prefer, [])
    }

    with_runtime_view(catalog, models, Keyword.fetch!(opts, :filters))
  end

  @doc "Load a filtered catalog and reuse the current view when its digest matches."
  @spec load(keyword()) :: {:ok, map()} | {:error, term()}
  def load(opts) do
    :global.trans({{__MODULE__, :load}, self()}, fn -> load_and_store(opts) end, [node()])
  end

  @doc "Replace the active view with an empty catalog using the given filters."
  @spec load_empty(keyword()) :: {:ok, map()}
  def load_empty(opts) do
    :global.trans(
      {{__MODULE__, :load}, self()},
      fn ->
        {filters, prefer} = Loader.settings(opts)
        snapshot = build([], [], [], filters: filters, prefer: prefer)
        :ok = put!(snapshot, opts)
        {:ok, snapshot}
      end,
      [node()]
    )
  end

  @doc "Return the current view's epoch or zero when no view is stored."
  @spec epoch() :: non_neg_integer()
  def epoch do
    case get() do
      %{epoch: epoch} -> epoch
      nil -> 0
    end
  end

  defp load_and_store(opts) do
    with {:ok, snapshot} <- Loader.load(opts) do
      digest = snapshot.meta.digest

      case current() do
        %{meta: %{digest: ^digest}} = previous ->
          {:ok, previous}

        _ ->
          :ok = put!(snapshot, opts)
          {:ok, snapshot}
      end
    end
  end

  @doc "Store the snapshot and options with a new local epoch."
  @spec put!(map(), keyword()) :: :ok
  def put!(snapshot, opts) do
    epoch = System.unique_integer([:monotonic, :positive])
    :persistent_term.put(@key, %{snapshot: snapshot, opts: opts, epoch: epoch})
  end

  @doc "Index the visible models and update alias and provider routing tables."
  @spec with_runtime_view(map(), [LLMDB.Model.t()], map()) :: map()
  def with_runtime_view(catalog, models, filters) do
    Map.merge(catalog, %{
      filters: filters,
      models_by_key: ModelResolver.index_models(models),
      aliases_by_key: ModelResolver.index_aliases(models),
      models: Enum.group_by(models, & &1.provider),
      routing: {
        ModelResolver.index_provider_lookup_ids(catalog.providers),
        ModelResolver.prefix_rules(catalog.providers)
      }
    })
  end

  defp load_preview! do
    case Loader.load(custom: %{}, allow: :all, deny: %{}, prefer: []) do
      {:ok, snapshot} -> snapshot
      {:error, reason} -> raise LLMDB.LoadError, reason: reason
    end
  end
end

defmodule LLMDB.Store do
  @moduledoc false

  defdelegate get(), to: LLMDB.ReqLLMCompat.Catalog
  defdelegate epoch(), to: LLMDB.ReqLLMCompat.Catalog
  defdelegate put!(snapshot, opts), to: LLMDB.ReqLLMCompat.Catalog
  defdelegate snapshot(), to: LLMDB.ReqLLMCompat.Catalog, as: :current
  defdelegate clear!(), to: LLMDB.ReqLLMCompat.Catalog
  defdelegate last_opts(), to: LLMDB.ReqLLMCompat.Catalog
end

defmodule LLMDB.Enrich do
  @moduledoc false

  defdelegate enrich_model(model), to: LLMDB.Model, as: :enrich_attributes
end

if "maintainer" not in Mix.Project.config()[:elixirc_paths] do
  defmodule LLMDB.Loader do
    @moduledoc false

    defdelegate load(opts \\ []), to: LLMDB.ReqLLMCompat.Loader
  end

  defmodule LLMDB.Catalog do
    @moduledoc false

    alias LLMDB.ReqLLMCompat.Catalog

    defdelegate build(providers, models, base_models, opts), to: Catalog
    defdelegate ensure_loaded!(), to: Catalog
    defdelegate snapshot(), to: Catalog
    defdelegate with_runtime_view(catalog, models, filters), to: Catalog
  end
end
