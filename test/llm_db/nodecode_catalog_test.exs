defmodule LLMDB.NodecodeCatalogTest do
  use ExUnit.Case, async: false

  alias LLMDB.Generated.ProviderRegistry
  alias LLMDB.Packaged

  setup do
    {:ok, _snapshot} = LLMDB.load()
    :ok
  end

  test "packages Nodecode's executable OpenAI-compatible runtime contract" do
    assert {:ok, provider} = LLMDB.provider(:nodecode)
    refute provider.catalog_only
    assert provider.name == "Nodecode"
    assert provider.base_url == "https://api.nodecode.ai/v1"
    assert provider.doc == "https://nodecode.ai/docs/cyber"
    assert provider.env == ["NODECODE_API_KEY"]
    assert provider.runtime.base_url == "https://api.nodecode.ai/v1"
    assert provider.runtime.doc_url == "https://nodecode.ai/docs/cyber"
    assert %{type: "bearer", env: ["NODECODE_API_KEY"]} = provider.runtime.auth
    assert {:ok, :nodecode} = ProviderRegistry.fetch("nodecode")

    packaged = Packaged.snapshot()["providers"]["nodecode"]
    refute packaged["catalog_only"]
    assert packaged["runtime"]["base_url"] == "https://api.nodecode.ai/v1"
    assert packaged["runtime"]["auth"]["type"] == "bearer"
    assert packaged["runtime"]["auth"]["env"] == ["NODECODE_API_KEY"]
  end

  test "packages nodecode-cyber-v1 with verified execution contracts and capabilities" do
    assert {:ok, model} = LLMDB.model("nodecode:nodecode-cyber-v1")
    assert model.id == "nodecode-cyber-v1"
    assert model.provider == :nodecode
    assert (model.provider_model_id || model.id) == "nodecode-cyber-v1"
    assert model.doc_url == "https://nodecode.ai/docs/cyber"
    refute model.catalog_only

    assert model.limits == %{context: 1_048_576, output: 131_072}
    assert %{input: 0.33, cache_read: 0.009, output: 1.32} = model.cost
    assert model.modalities == %{input: [:text, :image], output: [:text]}

    assert Enum.sort(Map.keys(model.execution)) == [:object, :text]

    for operation <- [:text, :object] do
      assert %{
               supported: true,
               family: "openai_chat_compatible",
               wire_protocol: "openai_chat",
               transport: "http_request",
               path: "/chat/completions"
             } = model.execution[operation]
    end

    assert model.capabilities.chat
    refute model.capabilities.embeddings
    refute model.capabilities.rerank
    assert model.capabilities.reasoning.enabled
    assert model.capabilities.reasoning.effort.supported
    assert model.capabilities.reasoning.effort.values == ["none", "low", "medium", "high", "max"]
    assert model.capabilities.reasoning.thinking.supported
    assert model.capabilities.reasoning.thinking.disable_supported
    assert model.capabilities.reasoning.thinking.raw_output_supported
    assert model.capabilities.tools.enabled
    assert model.capabilities.tools.streaming
    assert model.capabilities.tools.strict
    assert model.capabilities.tools.parallel
    assert model.capabilities.json == %{native: true, schema: true, strict: true}
    assert model.capabilities.caching == %{type: "implicit"}
    assert model.capabilities.streaming == %{text: true, tool_calls: true}

    assert model.extra["supported_endpoints"] == [
             "/v1/chat/completions",
             "/v1/responses",
             "/v1/messages"
           ]
  end
end
