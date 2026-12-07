defmodule LLMDB.Maintenance.Pricing do
  @moduledoc false

  alias LLMDB.Pricing

  @comparison_operators ~w(gt gte lt lte)
  @rate_group_policies ~w(at_most_one exactly_one)
  @canonical_token_groups %{
    "input" => "input_tokens",
    "output" => "output_tokens",
    "cache_read" => "cache_read_tokens",
    "cache_write" => "cache_write_tokens",
    "reasoning" => "reasoning_tokens"
  }

  @type component_role :: :rate | :derived_rate | :modifier
  @type validation_error :: %{
          required(:code) => atom(),
          required(:message) => String.t(),
          optional(:component_id) => String.t() | nil,
          optional(atom()) => term()
        }

  @doc """
  Returns the declared or inferred role of a pricing component.

  The optional `role` field is authoritative. Components without it retain the
  legacy behavior: `rate`, `derives_from`, and `applies_to` identify direct
  rates, derived rates, and modifiers. A component with none or more than one
  of these signatures is invalid for strict selection.
  """
  @spec component_role(map()) ::
          {:ok, component_role()}
          | {:error,
             :missing_component_role | :ambiguous_component_role | :invalid_component_role}
  def component_role(component) when is_map(component) do
    case field(component, :role) do
      role when role in ["rate", :rate] -> {:ok, :rate}
      role when role in ["derived_rate", :derived_rate] -> {:ok, :derived_rate}
      role when role in ["modifier", :modifier] -> {:ok, :modifier}
      nil -> infer_component_role(component)
      _other -> {:error, :invalid_component_role}
    end
  end

  @doc """
  Validates component roles, conditions, IDs, and cross-component references.

  This validation is additive. Legacy components do not need a `role`; their
  role is inferred with `component_role/1`. The function does not change the
  components.
  """
  @spec validate_components([map()]) :: :ok | {:error, [validation_error()]}
  def validate_components(components) when is_list(components) do
    errors =
      components
      |> Enum.flat_map(&component_validation_errors/1)
      |> Kernel.++(duplicate_id_errors(components))
      |> Kernel.++(reference_errors(components))
      |> Kernel.++(dependency_cycle_errors(components))
      |> Kernel.++(rate_group_policy_errors(components))

    case errors do
      [] -> :ok
      _errors -> {:error, errors}
    end
  end

  @doc """
  Selects components and applies strict structural and selection checks.

  `components_for/2` remains the backward-compatible low-level selector.
  `select_components/2` returns `{:ok, result}` only when component validation
  succeeds, no condition is unresolved, and no rate group selects more than one
  rate. A group with `rate_group_policy: "exactly_one"` must select one rate.

  The result always contains `components`, `unresolved`, and `errors`.
  """
  @spec select_components(map(), map() | keyword()) ::
          {:ok, %{components: [map()], unresolved: [map()], errors: []}}
          | {:error, %{components: [map()], unresolved: [map()], errors: [validation_error()]}}
  def select_components(model, context \\ %{}) when is_map(model) do
    pricing = Map.get(model, :pricing, Map.get(model, "pricing", %{}))
    candidates = components_list(pricing)
    selection = Pricing.components_for(model, context)

    validation_errors =
      case validate_components(candidates) do
        :ok -> []
        {:error, errors} -> errors
      end

    errors =
      case validation_errors do
        [] ->
          missing_pricing_errors(candidates) ++
            unresolved_selection_errors(selection.unresolved) ++
            selected_dependency_errors(selection.components) ++
            rate_selection_errors(candidates, selection.components)

        errors ->
          errors
      end

    result = Map.put(selection, :errors, errors)

    if errors == [] do
      {:ok, result}
    else
      {:error, result}
    end
  end

  defp components_list(pricing) when is_map(pricing) do
    Map.get(pricing, :components) || Map.get(pricing, "components") || []
  end

  defp components_list(_pricing), do: []

  defp infer_component_role(component) do
    signatures =
      [
        rate: present?(component, :rate),
        derived_rate: present?(component, :derives_from),
        modifier: present?(component, :applies_to)
      ]
      |> Enum.filter(fn {_role, present} -> present end)
      |> Enum.map(&elem(&1, 0))

    case signatures do
      [role] -> {:ok, role}
      [] -> {:error, :missing_component_role}
      _roles -> {:error, :ambiguous_component_role}
    end
  end

  defp component_validation_errors(component) do
    id_errors =
      if non_empty_string?(field(component, :id)) do
        []
      else
        [component_error(:invalid_component_id, component, "component id must be a string")]
      end

    role_errors =
      case component_role(component) do
        {:ok, role} ->
          role_shape_errors(component, role)

        {:error, :missing_component_role} ->
          [
            component_error(
              :missing_component_role,
              component,
              "component must declare role or contain exactly one role signature"
            )
          ]

        {:error, :ambiguous_component_role} ->
          [
            component_error(
              :ambiguous_component_role,
              component,
              "component contains fields from more than one role"
            )
          ]

        {:error, :invalid_component_role} ->
          [
            component_error(
              :invalid_component_role,
              component,
              "component role must be rate, derived_rate, or modifier"
            )
          ]
      end

    id_errors ++
      role_errors ++
      condition_errors(component, :applies_when) ++
      condition_errors(component, :excludes_when)
  end

  defp role_shape_errors(component, :rate) do
    required_field_errors(component, [
      {:rate, &non_negative_number?/1},
      {:unit, &non_empty_string?/1},
      {:per, &positive_integer?/1}
    ]) ++
      forbidden_field_errors(component, [:multiplier, :derives_from, :applies_to]) ++
      rate_group_field_errors(component)
  end

  defp role_shape_errors(component, :derived_rate) do
    required_field_errors(component, [
      {:multiplier, &non_negative_number?/1},
      {:derives_from, &non_empty_string?/1},
      {:unit, &non_empty_string?/1},
      {:per, &positive_integer?/1}
    ]) ++
      forbidden_field_errors(component, [:rate, :applies_to]) ++
      rate_group_field_errors(component)
  end

  defp role_shape_errors(component, :modifier) do
    required_field_errors(component, [
      {:multiplier, &non_negative_number?/1},
      {:applies_to, &non_empty_string_list?/1}
    ]) ++
      forbidden_field_errors(component, [
        :rate,
        :per,
        :meter,
        :derives_from,
        :rate_group,
        :rate_group_policy
      ])
  end

  defp required_field_errors(component, requirements) do
    Enum.flat_map(requirements, fn {key, valid?} ->
      if valid?.(field(component, key)) do
        []
      else
        [
          component_error(
            :invalid_role_field,
            component,
            "#{role_name(component)} requires a valid #{key}",
            %{field: key}
          )
        ]
      end
    end)
  end

  defp forbidden_field_errors(component, fields) do
    Enum.flat_map(fields, fn key ->
      if present?(component, key) do
        [
          component_error(
            :invalid_role_field,
            component,
            "#{role_name(component)} does not allow #{key}",
            %{field: key}
          )
        ]
      else
        []
      end
    end)
  end

  defp rate_group_field_errors(component) do
    group = field(component, :rate_group)
    policy = field(component, :rate_group_policy)

    cond do
      not is_nil(group) and not non_empty_string?(group) ->
        [
          component_error(
            :invalid_rate_group,
            component,
            "rate_group must be a non-empty string",
            %{field: :rate_group}
          )
        ]

      not is_nil(policy) and policy not in @rate_group_policies and
          policy not in [:at_most_one, :exactly_one] ->
        [
          component_error(
            :invalid_rate_group_policy,
            component,
            "rate_group_policy must be at_most_one or exactly_one",
            %{field: :rate_group_policy}
          )
        ]

      not is_nil(policy) and is_nil(group) ->
        [
          component_error(
            :missing_rate_group,
            component,
            "rate_group_policy requires rate_group",
            %{field: :rate_group}
          )
        ]

      true ->
        []
    end
  end

  defp condition_errors(component, field_name) do
    case field(component, field_name) do
      nil ->
        []

      conditions when is_map(conditions) ->
        Enum.flat_map(
          conditions,
          &nested_comparison_errors(component, field_name, [], &1)
        )

      _other ->
        [
          component_error(
            :invalid_conditions,
            component,
            "#{field_name} must be a map",
            %{field: field_name}
          )
        ]
    end
  end

  defp comparison_errors(component, field_name, path, conditions) do
    keys = Enum.map(Map.keys(conditions), &condition_key/1)
    comparison? = Enum.any?(keys, &(&1 in @comparison_operators))

    if comparison? do
      Enum.flat_map(conditions, fn {key, value} ->
        normalized = condition_key(key)

        cond do
          normalized not in @comparison_operators ->
            [
              component_error(
                :invalid_comparison_operator,
                component,
                "comparison map contains unsupported operator #{normalized}",
                %{field: field_name, path: path ++ [normalized]}
              )
            ]

          not is_number(value) ->
            [
              component_error(
                :invalid_comparison_value,
                component,
                "comparison operator #{normalized} requires a number",
                %{field: field_name, path: path ++ [normalized]}
              )
            ]

          true ->
            []
        end
      end)
    else
      Enum.flat_map(
        conditions,
        &nested_comparison_errors(component, field_name, path, &1)
      )
    end
  end

  defp nested_comparison_errors(component, field_name, path, {key, value})
       when is_map(value) do
    comparison_errors(component, field_name, path ++ [condition_key(key)], value)
  end

  defp nested_comparison_errors(_component, _field_name, _path, _condition), do: []

  defp duplicate_id_errors(components) do
    components
    |> Enum.group_by(&field(&1, :id))
    |> Enum.flat_map(fn
      {id, duplicates} when is_binary(id) and length(duplicates) > 1 ->
        [
          component_error(
            :duplicate_component_id,
            hd(duplicates),
            "component id #{id} is not unique",
            %{component_ids: List.duplicate(id, length(duplicates))}
          )
        ]

      _entry ->
        []
    end)
  end

  defp reference_errors(components) do
    by_id =
      components
      |> Enum.filter(&non_empty_string?(field(&1, :id)))
      |> Map.new(&{field(&1, :id), &1})

    Enum.flat_map(components, fn component ->
      derived_reference_errors(component, by_id) ++ modifier_reference_errors(component, by_id)
    end)
  end

  defp derived_reference_errors(component, by_id) do
    case component_role(component) do
      {:ok, :derived_rate} ->
        target_id = field(component, :derives_from)
        validate_derived_target(component, target_id, Map.get(by_id, target_id))

      _other ->
        []
    end
  end

  defp validate_derived_target(component, target_id, nil) do
    [
      component_error(
        :missing_derived_rate_target,
        component,
        "derives_from target #{inspect(target_id)} does not exist",
        %{target_id: target_id}
      )
    ]
  end

  defp validate_derived_target(component, target_id, target) do
    if component_role(target) in [{:ok, :rate}, {:ok, :derived_rate}] do
      []
    else
      [
        component_error(
          :invalid_derived_rate_target,
          component,
          "derives_from target #{inspect(target_id)} is not a rate",
          %{target_id: target_id}
        )
      ]
    end
  end

  defp modifier_reference_errors(component, by_id) do
    case component_role(component) do
      {:ok, :modifier} ->
        component
        |> field(:applies_to)
        |> List.wrap()
        |> Enum.flat_map(&modifier_target_errors(component, &1, by_id))

      _other ->
        []
    end
  end

  defp modifier_target_errors(component, pattern, by_id) when is_binary(pattern) do
    targets =
      by_id
      |> Enum.filter(fn {id, _target} -> component_pattern_matches?(pattern, id) end)
      |> Enum.map(&elem(&1, 1))

    cond do
      targets == [] ->
        [
          component_error(
            :missing_modifier_target,
            component,
            "applies_to target #{pattern} does not match a component",
            %{target_id: pattern}
          )
        ]

      Enum.any?(targets, fn target ->
        component_role(target) not in [{:ok, :rate}, {:ok, :derived_rate}]
      end) ->
        [
          component_error(
            :invalid_modifier_target,
            component,
            "applies_to target #{pattern} matches a non-rate component",
            %{target_id: pattern}
          )
        ]

      true ->
        []
    end
  end

  defp modifier_target_errors(component, pattern, _by_id) do
    [
      component_error(
        :invalid_modifier_target,
        component,
        "applies_to target must be a string",
        %{target_id: pattern}
      )
    ]
  end

  defp dependency_cycle_errors(components) do
    by_id =
      components
      |> Enum.filter(&non_empty_string?(field(&1, :id)))
      |> Map.new(&{field(&1, :id), &1})

    by_id
    |> Map.keys()
    |> Enum.map(&dependency_cycle(&1, by_id, []))
    |> Enum.reject(&is_nil/1)
    |> Enum.uniq_by(fn cycle -> cycle |> Enum.drop(-1) |> Enum.sort() end)
    |> Enum.map(fn cycle ->
      component = Map.get(by_id, hd(cycle), %{})

      component_error(
        :derived_rate_cycle,
        component,
        "derived rate dependency cycle: #{Enum.join(cycle, " -> ")}",
        %{component_ids: cycle}
      )
    end)
  end

  defp dependency_cycle(id, by_id, path) do
    case Enum.find_index(path, &(&1 == id)) do
      nil -> follow_dependency(id, by_id, path)
      start -> Enum.drop(path, start) ++ [id]
    end
  end

  defp follow_dependency(id, by_id, path) do
    case field(Map.get(by_id, id, %{}), :derives_from) do
      target when is_binary(target) -> dependency_cycle(target, by_id, path ++ [id])
      _other -> nil
    end
  end

  defp rate_group_policy_errors(components) do
    components
    |> Enum.filter(fn component ->
      component_role(component) in [{:ok, :rate}, {:ok, :derived_rate}] and
        non_empty_string?(field(component, :rate_group))
    end)
    |> Enum.group_by(&field(&1, :rate_group))
    |> Enum.flat_map(fn {group, members} ->
      policies =
        members
        |> Enum.map(&normalize_rate_group_policy(field(&1, :rate_group_policy)))
        |> Enum.reject(&is_nil/1)
        |> Enum.uniq()

      if length(policies) > 1 do
        [
          component_error(
            :conflicting_rate_group_policy,
            hd(members),
            "rate group #{group} has conflicting policies",
            %{rate_group: group, policies: policies}
          )
        ]
      else
        []
      end
    end)
  end

  defp missing_pricing_errors([]) do
    [
      %{
        code: :missing_pricing_components,
        message: "strict selection requires pricing components"
      }
    ]
  end

  defp missing_pricing_errors(components) do
    if Enum.any?(components, &(component_role(&1) in [{:ok, :rate}, {:ok, :derived_rate}])) do
      []
    else
      [
        %{
          code: :missing_rate_components,
          message: "strict selection requires at least one rate component"
        }
      ]
    end
  end

  defp unresolved_selection_errors([]), do: []

  defp unresolved_selection_errors(components) do
    ids = Enum.map(components, &field(&1, :id))

    [
      %{
        code: :unresolved_components,
        component_ids: ids,
        message: "selection requires more context for #{length(components)} component(s)"
      }
    ]
  end

  defp selected_dependency_errors(components) do
    selected_by_id =
      components
      |> Enum.filter(&non_empty_string?(field(&1, :id)))
      |> Map.new(&{field(&1, :id), &1})

    Enum.flat_map(components, fn component ->
      case component_role(component) do
        {:ok, :derived_rate} ->
          target_id = field(component, :derives_from)

          if Map.has_key?(selected_by_id, target_id) do
            []
          else
            [
              component_error(
                :unselected_derived_rate_target,
                component,
                "selected derived rate requires selected target #{inspect(target_id)}",
                %{target_id: target_id}
              )
            ]
          end

        _other ->
          []
      end
    end)
  end

  defp rate_selection_errors(candidates, selected) do
    candidate_groups = rate_groups(candidates)
    selected_groups = rate_groups(selected)

    Enum.flat_map(candidate_groups, fn {group, group_candidates} ->
      selected_rates = Map.get(selected_groups, group, [])
      policy = group_policy(group_candidates)

      cond do
        length(selected_rates) > 1 ->
          [
            %{
              code: :multiple_rates_for_group,
              rate_group: group,
              component_ids: Enum.map(selected_rates, &field(&1, :id)),
              message: "rate group #{group} selected more than one rate"
            }
          ]

        policy == "exactly_one" and selected_rates == [] ->
          [
            %{
              code: :missing_rate_for_group,
              rate_group: group,
              component_ids: Enum.map(group_candidates, &field(&1, :id)),
              message: "rate group #{group} must select exactly one rate"
            }
          ]

        true ->
          []
      end
    end)
  end

  defp rate_groups(components) do
    components
    |> Enum.filter(&(component_role(&1) in [{:ok, :rate}, {:ok, :derived_rate}]))
    |> Enum.group_by(&rate_group/1)
  end

  defp rate_group(component) do
    field(component, :rate_group) ||
      field(component, :meter) ||
      canonical_token_group(field(component, :id)) ||
      field(component, :id)
  end

  defp canonical_token_group("token." <> rest) do
    case String.split(rest, ".", parts: 2) do
      [meter | _rest] -> Map.get(@canonical_token_groups, meter, "token.#{meter}")
      _other -> nil
    end
  end

  defp canonical_token_group(_id), do: nil

  defp group_policy(components) do
    components
    |> Enum.map(&normalize_rate_group_policy(field(&1, :rate_group_policy)))
    |> Enum.find(&(&1 == "exactly_one"))
  end

  defp normalize_rate_group_policy(:at_most_one), do: "at_most_one"
  defp normalize_rate_group_policy(:exactly_one), do: "exactly_one"
  defp normalize_rate_group_policy(policy) when policy in @rate_group_policies, do: policy
  defp normalize_rate_group_policy(_policy), do: nil

  defp component_pattern_matches?(pattern, id) do
    if String.ends_with?(pattern, ".*") do
      prefix = String.trim_trailing(pattern, "*")
      String.starts_with?(id, prefix)
    else
      pattern == id
    end
  end

  defp role_name(component) do
    case component_role(component) do
      {:ok, role} -> role
      _other -> :component
    end
  end

  defp component_error(code, component, message, extra \\ %{}) do
    Map.merge(
      %{code: code, component_id: field(component, :id), message: message},
      extra
    )
  end

  defp condition_key(key) when is_atom(key), do: Atom.to_string(key)
  defp condition_key(key) when is_binary(key), do: key
  defp condition_key(key), do: inspect(key)

  defp present?(component, key), do: not is_nil(field(component, key))

  defp field(component, key) when is_map(component) and is_atom(key) do
    case Map.fetch(component, key) do
      {:ok, value} -> value
      :error -> Map.get(component, Atom.to_string(key))
    end
  end

  defp non_empty_string?(value), do: is_binary(value) and value != ""
  defp non_negative_number?(value), do: is_number(value) and value >= 0
  defp positive_integer?(value), do: is_integer(value) and value > 0

  defp non_empty_string_list?(value) do
    is_list(value) and value != [] and Enum.all?(value, &non_empty_string?/1)
  end
end
