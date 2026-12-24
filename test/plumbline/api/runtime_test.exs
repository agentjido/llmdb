defmodule Plumbline.Api.RuntimeTest do
  use Plumbline.APICase, async: true

  public_api LLMDB.Generated.ValidModalities do
    @spec list() :: [atom()]
    @spec member?(atom()) :: boolean()
  end

  public_api LLMDB.LoadError do
    @struct __exception__: :optional, reason: :optional
  end

  public_api LLMDB.Normalize do
    @spec normalize_provider_id(atom() | binary()) ::
            {:error, :bad_provider | :unknown_provider} | {:ok, atom()}
  end

  public_api LLMDB.Query do
    @function candidates: 0
    @function select: 0
    @spec candidates(keyword()) :: [{provider(), model_id()}]
    @spec capabilities(model_spec()) :: map() | nil
    @spec select(keyword()) :: {:error, :no_match} | {:ok, {provider(), model_id()}}
    @type model_id() :: String.t()
    @type model_spec() :: LLMDB.Model.t() | String.t() | {provider(), model_id()}
    @type provider() :: atom()
  end

  public_api LLMDB.Spec do
    @function build_spec: 1
    @function format_spec: 1
    @function parse_spec!: 1
    @function parse_spec: 1
    @function resolve: 1
    @spec build_spec(String.t() | {atom(), String.t()}, keyword()) :: String.t()
    @spec format_spec({atom(), String.t()}, atom() | nil) :: String.t()
    @spec normalize_spec(String.t() | {atom(), String.t()}) :: {atom(), String.t()}
    @spec parse_provider(atom() | binary()) ::
            {:error, :bad_provider | :unknown_provider} | {:ok, atom()}
    @spec parse_spec!(String.t() | {atom(), String.t()}, keyword()) :: {atom(), String.t()}
    @spec parse_spec(String.t() | {String.t() | atom(), String.t()}, keyword()) ::
            {:error,
             :ambiguous_format
             | :bad_provider
             | :empty_segment
             | :invalid_chars
             | :invalid_format
             | :unknown_provider
             | {:invalid_model_alias, String.t(), term()}
             | {:unknown_model_alias, String.t()}}
            | {:ok, {atom(), String.t()}}
    @spec resolve(String.t() | {String.t() | atom(), String.t()}, keyword()) ::
            {:error, term()} | {:ok, {atom(), String.t(), LLMDB.Model.t()}}
    @spec strip_prefix(atom(), String.t()) :: {String.t(), String.t() | nil}
  end

  public_api Mix.Tasks.LlmDb.Model.Install do
  end
end
