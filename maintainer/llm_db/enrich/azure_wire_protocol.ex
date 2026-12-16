defmodule LLMDB.Enrich.AzureWireProtocol do
  @moduledoc """
  Wire protocol enrichment using Azure AI Foundry inference task metadata.

  Reads cached model catalog data from Azure AI Foundry and uses
  the `inferenceTasks` field to determine which wire protocol each Azure
  model supports (openai_responses, openai_completion, anthropic_messages).

  Only enriches models from Azure providers since models.dev already syncs
  model data but lacks wire protocol information for Azure's model catalog.

  - `build_lookup/0` reads cached data and builds a model -> wire_protocol map
  - `enrich_models/1` applies wire protocol to Azure models using the lookup
  """

  require Logger

  @default_cache_dir "priv/llm_db/remote"
  @cache_id "azure-foundry"

  @chat_tasks ["chat-completion", "completions", "text-generation"]
  @lookup_suffixes ["-instruct"]

  @azure_providers [:azure, :azure_cognitive_services]

  @doc "Index cached Azure model entries by the names used for protocol lookup."
  @spec build_lookup() :: %{String.t() => atom()}
  def build_lookup do
    case File.read(cache_path()) do
      {:ok, bin} ->
        case Jason.decode(bin) do
          {:ok, models} ->
            build_lookup_from_models(models)

          {:error, err} ->
            Logger.warning("Failed to decode Azure Foundry cache: #{inspect(err)}")
            %{}
        end

      {:error, :enoent} ->
        Logger.debug("No Azure Foundry cache found, wire protocol lookup will be empty")
        %{}

      {:error, reason} ->
        Logger.warning("Failed to read Azure Foundry cache: #{inspect(reason)}")
        %{}
    end
  end

  @doc "Add wire protocol metadata to matching Azure models from the local cache."
  @spec enrich_models([map()]) :: [map()]
  def enrich_models(models) when is_list(models) do
    lookup = build_lookup()

    if map_size(lookup) == 0 do
      models
    else
      Enum.map(models, &enrich_model(&1, lookup))
    end
  end

  defp enrich_model(%{provider: provider, extra: %{wire_protocol: _}} = model, _lookup)
       when provider in @azure_providers,
       do: model

  defp enrich_model(%{provider: provider} = model, lookup)
       when provider in @azure_providers do
    set_wire_protocol(model, lookup)
  end

  defp enrich_model(model, _lookup), do: model

  defp set_wire_protocol(%{id: model_id} = model, lookup) do
    case resolve_wire_protocol(model_id, lookup) do
      nil ->
        model

      protocol ->
        extra = Map.get(model, :extra) || %{}
        Map.put(model, :extra, Map.put(extra, :wire_protocol, protocol))
    end
  end

  defp resolve_wire_protocol(model_id, lookup) do
    model_id
    |> lookup_candidates()
    |> Enum.find_value(&Map.get(lookup, &1))
  end

  @date_suffix ~r/-\d{4}-\d{2}-\d{2}$/

  defp strip_date_suffix(model_id) do
    Regex.replace(@date_suffix, model_id, "")
  end

  defp lookup_candidates(model_id) do
    canonical_id = strip_date_suffix(model_id)

    [model_id, canonical_id]
    |> Enum.flat_map(fn candidate ->
      [candidate | Enum.map(@lookup_suffixes, &"#{candidate}#{&1}")]
    end)
    |> Enum.uniq()
  end

  defp build_lookup_from_models(models) do
    Enum.reduce(models, %{}, fn model, acc ->
      name = model_name(model)
      tasks = get_in(model, ["annotations", "systemCatalogData", "inferenceTasks"]) || []

      case derive_wire_protocol(tasks) do
        nil -> acc
        protocol -> Map.put(acc, name, protocol)
      end
    end)
  end

  defp model_name(model) do
    model
    |> get_in(["annotations", "name"])
    |> to_string()
    |> String.downcase()
  end

  defp derive_wire_protocol(tasks) do
    cond do
      "messages" in tasks -> :anthropic_messages
      "responses" in tasks -> :openai_responses
      Enum.any?(tasks, &(&1 in @chat_tasks)) -> :openai_completion
      true -> nil
    end
  end

  @doc false
  @spec cache_path() :: Path.t()
  def cache_path do
    cache_dir = Application.get_env(:llm_db, :azure_foundry_cache_dir, @default_cache_dir)
    Path.join(cache_dir, "#{@cache_id}.json")
  end
end
