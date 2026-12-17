defmodule LLMDB.TariffContractTest do
  use Covenant.Case, component: "llmdb.tariff", async: true

  alias LLMDB.Pricing

  @short %{
    id: "token.input.short",
    kind: "token",
    per: 1_000_000,
    rate: 4.0,
    applies_when: %{input_tokens: %{lte: 100}}
  }
  @long %{
    id: "token.input.long",
    kind: "token",
    per: 1_000_000,
    rate: 12.0,
    applies_when: %{input_tokens: %{gt: 100}}
  }
  @batch %{
    id: "pricing.batch",
    applies_to: ["token.input.*"],
    applies_when: %{api: "batch"},
    multiplier: 0.5
  }

  @tag obligation: "llmdb.tariff.I1"
  test "the request selects one whole-request band before the batch discount" do
    for components <- [[@short, @long, @batch], [@batch, @long, @short]],
        {tokens, band, base} <- [
          {99, @short.id, 4.0},
          {100, @short.id, 4.0},
          {101, @long.id, 12.0}
        ],
        {api, factor, ids} <- [{"sync", 1.0, []}, {"batch", 0.5, ["pricing.batch"]}],
        context <- [%{input_tokens: tokens, api: api}, %{"input_tokens" => tokens, "api" => api}] do
      assert {:ok, %{currency: "USD", rates: %{"input_tokens" => rate}}} =
               resolve(components, context)

      assert rate.component_id == band
      assert rate.charge_scope == "full_request"
      assert rate.per == 1_000_000
      assert rate.rate == base * factor
      assert rate.modifier_ids == ids
    end

    assert {:error, {:missing_context, ["input_tokens"]}} =
             resolve([@short, @long], %{api: "batch"})

    assert {:error, {:missing_context, ["api"]}} =
             resolve([@short, @long, @batch], %{input_tokens: 100})

    context = %{input_tokens: 100, api: "batch"}
    overlap = %{@long | applies_when: %{input_tokens: %{gte: 100}}}

    assert {:error, {:overlapping_rates, "input_tokens"}} =
             resolve([@short, overlap, @batch], context)

    assert {:error, {:unsupported_rule, "pricing.batch"}} =
             resolve([@short, @long, @batch, @batch], context)
  end

  defp resolve(components, context) do
    model = %{pricing: %{currency: "USD", components: components}}
    Pricing.resolve(model, meters: ["input_tokens"], context: context)
  end
end
