defmodule LLMDB.ModelResolver do
  @moduledoc false

  @prefix_rules %{amazon_bedrock: ~w(us. eu. ap. apac. ca. au. jp. us-gov. global.)}

  @provider_aliases %{google_vertex_anthropic: :google_vertex}

  @doc false
  def provider_alias_of(provider, default), do: Map.get(@provider_aliases, provider, default)

  @type resolution :: {atom(), String.t(), map()}
  @type mode :: :canonical | :alias
  @type lookup :: (String.t(), mode() -> resolution() | nil)
  @type prefix_rules :: %{atom() => [String.t()]}

  @spec prefix_rules([map()]) :: prefix_rules()
  def prefix_rules(providers) do
    Enum.reduce(providers, @prefix_rules, fn provider, rules ->
      extra = field(provider, :extra) || %{}

      case field(extra, :model_id_prefixes) do
        prefixes when is_list(prefixes) ->
          normalized =
            prefixes
            |> Enum.filter(&(is_binary(&1) and &1 != ""))
            |> Enum.uniq()
            |> Enum.sort_by(&{-byte_size(&1), &1})

          Map.put(rules, field(provider, :id), normalized)

        _other ->
          rules
      end
    end)
  end

  @spec resolve_model(String.t(), [String.t()], lookup()) ::
          {:ok, resolution()} | {:error, :not_found}
  def resolve_model(model_id, prefixes, lookup) do
    case find_model(model_id, prefixes, lookup) do
      nil -> {:error, :not_found}
      match -> {:ok, match}
    end
  end

  @spec resolve_bare(
          String.t(),
          [resolution()],
          prefix_rules(),
          (atom(), String.t(), mode() -> resolution() | nil)
        ) :: {:ok, resolution()} | {:error, :not_found | :ambiguous}
  def resolve_bare(model_id, direct, rules, lookup) do
    prefixed =
      Enum.flat_map(rules, fn {provider_id, prefixes} ->
        case strip_prefix(model_id, prefixes) do
          {_base_id, nil} ->
            []

          {_base_id, _prefix} ->
            provider_lookup = fn lookup_id, mode -> lookup.(provider_id, lookup_id, mode) end
            [{provider_id, find_model(model_id, prefixes, provider_lookup)}]
        end
      end)

    replaced_providers =
      prefixed
      |> Enum.flat_map(fn
        {provider_id, nil} -> [provider_id]
        {provider_id, {actual_provider, _, _}} -> [provider_id, actual_provider]
      end)
      |> MapSet.new()

    direct =
      Enum.reject(direct, fn {provider, _, _} ->
        MapSet.member?(replaced_providers, provider)
      end)

    resolved =
      Enum.flat_map(prefixed, fn
        {_provider_id, nil} -> []
        {_provider_id, resolution} -> [resolution]
      end)

    matches =
      (direct ++ resolved)
      |> Enum.uniq_by(fn {provider, canonical_id, _model} -> {provider, canonical_id} end)

    case matches do
      [] -> {:error, :not_found}
      [match] -> {:ok, match}
      [_ | _] -> {:error, :ambiguous}
    end
  end

  defp find_model(model_id, prefixes, lookup) do
    case strip_prefix(model_id, prefixes) do
      {_base_id, nil} ->
        lookup.(model_id, :alias)

      {base_id, prefix} ->
        match =
          lookup.(model_id, :canonical) || lookup.(model_id, :alias) ||
            lookup.(base_id, :alias)

        resolve_prefixed(match, prefix, prefixes, lookup)
    end
  end

  defp resolve_prefixed(nil, _prefix, _prefixes, _lookup), do: nil

  defp resolve_prefixed({provider, canonical_id, model} = match, prefix, prefixes, lookup) do
    case strip_prefix(canonical_id, prefixes) do
      {_base_id, nil} ->
        returned_id = prefix <> canonical_id
        lookup.(returned_id, :canonical) || {provider, returned_id, model}

      {_base_id, _prefix} ->
        match
    end
  end

  @spec strip_prefix(String.t(), [String.t()]) :: {String.t(), String.t() | nil}
  def strip_prefix(model_id, prefixes) when is_binary(model_id) do
    Enum.find_value(prefixes, {model_id, nil}, fn prefix ->
      if String.starts_with?(model_id, prefix) do
        {String.replace_prefix(model_id, prefix, ""), prefix}
      end
    end)
  end

  def route_model(model, id, prefixes) do
    case strip_prefix(id, prefixes) do
      {_base, nil} ->
        model

      {_base, prefix} ->
        {api_id, _rest} = strip_prefix(model.provider_model_id || id, prefixes)
        %{model | provider_model_id: prefix <> api_id}
    end
  end

  @doc false
  def index_models(models) do
    Map.new(models, &{{field(&1, :provider), field(&1, :id)}, &1})
  end

  @doc false
  def index_aliases(models) do
    models
    |> Enum.flat_map(fn model ->
      provider = field(model, :provider)
      canonical_id = field(model, :id)

      Enum.map(field(model, :aliases) || [], fn alias_name ->
        {{provider, alias_name}, canonical_id}
      end)
    end)
    |> Map.new()
  end

  @doc false
  def index_provider_lookup_ids(providers) do
    provider_ids_by_name =
      Map.new(providers, fn provider ->
        provider_id = field(provider, :id)
        {to_string(provider_id), provider_id}
      end)

    Enum.reduce(providers, %{}, fn provider, acc ->
      provider_id = field(provider, :id)
      alias_of = normalize_provider_id(field(provider, :alias_of), provider_ids_by_name)
      acc = Map.put_new(acc, provider_id, [provider_id])

      if is_atom(alias_of) do
        Map.update(acc, alias_of, [alias_of, provider_id], fn ids ->
          Enum.uniq(ids ++ [provider_id])
        end)
      else
        acc
      end
    end)
  end

  defp normalize_provider_id(provider_id, _provider_ids_by_name) when is_atom(provider_id),
    do: provider_id

  defp normalize_provider_id(provider_id, provider_ids_by_name) when is_binary(provider_id),
    do: Map.get(provider_ids_by_name, provider_id)

  defp normalize_provider_id(_provider_id, _provider_ids_by_name), do: nil

  defp field(map, key), do: Map.get(map, key) || Map.get(map, Atom.to_string(key))
end
