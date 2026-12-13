defmodule LLMDB.BedrockErgoMetadataTest do
  use ExUnit.Case, async: true

  alias LLMDB.{Model}
  alias LLMDB.Build.Normalize
  alias LLMDB.Sources.Local

  test "Amazon Ergo 1.0 is listed on its Global and US cross-Region profiles" do
    assert {:ok, data} = Local.load(%{dir: "priv/llm_db/local"})

    models =
      data["amazon_bedrock"].models
      |> Normalize.normalize_models()
      |> Map.new(&{&1.id, Model.new!(&1)})

    assert %Model{} = global = Map.fetch!(models, "global.amazon.ergo-1.0")
    assert %Model{} = us = Map.fetch!(models, "us.amazon.ergo-1.0")

    assert %{input: 1.0, output: 3.0, cache_read: 0.03, cache_write: 1.25} = global.cost
    assert %{input: 1.1, output: 3.3, cache_read: 0.033, cache_write: 1.375} = us.cost

    for model <- [global, us] do
      assert model.limits.context == 1_000_000
      assert model.limits.output == 131_072
      assert model.modalities == %{input: [:text], output: [:text]}
      assert model.capabilities.reasoning.effort.values == ~w(low medium high xhigh max)
      refute model.capabilities.reasoning.thinking.disable_supported
      assert model.capabilities.batch.supported
    end
  end
end
