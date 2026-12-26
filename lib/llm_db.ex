defmodule LLMDB do
  @moduledoc """
  Fast, offline LLM model metadata catalog.

  Provides a simple, capability-aware API for querying LLM model metadata.
  Packaged lookups use a CDB index to read the relevant records from disk.

  ## Model Specs

  Model specifications can be expressed in multiple formats:
  - `"provider:model"` (e.g., `"openai:gpt-4o-mini"`) - Traditional colon format
  - `"model@provider"` (e.g., `"gpt-4o-mini@openai"`) - Filesystem-safe @ format
  - `{:provider, "model"}` (e.g., `{:openai, "gpt-4o-mini"}`) - Tuple format

  See the [Model Spec Formats](guides/model-spec-formats.md) guide for detailed information
  on when to use each format.

  ## Providers

  - `providers/0` - Get all providers as list of Provider structs
  - `provider/1` - Get a specific provider by ID

  ## Models

  - `models/0` - Get all models as list of Model structs
  - `models/1` - Get all models for a provider
  - `model/1` - Resolve a colon, @, or tuple model spec
  - `model/2` - Get a specific model by provider and ID
  - `model/3` - Get a canonical model with optional source revision

  ## Selection and Policy

  - `select/1` - Select first model matching capability requirements
  - `candidates/1` - Get all models matching capability requirements
  - `allowed?/1` - Check if the current filters allow a model
  - `capabilities/1` - Get capabilities map for a model

  ## Utilities

  - `parse/1,2` - Parse a model spec string (colon or @ format) into {provider, model_id} tuple
  - `parse!/1,2` - Parse a model spec string, raising on error
  - `format/1,2` - Format a {provider, model_id} tuple as a string
  - `build/1,2` - Build a spec string from various inputs, converting between formats

  ## Examples

      # Get all providers
      providers = LLMDB.providers()

      # Get a specific provider
      {:ok, provider} = LLMDB.provider(:openai)

      # Get all models for a provider
      models = LLMDB.models(:openai)

      # Get a specific model
      {:ok, model} = LLMDB.model(:openai, "gpt-4o-mini")

      # Parse spec and get model
      {:ok, model} = LLMDB.model("openai:gpt-4o-mini")

      # Select the first model that meets the requirements
      {:ok, {provider, model_id}} = LLMDB.select(
        require: [chat: true, tools: true],
        prefer: [:openai, :anthropic]
      )

      # Check if a model is allowed
      true = LLMDB.allowed?({:openai, "gpt-4o-mini"})
  """

  alias LLMDB.{Model, PackagedLookup, Provider, Query, Spec}

  require Logger

  @doc "Load the offline catalog with optional allow, deny, prefer and custom settings."
  @spec load(keyword()) :: {:ok, map()} | {:error, term()}
  defdelegate load(opts \\ []), to: LLMDB.Runtime.Catalog

  @doc "Load an empty catalog. Call load/1 to restore the packaged catalog."
  @spec load_empty(keyword()) :: {:ok, map()}
  defdelegate load_empty(opts \\ []), to: LLMDB.Runtime.Catalog

  @doc false
  defdelegate snapshot(), to: LLMDB.Runtime.Catalog, as: :current

  @doc false
  defdelegate epoch(), to: LLMDB.Runtime.Catalog

  @type provider :: atom()
  @type provider_input :: provider() | String.t()
  @type model_id :: String.t()
  @type catalog_revision :: %{snapshot_id: String.t(), generated_at: String.t() | nil}
  @type model_spec :: {provider(), model_id()} | String.t() | Model.t()

  # Providers

  @doc """
  Returns all providers as a list of Provider structs.

  Raises `LLMDB.LoadError` if the packaged catalog cannot be read.

  ## Examples

      providers = LLMDB.providers()
      #=> [%LLMDB.Provider{id: :anthropic, ...}, ...]
  """
  @spec providers() :: [Provider.t()]
  def providers do
    unwrap!(PackagedLookup.providers())
  end

  @doc """
  Returns a specific provider by ID.

  ## Parameters

  - `provider` - Provider atom (e.g., `:openai`) or provider name string
    (e.g., `"openai"`, `"google-vertex"`). Strings resolve through the packaged
    provider registry and never create atoms.

  ## Returns

  - `{:ok, provider}` - Provider found
  - `{:error, term}` - Provider not found

  ## Examples

      {:ok, provider} = LLMDB.provider(:openai)
  """
  @spec provider(provider_input()) :: {:ok, Provider.t()} | {:error, term()}
  def provider(provider) when is_atom(provider) or is_binary(provider) do
    PackagedLookup.resolve_provider(provider)
  end

  # Models

  @doc """
  Returns all models across all providers.

  Raises `LLMDB.LoadError` if the packaged catalog cannot be read.

  ## Examples

      models = LLMDB.models()
      #=> [%LLMDB.Model{}, ...]
  """
  @spec models() :: [Model.t()]
  def models do
    unwrap!(
      PackagedLookup.with_models(fn providers, models -> Enum.flat_map(providers, models) end)
    )
  end

  @doc """
  Returns all models for a specific provider.

  Raises `LLMDB.LoadError` if the packaged catalog cannot be read.

  ## Parameters

  - `provider` - Provider atom (e.g., `:openai`) or provider name string
    (e.g., `"openai"`). Strings never create atoms.

  ## Returns

  List of Model structs for the provider, or empty list if provider not found.

  ## Examples

      models = LLMDB.models(:openai)
      #=> [%LLMDB.Model{id: "gpt-4o", ...}, ...]
  """
  @spec models(provider_input()) :: [Model.t()]
  def models(provider) when is_binary(provider) do
    case LLMDB.Normalize.normalize_provider_id(provider) do
      {:ok, provider} -> models(provider)
      {:error, _} -> []
    end
  end

  def models(provider) when is_atom(provider) do
    unwrap!(PackagedLookup.with_models(fn _providers, models -> models.(provider) end))
  end

  @doc """
  Parses a model spec and returns the model.

  Supports "provider:model", "model@provider", and tuple formats. Tuple provider
  identifiers may be atoms or strings and are normalized through the same
  provider contract as string specs.

  ## Parameters

  - `spec` - A string spec or `{provider, model_id}` tuple

  ## Returns

  - `{:ok, model}` - Model found
  - `{:error, :unknown_provider}` - Provider not in the catalog, for every spec form
  - `{:error, :not_found}` - Known provider without the model
  - `{:error, term}` - Parse error

  ## Examples

      {:ok, model} = LLMDB.model("openai:gpt-4o-mini")
      {:ok, model} = LLMDB.model("gpt-4o-mini@openai")
      {:ok, model} = LLMDB.model({:openai, "gpt-4o-mini"})
      {:ok, model} = LLMDB.model({"openai", "gpt-4o-mini"})
      {:ok, model} = LLMDB.model("anthropic:claude-3-5-sonnet-20241022")
  """
  @spec model(String.t() | {provider_input(), model_id()}) ::
          {:ok, Model.t()} | {:error, term()}
  def model({provider, model_id})
      when (is_atom(provider) or is_binary(provider)) and is_binary(model_id) do
    read_model({provider, model_id})
  end

  def model(spec) when is_binary(spec), do: read_model(spec)

  @doc """
  Returns a specific model by provider and ID .

  The two-argument form also accepts a qualified spec and keyword options.
  Use `format: :colon` or `format: :at` to choose the spec separator.
  Use `request: true` to apply the provider request prefix and receive
  `{:error, {:not_found, provider, model_id}}` for a missing model of a known
  provider. An unknown provider returns `{:error, :unknown_provider}`.

  ## Parameters

  - `provider` - Provider atom (e.g., `:openai`)
  - `model_id` - Model ID string (e.g., `"gpt-4o-mini"`)

  ## Returns

  - `{:ok, model}` - Model found
  - `{:error, term}` - Model not found

  ## Examples

      {:ok, model} = LLMDB.model(:openai, "gpt-4o-mini")
  """
  @spec model(provider(), model_id()) :: {:ok, Model.t()} | {:error, term()}
  @spec model(String.t() | {provider_input(), model_id()}, keyword()) ::
          {:ok, Model.t()} | {:error, term()}
  def model(provider, id) when is_atom(provider) and is_binary(id),
    do: read_model({provider, id})

  def model(spec, opts)
      when (is_binary(spec) or is_tuple(spec)) and is_list(opts) do
    read_model(spec, Keyword.validate!(opts, [:format, request: false]))
  end

  defp read_model(spec, opts \\ []) do
    request? = Keyword.get(opts, :request, false)

    case PackagedLookup.resolve(spec, opts) do
      {:error, {:not_found, _, _}} when not request? ->
        {:error, :not_found}

      {:error, :unknown_provider} = error when is_tuple(spec) and is_atom(elem(spec, 0)) ->
        warn_unknown_provider(spec, request?)
        error

      result ->
        result
    end
  end

  # Earlier releases returned a not-found error for an unknown atom provider.
  # Warn callers that may still match the old value.
  defp warn_unknown_provider({provider, id}, request?) do
    previous =
      if request?, do: {:error, {:not_found, provider, id}}, else: {:error, :not_found}

    Logger.warning(
      "LLMDB.model returns {:error, :unknown_provider} for unknown provider " <>
        "#{inspect(provider)}. Earlier releases returned #{inspect(previous)} " <>
        "for this call; match on :unknown_provider instead."
    )
  end

  @doc "Returns the source revision of the offline catalog."
  @spec loaded_catalog_revision() :: catalog_revision()
  def loaded_catalog_revision, do: unwrap!(PackagedLookup.revision())

  @doc """
  Looks up a model by provider atom and ID with options.

  With `match: :exact`, looks up the exact canonical ID. Pass `:with_revision`
  to include its source revision and `catalog: :base` to search the bundled
  CDB only. A missing row of a known provider returns `{:error, :not_found}`;
  an unknown provider returns `{:error, :unknown_provider}`.

  Without `:match`, accepts the `model/2` lookup option `request: true` and
  behaves like `model({provider, id}, opts)`, resolving aliases and returning
  the request row.

      {:ok, row, revision} = LLMDB.model(:openai, "gpt-4o-mini", match: :exact, with_revision: true)
      {:ok, request_row} = LLMDB.model(:openai, "gpt-4o-mini", request: true)
  """
  @spec model(provider(), model_id(), keyword()) ::
          {:ok, Model.t()} | {:ok, Model.t(), catalog_revision()} | {:error, term()}
  def model(provider, id, opts) when is_atom(provider) and is_binary(id) do
    if opts != [] and Keyword.keys(opts) -- [:request] == [] do
      read_model({provider, id}, Keyword.validate!(opts, request: false))
    else
      exact_model(provider, id, opts)
    end
  end

  defp exact_model(provider, id, opts) do
    opts = Keyword.validate!(opts, [:match, catalog: :loaded, with_revision: false])

    unless opts[:match] == :exact and opts[:catalog] in [:loaded, :base] do
      raise ArgumentError, "expected match: :exact and catalog: :loaded or :base"
    end

    case PackagedLookup.exact_model(provider, id, opts) do
      {:error, :unknown_provider} = error ->
        warn_unknown_provider({provider, id}, false)
        error

      result ->
        result
    end
  end

  @doc """
  Fetches display and pricing metadata for an exact provider-model ID from LLMCatalog.

  This explicit HTTP request leaves the local catalog unchanged. Use `model/1`
  for offline lookups. Execution settings and provider URLs are outside this
  API. Configure the request timeout in milliseconds with `:timeout`.

      LLMDB.fetch_model({:openrouter, "openai/gpt-5.4"}, timeout: 5_000)
  """
  @spec fetch_model(String.t() | {provider_input(), model_id()}, keyword()) ::
          {:ok, Model.t()} | {:error, term()}
  def fetch_model(spec, opts \\ []), do: LLMDB.ModelMetadata.fetch(spec, opts)

  # Selection (delegated to Query)

  @doc """
  Selects the first model matching capability and sort requirements.

  Delegates to `LLMDB.Query.select/1`.

  ## Options

  - `:require` - Keyword list of required capabilities
  - `:forbid` - Keyword list of forbidden capabilities
  - `:prefer` - List of provider atoms in preference order
  - `:scope` - Either `:all` (default) or a specific provider atom
  - `:sort_by` - `:total_parameters`, `:active_parameters`, `:minimum_ram_gb`, or
    `:minimum_vram_gb` from optional `extra.llmfit` metadata
  - `:sort_order` - `:asc` (default) or `:desc`; models without a numeric value are last
  - `:architecture` - `:all` (default), `:dense`, `:moe`, or `:unknown`.
    Models without usable llmfit architecture metadata are `:unknown`.

  ## Returns

  - `{:ok, {provider, model_id}}` - First matching model
  - `{:error, :no_match}` - No models match the criteria

  ## Examples

      {:ok, {provider, model_id}} = LLMDB.select(
        require: [chat: true, tools: true],
        prefer: [:openai, :anthropic]
      )
  """
  @spec select() :: {:ok, {provider(), model_id()}} | {:error, :no_match}
  @spec select(keyword()) :: {:ok, {provider(), model_id()}} | {:error, :no_match}
  defdelegate select(opts \\ []), to: Query

  @doc """
  Returns all models matching capability and sort requirements.

  Delegates to `LLMDB.Query.candidates/1`.

  ## Options

  - `:require` - Keyword list of required capabilities
  - `:forbid` - Keyword list of forbidden capabilities
  - `:prefer` - List of provider atoms in preference order
  - `:scope` - Either `:all` (default) or a specific provider atom
  - `:sort_by` - `:total_parameters`, `:active_parameters`, `:minimum_ram_gb`, or
    `:minimum_vram_gb` from optional `extra.llmfit` metadata
  - `:sort_order` - `:asc` (default) or `:desc`; models without a numeric value are last
  - `:architecture` - `:all` (default), `:dense`, `:moe`, or `:unknown`.
    Models without usable llmfit architecture metadata are `:unknown`.

  ## Returns

  List of `{provider, model_id}` tuples matching the criteria.

  ## Examples

      candidates = LLMDB.candidates(
        require: [chat: true, tools: true],
        prefer: [:openai, :anthropic]
      )
  """
  @spec candidates() :: [{provider(), model_id()}]
  @spec candidates(keyword()) :: [{provider(), model_id()}]
  defdelegate candidates(opts \\ []), to: Query

  @doc """
  Gets capabilities for a model spec.

  Delegates to `LLMDB.Query.capabilities/1`.

  ## Parameters

  - `spec` - Either `{provider, model_id}` tuple, `"provider:model"` string, or `%Model{}` struct

  ## Examples

      caps = LLMDB.capabilities({:openai, "gpt-4o-mini"})
      #=> %{chat: true, tools: %{enabled: true, ...}, ...}
  """
  @spec capabilities(model_spec()) :: map() | nil
  defdelegate capabilities(spec), to: Query

  # Policy

  @doc """
  Returns true if the model is allowed by current filters.

  Resolves the spec like `model/1`, including aliases, and checks that the
  resolved row is visible in the filtered catalog.

  ## Parameters

  - `spec` - Either `%Model{}`, `{provider, model_id}` tuple, or `"provider:model"` string

  ## Returns

  `true` if the current filters allow the resolved model, `false` otherwise.
  A spec that is not a model, a 2-tuple or a string returns `false`. So does
  any lookup error, including an unreadable catalog; call `model/1` to see
  the reason.

  ## Examples

      true = LLMDB.allowed?({:openai, "gpt-4o-mini"})
      true = LLMDB.allowed?("openai:gpt-4o-mini")

      {:ok, model} = LLMDB.model(:openai, "gpt-4o-mini")
      true = LLMDB.allowed?(model)
  """
  @spec allowed?(model_spec()) :: boolean()
  def allowed?(%Model{provider: p, id: id}), do: allowed?({p, id})

  def allowed?({provider, id} = spec)
      when (is_atom(provider) or is_binary(provider)) and is_binary(id),
      do: match?({:ok, _}, PackagedLookup.resolve(spec, []))

  def allowed?(spec) when is_binary(spec), do: match?({:ok, _}, PackagedLookup.resolve(spec, []))
  def allowed?(_spec), do: false

  # Utilities

  @doc """
  Parses a model spec string into a {provider, model_id} tuple.

  Supports both "provider:model" (default) and "model@provider" (filename-safe) formats.
  Automatically detects the format based on separator present.

  ## Parameters

  - `spec` - String like `"openai:gpt-4o-mini"`, `"gpt-4o-mini@openai"`, or a tuple such as `{:openai, "gpt-4o-mini"}` or `{"openai", "gpt-4o-mini"}`
  - `opts` - Keyword list with optional `:format` to explicitly specify `:colon` or `:at`

  ## Returns

  - `{:ok, {provider, model_id}}` - Successfully parsed spec
  - `{:error, term}` - Invalid spec format

  ## Examples

      {:ok, {:openai, "gpt-4o-mini"}} = LLMDB.parse("openai:gpt-4o-mini")
      {:ok, {:openai, "gpt-4o-mini"}} = LLMDB.parse("gpt-4o-mini@openai")
      {:ok, {:anthropic, "claude-3-5-sonnet-20241022"}} = LLMDB.parse("anthropic:claude-3-5-sonnet-20241022")
      {:ok, {:openai, "gpt-4o"}} = LLMDB.parse({:openai, "gpt-4o"})
      {:ok, {:openai, "gpt-4o"}} = LLMDB.parse({"openai", "gpt-4o"})

      # With explicit format when ambiguous
      {:ok, {:openai, "model@test"}} = LLMDB.parse("openai:model@test", format: :colon)
  """
  @spec parse(String.t() | {provider_input(), model_id()}, keyword()) ::
          {:ok, {provider(), model_id()}} | {:error, term()}
  def parse(spec, opts \\ []), do: Spec.parse_spec(spec, opts)

  @doc """
  Parses a model spec string, raising on error.

  Same as `parse/2` but raises `ArgumentError` instead of returning error tuple.

  ## Examples

      {:openai, "gpt-4o-mini"} = LLMDB.parse!("openai:gpt-4o-mini")
      {:openai, "gpt-4o-mini"} = LLMDB.parse!("gpt-4o-mini@openai")
  """
  @spec parse!(String.t() | {provider_input(), model_id()}, keyword()) ::
          {provider(), model_id()}
  def parse!(spec, opts \\ []), do: Spec.parse_spec!(spec, opts)

  @doc """
  Formats a model spec tuple as a string.

  Converts a {provider, model_id} tuple to string format. The output format can be
  controlled via the `format` parameter or falls back to the application config
  `:llm_db, :model_spec_format` (default: `:provider_colon_model`).

  ## Parameters

  - `spec` - {provider, model_id} tuple
  - `format` - Optional format override (atom)

  ## Supported Formats

  - `:provider_colon_model` - "provider:model" (default)
  - `:model_at_provider` - "model@provider" (filename-safe)
  - `:filename_safe` - alias for `:model_at_provider`
  - `:colon` and `:at` - the `parse/2` names for the same two formats

  ## Examples

      "openai:gpt-4o-mini" = LLMDB.format({:openai, "gpt-4o-mini"})
      "gpt-4o-mini@openai" = LLMDB.format({:openai, "gpt-4o-mini"}, :filename_safe)
      "gpt-4o-mini@openai" = LLMDB.format({:openai, "gpt-4o-mini"}, :model_at_provider)
  """
  @spec format({provider(), model_id()}, atom() | nil) :: String.t()
  def format(spec, format \\ nil), do: Spec.format_spec(spec, format)

  @doc """
  Builds a model specification string from various inputs.

  Accepts strings (in any supported format) or tuples and outputs a string
  in the desired format. Useful for converting between formats.

  ## Parameters

  - `input` - Model spec as string or tuple
  - `opts` - Keyword list with optional `:format` for output format

  ## Examples

      "gpt-4@openai" = LLMDB.build("openai:gpt-4", format: :filename_safe)
      "openai:gpt-4" = LLMDB.build("gpt-4@openai", format: :provider_colon_model)
      "gpt-4@openai" = LLMDB.build({:openai, "gpt-4"}, format: :model_at_provider)
  """
  @spec build(String.t() | {provider(), model_id()}, keyword()) :: String.t()
  def build(input, opts \\ []), do: Spec.build_spec(input, opts)

  defp unwrap!({:ok, result}), do: result
  defp unwrap!({:error, reason}), do: raise(LLMDB.LoadError, reason: reason)
end
