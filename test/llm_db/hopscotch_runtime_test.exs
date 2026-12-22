defmodule LLMDB.HopscotchRuntimeTest do
  use ExUnit.Case, async: true

  alias LLMDB.Enrich.RuntimeContract
  alias LLMDB.Pricing
  alias LLMDB.Provider
  alias LLMDB.Sources.Local

  setup_all do
    {:ok, providers} = Local.load(%{dir: "priv/llm_db/local"})
    %{source: Map.fetch!(providers, "hopscotch")}
  end

  test "declares Hopscotch's OpenAI chat compatible runtime contract", %{source: source} do
    provider =
      source
      |> Map.delete(:models)
      |> Map.put(:id, :hopscotch)
      |> Provider.new!()
      |> RuntimeContract.enrich_provider()

    refute provider.catalog_only
    assert provider.name == "Hopscotch"
    assert provider.runtime.base_url == "https://api.hopscotchlabs.ai/v1"
    assert provider.runtime.auth.type == "bearer"
    assert provider.runtime.auth.env == ["HOPSCOTCH_API_KEY"]
    assert provider.runtime.doc_url == "https://docs.hopscotchlabs.ai/integrations/overview"
  end

  test "GLM-5.3 supports tools without forcing a named function", %{source: source} do
    model = Enum.find(source.models, &(&1.id == "z-ai/glm-5.3"))
    assert %{enabled: true, forced_choice: false} = model.capabilities.tools
    assert model.capabilities.streaming.tool_calls
  end

  test "ships pinned starter model IDs without fixed rates", %{source: source} do
    models = Map.new(source.models, &{&1.id, &1})

    assert Enum.sort(Map.keys(models)) == [
             "google-aistudio/gemini-4-neon",
             "z-ai/glm-5.3"
           ]

    for {id, model} <- models do
      assert model.provider == :hopscotch
      assert model.provider_model_id == id
      assert Map.get(model, :cost) in [nil, %{}]
      assert Pricing.components_for(model) == %{components: [], unresolved: []}
      assert model.extra.wire.protocol == "openai_chat"
    end
  end
end
