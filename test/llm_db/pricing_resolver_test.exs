defmodule LLMDB.PricingResolverTest do
  use ExUnit.Case, async: true

  alias LLMDB.Pricing

  test "derives a requested rate from an unrequested base before applying each modifier" do
    assert {:ok, model} = LLMDB.model("anthropic:claude-fable-5-1")

    assert {:ok, %{currency: "USD", rates: %{"cache_write_tokens" => rate}}} =
             Pricing.resolve(model,
               meters: ["cache_write_tokens"],
               context: %{api: "batch", cache_ttl: "1h", inference_geo: "global"}
             )

    assert rate == %{
             component_id: "token.cache_write.1h",
             modifier_ids: ["pricing.batch"],
             rate: 10.0,
             per: 1_000_000,
             charge_scope: "full_request",
             unit: "token"
           }

    assert {:error, {:missing_context, ["cache_ttl"]}} =
             Pricing.resolve(model,
               meters: ["cache_write_tokens"],
               context: %{api: "batch", inference_geo: "global"}
             )
  end

  test "ignores unresolved rates and modifiers for meters outside the request" do
    model = %{
      pricing: %{
        currency: "credits",
        components: [
          %{id: "token.input", kind: "token", per: 10_000, rate: 0},
          %{id: "storage.data", meter: "storage", per: 1, rate: 2},
          %{
            id: "pricing.storage",
            applies_to: ["storage.*"],
            applies_when: %{region: "us"},
            multiplier: 2
          }
        ]
      }
    }

    assert {:ok, %{currency: "credits", rates: %{"input_tokens" => %{rate: 0, per: 10_000}}}} =
             Pricing.resolve(model, meters: ["input_tokens"])

    assert {:error, {:missing_context, ["region"]}} =
             Pricing.resolve(model, meters: ["storage"])

    assert {:error, {:missing_rate, "output_tokens"}} =
             Pricing.resolve(model, meters: ["output_tokens"])
  end

  test "rejects overlapping rates and unsupported charge scopes" do
    base = %{id: "token.input", kind: "token", per: 1_000_000, rate: 1}
    another = %{base | id: "token.input.long"}

    assert {:error, {:overlapping_rates, "input_tokens"}} =
             Pricing.resolve(%{pricing: %{components: [base, another]}}, meters: ["input_tokens"])

    marginal = Map.put(base, :charge_scope, "marginal")

    assert {:error, {:unsupported_rule, "token.input"}} =
             Pricing.resolve(%{pricing: %{components: [marginal]}}, meters: ["input_tokens"])
  end

  test "rejects a cycle in custom derived rates" do
    a = %{id: "a", meter: "input", derives_from: "b", multiplier: 2}
    b = %{id: "b", meter: "output", derives_from: "a", multiplier: 2}

    assert {:error, {:unsupported_rule, "a"}} =
             Pricing.resolve(%{pricing: %{components: [a, b]}}, meters: ["input"])
  end

  test "accepts a legacy cost-only model and preserves explicit meter names" do
    assert {:ok, %{rates: %{"input_tokens" => %{rate: 1.5, per: 1_000_000}}}} =
             Pricing.resolve(%{"cost" => %{"input" => 1.5}}, meters: ["input_tokens"])

    assert Pricing.meter_key(%{"id" => "token.input.audio", "meter" => "audio_tokens"}) ==
             "audio_tokens"
  end

  test "normalizes legacy inline costs and keeps explicit component overrides" do
    assert {:ok, model} =
             LLMDB.Model.new_inline(%{
               provider: :openai,
               id: "inline-model",
               cost: %{input: 4, output: 10},
               pricing: %{
                 components: [%{id: "token.input", kind: "token", per: 1_000_000, rate: 3}]
               }
             })

    assert model.cost.input == 4

    assert {:ok, %{rates: %{"input_tokens" => %{rate: 3}, "output_tokens" => %{rate: 10}}}} =
             Pricing.resolve(model, meters: ["input_tokens", "output_tokens"])
  end
end
