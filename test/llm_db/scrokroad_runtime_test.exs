defmodule LLMDB.ScrokroadRuntimeTest do
  use ExUnit.Case, async: true

  alias LLMDB.Enrich.RuntimeContract
  alias LLMDB.Provider
  alias LLMDB.Sources.Local

  setup_all do
    {:ok, providers} = Local.load(%{dir: "priv/llm_db/local"})
    %{source: Map.fetch!(providers, "scrokroad")}
  end

  test "declares Scrokroad's OpenAI chat compatible runtime contract", %{source: source} do
    provider =
      source
      |> Map.delete(:models)
      |> Map.put(:id, :scrokroad)
      |> Provider.new!()
      |> RuntimeContract.enrich_provider()

    refute provider.catalog_only
    assert provider.name == "Scrokroad"
    assert provider.runtime.base_url == "https://api.scrokroad.com/v1"
    assert provider.runtime.auth.type == "bearer"
    assert provider.runtime.auth.env == ["SCROKROAD_API_KEY"]
    assert provider.runtime.doc_url == "https://scrokroad.com/docs/quickstart"
  end

  test "ships the model IDs with limits, rates and modalities", %{source: source} do
    models = Map.new(source.models, &{&1.id, &1})

    assert Enum.sort(Map.keys(models)) == [
             "deepseek-v4.1-flash",
             "deepseek-v4.1-flash-1214",
             "glm-5.3-flash-uncensored",
             "glm-5.3-uncensored",
             "minimax-m3.1-flash"
           ]

    for {id, model} <- models do
      assert model.provider == :scrokroad
      assert model.provider_model_id == id
      assert model.limits.context == 1_048_576
      assert model.extra.wire.protocol == "openai_chat"
      assert model.modalities.output == ["text"]
      assert model.cost.input > 0 and model.cost.output > 0
    end

    assert models["minimax-m3.1-flash"].cost == %{input: 0.045, output: 0.19, cache_read: 0.0045}
    assert models["minimax-m3.1-flash"].limits.output == 512_000
    assert models["glm-5.3-uncensored"].modalities.input == ["text"]
    assert models["deepseek-v4.1-flash"].modalities.input == ["text", "image"]
  end
end
