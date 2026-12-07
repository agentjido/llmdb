defmodule LLMDB.Runtime do
  @moduledoc """
  Runtime configuration compilation for consumer applications.

  Phase 2 of LLMDB: Compile runtime configuration by merging application
  environment config with per-call options, enabling consumers to:
  - Filter models by provider/model patterns (allow/deny)
  - Define provider preferences
  - Add custom providers/models

  This module handles the consumer-facing runtime configuration that gets
  applied when loading the packaged snapshot into the catalog.

  ## Example

      # Compile runtime config from app env + per-call opts
      runtime = LLMDB.Runtime.compile(
        allow: [:openai, :anthropic],
        custom: %{
          providers: [%{id: :myprov, name: "My Provider"}],
          models: [%{provider: :myprov, id: "my-model", capabilities: %{chat: true}}]
        }
      )

      # Runtime config can then be used to filter and customize the catalog
  """

  alias LLMDB.Config

  @doc """
  Compiles runtime configuration by merging app env and per-call options.

  Merges application environment configuration (from `config :llm_db, ...`) with
  options passed at load time, normalizes the configuration, and compiles filters.

  ## Parameters

  - `opts` - Keyword list of per-call options that override app env:
    - `:allow` - `:all`, list of providers `[:openai]`, or map `%{openai: :all | [patterns]}`
    - `:deny` - List of providers `[:provider]` or map `%{provider: [patterns]}`
    - `:prefer` - List of provider atoms in preference order
    - `:custom` - Map with provider IDs as keys, provider configs (with models) as values
    - `:provider_ids` - Optional list of known provider IDs for validation
    - `:runtime_overrides` - Map with optional `:filter` and `:prefer` keys.
      Top-level options take precedence when both forms set the same value.

  ## Returns

  Map with compiled runtime configuration:
  - `:filters` - Compiled allow/deny patterns
  - `:prefer` - Provider preference list
  - `:custom` - Normalized custom providers/models (%{providers: [...], models: [...]})
  - `:unknown` - List of unknown providers in filters (for warnings)

  ## Examples

      # Simple provider allow list
      runtime = Runtime.compile(allow: [:openai, :anthropic])
      runtime.filters.allow
      #=> %{openai: :all, anthropic: :all}

      # Provider allow list with model patterns
      runtime = Runtime.compile(
        allow: %{openai: ["gpt-4*"], anthropic: :all},
        deny: %{openai: ["gpt-4-0613"]}
      )

      # With custom providers
      runtime = Runtime.compile(
        custom: %{
          vllm: [
            name: "Local vLLM Provider",
            models: %{
              "llama-3" => %{capabilities: %{chat: true}}
            }
          ]
        }
      )
  """
  @spec compile(keyword()) :: map()
  def compile(opts \\ []) do
    # Get base config from app env
    base = Config.get()
    overrides = as_map(Keyword.get(opts, :runtime_overrides))
    filter = as_map(overrides[:filter])

    # Normalize and merge options
    allow = normalize_allow(Keyword.get(opts, :allow, Map.get(filter, :allow, base.allow)))
    deny = normalize_deny(Keyword.get(opts, :deny, Map.get(filter, :deny, base.deny)))
    prefer = Keyword.get(opts, :prefer, Map.get(overrides, :prefer, base.prefer)) || []
    custom = normalize_custom(Keyword.get(opts, :custom, base.custom))
    provider_ids = include_custom_provider_ids(Keyword.get(opts, :provider_ids), custom.providers)

    {filters, unknown: unknown} = Config.compile_filters(allow, deny, provider_ids)

    %{
      filters: filters,
      prefer: prefer,
      custom: custom,
      unknown: unknown,
      # Keep raw patterns for digest calculation
      raw_allow: allow,
      raw_deny: deny
    }
  end

  # Private helpers

  defp as_map(value) when is_map(value), do: value
  defp as_map(_value), do: %{}

  # Normalize :allow from various formats to canonical form
  defp normalize_allow(:all), do: :all

  defp normalize_allow(allow) when is_list(allow) do
    # Convert [:openai, :anthropic] to %{openai: :all, anthropic: :all}
    Map.new(allow, fn provider -> {provider, :all} end)
  end

  defp normalize_allow(allow) when is_map(allow), do: allow
  defp normalize_allow(nil), do: :all

  # Normalize :deny from various formats to canonical form
  defp normalize_deny(deny) when is_list(deny) do
    # Convert [:openai] to %{openai: :all}
    Map.new(deny, fn provider -> {provider, :all} end)
  end

  defp normalize_deny(deny) when is_map(deny), do: deny
  defp normalize_deny(nil), do: %{}

  # Normalize custom overlay from new format to internal format
  # New format: %{provider_id: [name: "...", models: %{id => config}]}
  # Internal format: %{providers: [...], models: [...]}
  defp normalize_custom(custom) when is_map(custom) and map_size(custom) > 0 do
    {providers, models} =
      Enum.reduce(custom, {[], []}, fn {provider_id, provider_config},
                                       {acc_providers, acc_models} ->
        # Normalize provider_id to atom
        provider_atom =
          case provider_id do
            id when is_atom(id) -> id
            id when is_binary(id) -> String.to_atom(id)
          end

        # Extract provider fields (only include non-nil values)
        provider_map =
          %{id: provider_atom}
          |> maybe_put(:name, Keyword.get(provider_config, :name))
          |> maybe_put(:base_url, Keyword.get(provider_config, :base_url))
          |> maybe_put(:env, Keyword.get(provider_config, :env))
          |> maybe_put(:config_schema, Keyword.get(provider_config, :config_schema))
          |> maybe_put(:doc, Keyword.get(provider_config, :doc))
          |> maybe_put(:pricing_defaults, Keyword.get(provider_config, :pricing_defaults))
          |> maybe_put(:runtime, Keyword.get(provider_config, :runtime))
          |> maybe_put(:catalog_only, Keyword.get(provider_config, :catalog_only))
          |> maybe_put(:extra, Keyword.get(provider_config, :extra))

        # Extract models
        provider_models =
          case Keyword.get(provider_config, :models) do
            models when is_map(models) ->
              Enum.map(models, fn {model_id, model_config} ->
                Map.merge(model_config, %{
                  id: model_id,
                  provider: provider_atom
                })
              end)

            _ ->
              []
          end

        {[provider_map | acc_providers], provider_models ++ acc_models}
      end)

    %{providers: Enum.reverse(providers), models: Enum.reverse(models)}
  end

  defp normalize_custom(_), do: %{providers: [], models: []}

  defp include_custom_provider_ids(nil, _custom_providers), do: nil

  defp include_custom_provider_ids(provider_ids, custom_providers) do
    custom_ids = Enum.map(custom_providers, & &1.id)
    Enum.uniq(provider_ids ++ custom_ids)
  end

  # Helper to conditionally add non-nil values to a map
  defp maybe_put(map, _key, nil), do: map
  defp maybe_put(map, key, value), do: Map.put(map, key, value)
end
