defmodule LLMDB.ProviderRuntimeDataTest do
  use ExUnit.Case, async: true

  alias LLMDB.Provider
  alias LLMDB.Test.CatalogCache

  @openai_compatible [
    :openai,
    :openrouter,
    :groq,
    :xai,
    :zenmux,
    :mistral,
    :togetherai,
    :github_models,
    :perplexity,
    :cloudflare_workers_ai,
    :fireworks_ai,
    :minimax,
    :friendli,
    :deepseek,
    :alibaba,
    :venice,
    :cerebras,
    :cheaperinference,
    :reflection,
    :zai,
    :stepfun,
    :stepfun_ai,
    :uberllm,
    :nodecode,
    :hopscotch,
    :trustedrouter,
    :scrokroad,
    :bf16,
    :anubisrouter,
    :aiapi_network,
    :builditomi
  ]

  test "zai_coder uses the Z.AI coding endpoint" do
    provider = CatalogCache.built_snapshot().snapshot["providers"]["zai_coder"]
    assert provider["base_url"] == "https://api.z.ai/api/coding/paas/v4"
    assert provider["doc"] == "https://docs.z.ai/devpack/quick-start"
  end

  test "provider TOML owns every executable provider runtime policy" do
    {:ok, providers} = CatalogCache.load_local()

    Enum.each(@openai_compatible, fn id ->
      runtime = provider_runtime(providers, id)

      assert is_binary(runtime.base_url), "missing runtime base URL for #{id}"
      assert runtime.auth.type == "bearer"

      assert is_list(runtime.auth.env) and runtime.auth.env != [],
             "missing runtime auth env for #{id}"

      assert runtime.execution.text == "openai_chat_compatible"
      assert runtime.execution.object == "openai_chat_compatible"
    end)

    for {id, family} <- [
          anthropic: "anthropic_messages",
          google: "google_generate_content",
          cohere: "cohere_chat"
        ] do
      runtime = provider_runtime(providers, id)
      assert runtime.execution.text == family
      assert is_list(runtime.auth.env) and runtime.auth.env != []
    end

    ollama_cloud = provider_runtime(providers, :ollama_cloud)
    assert ollama_cloud.execution.text == "openai_chat_compatible"
    refute Map.has_key?(ollama_cloud.execution, :object)

    albert = provider_runtime(providers, :albert)
    assert albert.base_url == "https://albert.api.etalab.gouv.fr/v1"
    assert albert.auth.type == "bearer"
    assert albert.auth.env == ["ALBERT_API_KEY"]
    assert albert.execution.rerank == "cohere_rerank_compatible"
    assert albert.execution.transcription == "openai_transcription"
    assert Map.get(albert.execution, :text) == nil
    assert Map.get(albert.execution, :object) == nil

    elevenlabs = provider_runtime(providers, :elevenlabs)
    assert elevenlabs.auth.env == ["ELEVENLABS_API_KEY"]
    assert elevenlabs.execution.speech == "elevenlabs_speech"
    assert elevenlabs.execution.transcription == "elevenlabs_transcription"

    typesafe = provider_runtime(providers, :typesafe)
    assert typesafe.base_url == "https://api.typesafe.ai"
    assert typesafe.auth.type == "bearer"
    assert typesafe.auth.env == ["TYPESAFE_API_KEY"]
    assert typesafe.execution.evaluate == "typesafe_systemone"
    assert Map.get(typesafe.execution, :text) == nil
    assert Map.get(typesafe.execution, :object) == nil
  end

  test "GreenPT routes reviewed text and structured output models to chat completions" do
    assert {:ok, provider} = LLMDB.provider(:greenpt)
    refute provider.catalog_only
    assert %{type: "bearer", env: ["GREENPT_API_KEY"]} = provider.runtime.auth

    for id <- ~w(deepseek-v4.1-flash-1214 glm-5.4) do
      assert {:ok, model} = LLMDB.model(:greenpt, id)
      refute model.catalog_only
      assert (model.provider_model_id || model.id) == id
      assert %{native: true, schema: true} = model.capabilities.json

      for operation <- [:text, :object] do
        assert %{
                 supported: true,
                 family: "openai_chat_compatible",
                 wire_protocol: "openai_chat",
                 path: path
               } = Map.fetch!(model.execution, operation)

        assert provider.runtime.base_url <> path == "https://api.greenpt.ai/v1/chat/completions"
      end
    end
  end

  test "Scaleway Whisper has a transcription contract with the documented request model ID" do
    provider = CatalogCache.built_snapshot().snapshot["providers"]["scaleway"]
    model = provider["models"]["whisper-large-v3"]

    refute provider["catalog_only"]
    assert provider["runtime"]["auth"]["type"] == "bearer"
    assert provider["runtime"]["auth"]["env"] == ["SCALEWAY_API_KEY"]

    refute model["catalog_only"]

    assert %{"transcription" => transcription} = model["execution"]
    assert map_size(model["execution"]) == 1
    assert transcription["supported"]
    assert transcription["family"] == "openai_transcription"
    assert transcription["wire_protocol"] == "openai_transcription"
    wire_id = transcription["provider_model_id"] || model["provider_model_id"] || model["id"]
    assert wire_id == "whisper-large-v3"

    base_url = transcription["base_url"] || provider["runtime"]["base_url"]
    assert base_url <> transcription["path"] == "https://api.scaleway.ai/v1/audio/transcriptions"
  end

  defp provider_runtime(providers, id) do
    providers
    |> Map.fetch!(Atom.to_string(id))
    |> Map.delete(:models)
    |> Map.put(:id, id)
    |> Provider.new!()
    |> Map.fetch!(:runtime)
  end
end
