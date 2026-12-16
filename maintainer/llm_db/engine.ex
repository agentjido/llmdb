defmodule LLMDB.Engine do
  @moduledoc """
  Pure ETL pipeline for BUILD-TIME LLM model catalog generation.

  Engine is a pure function: sources in, snapshot out. It processes ONLY
  the sources explicitly passed via options or configured sources.

  This module is designed for BUILD-TIME use (e.g., mix tasks) to generate
  complete, unfiltered snapshots from remote/local sources that will be
  packaged into the library.

  ## Maintainer boundary

  Direct orchestration through `run/1` is documentation-deprecated. Maintainers
  should use `mix llm_db.build`; custom source implementations should target
  the supported `LLMDB.Source` behaviour in the source checkout.

  ## Pipeline Stages

  1. **Ingest** - Load data from configured sources
  2. **Normalize** - Apply normalization to providers and models per layer
  3. **Validate** - Validate schemas and log dropped records per layer
  4. **Merge** - Combine layers with precedence rules (last wins)
  5. **Finalize** - Enrich and nest models under providers
  6. **Ensure viable** - Verify catalog has content (warns if empty)

  ## Architecture

  Sources are processed in order with last-wins precedence:
  1. First source (lowest precedence)
  2. Second source
  3. ... (higher precedence)
  4. Last source (highest precedence)

  The engine coordinates data ingestion, normalization, validation, merging,
  and finalization. The CDB writer and JSON exporter use the same validated catalog.

  The CDB indexes all offers. Runtime filters and preferences apply at query time.
  """

  require Logger

  alias LLMDB.{Config, Merge, Source, Validate}
  alias LLMDB.Build.Normalize
  alias LLMDB.Engine.LifecyclePolicy
  alias LLMDB.Enrich.{Flex, RuntimeContract}
  alias LLMDB.Maintenance.Enrich

  # List fields that should be unioned when merging models from multiple sources
  @list_union_keys [:aliases, :tags, :input, :output]

  @doc """
  Runs the complete ETL pipeline to generate a model catalog snapshot.

  Pure function that processes sources into a complete, unfiltered snapshot.
  BUILD-TIME only.

  ## Options

  - `:sources` - List of `{module, opts}` source tuples (optional, defaults to Source.configured())

  Note: `:allow`, `:deny`, `:prefer`, and `:filters` options are ignored.
  Filtering is a load-time concern applied via `LLMDB.load/1` and runtime config.

  ## Returns

  - `{:ok, snapshot_map}` - Success with v2 snapshot structure
  - `{:ok, snapshot_map}` - Empty catalog (warns but succeeds if no sources)
  - `{:error, term}` - Other error

  ## Snapshot Structure (v2)

  ```elixir
  %{
    version: 2,
    generated_at: String.t(),
    providers: %{atom => %{provider_fields... + models: %{String.t() => Model.t()}}}
  }
  ```

  The catalog contains all merged models that pass the source exclusion rules.
  """
  @spec run(keyword()) :: {:ok, map()} | {:error, term()}
  def run(opts \\ []) do
    with {:ok, snapshot, _report} <- build(opts, false), do: {:ok, snapshot}
  end

  @doc false
  @spec build_catalog(keyword()) :: {:ok, map(), map()} | {:error, term()}
  def build_catalog(opts \\ []) do
    policy =
      unless Keyword.has_key?(opts, :sources), do: "priv/llm_db/local/deprecated-families.toml"

    build(
      Keyword.put_new(opts, :lifecycle_policy, policy),
      Keyword.get(opts, :require_complete, true)
    )
  end

  defp build(opts, audit?) do
    sources = opts[:sources] || Source.configured()
    if sources == [], do: Logger.warning("No sources configured - catalog will be empty")

    layers = sources |> prioritize_source_precedence() |> Enum.map(&load_layer(&1, audit?))
    merged = merge_layers(layers)

    with {:ok, report} <- check_inputs(layers, merged, audit?),
         {:ok, policy} <- LifecyclePolicy.read(opts[:lifecycle_policy]),
         {:ok, snapshot} <- finalize(merged, policy),
         :ok <- ensure_viable(snapshot, audit?) do
      {:ok, snapshot, report}
    end
  end

  # Preserve the raw source revision and validate sparse overlays before merging.
  defp load_layer({module, opts}, audit?) do
    case load_source(module, opts, audit?) do
      {:ok, data} ->
        {providers, models} = flatten_nested_data(data)

        %{
          name: module,
          revision: if(audit?, do: source_revision(providers, models)),
          providers: Normalize.normalize_providers(providers),
          models: Normalize.normalize_models(models)
        }
        |> validate_rows(
          "from #{inspect(module)}",
          &Validate.validate_provider_overlay/1,
          &Validate.validate_model_overlay/1
        )

      {:error, reason} ->
        Logger.warning("Source #{inspect(module)} failed to load: #{inspect(reason)}")
        %{name: module, load_error: inspect(reason), providers: [], models: [], rejected: []}
    end
  end

  defp load_source(module, opts, audit?) do
    loader = if audit? and module == LLMDB.Sources.Local, do: :load_strict, else: :load

    with {:ok, data} <- apply(module, loader, [opts]) do
      Source.assert_canonical!(data)
      {:ok, data}
    end
  rescue
    error ->
      if audit?,
        do: {:error, {:invalid_source, Exception.message(error)}},
        else: reraise(error, __STACKTRACE__)
  end

  defp source_revision(providers, models) do
    content = :erlang.term_to_binary({providers, models}, [:deterministic])
    Base.encode16(:crypto.hash(:sha256, content), case: :lower)
  end

  defp validate_rows(rows, context, provider_check, model_check) do
    {providers, provider_errors} = check_batch(rows.providers, provider_check, :provider, context)
    {models, model_errors} = check_batch(rows.models, model_check, :model, context)

    Map.merge(rows, %{
      providers: providers,
      models: models,
      rejected: provider_errors ++ model_errors
    })
  end

  defp check_batch(rows, check, type, context) do
    {valid, rejected} = Validate.partition(rows, check)
    errors = Enum.map(rejected, fn {row, error} -> rejected_row(type, row, error) end)

    if errors != [] do
      Logger.warning(
        "Dropped #{length(errors)} invalid #{type}(s) #{context}: #{inspect(errors)}"
      )
    end

    {valid, Enum.sort(errors)}
  end

  defp merge_layers(layers) do
    # Keep the accumulated offers keyed across layers. Only descriptive lists
    # form unions. Pricing components merge by ID and other lists are replaced.
    resolver = Merge.resolver(union_list_keys: @list_union_keys)

    {providers, models} =
      Enum.reduce(layers, {[], %{}}, fn layer, {providers, models} ->
        overrides = Map.new(layer.models, &{{&1.provider, &1.id}, &1})

        merged =
          Map.merge(models, overrides, fn _, left, right ->
            Merge.deep_merge(left, right, resolver)
          end)

        {Merge.merge_providers(providers, layer.providers), merged}
      end)

    excludes =
      for p <- providers, is_list(p[:exclude_models]), into: %{}, do: {p.id, p.exclude_models}

    filtered_models = Merge.exclude_models(Map.values(models), excludes)

    validate_rows(
      %{providers: providers, models: filtered_models},
      "after merge",
      &Validate.validate_provider/1,
      &Validate.validate_model/1
    )
  end

  defp rejected_row(:provider, row, error) do
    %{provider: printable_id(row[:id]), id: nil, error: inspect(error)}
  end

  defp rejected_row(:model, row, error) do
    %{provider: printable_id(row[:provider]), id: printable_id(row[:id]), error: inspect(error)}
  end

  defp printable_id(value) when is_binary(value) or is_nil(value), do: value
  defp printable_id(value) when is_atom(value), do: Atom.to_string(value)
  defp printable_id(value), do: inspect(value)

  defp check_inputs(_validated, _merged, false), do: {:ok, nil}

  defp check_inputs(validated, merged, true) do
    report = input_report(validated, merged)

    incomplete? =
      Enum.any?(report.sources, fn source ->
        source.load_error != nil or source.offers == 0 or source.rejected_rows != [] or
          source.duplicate_identities != []
      end)

    if incomplete? or merged.models == [] or report.merge_rejections != [] or
         report.orphaned_offers != [] do
      {:error, {:incomplete_catalog, report}}
    else
      {:ok, report}
    end
  end

  defp input_report(validated, merged) do
    provider_ids = MapSet.new(merged.providers, & &1.id)

    orphaned_offers =
      merged.models
      |> Enum.reject(&MapSet.member?(provider_ids, &1.provider))
      |> Enum.map(fn model ->
        %{provider: printable_id(model.provider), id: printable_id(model.id)}
      end)

    sources =
      Enum.map(validated, fn layer ->
        %{
          name: inspect(layer.name),
          revision: layer[:revision],
          load_error: layer[:load_error],
          providers: length(layer.providers),
          offers: length(layer.models),
          rejected_rows: layer.rejected,
          duplicate_identities: duplicate_identities(layer.providers, layer.models)
        }
      end)

    %{
      sources: sources,
      merge_rejections: merged.rejected,
      orphaned_offers: orphaned_offers
    }
  end

  defp duplicate_identities(providers, models) do
    provider_dups =
      providers
      |> Enum.frequencies_by(& &1.id)
      |> Enum.filter(fn {_id, count} -> count > 1 end)
      |> Enum.map(fn {id, _count} -> %{kind: "provider", id: printable_id(id)} end)

    model_dups =
      models
      |> Enum.frequencies_by(&{&1.provider, &1.id})
      |> Enum.filter(fn {_key, count} -> count > 1 end)
      |> Enum.map(fn {{provider, id}, _count} ->
        %{kind: "model", provider: printable_id(provider), id: printable_id(id)}
      end)

    provider_dups ++ model_dups
  end

  # Stage 5: Finalize (Enrich → Nest)
  defp finalize(merged, policy) do
    models =
      merged.models
      |> Enrich.enrich_models()
      |> LifecyclePolicy.apply(policy)

    {providers, models} = RuntimeContract.enrich_for_validation(merged.providers, models)
    models = Flex.enrich_models(providers, models)

    with :ok <- Validate.validate_runtime_contract(providers, models) do
      published = Enum.map(providers, &RuntimeContract.publish_provider/1)

      {:ok,
       %{
         version: 2,
         generated_at: DateTime.utc_now() |> DateTime.to_iso8601(),
         providers: build_nested_providers(published, models)
       }}
    end
  end

  defp ensure_viable(snapshot, audit?) do
    if Enum.any?(snapshot.providers, fn {_id, provider} -> map_size(provider.models) > 0 end) do
      :ok
    else
      Logger.warning("Empty catalog generated - no providers or models found")
      if audit?, do: {:error, :empty_catalog}, else: :ok
    end
  end

  @doc """
  Applies allow/deny filters to models.

  Deny patterns always win over allow patterns.

  ## Parameters

  - `models` - List of model maps
  - `filters` - %{allow: compiled_patterns, deny: compiled_patterns}

  ## Returns

  Filtered list of models
  """
  @spec apply_filters([map()], map()) :: [map()]
  defdelegate apply_filters(models, filters), to: Config

  @doc """
  Builds the nested v2 provider structure for snapshot serialization.

  Groups models by provider and nests them under their provider.
  Models are keyed by model.id for easy lookup.

  ## Parameters

  - `providers` - List of provider maps
  - `models` - List of model maps

  ## Returns

  %{atom => %{provider fields + models: %{string => model}}}
  """
  @spec build_nested_providers([map()], [map()]) :: %{atom() => map()}
  def build_nested_providers(providers, models) do
    models_by_provider = Enum.group_by(models, & &1.provider)

    Map.new(providers, fn provider ->
      rows = Map.get(models_by_provider, provider.id, [])
      {provider.id, Map.put(provider, :models, Map.new(rows, &{&1.id, &1}))}
    end)
  end

  defp flatten_nested_data(data) when is_map(data) do
    Enum.reduce(data, {[], []}, fn {_provider_id, provider_data}, {provs_acc, mods_acc} ->
      models = Map.get(provider_data, :models, Map.get(provider_data, "models", []))
      provider = Map.delete(Map.delete(provider_data, :models), "models")

      {[provider | provs_acc], models ++ mods_acc}
    end)
  end

  # Local TOML overlays are the highest-precedence source regardless of config order.
  defp prioritize_source_precedence(sources) when is_list(sources) do
    {locals, non_locals} =
      Enum.split_with(sources, fn
        {LLMDB.Sources.Local, _opts} -> true
        _other -> false
      end)

    non_locals ++ locals
  end
end
