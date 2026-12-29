defmodule LLMDB.InferenceCatalogTest do
  use ExUnit.Case, async: false

  alias LLMDB.Sources.{InferenceNet, Remote}
  alias LLMDB.Test.CatalogCache

  @models_url "https://api.inference.net/v1/models"

  test "packages the current Inference.net endpoint and bearer authentication" do
    assert {:ok, provider} = LLMDB.provider(:inference)
    refute provider.catalog_only
    assert provider.base_url == "https://api.inference.net/v1"
    assert provider.runtime.base_url == "https://api.inference.net/v1"
    assert provider.runtime.auth.type == "bearer"
    assert provider.runtime.auth.env == ["INFERENCE_API_KEY"]
  end

  test "retains every cached public model and removes stale models.dev entries" do
    {:ok, source} = InferenceNet.load(%{})
    models = CatalogCache.packaged_snapshot()["providers"]["inference"]["models"]

    assert source["inference"].models != []
    assert Enum.sort(Map.keys(models)) == Enum.sort(Enum.map(source["inference"].models, & &1.id))
    refute Map.has_key?(models, "google/gemma-3")
    refute Map.has_key?(models, "meta/llama-3.1-8b-instruct")
  end

  test "loads current models as executable OpenAI-compatible chat models" do
    assert {:ok, model} = LLMDB.model("inference:deepseek-v4.1-flash-1017")
    refute model.catalog_only
    cache_dir = Application.get_env(:llm_db, :inference_net_cache_dir, "priv/llm_db/remote")
    assert {:ok, raw} = Remote.load(@models_url, cache_dir: cache_dir, cache_key: "inference-net")

    assert %{"context_length" => context, "max_completion_tokens" => output} =
             Enum.find(raw["data"], &(&1["id"] == model.id))

    assert is_integer(context) and context > 0
    assert is_integer(output) and output > 0 and output <= context
    assert model.limits == %{context: context, output: output}
    assert model.capabilities.reasoning.effort.values == ~w(none low high max)
    assert model.capabilities.tools.enabled
    assert model.capabilities.json.strict

    for operation <- [:text, :object] do
      contract = model.execution[operation]
      assert contract.supported
      assert contract.family == "openai_chat_compatible"
      assert contract.wire_protocol == "openai_chat"
      assert contract.path == "/chat/completions"
    end
  end

  test "packages the prices from the cached Inference.net catalog" do
    {:ok, source} = InferenceNet.load(%{})

    for source_model <- source["inference"].models do
      assert {:ok, model} = LLMDB.model({:inference, source_model.id})
      assert model.cost == source_model.cost
    end
  end

  test "keeps documented tool exceptions executable without tool claims" do
    for id <- ["llama-3.2-1b-instruct", "inference-net/schematron-v2-small"] do
      assert {:ok, model} = LLMDB.model({:inference, id})
      refute model.catalog_only
      refute model.capabilities.tools.enabled
      refute model.capabilities.streaming.tool_calls
      assert model.capabilities.json.schema
      assert model.execution.text.supported
    end
  end
end
