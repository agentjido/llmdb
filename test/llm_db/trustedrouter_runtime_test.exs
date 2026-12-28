defmodule LLMDB.TrustedRouterRuntimeTest do
  use ExUnit.Case, async: true

  alias LLMDB.Enrich.RuntimeContract
  alias LLMDB.Provider
  alias LLMDB.Sources.Local
  alias LLMDB.Sources.Remote

  test "declares TrustedRouter's OpenAI chat compatible runtime contract" do
    {:ok, providers} = Local.load(%{dir: "priv/llm_db/local"})

    provider =
      providers
      |> Map.fetch!("trustedrouter")
      |> Map.delete(:models)
      |> Map.put(:id, :trustedrouter)
      |> Provider.new!()
      |> RuntimeContract.enrich_provider()

    refute provider.catalog_only
    assert provider.runtime.base_url == "https://api.trustedrouter.com/v1"
    assert provider.runtime.default_headers == %{}
    assert provider.runtime.auth.type == "bearer"
    assert provider.runtime.auth.env == ["TRUSTEDROUTER_API_KEY"]
    assert provider.runtime.doc_url == "https://trustedrouter.com/docs"
  end

  test "routing pools have context windows and price ranges without fixed charges" do
    for name <- ~w(auto cheap fast zdr e2e confidential) do
      model = model("trustedrouter/" <> name)
      context = if name == "auto", do: 1_050_000, else: 1_048_576
      assert model.limits == %{context: context}
      assert model.modalities.input == [:text, :image]
      assert model.capabilities.tools.enabled
      assert model.capabilities.tools.forced_choice == name not in ~w(e2e confidential)
      assert model.capabilities.reasoning.enabled == (name == "fast")
      assert model.capabilities.json.schema
      assert model.execution.text.supported
      assert model.execution.object.supported
      assert model.cost == nil
      assert model.pricing == nil

      for direction <- ~w(input output) do
        assert [low, high] = model.extra["price_range_usd_per_million_tokens"][direction]
        assert low > 0 and low < high
      end
    end

    confidential = model("trustedrouter/confidential")
    assert confidential.extra["min_privacy"] == "confidential"
    assert confidential.execution.text.base_url == "https://api.confidential.trustedrouter.com/v1"
  end

  test "fusion panels cannot inherit the chat adapter or use sentinel prices" do
    for name <- ~w(synth synth-code) do
      panel = model("trustedrouter/" <> name)
      assert panel.catalog_only
      assert panel.limits == %{context: 200_000}
      assert panel.modalities.input == [:text]
      refute panel.capabilities.chat
      refute panel.capabilities.tools.enabled
      refute panel.capabilities.streaming.tool_calls
      refute panel.capabilities.reasoning.enabled
      refute panel.execution
      refute panel.cost
      refute panel.pricing
    end
  end

  test "verified chat routes keep imported limits and prices and support streamed tools" do
    {:ok, upstream} =
      Remote.load("https://models.dev/api.json",
        cache_dir: "priv/llm_db/upstream",
        cache_key: "models-dev"
      )

    for id <- ~w(deepseek/deepseek-v4-flash google/gemini-3.5-flash-lite) do
      imported = upstream["trustedrouter"]["models"][id]
      chat = model(id)
      assert chat.limits.context == imported["limit"]["context"]
      assert chat.limits.output == imported["limit"]["output"]
      assert chat.cost.input == imported["cost"]["input"]
      assert chat.cost.output == imported["cost"]["output"]
      assert chat.cost.cache_read == imported["cost"]["cache_read"]
      assert chat.capabilities.tools.forced_choice
      assert chat.capabilities.streaming.tool_calls
      assert chat.capabilities.streaming.text
      assert chat.capabilities.json.schema
      assert chat.execution.object.path == "/chat/completions"
    end
  end

  test "specialized routes expose only their verified operation" do
    for {id, op, protocol, path} <- [
          {"openai/text-embedding-3-small", :embed, "openai_embeddings", "/embeddings"},
          {"voyage/rerank-2.5", :rerank, "cohere_rerank", "/rerank"},
          {"x-ai/grok-voice-tts-1.0", :speech, "openai_speech", "/audio/speech"},
          {"openai/whisper-1", :transcription, "openai_transcription", "/audio/transcriptions"},
          {"tongyi-mai/z-image-turbo", :image, "trustedrouter_images", "/images"},
          {"bytedance/seedance-2.5", :video, "trustedrouter_video", "/videos"},
          {"trustedrouter/trev-1.0", :evaluate, "openrouter_decisions", "/v1/evaluate"}
        ] do
      route = model(id)
      refute route.catalog_only
      refute route.capabilities.chat
      assert Map.keys(route.execution) == [op]
      assert %{supported: true, path: ^path, wire_protocol: ^protocol} = route.execution[op]
    end

    assert model("openai/text-embedding-3-small").capabilities.embeddings
    assert model("voyage/rerank-2.5").capabilities.rerank
    decision = model("trustedrouter/trev-1.0")
    assert decision.capabilities.evaluate
    assert decision.execution.evaluate.provider_model_id == decision.id
    assert decision.execution.evaluate.base_url == "https://api.trustedrouter.com"
  end

  test "media prices use the provider's billing units" do
    for {id, meter, per, rate} <- [
          {"openai/whisper-1", "input.audio_seconds", 60, 0.00633},
          {"x-ai/grok-voice-tts-1.0", "input.billable_characters", 1_000_000, 15.825},
          {"tongyi-mai/z-image-turbo", {:image, nil}, 1, 0.005275}
        ] do
      assert {:ok, %{rates: %{^meter => %{per: ^per, rate: ^rate}}}} =
               LLMDB.Pricing.resolve(model(id), meters: [meter])
    end

    video = model("bytedance/seedance-2.5")
    assert {:error, _} = LLMDB.Pricing.resolve(video, meters: ["output_tokens"])

    for {resolution, rate} <- [{"480p", 11.2885}, {"720p", 11.2885}, {"1080p", 12.3435}] do
      assert {:ok, %{rates: %{"output_tokens" => %{per: 1_000_000, rate: ^rate}}}} =
               LLMDB.Pricing.resolve(video,
                 meters: ["output_tokens"],
                 context: %{resolution: resolution}
               )
    end
  end

  defp model(id) do
    assert {:ok, model} = LLMDB.model(:trustedrouter, id, match: :exact, catalog: :base)
    model
  end
end
