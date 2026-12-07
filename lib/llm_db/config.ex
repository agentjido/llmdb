defmodule LLMDB.Config do
  @moduledoc """
  Configuration reading and normalization for LLMDB.

  Reads from Application environment and provides normalized config maps
  and compiled filter patterns.
  """

  alias LLMDB.Merge

  @doc """
  Returns normalized configuration map from Application environment.

  Reads `:llm_db` application config and normalizes with defaults.

  ## Configuration Format

      config :llm_db,
        allow: :all,  # or [:openai, :anthropic] or %{openai: ["gpt-4*"]}
        deny: %{},    # or [:provider] or %{provider: ["pattern"]}
        prefer: [:openai, :anthropic],
        custom: %{
          vllm: [
            name: "Local vLLM Provider",
            base_url: "http://localhost:8000/v1",
            models: %{
              "llama-3" => %{capabilities: %{chat: true}},
              "mistral-7b" => %{capabilities: %{chat: true, tools: %{enabled: true}}}
            }
          ],
          custom_provider: [
            name: "My Custom Provider",
            models: %{
              "model-1" => %{capabilities: %{chat: true}}
            }
          ]
        }

  Provider keys can be atoms or strings. Patterns support glob syntax with `*` wildcards.

  Custom providers are defined with provider ID as key, and a keyword list containing:
  - `:name` - Provider name (optional)
  - `:base_url` - Base URL for API (optional)
  - `:models` - Map of model ID to model config

  ## Returns

  A map with keys:
  - `:snapshot_source` - Snapshot source descriptor (default: `:packaged`)
  - `:allow` - Allow patterns (`:all` or `%{provider => [patterns]}`)
  - `:deny` - Deny patterns (`%{provider => [patterns]}`)
  - `:prefer` - List of preferred provider atoms
  - `:custom` - Custom providers map (provider_id => provider_config)
  """
  @spec get() :: map()
  def get do
    config = Application.get_all_env(:llm_db)

    # Support both new top-level keys and legacy :filter key
    filter = Keyword.get(config, :filter, %{}) || %{}
    allow = Keyword.get(config, :allow, Map.get(filter, :allow, :all))
    deny = Keyword.get(config, :deny, Map.get(filter, :deny, %{}))

    %{
      snapshot_source: Keyword.get(config, :snapshot_source, :packaged),
      allow: allow,
      deny: deny,
      prefer: Keyword.get(config, :prefer, []),
      custom: Keyword.get(config, :custom, %{})
    }
  end

  @doc """
  Compiles allow/deny filter patterns to regexes for performance.

  ## Parameters

  - `allow` - `:all` or `%{provider_atom => [pattern_strings]}`
  - `deny` - `%{provider_atom => [pattern_strings]}`
  - `known_providers` - Optional list of known provider atoms for validation (defaults to all existing atoms)

  Patterns support glob syntax with `*` wildcards via `LLMDB.Merge.compile_pattern/1`.

  Provider keys that don't correspond to existing atoms are silently ignored.

  Deny patterns always win over allow patterns.

  ## Returns

  `{%{allow: compiled_patterns, deny: compiled_patterns}, unknown_providers}`

  Where allow patterns are `:all`, `:none`, or
  `%{provider => :all | [%Regex{}]}`,
  and `unknown_providers` is a list of provider keys that were ignored.
  """
  @spec compile_filters(allow :: :all | map(), deny :: map(), known_providers :: [atom()] | nil) ::
          {%{allow: :all | :none | map(), deny: map()}, unknown: [term()]}
  def compile_filters(allow, deny, known_providers \\ nil) do
    {compiled_allow, unknown_allow} = compile_patterns(allow, known_providers)
    {compiled_deny, unknown_deny} = compile_patterns(deny, known_providers)

    compiled_allow =
      if is_map(allow) and map_size(allow) > 0 and compiled_allow == %{} do
        :none
      else
        compiled_allow
      end

    unknown = Enum.uniq(unknown_allow ++ unknown_deny)

    {
      %{
        allow: compiled_allow,
        deny: compiled_deny
      },
      [unknown: unknown]
    }
  end

  @doc false
  @spec apply_filters([map()], map()) :: [map()]
  def apply_filters(models, %{allow: allow, deny: deny}) do
    Enum.filter(models, fn model ->
      provider = model.provider
      model_id = model.id

      # Deny wins - check first
      deny_patterns = Map.get(deny, provider, [])

      if deny_patterns == :all or Merge.matches_exclude?(model_id, deny_patterns) do
        false
      else
        # Then check allow
        case allow do
          :all ->
            true

          :none ->
            false

          allow_map when is_map(allow_map) ->
            case Map.fetch(allow_map, provider) do
              {:ok, :all} -> true
              {:ok, []} -> false
              {:ok, allow_patterns} -> Merge.matches_exclude?(model_id, allow_patterns)
              :error -> map_size(allow_map) == 0
            end
        end
      end
    end)
  end

  # Private helpers

  defp compile_patterns(:all, _known_providers), do: {:all, []}

  defp compile_patterns(patterns, known_providers) when is_map(patterns) do
    {compiled, unknown} =
      Enum.reduce(patterns, {%{}, []}, fn {provider, patterns_list},
                                          {acc_compiled, acc_unknown} ->
        case resolve_provider_key(provider, known_providers) do
          {:ok, provider_atom} ->
            compiled = compile_provider_patterns(patterns_list, provider_atom)

            {Map.put(acc_compiled, provider_atom, compiled), acc_unknown}

          {:error, _reason} ->
            # Unknown provider - add to unknown list, don't compile
            {acc_compiled, [provider | acc_unknown]}
        end
      end)

    {compiled, Enum.reverse(unknown)}
  end

  defp compile_patterns(_, _known_providers), do: {%{}, []}

  defp compile_provider_patterns(:all, _provider), do: :all

  defp compile_provider_patterns(patterns, provider) do
    patterns
    |> List.wrap()
    |> Enum.map(fn
      %Regex{} = regex ->
        regex

      pattern when is_binary(pattern) ->
        Merge.compile_pattern(pattern)

      other ->
        raise ArgumentError,
              "llm_db: filter pattern must be string, Regex, or :all, got: #{inspect(other)} for provider #{inspect(provider)}"
    end)
  end

  defp resolve_provider_key(provider, known_providers) when is_atom(provider) do
    # If known_providers specified, validate; otherwise trust the atom
    if known_providers == nil or provider in known_providers do
      {:ok, provider}
    else
      {:error, :unknown}
    end
  end

  defp resolve_provider_key(provider, known_providers) when is_binary(provider) do
    # Try to convert string to existing atom only
    try do
      provider_atom = String.to_existing_atom(provider)

      # If known_providers specified, validate
      if known_providers == nil or provider_atom in known_providers do
        {:ok, provider_atom}
      else
        {:error, :unknown}
      end
    rescue
      ArgumentError ->
        # String doesn't correspond to an existing atom
        {:error, :not_existing_atom}
    end
  end

  defp resolve_provider_key(provider, _known_providers) do
    raise ArgumentError,
          "llm_db: filter provider keys must be atoms or strings, got: #{inspect(provider)}"
  end
end
