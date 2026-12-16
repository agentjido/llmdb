defmodule Plumbline.Behavior.PricingTest do
  use ExUnit.Case, async: true

  alias LLMDB.Pricing

  @moduletag obligation: "llmdb.pricing.I1"
  @model Path.expand("../fixtures/pricing.json", __DIR__) |> File.read!() |> Jason.decode!()

  @tag scenario: "batch"
  test "batch applies the discount once" do
    assert {:ok, %{currency: "USD", rates: %{"input_tokens" => rate}}} =
             Pricing.resolve(@model, meters: ["input_tokens"], context: %{api: "batch"})

    assert %{rate: 2.0, per: 1_000_000, modifier_ids: ["pricing.batch"]} = rate
  end

  @tag scenario: "sync"
  test "a known non-batch request keeps the base rate" do
    assert {:ok, %{currency: "USD", rates: %{"input_tokens" => rate}}} =
             Pricing.resolve(@model, meters: ["input_tokens"], context: %{api: "sync"})

    assert %{rate: 4.0, per: 1_000_000, modifier_ids: []} = rate
  end

  @tag scenario: "unknown_api"
  test "missing context does not silently select a price" do
    assert {:error, {:missing_context, ["api"]}} =
             Pricing.resolve(@model, meters: ["input_tokens"])
  end
end
