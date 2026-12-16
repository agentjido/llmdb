defmodule LLMDB.Merge do
  @moduledoc """
  Precedence-aware merging with exclude handling for LLM model data.

  Provides functions to merge providers, models, and arbitrary maps with
  configurable precedence rules. Handles excludes via exact match or glob patterns.
  """

  @continue_deep_merge {__MODULE__, :continue_deep_merge}

  defguardp is_pricing_pair(left, right)
            when is_map(left) and is_map(right) and
                   (is_map_key(left, :components) or is_map_key(right, :components))

  @type resolver3 :: (any(), any(), any() -> any())
  @typedoc "Return this marker from a resolver to continue merging the nested maps."
  @type continue_deep_merge :: {module(), :continue_deep_merge}

  @doc """
  Creates a configurable deep merge resolver function.

  Returns a 3-arity function that can be passed to `deep_merge/3`
  with customizable behavior for list and special key handling.

  ## Options

  - `:union_list_keys` - List of keys whose list values should be unioned (default: [])
  - `:preserve_empty_list_keys` - List of keys where empty list on right preserves left (default: [])

  Normalized `:pricing` maps merge components by ID unless the higher-precedence
  map explicitly uses `merge: "replace"`.

  ## Examples

      # Model merging with list unions
      resolver = Merge.resolver(union_list_keys: [:aliases, :tags])
      Merge.deep_merge(base, override, resolver)

      # Provider merging preserving exclude_models
      resolver = Merge.resolver(preserve_empty_list_keys: [:exclude_models])
      Merge.deep_merge(base, override, resolver)
  """
  @spec resolver(keyword()) :: resolver3()
  def resolver(opts \\ []) do
    union_keys = Keyword.get(opts, :union_list_keys, [])
    preserve_empty_keys = Keyword.get(opts, :preserve_empty_list_keys, [])

    fn
      :pricing, left, right when is_pricing_pair(left, right) ->
        merge_pricing(left, right)

      key, left, right when is_list(left) and is_list(right) ->
        cond do
          key in union_keys -> union_unique(left, right)
          key in preserve_empty_keys and right == [] -> left
          true -> right
        end

      _key, left, right when is_map(left) and is_map(right) ->
        continue_deep_merge()

      _key, left, nil ->
        left

      _key, _left, right ->
        right
    end
  end

  @doc false
  @spec continue_deep_merge() :: continue_deep_merge()
  def continue_deep_merge, do: @continue_deep_merge

  @doc """
  Deep merges two maps with conflict resolution delegated to a 3-arity resolver.

  The resolver receives the current key, left value, and right value. Returning
  `continue_deep_merge()` for a map conflict recursively merges the nested maps.
  """
  @spec deep_merge(any(), any(), resolver3()) :: any()
  def deep_merge(left, right, resolver)
      when is_map(left) and is_map(right) and is_function(resolver, 3) do
    right = normalize_override(right)

    Map.merge(left, right, fn key, left_value, right_value ->
      resolve_merge_conflict(key, left_value, right_value, resolver)
    end)
  end

  def deep_merge(_left, right, resolver) when is_function(resolver, 3), do: right

  @doc """
  Merges two maps with precedence rules.

  - Scalar values: higher precedence wins
  - Maps: deep merge recursively
  - Lists: concat and de-dup by value
  - Pricing components: merge by ID, respecting an explicit `"replace"` mode
  - Higher precedence source always wins on scalars

  ## Examples

      iex> LLMDB.Merge.merge(%{a: 1}, %{b: 2}, :higher)
      %{a: 1, b: 2}

      iex> LLMDB.Merge.merge(%{a: 1}, %{a: 2}, :higher)
      %{a: 2}

      iex> LLMDB.Merge.merge(%{a: 1}, %{a: 2}, :lower)
      %{a: 1}

      iex> LLMDB.Merge.merge(%{a: %{b: 1}}, %{a: %{c: 2}}, :higher)
      %{a: %{b: 1, c: 2}}

      iex> LLMDB.Merge.merge(%{a: [1, 2]}, %{a: [2, 3]}, :higher)
      %{a: [1, 2, 3]}
  """
  @spec merge(map(), map(), :higher | :lower) :: map()
  def merge(base, override, precedence) when is_map(base) and is_map(override) do
    case precedence do
      :higher -> deep_merge(base, override, precedence_resolver(:higher))
      :lower -> deep_merge(base, override, precedence_resolver(:lower))
    end
  end

  @doc """
  Merges two provider lists by :id key.

  Higher precedence (override) wins on conflicts.

  ## Examples

      iex> base = [%{id: :openai, name: "OpenAI"}]
      iex> override = [%{id: :openai, name: "OpenAI Updated"}, %{id: :anthropic, name: "Anthropic"}]
      iex> result = LLMDB.Merge.merge_providers(base, override)
      iex> Enum.sort_by(result, & &1.id)
      [%{id: :anthropic, name: "Anthropic"}, %{id: :openai, name: "OpenAI Updated"}]
  """
  @spec merge_providers([map()], [map()]) :: [map()]
  def merge_providers(base_providers, override_providers)
      when is_list(base_providers) and is_list(override_providers) do
    base_map = Map.new(base_providers, fn p -> {Map.get(p, :id), p} end)
    override_map = Map.new(override_providers, fn p -> {Map.get(p, :id), p} end)

    Map.merge(base_map, override_map, fn _id, base_provider, override_provider ->
      deep_merge(
        base_provider,
        override_provider,
        resolver(
          union_list_keys: [:exclude_models],
          preserve_empty_list_keys: [:exclude_models]
        )
      )
    end)
    |> Map.values()
  end

  @doc """
  Merges two model lists by {provider, id} identity, applying excludes.

  - Merge models by {provider, id} identity
  - Apply excludes: %{provider_atom => [patterns]} where patterns can be exact strings or globs with *
  - Compile glob patterns to regex once for performance
  - Higher precedence (override) wins on conflicts

  ## Examples

      iex> base = [%{id: "gpt-4", provider: :openai}]
      iex> override = [%{id: "gpt-4", provider: :openai, capabilities: %{tools: true}}]
      iex> LLMDB.Merge.merge_models(base, override, %{})
      [%{id: "gpt-4", provider: :openai, capabilities: %{tools: true}}]

      iex> base = [%{id: "gpt-4", provider: :openai}, %{id: "gpt-3", provider: :openai}]
      iex> excludes = %{openai: ["gpt-3"]}
      iex> LLMDB.Merge.merge_models(base, [], excludes)
      [%{id: "gpt-4", provider: :openai}]

      iex> base = [%{id: "gpt-4o-mini", provider: :openai}, %{id: "gpt-5-pro", provider: :openai}]
      iex> excludes = %{openai: ["gpt-5-*"]}
      iex> LLMDB.Merge.merge_models(base, [], excludes)
      [%{id: "gpt-4o-mini", provider: :openai}]
  """
  @spec merge_models([map()], [map()], map()) :: [map()]
  def merge_models(base_models, override_models, excludes)
      when is_list(base_models) and is_list(override_models) and is_map(excludes) do
    base_map = Map.new(base_models, fn m -> {{Map.get(m, :provider), Map.get(m, :id)}, m} end)

    override_map =
      Map.new(override_models, fn m -> {{Map.get(m, :provider), Map.get(m, :id)}, m} end)

    Map.merge(base_map, override_map, fn _identity, base_model, override_model ->
      deep_merge(base_model, override_model, precedence_resolver(:higher))
    end)
    |> Map.values()
    |> exclude_models(excludes)
  end

  @doc false
  @spec exclude_models([map()], map()) :: [map()]
  def exclude_models(models, excludes) do
    compiled_excludes = compile_excludes(excludes)

    Enum.reject(models, fn model ->
      provider = Map.get(model, :provider)
      model_id = Map.get(model, :id)
      patterns = Map.get(compiled_excludes, provider, [])
      matches_exclude?(model_id, patterns)
    end)
  end

  @doc """
  Merges two lists of maps by a shared ID key.

  Keeps the base list order, overrides items with matching IDs from the override list,
  and appends override-only items in their original order.

  Used by `LLMDB.Pricing` to merge pricing components from provider defaults
  with model-specific overrides.

  ## Parameters

  - `base_list` - The base list of maps (order preserved)
  - `override_list` - Maps that override or extend the base list
  - `id_key` - The key to match on (default: `:id`). Supports both atom and string keys.

  ## Examples

      # Override matching items, preserve order
      iex> base = [%{id: "a", value: 1}, %{id: "b", value: 2}]
      iex> override = [%{id: "b", value: 20}]
      iex> LLMDB.Merge.merge_list_by_id(base, override)
      [%{id: "a", value: 1}, %{id: "b", value: 20}]

      # Append new items from override
      iex> base = [%{id: "a", value: 1}]
      iex> override = [%{id: "b", value: 2}, %{id: "c", value: 3}]
      iex> LLMDB.Merge.merge_list_by_id(base, override)
      [%{id: "a", value: 1}, %{id: "b", value: 2}, %{id: "c", value: 3}]

      # Pricing component merge example
      iex> defaults = [%{id: "tool.search", rate: 10.0}, %{id: "tool.code", rate: 5.0}]
      iex> overrides = [%{id: "tool.search", rate: 0.0}]  # Free search
      iex> LLMDB.Merge.merge_list_by_id(defaults, overrides)
      [%{id: "tool.search", rate: 0.0}, %{id: "tool.code", rate: 5.0}]
  """
  @spec merge_list_by_id([map()], [map()], atom() | String.t()) :: [map()]
  def merge_list_by_id(base_list, override_list, id_key \\ :id)
      when is_list(base_list) and is_list(override_list) do
    base_ids =
      base_list
      |> Enum.map(&list_item_id(&1, id_key))
      |> MapSet.new()

    overrides =
      override_list
      |> Enum.reduce(%{}, fn item, acc ->
        Map.put(acc, list_item_id(item, id_key), item)
      end)

    merged =
      Enum.map(base_list, fn item ->
        Map.get(overrides, list_item_id(item, id_key), item)
      end)

    extras =
      Enum.filter(override_list, fn item ->
        id = list_item_id(item, id_key)
        not MapSet.member?(base_ids, id)
      end)

    merged ++ extras
  end

  defp list_item_id(item, id_key) when is_map(item) and is_atom(id_key) do
    Map.get(item, id_key) || Map.get(item, Atom.to_string(id_key))
  end

  defp list_item_id(item, id_key) when is_map(item) and is_binary(id_key) do
    Map.get(item, id_key) || map_get_existing_atom(item, id_key)
  end

  defp map_get_existing_atom(item, key) do
    case to_existing_atom(key) do
      {:ok, atom} -> Map.get(item, atom)
      :error -> nil
    end
  end

  defp to_existing_atom(key) do
    try do
      {:ok, String.to_existing_atom(key)}
    rescue
      ArgumentError -> :error
    end
  end

  @doc """
  Compiles exclude patterns to regex for performance.

  Converts a map of %{provider => [patterns]} to %{provider => [compiled_patterns]}
  where each pattern is either kept as a string (for exact match) or compiled to regex (for globs).

  ## Examples

      iex> result = LLMDB.Merge.compile_excludes(%{openai: ["gpt-3", "gpt-5-*"]})
      iex> [exact, pattern] = result.openai
      iex> exact
      "gpt-3"
      iex> Regex.match?(pattern, "gpt-5-pro")
      true
  """
  @spec compile_excludes(map()) :: map()
  def compile_excludes(excludes) when is_map(excludes) do
    Map.new(excludes, fn {provider, patterns} ->
      compiled =
        Enum.map(patterns, fn pattern ->
          if String.contains?(pattern, "*") do
            compile_pattern(pattern)
          else
            pattern
          end
        end)

      {provider, compiled}
    end)
  end

  @doc """
  Converts a glob pattern to an anchored regex.

  - "*" becomes ".*"
  - Escape other regex special chars
  - Anchor with ^ and $

  ## Examples

      iex> pattern = LLMDB.Merge.compile_pattern("gpt-*")
      iex> Regex.match?(pattern, "gpt-4")
      true

      iex> pattern = LLMDB.Merge.compile_pattern("gpt-5-*-mini")
      iex> Regex.match?(pattern, "gpt-5-turbo-mini")
      true
  """
  @spec compile_pattern(String.t()) :: Regex.t()
  def compile_pattern(pattern) when is_binary(pattern) do
    escaped = Regex.escape(pattern)
    regex_pattern = String.replace(escaped, "\\*", ".*")
    Regex.compile!("^#{regex_pattern}$")
  end

  @doc """
  Checks if a model_id matches any exclude pattern.

  Patterns can be exact strings or compiled regexes.

  ## Examples

      iex> LLMDB.Merge.matches_exclude?("gpt-4", ["gpt-3", "gpt-5"])
      false

      iex> LLMDB.Merge.matches_exclude?("gpt-3", ["gpt-3", "gpt-5"])
      true

      iex> LLMDB.Merge.matches_exclude?("gpt-5-pro", [~r/^gpt-5-.*$/])
      true

      iex> LLMDB.Merge.matches_exclude?("gpt-4", [~r/^gpt-5-.*$/])
      false
  """
  @spec matches_exclude?(String.t() | nil, [String.t() | Regex.t()]) :: boolean()
  def matches_exclude?(nil, _patterns), do: false

  def matches_exclude?(model_id, patterns) when is_binary(model_id) and is_list(patterns) do
    Enum.any?(patterns, fn
      pattern when is_binary(pattern) -> model_id == pattern
      %Regex{} = pattern -> Regex.match?(pattern, model_id)
    end)
  end

  # Private helpers

  defp precedence_resolver(:higher) do
    fn
      :pricing, left, right when is_pricing_pair(left, right) ->
        merge_pricing(left, right)

      _key, left, right when is_map(left) and is_map(right) ->
        continue_deep_merge()

      _key, left, right when is_list(left) and is_list(right) ->
        union_unique(left, right)

      _key, _left, right ->
        right
    end
  end

  defp precedence_resolver(:lower) do
    fn
      :pricing, left, right when is_pricing_pair(left, right) ->
        merge_pricing(right, left)

      _key, left, right when is_map(left) and is_map(right) ->
        continue_deep_merge()

      _key, left, right when is_list(left) and is_list(right) ->
        union_unique(left, right)

      _key, left, _right ->
        left
    end
  end

  # Normalized pricing maps use component IDs as identities at both build and
  # runtime. Replace whole matching components so obsolete conditions cannot leak
  # into a higher-precedence rate; preserve unrelated API rates and modifiers.
  defp merge_pricing(_left, %{merge: mode} = right) when mode in ["replace", :replace], do: right

  defp merge_pricing(left, right) do
    components = merge_list_by_id(Map.get(left, :components, []), Map.get(right, :components, []))

    left
    |> Map.merge(right)
    |> Map.put(:components, components)
  end

  defp union_unique(left, right) when is_list(left) and is_list(right) do
    (left ++ right) |> Enum.uniq()
  end

  defp resolve_merge_conflict(key, left, right, resolver) do
    case resolver.(key, left, right) do
      @continue_deep_merge when is_map(left) and is_map(right) ->
        deep_merge(left, right, resolver)

      @continue_deep_merge ->
        right

      resolved ->
        resolved
    end
  end

  defp normalize_override(%{__struct__: struct} = override)
       when struct in [LLMDB.Model, LLMDB.Provider] do
    override
    |> Map.from_struct()
    |> Enum.reject(fn {_key, value} -> is_nil(value) end)
    |> Map.new()
  end

  defp normalize_override(map) when is_map(map), do: map
end
