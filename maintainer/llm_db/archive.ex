defmodule LLMDB.Archive do
  @moduledoc "Reads complete, verified catalog releases for browsing and maintenance."

  alias LLMDB.{Model, ModelJSON, Pricing, Provider, Snapshot}
  alias LLMDB.Generated.{ProviderRegistry, ValidModalities}

  @doc "Decodes a release and prepares each offer, including its effective pricing."
  @spec decode(binary()) ::
          {:ok,
           %{
             providers: [map()],
             models: [map()],
             generated_at: String.t() | nil,
             snapshot_id: String.t() | nil
           }}
          | {:error, term()}
  def decode(content) do
    with {:ok, snapshot} <- Snapshot.decode(content),
         {:ok, {providers, models, generated_at, revision}} <- snapshot_items(snapshot) do
      {:ok,
       %{
         providers: providers,
         models: apply_catalog_pricing(providers, models),
         generated_at: generated_at,
         snapshot_id: revision
       }}
    end
  end

  @doc false
  @spec apply_catalog_pricing([map()], [map()]) :: [map()]
  def apply_catalog_pricing(providers, models) do
    defaults = Map.new(providers, &{&1.id, Map.get(&1, :pricing_defaults)})
    Enum.map(models, &Pricing.apply_offer_pricing(&1, Map.get(defaults, &1.provider)))
  end

  @doc false
  @spec snapshot_items(map()) ::
          {:ok, {[map()], [map()], String.t() | nil, String.t() | nil}} | {:error, term()}
  def snapshot_items(snapshot) when is_map(snapshot) do
    providers = get_value(snapshot, :providers)
    models = get_value(snapshot, :models)
    generated_at = get_value(snapshot, :generated_at)
    snapshot_id = snapshot_snapshot_id(snapshot)

    case {get_value(snapshot, :version), providers, models} do
      {2, nested, _} when is_map(nested) ->
        {providers, models} = flatten_nested_providers(nested)
        deserialize_snapshot_items(providers, models, generated_at, snapshot_id)

      {_, providers, models} when is_list(providers) and is_list(models) ->
        deserialize_snapshot_items(providers, models, generated_at, snapshot_id)

      _ ->
        {:error, :invalid_snapshot_format}
    end
  end

  def snapshot_items(_snapshot), do: {:error, :invalid_snapshot_format}

  defp deserialize_snapshot_items(providers, models, generated_at, snapshot_id) do
    with {:ok, providers} <- deserialize_json_atoms(providers, :provider),
         {:ok, models} <- deserialize_json_atoms(models, :model) do
      {:ok, {providers, models, generated_at, snapshot_id}}
    end
  end

  defp flatten_nested_providers(nested_providers) when is_map(nested_providers) do
    {providers, all_models} =
      Enum.reduce(nested_providers, {[], []}, fn {_provider_id, provider_data},
                                                 {acc_providers, acc_models} ->
        # Extract provider without models key
        provider = map_delete(provider_data, :models)

        # Get provider ID as string for models
        provider_id_str =
          case get_value(provider_data, :id) do
            a when is_atom(a) -> Atom.to_string(a)
            s when is_binary(s) -> s
          end

        # Extract models and ensure they have provider field
        models =
          case get_value(provider_data, :models) do
            models when is_map(models) ->
              Enum.map(models, fn {_model_id, model_data} ->
                map_put_new(model_data, :provider, provider_id_str)
              end)

            _ ->
              []
          end

        {[provider | acc_providers], models ++ acc_models}
      end)

    {Enum.reverse(providers), Enum.reverse(all_models)}
  end

  defp deserialize_json_atoms(items, :provider) do
    deserialize_items(items, &normalize_provider_item/1, &Provider.new/1, :provider)
  end

  defp deserialize_json_atoms(items, :model) do
    deserialize_items(items, &normalize_model_item/1, &Model.new/1, :model)
  end

  defp deserialize_items(items, normalize, validate, type) do
    Enum.reduce_while(items, {:ok, []}, fn item, {:ok, acc} ->
      with {:ok, normalized} <- normalize.(item),
           {:ok, value} <- validate.(normalized) do
        {:cont, {:ok, [value | acc]}}
      else
        {:error, reason} -> {:halt, {:error, {:invalid_snapshot_item, type, reason}}}
      end
    end)
    |> case do
      {:ok, values} -> {:ok, Enum.reverse(values)}
      error -> error
    end
  end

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

  defp snapshot_snapshot_id(snapshot) when is_map(snapshot) do
    snapshot["snapshot_id"] || snapshot[:snapshot_id]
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
           |> ModelJSON.atomize_known_keys()
           |> Map.put(:id, normalized_id)}
        end

      _other ->
        {:error, :invalid_provider}
    end
  end

  defp normalize_model_item(%Model{} = model), do: {:ok, Map.from_struct(model)}

  defp normalize_model_item(model) when is_map(model) do
    with {:ok, normalized_provider} <- provider_atom(get_value(model, :provider)),
         {:ok, normalized_model} <- normalize_model_modalities(model) do
      {:ok,
       normalized_model
       |> ModelJSON.atomize_known_keys()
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

  defp map_put_new(%_{} = struct, key, value), do: Map.put_new(struct, key, value)

  defp map_put_new(map, key, value) when is_map(map) do
    cond do
      Map.has_key?(map, key) -> map
      Map.has_key?(map, Atom.to_string(key)) -> map
      true -> Map.put(map, key, value)
    end
  end

  defp map_delete(%_{} = struct, key), do: Map.delete(struct, key)

  defp map_delete(map, key) when is_map(map) do
    map
    |> Map.delete(key)
    |> Map.delete(Atom.to_string(key))
  end
end
