defmodule LLMDB.CatalogExecutionTest do
  use ExUnit.Case, async: true

  test "Scribe uses the transcription endpoint of each provider" do
    native = model(:elevenlabs, "scribe_v2")
    assert native.modalities == %{input: [:audio], output: [:text]}

    assert only_operation(native, :transcription, "elevenlabs_transcription").path ==
             "/v1/speech-to-text"

    routed = model(:openrouter, "elevenlabs/scribe-v2")
    assert routed.modalities == %{input: [:audio], output: [:transcription]}

    assert only_operation(routed, :transcription, "openai_transcription").path ==
             "/audio/transcriptions"
  end

  test "ElevenLabs speech takes the voice ID in the path" do
    for id <- ~w(eleven_flash_v2_5 eleven_multilingual_v2 eleven_turbo_v2_5 eleven_v3) do
      speech = only_operation(model(:elevenlabs, id), :speech, "elevenlabs_speech")
      assert speech.path == "/v1/text-to-speech/{voice_id}"
    end
  end

  test "only the H3 video models use the MiniMax V2 video endpoint" do
    for id <- ~w(MiniMax-H3 MiniMax-H3-Highspeed MiniMax-H3-Lite) do
      model = model(:minimax, id)
      assert model.modalities == %{input: [:text], output: [:video]}
      video = only_operation(model, :video, "minimax_video_v2")
      assert video.base_url <> video.path == "https://api.minimax.io/v2/video_generation"
    end

    assert model(:minimax, "image-01").execution.image.path == "/image_generation"
    refute Map.has_key?(model(:minimax, "MiniMax-M3").execution, :video)
  end

  test "Grok Imagine Image 2.0 uses image generation" do
    model = model(:xai, "grok-imagine-image-2.0")
    refute model.capabilities.chat
    assert model.modalities.output == [:image]
    assert only_operation(model, :image, "openai_images").path == "/images/generations"
  end

  test "Gemini embedding paths use one models prefix for single and batch requests" do
    for id <- ~w(gemini-embedding-001 gemini-embedding-2) do
      model = model(:google, id)
      embed = only_operation(model, :embed, "google_embed_content")
      wire_id = embed[:provider_model_id] || model.provider_model_id || model.id
      batch = model.extra["batch_embed_path"]

      assert String.replace(embed.path, "{provider_model_id}", wire_id) ==
               "/models/#{id}:embedContent"

      assert String.replace(batch, "{provider_model_id}", wire_id) ==
               "/models/#{id}:batchEmbedContents"
    end
  end

  test "GPT-5.6 Luna, Sol and Terra default to Responses for text and objects" do
    for id <- ~w(gpt-5.6-luna gpt-5.6-sol gpt-5.6-terra), op <- [:text, :object] do
      model = model(:openai, id)
      assert model.capabilities.chat
      assert model.extra["wire"]["protocol"] == "openai_responses"

      assert %{
               supported: true,
               family: "openai_responses_compatible",
               path: "/responses",
               wire_protocol: "openai_responses"
             } = model.execution[op]
    end
  end

  defp model(provider, id) do
    assert {:ok, model} = LLMDB.model(provider, id, match: :exact, catalog: :base)
    refute model.catalog_only
    model
  end

  defp only_operation(model, operation, protocol) do
    assert Map.keys(model.execution) == [operation]

    assert %{supported: true, family: ^protocol, wire_protocol: ^protocol} =
             model.execution[operation]
  end
end
