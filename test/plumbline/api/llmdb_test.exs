if Version.match?(System.version(), "~> 1.20") do
  defmodule Plumbline.Api.LLMDBTest do
    use Plumbline.APICase, async: true

    public_api LLMDB do
      @type catalog_revision() :: %{snapshot_id: String.t(), generated_at: String.t() | nil}
      @type model_id() :: String.t()
      @type model_spec() :: {provider(), model_id()} | String.t() | LLMDB.Model.t()
      @type provider() :: atom()
      @type provider_input() :: provider() | String.t()
      @spec allowed?(model_spec()) :: boolean()
      @function build: 1
      @spec build(String.t() | {provider(), model_id()}, keyword()) :: String.t()
      @spec candidates() :: [{provider(), model_id()}]
      @spec candidates(keyword()) :: [{provider(), model_id()}]
      @spec capabilities(model_spec()) :: map() | nil
      @function fetch_model: 1
      @spec fetch_model(String.t() | {provider_input(), model_id()}, keyword()) ::
              {:ok, LLMDB.Model.t()} | {:error, term()}
      @function format: 1
      @spec format({provider(), model_id()}, atom() | nil) :: String.t()
      @function load: 0
      @spec load(keyword()) :: {:ok, map()} | {:error, term()}
      @function load_empty: 0
      @spec load_empty(keyword()) :: {:ok, map()}
      @spec loaded_catalog_revision() :: catalog_revision()
      @spec model(String.t() | {provider_input(), model_id()}) ::
              {:ok, LLMDB.Model.t()} | {:error, term()}
      @spec model(String.t() | {provider_input(), model_id()}, keyword()) ::
              {:ok, LLMDB.Model.t()} | {:error, term()}
      @spec model(provider(), model_id()) :: {:ok, LLMDB.Model.t()} | {:error, term()}
      @spec model(provider(), model_id(), keyword()) ::
              {:ok, LLMDB.Model.t()}
              | {:ok, LLMDB.Model.t(), catalog_revision()}
              | {:error, term()}
      @spec models() :: [LLMDB.Model.t()]
      @spec models(provider()) :: [LLMDB.Model.t()]
      @function parse: 1
      @spec parse(String.t() | {provider_input(), model_id()}, keyword()) ::
              {:ok, {provider(), model_id()}} | {:error, term()}
      @function parse!: 1
      @spec parse!(String.t() | {provider_input(), model_id()}, keyword()) ::
              {provider(), model_id()}
      @spec provider(provider()) :: {:ok, LLMDB.Provider.t()} | {:error, term()}
      @spec providers() :: [LLMDB.Provider.t()]
      @spec select() :: {:ok, {provider(), model_id()}} | {:error, :no_match}
      @spec select(keyword()) :: {:ok, {provider(), model_id()}} | {:error, :no_match}
    end
  end
end
