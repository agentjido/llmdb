defmodule Plumbline.Behavior.PricingTest do
  use ExUnit.Case, async: true

  alias LLMDB.Pricing

  # The feature and scenario titles link these tests to
  # test/contracts/features/pricing.feature.
  @moduletag obligation: "llmdb.pricing.I1",
             feature:
               "Apply a batch discount once and require enough context to determine the price"
  @model Path.expand("../fixtures/pricing.json", __DIR__) |> File.read!() |> Jason.decode!()

  @tag scenario: "Apply the batch discount once"
  test "batch applies the discount once" do
    assert {:ok, %{currency: "USD", rates: %{"input_tokens" => rate}}} =
             Pricing.resolve(@model, meters: ["input_tokens"], context: %{api: "batch"})

    assert %{rate: 2.0, per: 1_000_000, modifier_ids: ["pricing.batch"]} = rate
  end

  @tag scenario: "Keep the base price for synchronous requests"
  test "a known non-batch request keeps the base rate" do
    assert {:ok, %{currency: "USD", rates: %{"input_tokens" => rate}}} =
             Pricing.resolve(@model, meters: ["input_tokens"], context: %{api: "sync"})

    assert %{rate: 4.0, per: 1_000_000, modifier_ids: []} = rate
  end

  @tag scenario: "Reject missing context"
  test "missing context does not silently select a price" do
    assert {:error, {:missing_context, ["api"]}} =
             Pricing.resolve(@model, meters: ["input_tokens"])
  end
end
