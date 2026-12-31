defmodule LLMDB.AIAPINetworkRuntimeTest do
  use ExUnit.Case, async: true

  alias LLMDB.Enrich.RuntimeContract
  alias LLMDB.Pricing
  alias LLMDB.Provider
  alias LLMDB.Test.CatalogCache

  setup_all do
    {:ok, providers} = CatalogCache.load_local()
    %{source: Map.fetch!(providers, "aiapi_network")}
  end

  test "declares AI API's OpenAI chat compatible runtime contract", %{source: source} do
    provider =
      source
      |> Map.delete(:models)
      |> Map.put(:id, :aiapi_network)
      |> Provider.new!()
      |> RuntimeContract.enrich_provider()

    refute provider.catalog_only
    assert provider.name == "AI API (aiapi.network)"
    assert provider.base_url == "https://api.aiapi.network/v1"
    assert provider.runtime.base_url == "https://api.aiapi.network/v1"
    assert provider.runtime.auth.type == "bearer"
    assert provider.runtime.auth.env == ["AI_API_KEY"]
    assert provider.runtime.doc_url == "https://docs.aiapi.network/quickstart"
  end

  test "selects the three starter models for native JSON schema output" do
    candidates =
      LLMDB.candidates(scope: :aiapi_network, require: [json_native: true, json_schema: true])

    for id <- ~w(deepseek-v4.1-flash glm-5.3-flash gpt-6.1-terra) do
      assert {:aiapi_network, id} in candidates
    end
  end

  test "ships starter model IDs with limits and without fixed rates", %{source: source} do
    models = Map.new(source.models, &{&1.id, &1})

    assert Map.new(models, fn {id, model} -> {id, {model.limits.context, model.limits.output}} end) ==
             %{
               "deepseek-v4.1-flash" => {1_048_576, 384_000},
               "glm-5.3-flash" => {1_048_576, 131_072},
               "gpt-6.1-terra" => {1_050_000, 128_000}
             }

    for {id, model} <- models do
      assert model.provider == :aiapi_network
      assert model.provider_model_id == id
      assert model.capabilities.tools.enabled
      assert Map.get(model, :cost) in [nil, %{}]
      assert Pricing.components_for(model) == %{components: [], unresolved: []}
      assert model.extra.wire.protocol == "openai_chat"
    end
  end
end
