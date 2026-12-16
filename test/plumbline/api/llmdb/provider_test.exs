if Version.match?(System.version(), "~> 1.20") do
  defmodule Plumbline.Api.LLMDB.ProviderTest do
    use Plumbline.APICase, async: true

    public_api LLMDB.Provider do
      @struct [
        alias_of: :optional,
        base_url: :optional,
        catalog_only: :optional,
        config_schema: :optional,
        doc: :optional,
        env: :optional,
        exclude_models: :optional,
        extra: :optional,
        id: :required,
        name: :optional,
        pricing_defaults: :optional,
        runtime: :optional
      ]
      @type t() :: %LLMDB.Provider{
              alias_of: nil | nil | atom(),
              base_url: nil | nil | binary(),
              catalog_only: boolean(),
              config_schema:
                nil
                | nil
                | [
                    %{
                      optional(:default) => nil | any(),
                      optional(:doc) => nil | binary(),
                      name: binary(),
                      required: boolean(),
                      type: binary()
                    }
                  ],
              doc: nil | nil | binary(),
              env: nil | nil | [binary()],
              exclude_models: nil | nil | [binary()],
              extra: nil | nil | map(),
              id: atom(),
              name: nil | nil | binary(),
              pricing_defaults:
                nil
                | nil
                | %{
                    optional(:currency) => nil | binary(),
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
                    ]
                  },
              runtime:
                nil
                | nil
                | %{
                    optional(:auth) =>
                      nil
                      | %{
                          optional(:header_name) => nil | binary(),
                          optional(:query_name) => nil | binary(),
                          optional(:type) => nil | binary(),
                          env: [binary()],
                          headers: [
                            %{
                              optional(:env) => nil | binary(),
                              optional(:value) => nil | binary(),
                              name: binary()
                            }
                          ]
                        },
                    optional(:base_url) => nil | binary(),
                    optional(:config_schema) =>
                      nil
                      | [
                          %{
                            optional(:default) => nil | any(),
                            optional(:doc) => nil | binary(),
                            name: binary(),
                            required: boolean(),
                            type: binary()
                          }
                        ],
                    optional(:doc_url) => nil | binary(),
                    optional(:execution) =>
                      nil
                      | %{
                          optional(:embed) => nil | binary(),
                          optional(:evaluate) => nil | binary(),
                          optional(:image) => nil | binary(),
                          optional(:object) => nil | binary(),
                          optional(:realtime) => nil | binary(),
                          optional(:rerank) => nil | binary(),
                          optional(:speech) => nil | binary(),
                          optional(:text) => nil | binary(),
                          optional(:transcription) => nil | binary()
                        },
                    default_headers: map(),
                    default_query: map()
                  }
            }
      @spec new(map()) :: {:ok, t()} | {:error, term()}
      @spec new!(map()) :: t()
      @spec schema() :: Zoi.schema()
    end
  end
end
