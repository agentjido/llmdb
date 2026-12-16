defmodule LLMDB.Pricing do
  @moduledoc """
  Converts legacy cost fields and selects price components for a request.

  ## Pricing Structure

  The `pricing` field on models contains:

      %{
        currency: "USD",
        merge: "merge_by_id",  # or "replace"
        components: [
          %{id: "token.input", kind: "token", unit: "token", per: 1_000_000, rate: 3.0},
          %{id: "tool.web_search", kind: "tool", tool: "web_search", unit: "call", per: 1000, rate: 10.0}
        ]
      }

  See the [Pricing and Billing guide](pricing-and-billing.md) for full documentation.
  """

  @type meter ::
          String.t() | {:tool, String.t() | nil, String.t() | nil} | {:image, String.t() | nil}
  @type effective_rate :: %{
          rate: number(),
          per: number(),
          unit: String.t() | nil,
          charge_scope: String.t(),
          component_id: String.t(),
          modifier_ids: [String.t()]
        }
  @type resolution_error ::
          {:missing_context, [String.t()]}
          | {:missing_rate, meter()}
          | {:overlapping_rates, meter()}
          | {:unsupported_rule, String.t() | nil}

  @doc false
  @spec apply_offer_pricing(map(), map() | nil) :: map()
  def apply_offer_pricing(model, defaults) do
    model
    |> apply_cost_components_to_model()
    |> apply_defaults_to_model(defaults)
  end

  @doc """
  Selects pricing components that apply for a request context.

  This helper does not calculate final cost. It separates components with fully
  satisfied conditions from components that cannot be resolved because the
  supplied context is incomplete. Missing or `nil` context values are unknown;
  a known non-matching application condition or matching exclusion rules a
  component out even if another condition is unknown.

  Conditions are conjunctive and accept atom or string keys, nested maps, and
  numeric `gt`/`gte`/`lt`/`lte` comparisons. Selected components are returned
  unchanged: callers must resolve derived rates and apply matching modifiers
  once. This helper neither resolves overlapping rate components nor validates
  provider request eligibility. See the pricing guide for current-model examples.

  ## Examples

      iex> model = %{pricing: %{components: [
      ...>   %{id: "token.input", rate: 5.0},
      ...>   %{id: "token.input.long_context", rate: 10.0, applies_when: %{input_tokens: %{gt: 272_000}}}
      ...> ]}}
      iex> LLMDB.Pricing.components_for(model, input_tokens: 900_000).components |> Enum.map(& &1.id)
      ["token.input", "token.input.long_context"]
  """
  @spec components_for(map(), map() | keyword()) :: %{components: [map()], unresolved: [map()]}
  def components_for(model, context \\ %{}) when is_map(model) do
    {active, unresolved} = classify(components_list(field(model, :pricing)), context_map(context))
    %{components: active, unresolved: unresolved}
  end

  @doc """
  Resolves the effective rate for each requested meter given confirmed pricing facts.

  Pass `:meters` as a list of keys from `meter_key/1` and `:context` as a map
  or keyword list. A derived rate may use a base rate outside that list.
  The result contains the currency, rate, unit, denominator, charge scope,
  and the IDs of the selected component and its modifiers.

  Missing context, missing rates, overlapping rates, and unsupported rules
  return errors. Rules that cannot affect the requested meters are ignored.
  The caller supplies billable quantities and calculates the total.
  """
  @spec resolve(map(), keyword()) ::
          {:ok, %{currency: String.t(), rates: %{optional(meter()) => effective_rate()}}}
          | {:error, resolution_error()}
  def resolve(model, opts) when is_map(model) and is_list(opts) do
    context = context_map(Keyword.get(opts, :context, %{}))
    pricing = field(model, :pricing)

    pricing =
      if components_list(pricing) == [] do
        model |> apply_offer_pricing(nil) |> field(:pricing)
      else
        pricing
      end

    components = components_list(pricing)
    {modifiers, rates} = Enum.split_with(components, &modifier?/1)
    rates_by_id = Enum.group_by(rates, &name(field(&1, :id)))
    rates_by_meter = Enum.group_by(rates, &meter_key/1)

    opts
    |> Keyword.fetch!(:meters)
    |> Enum.uniq()
    |> Enum.reduce_while({:ok, %{}}, fn meter, {:ok, resolved} ->
      with {:ok, component} <- select_rate(Map.get(rates_by_meter, meter, []), context, meter),
           {:ok, rate} <- base_rate(component, rates_by_id, context, []),
           {:ok, effective} <- apply_modifiers(rate, modifiers, context) do
        {:cont, {:ok, Map.put(resolved, meter, effective)}}
      else
        {:error, _reason} = error -> {:halt, error}
      end
    end)
    |> case do
      {:ok, rates} -> {:ok, %{currency: field(pricing, :currency) || "USD", rates: rates}}
      error -> error
    end
  end

  @doc """
  Returns the key used to request a rate for a raw pricing component.

  Named meters use strings. Legacy tool and image rates without a named meter
  use `{:tool, name, unit}` and `{:image, size_class}` respectively.
  """
  @spec meter_key(map()) :: meter() | nil
  def meter_key(component) when is_map(component) do
    id = name(field(component, :id))

    name(field(component, :meter)) ||
      case name(field(component, :kind)) do
        "token" -> legacy_token_meter(id) || id
        "tool" -> {:tool, name(field(component, :tool)), name(field(component, :unit))}
        "image" -> {:image, name(field(component, :size_class))}
        _other -> id
      end
  end

  defp legacy_token_meter("token." <> name) do
    case hd(String.split(name, ".", parts: 2)) do
      "cache" -> "cache_read_tokens"
      meter when meter in ~w(input output cache_read cache_write reasoning) -> meter <> "_tokens"
      _other -> nil
    end
  end

  defp legacy_token_meter(_id), do: nil

  @doc false
  @spec component_role(map()) ::
          {:ok, :rate | :derived_rate | :modifier}
          | {:error,
             :invalid_component_role | :missing_component_role | :ambiguous_component_role}
  def component_role(component) do
    case field(component, :role) do
      role when role in ["rate", :rate] -> {:ok, :rate}
      role when role in ["derived_rate", :derived_rate] -> {:ok, :derived_rate}
      role when role in ["modifier", :modifier] -> {:ok, :modifier}
      nil -> infer_role(component)
      _other -> {:error, :invalid_component_role}
    end
  end

  defp infer_role(component) do
    signatures = [rate: :rate, derived_rate: :derives_from, modifier: :applies_to]

    case for {role, key} <- signatures, not is_nil(field(component, key)), do: role do
      [role] -> {:ok, role}
      [] -> {:error, :missing_component_role}
      _roles -> {:error, :ambiguous_component_role}
    end
  end

  defp modifier?(component) do
    field(component, :role) in ["modifier", :modifier] or
      not is_nil(field(component, :applies_to))
  end

  defp select_rate(rates, context, meter) do
    {active, unresolved} = classify(rates, context)

    case {active, unresolved} do
      {[_first, _second | _rest], _} -> {:error, {:overlapping_rates, meter}}
      {_, [_ | _]} -> missing_context(unresolved, context)
      {[rate], []} -> {:ok, rate}
      {[], []} -> {:error, {:missing_rate, meter}}
    end
  end

  defp classify(components, context) do
    Enum.reduce(Enum.reverse(components), {[], []}, fn component, {active, unresolved} ->
      case component_status(component, context) do
        :applies -> {[component | active], unresolved}
        :unresolved -> {active, [component | unresolved]}
        :excluded -> {active, unresolved}
      end
    end)
  end

  defp missing_context(components, context) do
    keys =
      for component <- components,
          clauses <- [:applies_when, :excludes_when],
          conditions = field(component, clauses),
          is_map(conditions),
          {key, expected} <- conditions,
          condition_status(key, expected, context) == :unknown,
          do: to_string(key)

    {:error, {:missing_context, keys |> Enum.uniq() |> Enum.sort()}}
  end

  defp base_rate(component, rates_by_id, context, visited) do
    id = name(field(component, :id))
    scope = name(field(component, :charge_scope)) || "full_request"

    with true <- is_binary(id) and id != "" and scope == "full_request",
         false <- id in visited,
         {:ok, role} <- component_role(component),
         {:ok, {rate, per}} <- rate_value(role, component, rates_by_id, context, [id | visited]) do
      {:ok,
       %{
         rate: rate,
         per: per,
         unit: name(field(component, :unit)) || default_unit(component),
         charge_scope: scope,
         component_id: id,
         modifier_ids: []
       }}
    else
      {:error, {:missing_context, _keys}} = error -> error
      _ -> {:error, {:unsupported_rule, id}}
    end
  end

  defp rate_value(:rate, component, _rates, _context, _visited) do
    rate = field(component, :rate)
    per = field(component, :per)

    if non_negative?(rate) and positive?(per), do: {:ok, {rate, per}}, else: :error
  end

  defp rate_value(:derived_rate, component, rates, context, visited) do
    id = name(field(component, :derives_from))
    multiplier = field(component, :multiplier)

    with true <- is_binary(id) and non_negative?(multiplier),
         {:ok, base} <- select_rate(Map.get(rates, id, []), context, id),
         {:ok, rate} <- base_rate(base, rates, context, visited),
         per <- field(component, :per) || rate.per,
         true <- positive?(per),
         true <- (name(field(component, :unit)) || rate.unit) == rate.unit do
      {:ok, {rate.rate * multiplier * per / rate.per, per}}
    end
  end

  defp rate_value(_role, _component, _rates, _context, _visited), do: :error

  defp apply_modifiers(rate, modifiers, context) do
    matching = Enum.filter(modifiers, &targets?(&1, rate.component_id))

    case classify(matching, context) do
      {_active, [_ | _] = unresolved} ->
        missing_context(unresolved, context)

      {active, []} ->
        Enum.reduce_while(active, {:ok, 1.0, []}, &combine_modifier/2)
        |> case do
          {:ok, _factor, []} ->
            {:ok, rate}

          {:ok, factor, ids} ->
            {:ok, %{rate | rate: rate.rate * factor, modifier_ids: Enum.reverse(ids)}}

          error ->
            error
        end
    end
  end

  defp combine_modifier(component, {:ok, factor, ids}) do
    id = name(field(component, :id))
    multiplier = field(component, :multiplier)

    if is_binary(id) and non_negative?(multiplier) and
         component_role(component) == {:ok, :modifier} and
         name(field(component, :charge_scope)) in [nil, "full_request"] and id not in ids do
      {:cont, {:ok, factor * multiplier, [id | ids]}}
    else
      {:halt, {:error, {:unsupported_rule, id}}}
    end
  end

  defp targets?(component, id) do
    component |> field(:applies_to) |> List.wrap() |> Enum.any?(&target_matches?(&1, id))
  end

  @doc false
  @spec target_matches?(String.t(), String.t()) :: boolean()
  def target_matches?(pattern, id) when is_binary(pattern) and is_binary(id) do
    case String.split(pattern, "*", parts: 2) do
      [exact] -> exact == id
      [prefix, ""] -> String.ends_with?(prefix, ".") and String.starts_with?(id, prefix)
      _other -> false
    end
  end

  def target_matches?(_pattern, _id), do: false

  defp field(map, key) when is_map(map), do: Map.get(map, key, Map.get(map, Atom.to_string(key)))
  defp field(_map, _key), do: nil

  defp name(nil), do: nil
  defp name(value) when is_atom(value), do: Atom.to_string(value)
  defp name(value) when is_binary(value), do: value
  defp name(_value), do: nil

  defp default_unit(component) do
    if name(field(component, :kind)) == "token", do: "token"
  end

  defp non_negative?(number), do: is_number(number) and number >= 0
  defp positive?(number), do: is_number(number) and number > 0

  defp apply_defaults_to_model(model, nil), do: model

  defp apply_defaults_to_model(model, defaults) do
    case Map.get(model, :pricing) do
      nil -> Map.put(model, :pricing, defaults)
      pricing -> Map.put(model, :pricing, merge_pricing(defaults, pricing))
    end
  end

  defp apply_cost_components_to_model(model) do
    cost = Map.get(model, :cost) || Map.get(model, "cost")

    if is_map(cost) and map_size(cost) > 0 do
      pricing = Map.get(model, :pricing) || Map.get(model, "pricing") || %{}
      existing_components = components_list(pricing)

      cost_components = cost_components(cost, pricing)
      merged_components = merge_list_by_id(cost_components, existing_components)

      currency =
        Map.get(pricing, :currency) || Map.get(pricing, "currency") || "USD"

      updated_pricing =
        pricing
        |> Map.put(:currency, currency)
        |> Map.put(:components, merged_components)

      Map.put(model, :pricing, updated_pricing)
    else
      model
    end
  end

  defp merge_pricing(defaults, pricing) do
    case merge_mode(pricing) do
      "replace" -> pricing
      _ -> merge_by_id(defaults, pricing)
    end
  end

  defp merge_mode(pricing) do
    mode = Map.get(pricing, :merge) || Map.get(pricing, "merge")

    case mode do
      :replace -> "replace"
      "replace" -> "replace"
      :merge_by_id -> "merge_by_id"
      "merge_by_id" -> "merge_by_id"
      _ -> "merge_by_id"
    end
  end

  defp merge_by_id(defaults, pricing) do
    currency =
      Map.get(pricing, :currency) ||
        Map.get(pricing, "currency") ||
        Map.get(defaults, :currency) ||
        Map.get(defaults, "currency")

    default_components = components_list(defaults)
    pricing_components = components_list(pricing)
    merged_components = merge_list_by_id(default_components, pricing_components)

    pricing
    |> Map.put(:currency, currency)
    |> Map.put(:components, merged_components)
  end

  defp components_list(pricing) when is_map(pricing) do
    Map.get(pricing, :components) || Map.get(pricing, "components") || []
  end

  defp components_list(_pricing), do: []

  defp component_status(component, context) do
    excludes_when = Map.get(component, :excludes_when) || Map.get(component, "excludes_when")
    applies_when = Map.get(component, :applies_when) || Map.get(component, "applies_when")

    application = conditions_status(applies_when, context, :application)
    exclusion = conditions_status(excludes_when, context, :exclusion)

    case {application, exclusion} do
      {:no_match, _} -> :excluded
      {_, :match} -> :excluded
      {:match, :no_match} -> :applies
      _ -> :unresolved
    end
  end

  defp conditions_status(nil, _context, :application), do: :match
  defp conditions_status(nil, _context, :exclusion), do: :no_match
  defp conditions_status(conditions, _context, :application) when conditions == %{}, do: :match
  defp conditions_status(conditions, _context, :exclusion) when conditions == %{}, do: :no_match

  defp conditions_status(conditions, context, _mode) when is_map(conditions) do
    conditions
    |> Enum.map(fn {key, expected} -> condition_status(key, expected, context) end)
    |> merge_condition_statuses()
  end

  defp conditions_status(_conditions, _context, _mode), do: :unknown

  defp condition_status(key, expected, context) do
    case fetch_context(context, key) do
      {:ok, actual} -> expected_status(expected, actual)
      :error -> :unknown
    end
  end

  defp expected_status(_expected, nil), do: :unknown

  defp expected_status(expected, actual) when is_map(expected) and is_map(actual) do
    if comparison_map?(expected) do
      comparison_status(expected, actual)
    else
      expected
      |> Enum.map(fn {key, nested_expected} -> condition_status(key, nested_expected, actual) end)
      |> merge_condition_statuses()
    end
  end

  defp expected_status(expected, actual) when is_map(expected) do
    if comparison_map?(expected) do
      comparison_status(expected, actual)
    else
      :no_match
    end
  end

  defp expected_status(true, actual), do: truthy_status(actual)
  defp expected_status(expected, actual), do: if(expected == actual, do: :match, else: :no_match)

  defp comparison_map?(map) when is_map(map) do
    map
    |> Map.keys()
    |> Enum.any?(&(&1 in [:gt, "gt", :gte, "gte", :lt, "lt", :lte, "lte"]))
  end

  defp comparison_status(comparisons, actual) when is_number(actual) do
    comparisons
    |> Enum.map(fn
      {key, expected} when key in [:gt, "gt"] and is_number(expected) -> actual > expected
      {key, expected} when key in [:gte, "gte"] and is_number(expected) -> actual >= expected
      {key, expected} when key in [:lt, "lt"] and is_number(expected) -> actual < expected
      {key, expected} when key in [:lte, "lte"] and is_number(expected) -> actual <= expected
      _other -> :unknown
    end)
    |> bools_to_status()
  end

  defp comparison_status(_comparisons, _actual), do: :unknown

  defp truthy_status(false), do: :no_match
  defp truthy_status(_actual), do: :match

  defp merge_condition_statuses(statuses) do
    cond do
      Enum.any?(statuses, &(&1 == :no_match)) -> :no_match
      Enum.any?(statuses, &(&1 == :unknown)) -> :unknown
      true -> :match
    end
  end

  defp bools_to_status(results) do
    cond do
      Enum.any?(results, &(&1 == false)) -> :no_match
      Enum.any?(results, &(&1 == :unknown)) -> :unknown
      true -> :match
    end
  end

  defp fetch_context(context, key) do
    cond do
      Map.has_key?(context, key) ->
        {:ok, Map.get(context, key)}

      is_atom(key) and Map.has_key?(context, Atom.to_string(key)) ->
        {:ok, Map.get(context, Atom.to_string(key))}

      is_binary(key) ->
        atom_key = existing_atom(key)

        if not is_nil(atom_key) and Map.has_key?(context, atom_key) do
          {:ok, Map.get(context, atom_key)}
        else
          :error
        end

      true ->
        :error
    end
  end

  defp existing_atom(key) when is_binary(key) do
    String.to_existing_atom(key)
  rescue
    ArgumentError -> nil
  end

  defp context_map(context) when is_list(context), do: Map.new(context)
  defp context_map(context) when is_map(context), do: context
  defp context_map(_context), do: %{}

  defp cost_components(cost, pricing) do
    excluded =
      Map.get(pricing, :excluded_cost_components) ||
        Map.get(pricing, "excluded_cost_components") || []

    Enum.reject(cost_components(cost), &(&1.id in excluded))
  end

  defp cost_components(cost) when is_map(cost) do
    []
    |> maybe_add_token_component("token.input", Map.get(cost, :input) || Map.get(cost, "input"))
    |> maybe_add_token_component(
      "token.output",
      Map.get(cost, :output) || Map.get(cost, "output")
    )
    |> maybe_add_token_component(
      "token.cache_read",
      Map.get(cost, :cache_read) || Map.get(cost, "cache_read") ||
        Map.get(cost, :cached_input) || Map.get(cost, "cached_input")
    )
    |> maybe_add_token_component(
      "token.cache_write",
      Map.get(cost, :cache_write) || Map.get(cost, "cache_write")
    )
    |> maybe_add_token_component(
      "token.reasoning",
      Map.get(cost, :reasoning) || Map.get(cost, "reasoning")
    )
  end

  defp maybe_add_token_component(components, _id, nil), do: components

  defp maybe_add_token_component(components, id, rate) when is_number(rate) do
    components ++ [%{id: id, kind: "token", unit: "token", per: 1_000_000, rate: rate}]
  end

  defp maybe_add_token_component(components, _id, _rate), do: components

  defp merge_list_by_id(base_list, override_list)
       when is_list(base_list) and is_list(override_list) do
    base_ids =
      base_list
      |> Enum.map(&list_item_id(&1))
      |> MapSet.new()

    overrides =
      override_list
      |> Enum.reduce(%{}, fn item, acc ->
        Map.put(acc, list_item_id(item), item)
      end)

    merged =
      Enum.map(base_list, fn item ->
        Map.get(overrides, list_item_id(item), item)
      end)

    extras =
      Enum.filter(override_list, fn item ->
        id = list_item_id(item)
        not MapSet.member?(base_ids, id)
      end)

    merged ++ extras
  end

  defp list_item_id(item), do: Map.get(item, :id) || Map.get(item, "id")
end
