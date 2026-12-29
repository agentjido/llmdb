defmodule LLMDB.AnubisRouterRuntimeTest do
  use ExUnit.Case, async: true

  alias LLMDB.Enrich.RuntimeContract
  alias LLMDB.Provider
  alias LLMDB.Sources.Local

  setup_all do
    {:ok, providers} = Local.load(%{dir: "priv/llm_db/local"})
    %{source: Map.fetch!(providers, "anubisrouter")}
  end

  test "declares Anubis Router's OpenAI chat compatible runtime contract", %{source: source} do
    provider =
      source
      |> Map.delete(:models)
      |> Map.put(:id, :anubisrouter)
      |> Provider.new!()
      |> RuntimeContract.enrich_provider()

    refute provider.catalog_only
    assert provider.name == "Anubis Router"
    assert provider.runtime.base_url == "https://api.anubisrouter.com/v1"
    assert provider.runtime.auth.type == "bearer"
    assert provider.runtime.auth.env == ["ANUBIS_ROUTER_API_KEY"]
    assert provider.runtime.doc_url == "https://anubisrouter.com/docs"
  end

  test "ships the model IDs with limits, rates and modalities", %{source: source} do
    models = Map.new(source.models, &{&1.id, &1})

    assert Enum.sort(Map.keys(models)) == [
             "deepseek/deepseek-v4.1-flash",
             "deepseek/deepseek-v4.1-flash-1017-abliterated",
             "google/gemini-3.8-flash",
             "google/gemini-4-hydrogen",
             "z-ai/glm-5.3-flash"
           ]

    for {id, model} <- models do
      assert model.provider == :anubisrouter
      assert model.provider_model_id == id
      assert model.limits.output == 65_536
      assert model.extra.wire.protocol == "openai_chat"
      assert model.modalities.output == ["text"]
      assert model.cost.input > 0 and model.cost.output > 0
    end

    assert models["deepseek/deepseek-v4.1-flash"].limits.context == 512_000
    assert models["deepseek/deepseek-v4.1-flash"].cost.cache_read == 0.0047
    assert models["google/gemini-3.8-flash"].cost.cache_write == 0.048302
    assert models["deepseek/deepseek-v4.1-flash-1017-abliterated"].modalities.input == ["text"]
  end
end
