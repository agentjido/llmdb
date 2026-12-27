defmodule LLMDB.BF16RuntimeTest do
  use ExUnit.Case, async: true

  alias LLMDB.Build.Normalize
  alias LLMDB.Enrich.RuntimeContract
  alias LLMDB.Model
  alias LLMDB.Pricing
  alias LLMDB.Provider
  alias LLMDB.Sources.Local

  @router_ids [
    "bf16/auto",
    "bf16/auto:coding",
    "bf16/auto:fast",
    "bf16/auto:reasoning"
  ]

  @concrete_rates %{
    "deepseek/deepseek-v4.1-flash-uncensored" => %{input: 0.0765, output: 0.342, cache_read: 0.03},
    "deepseek/deepseek-v4.1-flash-uncensored-fast" => %{
      input: 0.108,
      output: 0.405,
      cache_read: 0.05
    },
    "moonshotai/kimi-k3.1-pro-uncensored" => %{input: 1.95, output: 6.9, cache_read: 0.28},
    "qwen/qwen4-35b-a3b-uncensored" => %{input: 0.058, output: 0.34, cache_read: 0.02},
    "zai-org/glm-5.3-flash-uncensored" => %{input: 0.3, output: 1.12, cache_read: 0.065},
    "zai-org/glm-5.3-uncensored" => %{input: 1.35, output: 4.2, cache_read: 0.25},
    "zai-org/glm-5.4-uncensored" => %{input: 2.0, output: 4.4, cache_read: 0.28}
  }

  setup_all do
    {:ok, providers} = Local.load(%{dir: "priv/llm_db/local"})
    %{source: Map.fetch!(providers, "bf16")}
  end

  test "declares bf16.ai's OpenAI chat compatible runtime contract", %{source: source} do
    provider =
      source
      |> Map.delete(:models)
      |> Map.put(:id, :bf16)
      |> Provider.new!()
      |> RuntimeContract.enrich_provider()

    refute provider.catalog_only
    assert provider.name == "bf16.ai"
    assert provider.runtime.base_url == "https://api.bf16.ai/v1"
    assert provider.runtime.default_headers == %{}
    assert provider.runtime.auth.type == "bearer"
    assert provider.runtime.auth.env == ["BF16_API_KEY"]
    assert provider.runtime.doc_url == "https://bf16.ai/docs"
  end

  test "finds both DeepSeek V4.1 Flash models when parallel tool calls are required" do
    candidates = LLMDB.candidates(scope: :bf16, require: [tools_parallel: true])

    assert {:bf16, "deepseek/deepseek-v4.1-flash-uncensored"} in candidates
    assert {:bf16, "deepseek/deepseek-v4.1-flash-uncensored-fast"} in candidates
  end

  test "ships all 11 live endpoints with limits, rates, modalities, and execution metadata", %{
    source: source
  } do
    provider =
      source
      |> Map.delete(:models)
      |> Map.put(:id, :bf16)
      |> Provider.new!()
      |> RuntimeContract.enrich_provider()

    models = Map.new(source.models, &{&1.id, &1})
    normalized_models = source.models |> Normalize.normalize_models() |> Map.new(&{&1.id, &1})
    expected_ids = Enum.sort(@router_ids ++ Map.keys(@concrete_rates))

    assert Enum.sort(Map.keys(models)) == expected_ids

    for {id, raw_model} <- models do
      assert raw_model.provider == :bf16
      assert raw_model.provider_model_id == id
      assert raw_model.limits.context == 1_048_576
      assert raw_model.limits.output == 131_072
      assert raw_model.modalities.output == ["text"]
      assert raw_model.extra.wire.protocol == "openai_chat"

      enriched =
        normalized_models
        |> Map.fetch!(id)
        |> Model.new!()
        |> RuntimeContract.enrich_model(provider)

      refute enriched.catalog_only
      assert enriched.execution.text.supported
      assert enriched.execution.text.family == "openai_chat_compatible"
      assert enriched.execution.object.supported
      assert enriched.execution.object.family == "openai_chat_compatible"
    end

    for id <- @router_ids do
      model = Map.fetch!(models, id)
      assert Map.get(model, :cost) in [nil, %{}]
      assert Pricing.components_for(model) == %{components: [], unresolved: []}
      assert model.modalities.input == ["text", "image"]
    end

    for {id, expected_cost} <- @concrete_rates do
      model = Map.fetch!(models, id)
      assert model.cost == expected_cost
    end

    assert models["zai-org/glm-5.3-uncensored"].modalities.input == ["text"]
    assert models["zai-org/glm-5.4-uncensored"].modalities.input == ["text", "image"]

    assert models["zai-org/glm-5.4-uncensored"].capabilities.reasoning.effort == %{
             supported: true,
             values: ["low", "high", "max"]
           }

    assert models["deepseek/deepseek-v4.1-flash-uncensored"].modalities.input == ["text", "image"]
  end
end
