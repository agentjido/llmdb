defmodule LLMDB.PricingStrengthTest do
  use ExUnit.Case, async: true

  alias LLMDB.Pricing

  @model Path.expand("../../plumbline/fixtures/pricing.json", __DIR__)
         |> File.read!()
         |> Jason.decode!()

  @tag obligation: "llmdb.pricing.I1", scenario: "batch"
  test "the batch price is per million input tokens" do
    assert {:ok, %{rates: %{"input_tokens" => %{per: 1_000_000, unit: "token"}}}} =
             Pricing.resolve(@model, meters: ["input_tokens"], context: %{api: "batch"})
  end

  @tag obligation: "llmdb.pricing.I1", scenario: "sync"
  test "the synchronous price is per million input tokens" do
    assert {:ok, %{rates: %{"input_tokens" => %{per: 1_000_000, unit: "token"}}}} =
             Pricing.resolve(@model, meters: ["input_tokens"], context: %{api: "sync"})
  end
end
