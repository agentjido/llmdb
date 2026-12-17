if Version.match?(System.version(), "~> 1.20") do
  defmodule Plumbline.Api.LLMDB.PricingTest do
    use Plumbline.APICase, async: true

    public_api LLMDB.Pricing do
      @type effective_rate() :: %{
              rate: number(),
              per: number(),
              unit: String.t() | nil,
              charge_scope: String.t(),
              component_id: String.t(),
              modifier_ids: [String.t()]
            }
      @type meter() ::
              String.t()
              | {:tool, String.t() | nil, String.t() | nil}
              | {:image, String.t() | nil}
      @type resolution_error() ::
              {:missing_context, [String.t()]}
              | {:missing_rate, meter()}
              | {:overlapping_rates, meter()}
              | {:unsupported_rule, String.t() | nil}
      @function components_for: 1
      @spec components_for(map(), map() | keyword()) :: %{
              components: [map()],
              unresolved: [map()]
            }
      @spec meter_key(map()) :: meter() | nil
      @spec resolve(map(), keyword()) ::
              {:ok, %{currency: String.t(), rates: %{optional(meter()) => effective_rate()}}}
              | {:error, resolution_error()}
    end
  end
end
