defmodule LLMDB.Maintenance.Enrich do
  @moduledoc false

  alias LLMDB.Model
  alias LLMDB.Sources.Llmfit

  @doc """
  Enriches a list of model maps.

  Applies `enrich_model/1` to each model in the list.

  ## Examples

      iex> LLMDB.Maintenance.Enrich.enrich_models([
      ...>   %{id: "gpt-4o", provider: :openai},
      ...>   %{id: "claude-3-opus", provider: :anthropic}
      ...> ])
      [
        %{id: "gpt-4o", provider: :openai, family: "gpt", provider_model_id: "gpt-4o"},
        %{id: "claude-3-opus", provider: :anthropic, family: "claude-3", provider_model_id: "claude-3-opus"}
      ]
  """
  @spec enrich_models([map()]) :: [map()]
  def enrich_models(models) when is_list(models) do
    models
    |> Enum.map(&Model.enrich_attributes/1)
    |> inherit_canonical_costs()
    |> enrich_llmfit_metadata()
    |> LLMDB.Enrich.AzureWireProtocol.enrich_models()
    |> inherit_hosted_claude_reasoning()
    |> Enum.map(&remove_unpublished_limits/1)
    |> Enum.map(&remove_unpublished_inputs/1)
  end

  # Descriptive input lists merge by union. A local source can withdraw an upstream claim.
  defp remove_unpublished_inputs(%{modalities: %{input: inputs}, extra: extra} = model)
       when is_list(inputs) and is_map(extra) do
    case Map.get(extra, :unpublished_input_modalities, extra["unpublished_input_modalities"]) do
      omitted when is_list(omitted) ->
        put_in(model.modalities.input, Enum.reject(inputs, &(to_string(&1) in omitted)))

      _ ->
        model
    end
  end

  defp remove_unpublished_inputs(model), do: model

  defp remove_unpublished_limits(%{limits: limits, extra: extra} = model)
       when is_map(limits) and is_map(extra) do
    unpublished = Map.get(extra, :unpublished_limits, Map.get(extra, "unpublished_limits", []))

    if is_list(unpublished) do
      fields =
        for {name, field} <- [{"context", :context}, {"input", :input}, {"output", :output}],
            name in unpublished,
            do: field

      limits = Map.drop(limits, fields)
      Map.put(model, :limits, if(map_size(limits) == 0, do: nil, else: limits))
    else
      model
    end
  end

  defp remove_unpublished_limits(model), do: model

  @date_suffix ~r/-\d{4}-\d{2}-\d{2}$/

  @doc """
  Propagates cost from canonical models to their dated variants.

  For models with a date suffix (e.g., `gpt-4o-mini-2024-07-18`), if the model
  has no cost, looks up the canonical model (e.g., `gpt-4o-mini`) from the same
  provider and copies its cost.

  Models that already have a cost are left unchanged.

  ## Examples

      iex> models = [
      ...>   %{id: "gpt-4o-mini", provider: :openai, cost: %{input: 0.15, output: 0.6}},
      ...>   %{id: "gpt-4o-mini-2024-07-18", provider: :openai}
      ...> ]
      iex> [_, dated] = LLMDB.Maintenance.Enrich.inherit_canonical_costs(models)
      iex> dated.cost
      %{input: 0.15, output: 0.6}
  """
  @spec inherit_canonical_costs([map()]) :: [map()]
  def inherit_canonical_costs(models) when is_list(models) do
    canonicals_with_cost =
      models
      |> Enum.reject(&dated_model?/1)
      |> Enum.filter(&has_cost?/1)
      |> Map.new(&{{&1.provider, &1.id}, &1.cost})

    Enum.map(models, fn model ->
      if dated_model?(model) and not has_cost?(model) do
        canonical_id = Regex.replace(@date_suffix, model.id, "")

        case Map.get(canonicals_with_cost, {model.provider, canonical_id}) do
          nil -> model
          cost -> Map.put(model, :cost, cost)
        end
      else
        model
      end
    end)
  end

  @anthropic_messages_hosts [:amazon_bedrock, :google_vertex, :google_vertex_anthropic]
  @inherited_reasoning_keys [:thinking, :effort]

  @doc """
  Copies native Claude reasoning metadata to hosted Claude models that lack it.

  Amazon Bedrock, Google Vertex AI and Azure serve Claude with the Anthropic
  Messages request body, so a hosted entry accepts the same thinking types and
  effort levels as the native model named by its `canonical_model_id`.
  Upstream sources usually publish only `reasoning.enabled` for hosted entries.

  For a model hosted on Bedrock or Vertex AI, or one whose `wire_protocol` is
  `anthropic_messages`, that links to an `anthropic/` canonical model, this
  fills `capabilities.reasoning.thinking`, `capabilities.reasoning.effort` and
  `extra.thinking_constraints` from the native model when the hosted entry has
  none. Values the hosted entry already sets are kept, and entries whose
  reasoning is explicitly disabled are left alone.

  Routers that translate Claude into another request format, such as
  OpenRouter, are not changed.

  ## Examples

      iex> models = [
      ...>   %{
      ...>     id: "claude-sonnet-5-5",
      ...>     provider: :anthropic,
      ...>     capabilities: %{reasoning: %{enabled: true, thinking: %{types: ["adaptive", "between_tools"]}}}
      ...>   },
      ...>   %{
      ...>     id: "global.anthropic.claude-sonnet-5-5",
      ...>     provider: :amazon_bedrock,
      ...>     capabilities: %{reasoning: %{enabled: true}},
      ...>     extra: %{canonical_model_id: "anthropic/claude-sonnet-5-5"}
      ...>   }
      ...> ]
      iex> [_native, hosted] = LLMDB.Maintenance.Enrich.inherit_hosted_claude_reasoning(models)
      iex> hosted.capabilities.reasoning.thinking.types
      ["adaptive", "between_tools"]
  """
  @spec inherit_hosted_claude_reasoning([map()]) :: [map()]
  def inherit_hosted_claude_reasoning(models) when is_list(models) do
    natives =
      models
      |> Enum.filter(&(Map.get(&1, :provider) == :anthropic))
      |> Map.new(&{"anthropic/" <> &1.id, &1})

    Enum.map(models, fn model ->
      with true <- anthropic_messages_host?(model),
           "anthropic/" <> _ = canonical_id <- extra_value(model, :canonical_model_id),
           %{} = native <- Map.get(natives, canonical_id) do
        inherit_reasoning(model, native)
      else
        _ -> model
      end
    end)
  end

  defp anthropic_messages_host?(model) do
    Map.get(model, :provider) in @anthropic_messages_hosts or
      extra_value(model, :wire_protocol) in ["anthropic_messages", :anthropic_messages]
  end

  defp inherit_reasoning(model, native) do
    hosted_reasoning = reasoning_of(model)

    if Map.get(hosted_reasoning, :enabled) == false do
      model
    else
      inherited =
        native
        |> reasoning_of()
        |> Map.take(@inherited_reasoning_keys)
        |> Enum.reject(fn {_key, value} -> is_nil(value) end)
        |> Map.new()

      reasoning =
        Map.merge(inherited, hosted_reasoning, fn _key, native_value, hosted_value ->
          if is_nil(hosted_value), do: native_value, else: hosted_value
        end)

      capabilities =
        model
        |> Map.get(:capabilities)
        |> normalize_extra_map()
        |> Map.put(:reasoning, reasoning)

      model
      |> Map.put(:capabilities, capabilities)
      |> inherit_thinking_constraints(native)
    end
  end

  defp inherit_thinking_constraints(model, native) do
    case {extra_value(model, :thinking_constraints), extra_value(native, :thinking_constraints)} do
      {nil, constraints} when not is_nil(constraints) ->
        extra =
          model
          |> Map.get(:extra)
          |> normalize_extra_map()
          |> Map.put(:thinking_constraints, constraints)

        Map.put(model, :extra, extra)

      _ ->
        model
    end
  end

  defp reasoning_of(model) do
    model
    |> Map.get(:capabilities)
    |> normalize_extra_map()
    |> Map.get(:reasoning)
    |> normalize_extra_map()
  end

  defp extra_value(model, key) do
    extra = normalize_extra_map(Map.get(model, :extra))
    Map.get(extra, key, Map.get(extra, Atom.to_string(key)))
  end

  defp dated_model?(%{id: id}), do: Regex.match?(@date_suffix, id)

  defp has_cost?(%{cost: cost}) when is_map(cost) and map_size(cost) > 0, do: true
  defp has_cost?(_), do: false

  defp enrich_llmfit_metadata(models) do
    if Application.get_env(:llm_db, :llmfit_enrichment, true) do
      case Llmfit.load_index(%{}) do
        {:ok, index} when map_size(index) > 0 ->
          Enum.map(models, &merge_llmfit_metadata(&1, index))

        _ ->
          models
      end
    else
      models
    end
  end

  defp merge_llmfit_metadata(model, llmfit_index) do
    with repo_id when is_binary(repo_id) <- find_hf_repo_id(model),
         llmfit_metadata when is_map(llmfit_metadata) <- Map.get(llmfit_index, repo_id) do
      model
      |> put_llmfit_extra(llmfit_metadata, repo_id)
      |> maybe_set_context_limit(Map.get(llmfit_metadata, :context_length))
      |> maybe_set_release_date(Map.get(llmfit_metadata, :release_date))
    else
      _ -> model
    end
  end

  defp put_llmfit_extra(model, llmfit_metadata, repo_id) do
    extra =
      model
      |> Map.get(:extra, %{})
      |> normalize_extra_map()
      |> Map.put(:llmfit, Map.put(llmfit_metadata, :matched_hugging_face_id, repo_id))

    Map.put(model, :extra, extra)
  end

  defp normalize_extra_map(extra) when is_map(extra), do: extra
  defp normalize_extra_map(_), do: %{}

  defp maybe_set_context_limit(model, context_length)
       when is_integer(context_length) and context_length > 0 do
    limits = Map.get(model, :limits)

    cond do
      is_map(limits) and not is_nil(Map.get(limits, :context)) ->
        model

      is_map(limits) ->
        Map.put(model, :limits, Map.put(limits, :context, context_length))

      true ->
        Map.put(model, :limits, %{context: context_length})
    end
  end

  defp maybe_set_context_limit(model, _), do: model

  defp maybe_set_release_date(%{release_date: release_date} = model, incoming)
       when is_binary(release_date) and byte_size(release_date) > 0 and is_binary(incoming),
       do: model

  defp maybe_set_release_date(model, incoming)
       when is_binary(incoming) and byte_size(incoming) > 0,
       do: Map.put(model, :release_date, incoming)

  defp maybe_set_release_date(model, _), do: model

  defp find_hf_repo_id(model) do
    from_extra =
      model
      |> Map.get(:extra, %{})
      |> case do
        extra when is_map(extra) ->
          Map.get(extra, :hugging_face_id) || Map.get(extra, "hugging_face_id")

        _ ->
          nil
      end

    cond do
      is_binary(from_extra) and byte_size(from_extra) > 0 ->
        from_extra

      is_binary(model_id = Map.get(model, :id)) and String.contains?(model_id, "/") ->
        model_id

      true ->
        nil
    end
  end
end
