if Version.match?(System.version(), "~> 1.20") do
  defmodule Plumbline.Api.LLMDB.ModelTest do
    use Plumbline.APICase, async: true

    public_api LLMDB.Model do
      @struct [
        aliases: :optional,
        base_url: :optional,
        capabilities: :optional,
        catalog_only: :optional,
        cost: :optional,
        deprecated: :optional,
        doc_url: :optional,
        execution: :optional,
        extra: :optional,
        family: :optional,
        id: :required,
        knowledge: :optional,
        last_updated: :optional,
        lifecycle: :optional,
        limits: :optional,
        modalities: :optional,
        model: :optional,
        name: :optional,
        pricing: :optional,
        provider: :required,
        provider_model_id: :optional,
        release_date: :optional,
        retired: :optional,
        tags: :optional
      ]
      @type t() :: %LLMDB.Model{
              aliases: [binary()],
              base_url: nil | nil | binary(),
              capabilities:
                nil
                | nil
                | %{
                    optional(:batch) => nil | %{features: [binary()], supported: boolean()},
                    optional(:caching) => nil | %{optional(:type) => nil | binary()},
                    optional(:citations) => nil | %{features: [binary()], supported: boolean()},
                    optional(:code_execution) =>
                      nil | %{features: [binary()], supported: boolean()},
                    optional(:context_management) =>
                      nil | %{features: [binary()], supported: boolean()},
                    optional(:evaluate) => boolean(),
                    chat: boolean(),
                    embeddings:
                      boolean()
                      | %{
                          optional(:default_dimensions) => nil | integer(),
                          optional(:max_dimensions) => nil | integer(),
                          optional(:min_dimensions) => nil | integer()
                        },
                    json: %{
                      optional(:native) => nil | boolean(),
                      optional(:schema) => nil | boolean(),
                      optional(:strict) => nil | boolean()
                    },
                    reasoning: %{
                      optional(:effort) =>
                        nil
                        | %{
                            optional(:default) => nil | binary(),
                            supported: boolean(),
                            values: [binary()]
                          },
                      optional(:enabled) => nil | boolean(),
                      optional(:thinking) =>
                        nil
                        | %{
                            optional(:default_type) => nil | binary(),
                            optional(:disable_supported) => nil | boolean(),
                            optional(:encrypted_supported) => nil | boolean(),
                            optional(:raw_output_supported) => nil | boolean(),
                            optional(:summary_supported) => nil | boolean(),
                            supported: boolean(),
                            types: [binary()]
                          },
                      optional(:token_budget) =>
                        nil
                        | integer()
                        | %{
                            optional(:default) => nil | integer(),
                            optional(:max) => nil | integer(),
                            optional(:min) => nil | integer()
                          }
                    },
                    rerank: boolean(),
                    streaming: %{
                      optional(:text) => nil | boolean(),
                      optional(:tool_calls) => nil | boolean()
                    },
                    tools: %{
                      optional(:enabled) => nil | boolean(),
                      optional(:forced_choice) => nil | boolean(),
                      optional(:parallel) => nil | boolean(),
                      optional(:streaming) => nil | boolean(),
                      optional(:strict) => nil | boolean()
                    }
                  },
              catalog_only: boolean(),
              cost:
                nil
                | nil
                | %{
                    optional(:audio) => nil | number(),
                    optional(:cache_read) => nil | number(),
                    optional(:cache_write) => nil | number(),
                    optional(:image) => nil | number(),
                    optional(:input) => nil | number(),
                    optional(:input_audio) => nil | number(),
                    optional(:input_video) => nil | number(),
                    optional(:output) => nil | number(),
                    optional(:output_audio) => nil | number(),
                    optional(:output_video) => nil | number(),
                    optional(:reasoning) => nil | number(),
                    optional(:request) => nil | number(),
                    optional(:training) => nil | number()
                  },
              deprecated: boolean(),
              doc_url: nil | nil | binary(),
              execution:
                nil
                | nil
                | %{
                    optional(:embed) =>
                      nil
                      | %{
                          optional(:base_url) => nil | binary(),
                          optional(:family) => nil | binary(),
                          optional(:path) => nil | binary(),
                          optional(:provider_model_id) => nil | binary(),
                          optional(:transport) => nil | binary(),
                          optional(:wire_protocol) => nil | binary(),
                          supported: boolean()
                        },
                    optional(:evaluate) =>
                      nil
                      | %{
                          optional(:base_url) => nil | binary(),
                          optional(:family) => nil | binary(),
                          optional(:path) => nil | binary(),
                          optional(:provider_model_id) => nil | binary(),
                          optional(:transport) => nil | binary(),
                          optional(:wire_protocol) => nil | binary(),
                          supported: boolean()
                        },
                    optional(:image) =>
                      nil
                      | %{
                          optional(:base_url) => nil | binary(),
                          optional(:family) => nil | binary(),
                          optional(:path) => nil | binary(),
                          optional(:provider_model_id) => nil | binary(),
                          optional(:transport) => nil | binary(),
                          optional(:wire_protocol) => nil | binary(),
                          supported: boolean()
                        },
                    optional(:object) =>
                      nil
                      | %{
                          optional(:base_url) => nil | binary(),
                          optional(:family) => nil | binary(),
                          optional(:path) => nil | binary(),
                          optional(:provider_model_id) => nil | binary(),
                          optional(:transport) => nil | binary(),
                          optional(:wire_protocol) => nil | binary(),
                          supported: boolean()
                        },
                    optional(:realtime) =>
                      nil
                      | %{
                          optional(:base_url) => nil | binary(),
                          optional(:family) => nil | binary(),
                          optional(:path) => nil | binary(),
                          optional(:provider_model_id) => nil | binary(),
                          optional(:transport) => nil | binary(),
                          optional(:wire_protocol) => nil | binary(),
                          supported: boolean()
                        },
                    optional(:rerank) =>
                      nil
                      | %{
                          optional(:base_url) => nil | binary(),
                          optional(:family) => nil | binary(),
                          optional(:path) => nil | binary(),
                          optional(:provider_model_id) => nil | binary(),
                          optional(:transport) => nil | binary(),
                          optional(:wire_protocol) => nil | binary(),
                          supported: boolean()
                        },
                    optional(:speech) =>
                      nil
                      | %{
                          optional(:base_url) => nil | binary(),
                          optional(:family) => nil | binary(),
                          optional(:path) => nil | binary(),
                          optional(:provider_model_id) => nil | binary(),
                          optional(:transport) => nil | binary(),
                          optional(:wire_protocol) => nil | binary(),
                          supported: boolean()
                        },
                    optional(:text) =>
                      nil
                      | %{
                          optional(:base_url) => nil | binary(),
                          optional(:family) => nil | binary(),
                          optional(:path) => nil | binary(),
                          optional(:provider_model_id) => nil | binary(),
                          optional(:transport) => nil | binary(),
                          optional(:wire_protocol) => nil | binary(),
                          supported: boolean()
                        },
                    optional(:transcription) =>
                      nil
                      | %{
                          optional(:base_url) => nil | binary(),
                          optional(:family) => nil | binary(),
                          optional(:path) => nil | binary(),
                          optional(:provider_model_id) => nil | binary(),
                          optional(:transport) => nil | binary(),
                          optional(:wire_protocol) => nil | binary(),
                          supported: boolean()
                        },
                    optional(:video) =>
                      nil
                      | %{
                          optional(:base_url) => nil | binary(),
                          optional(:family) => nil | binary(),
                          optional(:path) => nil | binary(),
                          optional(:provider_model_id) => nil | binary(),
                          optional(:transport) => nil | binary(),
                          optional(:wire_protocol) => nil | binary(),
                          supported: boolean()
                        }
                  },
              extra: nil | nil | map(),
              family: nil | nil | binary(),
              id: binary(),
              knowledge: nil | nil | binary(),
              last_updated: nil | nil | binary(),
              lifecycle:
                nil
                | nil
                | %{
                    optional(:deprecated_at) => nil | binary(),
                    optional(:replacement) => nil | binary(),
                    optional(:retires_at) => nil | binary(),
                    optional(:status) => nil | binary()
                  },
              limits:
                nil
                | nil
                | %{
                    optional(:context) => nil | integer(),
                    optional(:input) => nil | integer(),
                    optional(:output) => nil | integer()
                  },
              modalities:
                nil
                | nil
                | %{optional(:input) => nil | [atom()], optional(:output) => nil | [atom()]},
              model: nil | nil | binary(),
              name: nil | nil | binary(),
              pricing:
                nil
                | nil
                | %{
                    optional(:currency) => nil | binary(),
                    optional(:excluded_cost_components) => nil | [binary()],
                    components: [
                      %{
                        optional(:applies_to) => nil | [binary()],
                        optional(:applies_when) => nil | map(),
                        optional(:charge_scope) => nil | binary(),
                        optional(:derives_from) => nil | binary(),
                        optional(:excludes_when) => nil | map(),
                        optional(:kind) => nil | binary(),
                        optional(:meter) => nil | binary(),
                        optional(:mode) => nil | binary(),
                        optional(:multiplier) => nil | number(),
                        optional(:notes) => nil | binary(),
                        optional(:per) => nil | integer(),
                        optional(:rate) => nil | number(),
                        optional(:rate_group) => nil | binary(),
                        optional(:rate_group_policy) => nil | binary(),
                        optional(:role) => nil | binary(),
                        optional(:size_class) => nil | binary(),
                        optional(:source) => nil | binary(),
                        optional(:tool) => nil | atom() | binary(),
                        optional(:unit) => nil | binary(),
                        id: binary()
                      }
                    ],
                    merge: binary()
                  },
              provider: atom(),
              provider_model_id: nil | nil | binary(),
              release_date: nil | nil | binary(),
              retired: boolean(),
              tags: nil | nil | [binary()]
            }
      @function deprecated?: 1
      @spec deprecated?(t(), DateTime.t()) :: boolean()
      @function effective_status: 1
      @spec effective_status(t(), DateTime.t()) :: String.t()
      @spec format_spec(t()) :: String.t()
      @spec format_spec(t(), atom() | nil) :: String.t()
      @spec lifecycle_status(t()) :: String.t() | nil
      @spec new(map()) :: {:ok, t()} | {:error, term()}
      @spec new!(map()) :: t()
      @spec new_inline(map()) :: {:ok, t()} | {:error, term()}
      @function retired?: 1
      @spec retired?(t(), DateTime.t()) :: boolean()
      @spec schema() :: Zoi.schema()
      @spec spec(t()) :: String.t()
      @spec spec(t(), atom() | nil) :: String.t()
    end
  end
end
