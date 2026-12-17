defmodule LLMDB.Loader do
  @moduledoc """
  Handles loading and merging of packaged snapshots with runtime customization.

  Phase 2 of LLMDB: Load the packaged snapshot, apply custom overlays,
  compile filters, and build indexes for runtime queries.

  This module encapsulates all snapshot loading logic, keeping the main
  LLMDB module focused on the query API.
  """

  alias LLMDB.{
    Catalog,
    Digest,
    Config,
    Merge,
    Model,
    Provider,
    Runtime,
    Snapshot
  }

  alias LLMDB.Generated.{ProviderRegistry, ValidModalities}
  alias LLMDB.Schema.Overlay
  alias LLMDB.Snapshot.ReleaseStore

  require Logger

  @shared_model_fields ~w(limits cost pricing modalities capabilities lifecycle execution extra tags)a

  @doc """
  Loads the packaged snapshot and applies runtime configuration.

  This is the main entry point for Phase 2 (runtime) loading. It:
  1. Loads the packaged snapshot
  2. Normalizes providers/models from v1 or v2 format
  3. Merges custom providers/models overlay
  4. Compiles and applies filters
  5. Builds indexes for O(1) queries
  6. Returns snapshot ready for Store

  ## Parameters

  - `opts` - Keyword list passed to Runtime.compile/1

  ## Returns

  - `{:ok, snapshot}` - Successfully loaded and prepared snapshot
  - `{:error, :no_snapshot}` - No packaged snapshot available
  - `{:error, term}` - Other errors

  ## Examples

      {:ok, snapshot} = Loader.load()

      {:ok, snapshot} = Loader.load(
        allow: [:openai],
        custom: %{
          local: [
            models: %{"llama-3" => %{capabilities: %{chat: true}}}
          ]
        }
      )
  """
  @spec load(keyword()) :: {:ok, map()} | {:error, term()}
  def load(opts \\ []) do
    with {:ok, document} <- load_snapshot_document(snapshot_source(opts)) do
      load_document(document, opts)
    end
  end

  @doc false
  @spec load_document(map(), keyword()) :: {:ok, map()} | {:error, term()}
  def load_document(document, opts) do
    with {:ok, items} <- snapshot_items(document) do
      load_items(items, opts)
    end
  end

  defp load_items({providers, models, generated_at, source_snapshot_id}, opts) do
    runtime = Runtime.compile(opts ++ [provider_ids: Enum.map(providers, & &1.id)])

    with {providers2, priced_models} <- merge_and_price(providers, models, runtime.custom),
         :ok <- warn_unknown_providers(runtime.unknown, providers2),
         shared_models <-
           share_model_fields(priced_models, String.to_integer(System.otp_release())),
         filtered_models <- Config.apply_filters(shared_models, runtime.filters),
         :ok <- validate_not_empty(filtered_models, runtime),
         snapshot <-
           build_snapshot(
             providers2,
             filtered_models,
             shared_models,
             runtime,
             generated_at,
             source_snapshot_id
           ) do
      {:ok, snapshot}
    end
  end

  @doc """
  Computes a digest for a snapshot configuration.

  Used to detect if a reload would result in the same snapshot,
  enabling idempotent load operations.

  ## Parameters

  - `providers` - List of provider maps
  - `base_models` - List of all models before filtering
  - `runtime` - Runtime configuration map

  ## Returns

  Lowercase SHA-256 semantic fingerprint.
  """
  @spec compute_digest(list(), list(), map()) :: String.t()
  def compute_digest(providers, base_models, runtime) do
    compute_digest(providers, base_models, runtime, %{
      source_generated_at: nil,
      source_snapshot_id: nil
    })
  end

  @doc false
  @spec compute_digest(list(), list(), map(), map()) :: String.t()
  def compute_digest(providers, base_models, runtime, source_metadata) do
    semantic_catalog = %{
      version: 2,
      providers: Enum.sort_by(providers, & &1.id),
      models: Enum.sort_by(base_models, &{&1.provider, &1.id}),
      filters: runtime.filters,
      prefer: runtime.prefer,
      source: source_metadata
    }

    Digest.sha256(semantic_catalog, &__digest_node__/1)
  end

  # The canonical form `compute_digest/4` hashes (`LLMDB.Digest`). Maps become
  # sorted entries so digest stability does not depend on the OTP 24.1+
  # `:deterministic` option or on a map's internal representation; tagged
  # composite values preserve distinctions between maps, lists and tuples while
  # removing VM-specific representation details. A wide map, list or tuple is
  # walked node by node, its map keys canonicalized eagerly (keys are small);
  # anything else is canonicalized whole.
  @doc false
  @spec __digest_node__(term(), non_neg_integer()) ::
          {:leaf, term()}
          | {:map, :llm_db_digest_map, [{term(), term()}]}
          | {:items, :llm_db_digest_list | :llm_db_digest_tuple, list()}
  def __digest_node__(term, fanout \\ Digest.fanout()) do
    cond do
      is_struct(term, Regex) ->
        {:leaf, canonical_digest_term(term)}

      is_map(term) and Digest.large?(term, fanout) ->
        {:map, :llm_db_digest_map, digest_entries(term)}

      is_list(term) and Digest.large?(term, fanout) ->
        {:items, :llm_db_digest_list, term}

      is_tuple(term) and Digest.large?(term, fanout) ->
        {:items, :llm_db_digest_tuple, Tuple.to_list(term)}

      true ->
        {:leaf, canonical_digest_term(term)}
    end
  end

  defp digest_entries(map) do
    map
    |> Map.to_list()
    |> Enum.map(fn {key, value} -> {canonical_digest_term(key), value} end)
    |> Enum.sort_by(fn {key, _value} -> :erlang.term_to_binary(key) end)
  end

  defp canonical_digest_term(%Regex{source: source, opts: opts}) do
    {:llm_db_digest_regex, source, canonical_digest_term(opts)}
  end

  defp canonical_digest_term(term) when is_map(term) do
    entries =
      term
      |> Map.to_list()
      |> Enum.map(fn {key, value} ->
        {canonical_digest_term(key), canonical_digest_term(value)}
      end)
      |> Enum.sort_by(fn {key, _value} -> :erlang.term_to_binary(key) end)

    {:llm_db_digest_map, entries}
  end

  defp canonical_digest_term(term) when is_list(term) do
    {:llm_db_digest_list, Enum.map(term, &canonical_digest_term/1)}
  end

  defp canonical_digest_term(term) when is_tuple(term) do
    {:llm_db_digest_tuple, term |> Tuple.to_list() |> Enum.map(&canonical_digest_term/1)}
  end

  defp canonical_digest_term(term), do: term

  @doc "Decode a snapshot into providers, models, generation time and source revision."
  @spec snapshot_items(map()) ::
          {:ok, {[Provider.t()], [Model.t()], String.t() | nil, String.t() | nil}}
          | {:error, term()}
  defdelegate snapshot_items(document), to: LLMDB.Archive

  defp deserialize_modality_list(list) when is_list(list) do
    Enum.reduce_while(list, {:ok, []}, fn
      modality, {:ok, acc} when is_binary(modality) or is_atom(modality) ->
        case ValidModalities.fetch(modality) do
          {:ok, atom} -> {:cont, {:ok, [atom | acc]}}
          :error -> {:halt, {:error, {:unknown_modality, modality}}}
        end

      modality, _acc ->
        {:halt, {:error, {:invalid_modality, modality}}}
    end)
    |> case do
      {:ok, modalities} -> {:ok, Enum.reverse(modalities)}
      error -> error
    end
  end

  defp merge_and_price(providers, models, custom) do
    {providers, models} = merge_custom({providers, models}, custom)
    {providers, LLMDB.Archive.apply_catalog_pricing(providers, models)}
  end

  defp merge_custom({providers, models}, %{providers: [], models: []}) do
    # No custom overlay
    {providers, models}
  end

  defp merge_custom({providers, models}, custom) do
    custom_providers = validate_custom_overlays!(custom.providers, :provider)
    custom_models = validate_custom_overlays!(custom.models, :model)

    merged_providers =
      providers
      |> Merge.merge_providers(custom_providers)
      |> revalidate_merged!(&Overlay.validate_provider/1, "custom provider")

    merged_models =
      models
      |> Merge.merge_models(custom_models, %{})
      |> revalidate_merged!(&Overlay.validate_model/1, "custom model")

    {merged_providers, merged_models}
  end

  defp validate_custom_overlays!(items, :provider) when is_list(items) do
    Enum.map(items, fn provider ->
      with {:ok, normalized} <- normalize_provider_item(provider) do
        validate_custom_overlay!(
          normalized,
          &Overlay.validate_provider_overlay/1,
          "custom provider"
        )
      else
        {:error, reason} -> raise ArgumentError, "Invalid custom provider: #{inspect(reason)}"
      end
    end)
  end

  defp validate_custom_overlays!(items, :model) when is_list(items) do
    Enum.map(items, fn model ->
      with {:ok, normalized} <- normalize_model_item(model) do
        validate_custom_overlay!(normalized, &Overlay.validate_model_overlay/1, "custom model")
      else
        {:error, reason} -> raise ArgumentError, "Invalid custom model: #{inspect(reason)}"
      end
    end)
  end

  defp validate_custom_overlay!(item, validator, label) do
    case validator.(item) do
      {:ok, overlay} ->
        overlay

      {:error, reason} ->
        raise ArgumentError, "Invalid #{label}: #{inspect(reason)}"
    end
  end

  defp revalidate_merged!(items, validator, label) when is_list(items) do
    Enum.map(items, fn item ->
      case validator.(item) do
        {:ok, validated} ->
          validated

        {:error, reason} ->
          raise ArgumentError, "Invalid #{label} after merge: #{inspect(reason)}"
      end
    end)
  end

  defp warn_unknown_providers([], _providers), do: :ok

  defp warn_unknown_providers(unknown_providers, providers) do
    provider_ids_set = MapSet.new(providers, & &1.id)

    Logger.warning(
      "llm_db: unknown provider(s) in filter: #{inspect(unknown_providers)}. " <>
        "Known providers: #{inspect(MapSet.to_list(provider_ids_set))}. " <>
        "Check spelling or remove unknown providers from configuration."
    )

    :ok
  end

  defp validate_not_empty(filtered_models, runtime) do
    if runtime.filters.allow != :all and filtered_models == [] do
      {:error,
       "llm_db: filters eliminated all models. Check :llm_db filter configuration. " <>
         "allow: #{summarize_filter(runtime.raw_allow)}, deny: #{summarize_filter(runtime.raw_deny)}. " <>
         "Use allow: :all to widen filters or remove deny patterns."}
    else
      :ok
    end
  end

  # Older Erlang releases treat positive and negative zero as the same map key.
  defp share_model_fields(models, otp_release) when otp_release < 27, do: models

  # Reuse equal immutable values in the catalog copied to persistent_term.
  defp share_model_fields(models, _otp_release) do
    {models, _values} =
      Enum.map_reduce(models, %{}, fn model, values ->
        Enum.reduce(@shared_model_fields, {model, values}, fn field, {model, values} ->
          value = Map.fetch!(model, field)

          case Map.fetch(values, value) do
            {:ok, shared} -> {Map.put(model, field, shared), values}
            :error -> {model, Map.put(values, value, value)}
          end
        end)
      end)

    models
  end

  defp build_snapshot(
         providers,
         filtered_models,
         base_models,
         runtime,
         generated_at,
         source_snapshot_id
       ) do
    source_metadata = %{source_generated_at: generated_at, source_snapshot_id: source_snapshot_id}

    Catalog.build(providers, filtered_models, base_models,
      filters: runtime.filters,
      prefer: runtime.prefer,
      source_generated_at: generated_at,
      source_snapshot_id: source_snapshot_id,
      loaded_at: DateTime.utc_now() |> DateTime.to_iso8601(),
      digest: compute_digest(providers, base_models, runtime, source_metadata)
    )
  end

  defp summarize_filter(:all), do: ":all"

  defp summarize_filter(filter) when is_map(filter) and map_size(filter) == 0 do
    "%{}"
  end

  defp summarize_filter(filter) when is_map(filter) do
    keys = Map.keys(filter) |> Enum.take(5)

    if map_size(filter) > 5 do
      "#{inspect(keys)} ... (#{map_size(filter)} providers total)"
    else
      inspect(filter)
    end
  end

  @doc false
  @spec snapshot_source(keyword()) ::
          :packaged | Path.t() | {:file, Path.t()} | {:github_releases, keyword() | map()}
  def snapshot_source(opts) do
    case Keyword.get(opts, :snapshot_source, Config.get().snapshot_source) do
      :packaged -> Application.get_env(:llm_db, :snapshot_path) || :packaged
      source -> source
    end
  end

  defp load_snapshot_document(:packaged),
    do: load_snapshot_document({:file, Snapshot.packaged_path()})

  defp load_snapshot_document({:file, path}) when is_binary(path) do
    Snapshot.read(path, integrity_policy: integrity_policy())
  end

  defp load_snapshot_document({:github_releases, store_opts}) do
    {ref, overrides} = release_ref_and_overrides(store_opts)

    case ReleaseStore.fetch_snapshot(ref, overrides) do
      {:ok, %{snapshot: snapshot}} -> {:ok, snapshot}
      {:error, reason} -> {:error, reason}
    end
  end

  defp load_snapshot_document(other) when is_binary(other),
    do: load_snapshot_document({:file, other})

  defp load_snapshot_document(_), do: {:error, :invalid_snapshot_source}

  defp integrity_policy do
    Application.get_env(:llm_db, :integrity_policy, :strict)
  end

  defp release_ref_and_overrides(store_opts) do
    normalized =
      cond do
        is_map(store_opts) -> store_opts
        Keyword.keyword?(store_opts) -> Enum.into(store_opts, %{})
        true -> %{}
      end

    ref =
      Map.get(normalized, :ref) ||
        Map.get(normalized, "ref") ||
        :latest

    overrides =
      normalized
      |> Map.delete(:ref)
      |> Map.delete("ref")

    {ref, overrides}
  end

  defp provider_atom(provider) when is_atom(provider), do: {:ok, provider}

  defp provider_atom(provider) when is_binary(provider) do
    case ProviderRegistry.fetch_snapshot(provider) do
      {:ok, atom} ->
        {:ok, atom}

      :error ->
        try do
          {:ok, String.to_existing_atom(provider)}
        rescue
          ArgumentError -> {:error, {:unknown_provider_id, provider}}
        end
    end
  end

  defp provider_atom(provider), do: {:error, {:invalid_provider_id, provider}}

  defp normalize_provider_item(provider) do
    case provider do
      %Provider{} ->
        {:ok, provider}

      provider when is_map(provider) ->
        with {:ok, normalized_id} <- provider_atom(get_value(provider, :id)) do
          {:ok,
           provider
           |> LLMDB.ModelJSON.atomize_known_keys()
           |> Map.put(:id, normalized_id)}
        end

      _other ->
        {:error, :invalid_provider}
    end
  end

  defp normalize_model_item(%Model{} = model), do: {:ok, model}

  defp normalize_model_item(model) when is_map(model) do
    with {:ok, normalized_provider} <- provider_atom(get_value(model, :provider)),
         {:ok, normalized_model} <- normalize_model_modalities(model) do
      {:ok,
       normalized_model
       |> LLMDB.ModelJSON.atomize_known_keys()
       |> Map.put(:provider, normalized_provider)}
    end
  end

  defp normalize_model_item(_model), do: {:error, :invalid_model}

  defp normalize_model_modalities(model) do
    case get_value(model, :modalities) do
      modalities when is_map(modalities) ->
        with {:ok, normalized} <- maybe_normalize_modality(modalities, :input),
             {:ok, normalized} <- maybe_normalize_modality(normalized, :output) do
          {:ok, put_value(model, :modalities, normalized)}
        end

      _other ->
        {:ok, model}
    end
  end

  defp maybe_normalize_modality(modalities, key) do
    case get_value(modalities, key) do
      list when is_list(list) ->
        with {:ok, normalized} <- deserialize_modality_list(list) do
          {:ok, put_value(modalities, key, normalized)}
        end

      _other ->
        {:ok, modalities}
    end
  end

  defp get_value(map, key) when is_map(map) do
    Map.get(map, key, Map.get(map, Atom.to_string(key)))
  end

  defp put_value(%_{} = struct, key, value), do: Map.put(struct, key, value)

  defp put_value(map, key, value) when is_map(map) do
    cond do
      Map.has_key?(map, key) -> Map.put(map, key, value)
      Map.has_key?(map, Atom.to_string(key)) -> Map.put(map, Atom.to_string(key), value)
      true -> Map.put(map, key, value)
    end
  end
end
