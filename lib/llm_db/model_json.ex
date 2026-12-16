defmodule LLMDB.ModelJSON do
  @moduledoc false

  alias LLMDB.Generated.{ProviderRegistry, ValidModalities}

  @known_snapshot_keys [
    :alias_of,
    :aliases,
    :applies_to,
    :applies_when,
    :audio,
    :auth,
    :base_url,
    :batch,
    :cache_read,
    :cache_write,
    :caching,
    :capabilities,
    :catalog_only,
    :charge_scope,
    :chat,
    :citations,
    :code_execution,
    :components,
    :config_schema,
    :context,
    :context_management,
    :cost,
    :currency,
    :default,
    :default_dimensions,
    :default_headers,
    :default_query,
    :default_type,
    :deprecated,
    :deprecated_at,
    :derives_from,
    :disable_supported,
    :doc,
    :doc_url,
    :effort,
    :embed,
    :embeddings,
    :enabled,
    :encrypted_supported,
    :env,
    :evaluate,
    :exclude_models,
    :excluded_cost_components,
    :excludes_when,
    :execution,
    :extra,
    :family,
    :features,
    :forced_choice,
    :header_name,
    :headers,
    :id,
    :image,
    :input,
    :input_audio,
    :input_video,
    :json,
    :knowledge,
    :kind,
    :last_updated,
    :lifecycle,
    :limits,
    :max,
    :max_dimensions,
    :merge,
    :meter,
    :min,
    :min_dimensions,
    :modalities,
    :mode,
    :model,
    :multiplier,
    :name,
    :native,
    :notes,
    :object,
    :output,
    :output_audio,
    :output_video,
    :parallel,
    :path,
    :per,
    :pricing,
    :pricing_defaults,
    :provider,
    :provider_model_id,
    :query_name,
    :rate,
    :rate_group,
    :rate_group_policy,
    :raw_output_supported,
    :realtime,
    :reasoning,
    :release_date,
    :replacement,
    :request,
    :required,
    :rerank,
    :retired,
    :retires_at,
    :role,
    :runtime,
    :schema,
    :size_class,
    :source,
    :speech,
    :status,
    :storage,
    :streaming,
    :strict,
    :summary_supported,
    :supported,
    :tags,
    :text,
    :thinking,
    :token_budget,
    :tool,
    :tool_calls,
    :tools,
    :training,
    :transcription,
    :transport,
    :type,
    :types,
    :unit,
    :value,
    :values,
    :video,
    :wire_protocol
  ]

  @known_snapshot_keys_by_name Map.new(@known_snapshot_keys, &{Atom.to_string(&1), &1})
  @known_snapshot_key_set MapSet.new(@known_snapshot_keys)
  @opaque_snapshot_keys MapSet.new([
                          :applies_when,
                          :default,
                          :default_headers,
                          :default_query,
                          :excludes_when,
                          :extra
                        ])

  @doc "Normalize a decoded model's provider, modalities and recognized keys."
  @spec normalize_json_model(map()) :: map()
  def normalize_json_model(%{"provider" => provider} = model) when is_binary(provider) do
    normalized_provider =
      case ProviderRegistry.fetch_snapshot(provider) do
        {:ok, atom} -> atom
        :error -> provider
      end

    normalize_model(model, normalized_provider)
  end

  @doc "Normalize model keys and modalities using an already resolved provider ID."
  @spec normalize_model(map(), atom() | String.t()) :: map()
  def normalize_model(model, provider) do
    model
    |> normalize_json_modalities()
    |> atomize_known_keys()
    |> Map.put(:provider, provider)
  end

  defp normalize_json_modalities(model) do
    case get_value(model, :modalities) do
      modalities when is_map(modalities) ->
        normalized =
          modalities
          |> maybe_normalize_json_modality(:input)
          |> maybe_normalize_json_modality(:output)

        put_value(model, :modalities, normalized)

      _other ->
        model
    end
  end

  defp maybe_normalize_json_modality(modalities, key) do
    case get_value(modalities, key) do
      list when is_list(list) ->
        put_value(modalities, key, Enum.map(list, &normalize_modality/1))

      _other ->
        modalities
    end
  end

  defp normalize_modality(item) do
    case ValidModalities.fetch(item) do
      {:ok, atom} -> atom
      :error -> item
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

  @doc "Convert only recognized JSON field names to atoms and preserve unknown keys."
  @spec atomize_known_keys(term()) :: term()
  def atomize_known_keys(%_{} = struct), do: struct

  def atomize_known_keys(map) when is_map(map) do
    Map.new(map, fn {key, value} ->
      normalized_key = normalize_known_key(key)

      normalized_value =
        cond do
          MapSet.member?(@opaque_snapshot_keys, normalized_key) -> value
          MapSet.member?(@known_snapshot_key_set, normalized_key) -> atomize_known_keys(value)
          true -> value
        end

      {normalized_key, normalized_value}
    end)
  end

  def atomize_known_keys(list) when is_list(list), do: Enum.map(list, &atomize_known_keys/1)
  def atomize_known_keys(value), do: value

  defp normalize_known_key(key) when is_atom(key), do: key

  defp normalize_known_key(key) when is_binary(key) do
    Map.get(@known_snapshot_keys_by_name, key, key)
  end
end
