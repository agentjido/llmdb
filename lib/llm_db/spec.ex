defmodule LLMDB.Spec do
  @moduledoc """
  Canonical "provider:model" spec parsing and resolution.

  This module provides functions to parse and resolve model specifications in various formats,
  including "provider:model" strings, "model@provider" strings (filename-safe), tuples,
  and bare model IDs with provider scope.

  ## String Formats

  Two string formats are supported:

  - `"provider:model"` - Traditional colon separator (default)
  - `"model@provider"` - Email-like format, filesystem-safe for filenames

  Both formats parse to the same internal representation and can be used interchangeably.
  The @ format is recommended when model specs are used in filenames, CI artifact names,
  or other filesystem contexts.

  ## Amazon Bedrock Inference Profiles

  For Amazon Bedrock models, inference profile IDs with region prefixes (us., eu., ap., apac., ca.,
  au., jp., us-gov., global.) are supported. A regional catalog entry supplies its own metadata
  and pricing. If no regional entry exists, lookup can use an alias or the base model, while
  preserving the region prefix in the returned model ID. For example:

      iex> LLMDB.Spec.resolve("amazon_bedrock:us.anthropic.claude-opus-4-1-20250805-v1:0")
      {:ok, {:amazon_bedrock, "us.anthropic.claude-opus-4-1-20250805-v1:0", %LLMDB.Model{}}}

  When the catalog has only the base entry "anthropic.claude-opus-4-1-20250805-v1:0", the lookup
  uses its metadata, but the returned model ID retains the "us." prefix for API routing purposes.
  """

  alias LLMDB.Generated.ProviderRegistry
  alias LLMDB.Model
  alias LLMDB.Normalize
  alias LLMDB.PackagedLookup

  require Logger

  @doc """
  Parses and validates a provider identifier.

  Accepts atom or binary input, normalizes to atom, and verifies the provider
  exists in the current catalog.

  ## Parameters

  - `input` - Provider identifier as atom or binary

  ## Returns

  - `{:ok, atom}` - Normalized provider atom if valid and exists in catalog
  - `{:error, :unknown_provider}` - Provider not found in catalog
  - `{:error, :bad_provider}` - Invalid provider format

  ## Examples

      iex> LLMDB.Spec.parse_provider(:openai)
      {:ok, :openai}

      iex> LLMDB.Spec.parse_provider("google-vertex")
      {:ok, :google_vertex}

      iex> LLMDB.Spec.parse_provider("nonexistent")
      {:error, :unknown_provider}
  """
  @spec parse_provider(atom() | binary()) ::
          {:ok, atom()} | {:error, :unknown_provider | :bad_provider}
  def parse_provider(input) do
    with {:ok, provider_atom} <- Normalize.normalize_provider_id(input),
         {:ok, _} <- verify_provider_exists(provider_atom) do
      {:ok, provider_atom}
    end
  end

  @doc """
  Parses a model specification string in either "provider:model" or "model@provider" format.

  Automatically detects the format based on separators present. Validates the provider
  exists in the catalog and checks for reserved characters in segments.

  ## Parameters

  - `spec` - String in "provider:model" or "model@provider" format, or a
    `{provider, model_id}` tuple whose provider is an atom or string.
    Use `"model:name"` to look up a local alias from the `:model_aliases` config.
  - `opts` - Keyword list with optional `:format` to explicitly specify format

  ## Options

  - `:format` - Explicitly specify the format as `:colon` or `:at`. Required when both separators present.

  ## Returns

  - `{:ok, {provider_atom, model_id}}` - Parsed and normalized spec
  - `{:error, :invalid_format}` - No valid separator found
  - `{:error, :ambiguous_format}` - Both separators present without explicit format
  - `{:error, :unknown_provider}` - Provider not found in catalog
  - `{:error, :bad_provider}` - Invalid provider format
  - `{:error, :invalid_chars}` - Reserved characters in provider or model segments
  - `{:error, :empty_segment}` - Provider or model segment is empty
  - `{:error, {:unknown_model_alias, name}}` - Local alias is missing
  - `{:error, {:invalid_model_alias, name, reason}}` - Local alias config or target is invalid

  ## Examples

      iex> LLMDB.Spec.parse_spec("openai:gpt-4")
      {:ok, {:openai, "gpt-4"}}

      iex> LLMDB.Spec.parse_spec("gpt-4@openai")
      {:ok, {:openai, "gpt-4"}}

      iex> LLMDB.Spec.parse_spec("google-vertex:gemini-pro")
      {:ok, {:google_vertex, "gemini-pro"}}

      iex> LLMDB.Spec.parse_spec("provider:model@ambiguous", format: :colon)
      {:ok, {:provider, "model@ambiguous"}}

      iex> LLMDB.Spec.parse_spec("gpt-4")
      {:error, :invalid_format}
  """
  @spec parse_spec(String.t() | {atom() | String.t(), String.t()}, keyword()) ::
          {:ok, {atom(), String.t()}}
          | {:error,
             :invalid_format
             | :ambiguous_format
             | :unknown_provider
             | :bad_provider
             | :invalid_chars
             | :empty_segment
             | {:unknown_model_alias, String.t()}
             | {:invalid_model_alias, String.t(), term()}}
  def parse_spec(input, opts \\ []) do
    parse_lookup_spec(input, opts, &parse_provider/1)
  end

  @doc false
  @spec parse_spec(String.t() | {atom() | String.t(), String.t()}, keyword(), (String.t() ->
                                                                                 {:ok, atom()}
                                                                                 | {:error,
                                                                                    term()})) ::
          {:ok, {atom(), String.t()}} | {:error, term()}
  def parse_spec(input, opts, provider_lookup) when is_function(provider_lookup, 1) do
    parse_lookup_spec(input, opts, provider_lookup)
  end

  @doc false
  @spec parse_registered_spec(String.t() | {atom() | String.t(), String.t()}) ::
          {:ok, {atom(), String.t()}} | {:error, term()}
  def parse_registered_spec(input) do
    parse_spec_with(input, [], &parse_registered_provider/1)
  end

  defp parse_registered_provider(input) do
    with {:ok, atom} <- Normalize.normalize_provider_id(input),
         {:ok, ^atom} <- ProviderRegistry.fetch(Atom.to_string(atom)) do
      {:ok, atom}
    else
      :error -> {:error, :unknown_provider}
      error -> error
    end
  end

  defp parse_lookup_spec("model:" <> name = spec, opts, lookup) do
    cond do
      String.contains?(name, [":", "@"]) -> parse_spec_with(spec, opts, lookup)
      String.trim(name) == "" -> {:error, :empty_segment}
      true -> parse_model_alias(String.trim(name), lookup)
    end
  end

  defp parse_lookup_spec(spec, opts, lookup), do: parse_spec_with(spec, opts, lookup)

  defp parse_model_alias(name, lookup) do
    case Application.get_env(:llm_db, :model_aliases, %{}) do
      %{^name => target} when is_binary(target) ->
        case parse_spec_with(target, [], lookup) do
          {:ok, _} = result -> result
          {:error, reason} -> {:error, {:invalid_model_alias, name, reason}}
        end

      %{^name => _} ->
        {:error, {:invalid_model_alias, name, :invalid_format}}

      aliases when is_map(aliases) ->
        {:error, {:unknown_model_alias, name}}

      _ ->
        {:error, {:invalid_model_alias, name, :invalid_config}}
    end
  end

  defp parse_spec_with({provider, model_id}, _opts, _lookup)
       when is_atom(provider) and is_binary(model_id) do
    {:ok, {provider, model_id}}
  end

  defp parse_spec_with({provider, model_id}, _opts, lookup)
       when is_binary(provider) and is_binary(model_id) do
    with {:ok, provider_atom} <- lookup.(provider) do
      {:ok, {provider_atom, model_id}}
    end
  end

  defp parse_spec_with(spec, opts, lookup) when is_binary(spec) do
    has_colon = String.contains?(spec, ":")
    has_at = String.contains?(spec, "@")

    case {has_colon, has_at, Keyword.get(opts, :format)} do
      {true, true, nil} ->
        parse_mixed_format(spec, lookup)

      {true, true, :colon} ->
        parse_colon_format(spec, lookup)

      {true, true, :at} ->
        parse_at_format(spec, lookup)

      {true, false, _} ->
        parse_colon_format(spec, lookup)

      {false, true, _} ->
        parse_at_format(spec, lookup)

      {false, false, _} ->
        {:error, :invalid_format}
    end
  end

  @doc """
  Parses a model specification string, raising on error.

  Same as `parse_spec/2` but raises `ArgumentError` instead of returning error tuple.

  ## Examples

      iex> LLMDB.Spec.parse_spec!("openai:gpt-4")
      {:openai, "gpt-4"}

      iex> LLMDB.Spec.parse_spec!("gpt-4@openai")
      {:openai, "gpt-4"}
  """
  @spec parse_spec!(String.t() | {atom(), String.t()}, keyword()) :: {atom(), String.t()}
  def parse_spec!(input, opts \\ []) do
    case parse_spec(input, opts) do
      {:ok, result} ->
        result

      {:error, reason} ->
        raise ArgumentError,
              "invalid model spec: #{inspect(input)} (#{inspect(reason)})"
    end
  end

  @doc """
  Formats a model specification as a string.

  Converts a {provider, model_id} tuple to string format. The output format can be
  controlled via the `format` parameter or falls back to the application config
  `:llm_db, :model_spec_format` (default: `:provider_colon_model`).

  ## Parameters

  - `spec` - {provider_atom, model_id} tuple
  - `format` - Optional format override (atom)

  ## Supported Formats

  - `:provider_colon_model` - "provider:model" (default)
  - `:model_at_provider` - "model@provider" (filename-safe)
  - `:filename_safe` - alias for `:model_at_provider`
  - `:colon` and `:at` - the `parse_spec/2` names for the same two formats

  ## Examples

      iex> LLMDB.Spec.format_spec({:openai, "gpt-4"})
      "openai:gpt-4"

      iex> LLMDB.Spec.format_spec({:openai, "gpt-4"}, :model_at_provider)
      "gpt-4@openai"

      iex> LLMDB.Spec.format_spec({:openai, "gpt-4o-mini"}, :filename_safe)
      "gpt-4o-mini@openai"
  """
  @spec format_spec({atom(), String.t()}, atom() | nil) :: String.t()
  def format_spec({provider, model_id}, format \\ nil)
      when is_atom(provider) and is_binary(model_id) do
    actual_format =
      format || Application.get_env(:llm_db, :model_spec_format, :provider_colon_model)

    case actual_format do
      format when format in [:provider_colon_model, :colon] ->
        "#{provider}:#{model_id}"

      format when format in [:model_at_provider, :filename_safe, :at] ->
        "#{model_id}@#{provider}"

      other ->
        raise ArgumentError, "unknown format #{inspect(other)}"
    end
  end

  @doc """
  Builds a model specification string from various inputs.

  Accepts strings (in any supported format) or tuples and outputs a string
  in the desired format.

  ## Parameters

  - `input` - Model spec as string or tuple
  - `opts` - Keyword list with optional `:format` for output format

  ## Examples

      iex> LLMDB.Spec.build_spec("openai:gpt-4", format: :filename_safe)
      "gpt-4@openai"

      iex> LLMDB.Spec.build_spec({:openai, "gpt-4"}, format: :model_at_provider)
      "gpt-4@openai"
  """
  @spec build_spec(String.t() | {atom(), String.t()}, keyword()) :: String.t()
  def build_spec(input, opts \\ []) do
    spec = normalize_spec(input)
    format_spec(spec, Keyword.get(opts, :format))
  end

  @doc """
  Normalizes a model specification to tuple format.

  Accepts either a string (in any supported format) or a tuple and returns
  a normalized {provider, model_id} tuple.

  ## Examples

      iex> LLMDB.Spec.normalize_spec("openai:gpt-4")
      {:openai, "gpt-4"}

      iex> LLMDB.Spec.normalize_spec("gpt-4@openai")
      {:openai, "gpt-4"}

      iex> LLMDB.Spec.normalize_spec({:openai, "gpt-4"})
      {:openai, "gpt-4"}
  """
  @spec normalize_spec(String.t() | {atom(), String.t()}) :: {atom(), String.t()}
  def normalize_spec({provider, model_id}) when is_atom(provider) and is_binary(model_id) do
    {provider, model_id}
  end

  def normalize_spec(input) when is_binary(input) do
    parse_spec!(input)
  end

  # Private parsing helpers

  defp parse_colon_format(spec, lookup) do
    case String.split(spec, ":", parts: 2) do
      [provider_str, model_id] ->
        with {:ok, _} <- validate_provider_segment(provider_str),
             {:ok, _} <- validate_model_segment(model_id, :colon),
             {:ok, provider_atom} <- lookup.(provider_str) do
          {:ok, {provider_atom, String.trim(model_id)}}
        end

      _ ->
        {:error, :invalid_format}
    end
  end

  defp parse_at_format(spec, lookup) do
    case String.split(spec, "@", parts: 2) do
      [model_id, provider_str] ->
        with {:ok, _} <- validate_model_segment(model_id, :at),
             {:ok, _} <- validate_provider_segment(provider_str),
             {:ok, provider_atom} <- lookup.(provider_str) do
          {:ok, {provider_atom, String.trim(model_id)}}
        end

      _ ->
        {:error, :invalid_format}
    end
  end

  defp validate_provider_segment(segment) do
    trimmed = String.trim(segment)

    cond do
      trimmed == "" ->
        {:error, :empty_segment}

      String.contains?(segment, ":") ->
        {:error, :invalid_chars}

      String.contains?(segment, "@") ->
        {:error, :invalid_chars}

      true ->
        {:ok, segment}
    end
  end

  defp parse_mixed_format(spec, lookup) do
    [_, provider_part] = String.split(spec, "@", parts: 2)

    case lookup.(provider_part) do
      {:ok, provider} -> parse_at_format(spec, fn _ -> {:ok, provider} end)
      {:error, _} -> parse_colon_format(spec, lookup)
    end
  end

  defp validate_model_segment(segment, _format) do
    if String.trim(segment) == "", do: {:error, :empty_segment}, else: {:ok, segment}
  end

  @doc """
  Resolves a model specification to a canonical model record.

  Accepts multiple input formats:
  - "provider:model" string
  - "model@provider" string
  - {provider, model_id} tuple with an atom or string provider
  - Bare "model" string with opts[:scope] = provider_atom

  Handles alias resolution and validates the model exists in the catalog.

  ## Parameters

  - `input` - Model specification in one of the supported formats
  - `opts` - Keyword list with optional `:scope` for bare model resolution

  ## Returns

  - `{:ok, {provider, canonical_id, Model.t()}}` - Resolved model
  - `{:error, :unknown_provider}` - Provider not in the catalog
  - `{:error, :not_found}` - Model doesn't exist
  - `{:error, :ambiguous}` - Bare model ID exists under multiple providers without scope
  - `{:error, :invalid_format}` - Malformed input
  - `{:error, term}` - Other parsing errors

  ## Examples

      iex> LLMDB.Spec.resolve("openai:gpt-4")
      {:ok, {:openai, "gpt-4", %LLMDB.Model{}}}

      iex> LLMDB.Spec.resolve({:openai, "gpt-4"})
      {:ok, {:openai, "gpt-4", %LLMDB.Model{}}}

      iex> LLMDB.Spec.resolve("gpt-4@openai")
      {:ok, {:openai, "gpt-4", %LLMDB.Model{}}}

      iex> LLMDB.Spec.resolve("gpt-4", scope: :openai)
      {:ok, {:openai, "gpt-4", %LLMDB.Model{}}}

      iex> LLMDB.Spec.resolve("gpt-4")
      {:error, :ambiguous}
  """
  @spec resolve(String.t() | {atom() | String.t(), String.t()}, keyword()) ::
          {:ok, {atom(), String.t(), Model.t()}} | {:error, term()}
  def resolve(input, opts \\ [])

  def resolve(spec, opts) when is_binary(spec) do
    case {String.contains?(spec, ":"), String.contains?(spec, "@"), opts[:scope]} do
      {true, _, _} ->
        qualified(spec)

      {false, _, provider} when is_atom(provider) and not is_nil(provider) ->
        scoped(provider, spec)

      {false, _, _} ->
        qualified_or_bare(spec)
    end
  end

  def resolve({provider, model_id}, _opts)
      when is_binary(model_id) and
             (is_atom(provider) or is_binary(provider)) do
    case qualified({provider, model_id}) do
      {:error, :unknown_provider} = error when is_atom(provider) ->
        warn_unknown_provider(provider, error)

      result ->
        result
    end
  end

  def resolve(_, _), do: {:error, :invalid_format}

  defp qualified(spec) do
    case PackagedLookup.resolve(spec, resolution: true) do
      {:error, {:not_found, _, _}} ->
        {:error, :not_found}

      result ->
        result
    end
  end

  # Earlier releases returned {:error, :not_found} for an unknown atom provider.
  # Warn callers that may still match the old value.
  defp warn_unknown_provider(provider, error) do
    Logger.warning(
      "LLMDB.Spec.resolve/2 returns {:error, :unknown_provider} for unknown provider " <>
        "#{inspect(provider)}. Earlier releases returned {:error, :not_found} " <>
        "for this call; match on :unknown_provider instead."
    )

    error
  end

  defp scoped(provider, spec) do
    case qualified({provider, spec}) do
      {:error, :not_found} ->
        scoped_fallback(spec)

      {:error, :unknown_provider} = error ->
        if String.contains?(spec, "@"),
          do: qualified(spec),
          else: warn_unknown_provider(provider, error)

      result ->
        result
    end
  end

  defp scoped_fallback(spec) do
    if String.contains?(spec, "@"), do: qualified(spec), else: {:error, :not_found}
  end

  defp qualified_or_bare(spec) do
    if String.contains?(spec, "@") do
      case qualified(spec) do
        {:error, _} = error -> bare_or_error(spec, error)
        result -> result
      end
    else
      PackagedLookup.resolve_bare(spec)
    end
  end

  defp bare_or_error(spec, error) do
    case PackagedLookup.resolve_bare(spec) do
      {:error, :not_found} -> error
      result -> result
    end
  end

  defp verify_provider_exists(provider_atom) do
    case PackagedLookup.resolve_provider(provider_atom) do
      {:ok, _provider} -> {:ok, provider_atom}
      {:error, :not_found} -> {:error, :unknown_provider}
      {:error, reason} -> raise LLMDB.LoadError, reason: reason
    end
  end

  @doc """
  Splits a declared provider prefix from a model ID.

  Uses the provider's `extra.model_id_prefixes` metadata from the loaded catalog.
  Amazon Bedrock retains its compatibility defaults when no override is declared.
  Returns `{base_id, prefix}` using the longest matching prefix. If the provider
  has no prefix rules or none matches, returns `{model_id, nil}` unchanged.
  """
  @spec strip_prefix(atom(), String.t()) :: {String.t(), String.t() | nil}
  defdelegate strip_prefix(provider, model_id), to: PackagedLookup
end
