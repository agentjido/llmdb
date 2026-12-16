defmodule LLMDB.GoogleMetadataTest do
  use ExUnit.Case, async: true

  alias LLMDB.Build.Normalize
  alias LLMDB.ExecutionContract
  alias LLMDB.Maintenance.Pricing, as: PricingValidation
  alias LLMDB.Model
  alias LLMDB.Pricing
  alias LLMDB.Provider
  alias LLMDB.Sources.Local
  alias LLMDB.Validate

  @local_dir "priv/llm_db/local"

  @retired_lifecycle %{
    "gemini-2.0-flash" => {"2026-06-01", "gemini-3.6-flash"},
    "gemini-2.0-flash-001" => {"2026-06-01", "gemini-3.6-flash"},
    "gemini-2.0-flash-lite" => {"2026-06-01", "gemini-3.1-flash-lite"},
    "gemini-2.0-flash-lite-001" => {"2026-06-01", "gemini-3.1-flash-lite"},
    "gemini-3-pro-preview" => {"2026-03-09", "gemini-3.1-pro-preview"},
    "gemini-3.1-flash-lite-preview" => {"2026-05-25", "gemini-3.1-flash-lite"},
    "gemini-3.1-flash-image-preview" => {"2026-06-25", "gemini-nano-banana-2.1"},
    "gemini-3-pro-image-preview" => {"2026-06-25", "gemini-3-pro-image"},
    "gemini-robotics-er-1.5-preview" => {"2026-04-30", "gemini-robotics-er-2-preview"},
    "imagen-4.0-fast-generate-001" => {"2026-08-17", "gemini-nano-banana-2.1"},
    "imagen-4.0-generate-001" => {"2026-08-17", "gemini-nano-banana-2.1"},
    "imagen-4.0-ultra-generate-001" => {"2026-08-17", "gemini-nano-banana-2.1"}
  }

  @deprecated_lifecycle %{
    "gemini-2.5-flash" => {nil, "gemini-3.5-flash-lite"},
    "gemini-2.5-flash-image" => {"2027-03-15", "gemini-3.1-flash-lite-image"},
    "gemini-2.5-pro" => {nil, "gemini-3.8-flash"},
    "gemini-4-argon" => {nil, "gemini-4-carbon"}
  }

  test "Google provider metadata points at Gemini API docs and accepted API key env vars" do
    {provider, _models} = google_provider_and_models()

    assert provider.doc == "https://ai.google.dev/gemini-api/docs"
    assert provider.env == ["GOOGLE_API_KEY", "GEMINI_API_KEY"]
  end

  test "Gemini Decision 1 describes multimodal evaluation without generation" do
    {_provider, models} = google_provider_and_models()
    model = Map.fetch!(models, "gemini-decision-1")

    assert model.name == "Gemini Decision 1"
    assert model.provider_model_id == "gemini-decision-1"
    assert model.release_date == "2026-11-11"
    assert model.doc_url == "https://aistudio.google.com/docs/models/gemini-decision-1"
    assert model.limits.context == 262_144
    assert model.limits.input == 262_144
    assert model.modalities.input == [:text, :image, :video, :audio, :pdf]
    assert model.modalities.output == [:decisions]
    assert model.capabilities.evaluate
    refute model.capabilities.chat
    refute model.capabilities.embeddings
    refute model.capabilities.reasoning.enabled
    refute model.capabilities.tools.enabled
    refute model.capabilities.streaming.text
    refute model.capabilities.batch.supported
    refute model.capabilities.code_execution.supported
    assert model.extra.decisions.question_types == ["noul", "choice", "score"]
    assert model.extra.decisions.max_questions == 1000
    assert model.extra.decisions.min_choices == 2
    assert model.extra.decisions.max_choices == 255
    assert model.extra.decisions.min_score_levels == 2
    assert model.extra.decisions.max_score_levels == 255
    assert model.extra.decisions.output_tokens == 0
    assert model.lifecycle.status == "active"
  end

  test "Gemini Decision 1 has a validated direct Google evaluation contract" do
    {provider, models} = google_provider_and_models()
    model = Map.fetch!(models, "gemini-decision-1")
    {[provider], [model]} = ExecutionContract.enrich_for_validation([provider], [model])

    refute model.catalog_only
    assert Map.keys(model.execution) == [:evaluate]
    assert model.execution.evaluate.supported
    assert model.execution.evaluate.family == "google_decisions"
    assert model.execution.evaluate.wire_protocol == "google_decisions"
    assert model.execution.evaluate.transport == "http"

    assert model.execution.evaluate.base_url ==
             "https://generativelanguage.googleapis.com/v1beta"

    assert model.execution.evaluate.path == "/decisions"
    assert model.execution.evaluate.provider_model_id == "gemini-decision-1"
    assert provider.runtime.auth.type == "header"
    assert provider.runtime.auth.header_name == "x-goog-api-key"
    assert :ok = Validate.validate_runtime_contract([provider], [model])
  end

  test "Gemini Decision 1 charges only input tokens after provider pricing enrichment" do
    {provider, models} = google_provider_and_models()
    model = Map.fetch!(models, "gemini-decision-1")
    model = Pricing.apply_offer_pricing(model, nil)
    [model] = LLMDB.Archive.apply_catalog_pricing([provider], [model])

    assert model.cost.input == 0.10
    assert model.cost.output == 0.0

    assert {:ok, %{components: components, unresolved: [], errors: []}} =
             PricingValidation.select_components(model)

    assert Enum.sort(Enum.map(components, & &1.id)) == ["token.input", "token.output"]
    assert pricing_component(model, "token.input").per == 1_000_000
    assert pricing_rate(model, "token.input") == 0.10
    assert pricing_rate(model, "token.output") == 0.0
  end

  test "local Google overrides codify official Gemini deprecation schedules" do
    {_provider, models} = google_provider_and_models()

    Enum.each(@retired_lifecycle, fn {model_id, {retires_at, replacement}} ->
      model = Map.fetch!(models, model_id)

      assert model.lifecycle.status == "retired"
      assert Map.get(model.lifecycle, :retires_at) == retires_at
      assert model.lifecycle.replacement == replacement
      assert model.deprecated
      assert model.retired
      assert Model.effective_status(model, ~U[2026-12-07 00:00:00Z]) == "retired"
    end)

    Enum.each(@deprecated_lifecycle, fn {model_id, {retires_at, replacement}} ->
      model = Map.fetch!(models, model_id)

      assert model.lifecycle.status == "deprecated"
      assert Map.get(model.lifecycle, :retires_at) == retires_at
      assert Map.get(model.lifecycle, :replacement) == replacement
      assert model.deprecated
      refute model.retired
    end)

    for model_id <- ~w(gemini-2.5-flash-lite gemini-3.1-flash-lite gemini-embedding-001) do
      model = Map.fetch!(models, model_id)

      assert model.lifecycle.status == "active"
      assert is_nil(Map.get(model.lifecycle, :retires_at))
      refute model.deprecated
    end
  end

  test "local Google overrides capture docs-only image and embedding metadata" do
    {_provider, models} = google_provider_and_models()

    flash_image = Map.fetch!(models, "gemini-3.1-flash-image")
    assert flash_image.limits.context == 131_072
    assert flash_image.limits.output == 32_768
    assert flash_image.cost.input == 0.5
    assert flash_image.cost.output == 3.0
    assert flash_image.modalities.input == [:text, :image, :pdf]
    assert flash_image.modalities.output == [:text, :image]
    assert flash_image.capabilities.reasoning.enabled
    assert pricing_rate(flash_image, "image.output.4k") == 0.151

    pro_image = Map.fetch!(models, "gemini-3-pro-image")
    assert pro_image.limits.context == 65_536
    assert pro_image.limits.output == 32_768
    assert pro_image.cost.input == 2.0
    assert pro_image.cost.output == 12.0
    assert pro_image.capabilities.json.schema
    assert pricing_rate(pro_image, "image.output.4096x4096") == 0.24

    embedding = Map.fetch!(models, "gemini-embedding-2")
    assert embedding.limits.context == 8192
    assert embedding.cost.input == 0.20
    assert embedding.cost.image == 0.45
    assert embedding.cost.audio == 6.50
    assert embedding.cost.input_video == 12.00
    assert embedding.modalities.input == [:text, :image, :video, :audio, :pdf]
    assert embedding.modalities.output == [:embedding]
    assert embedding.capabilities.embeddings.min_dimensions == 128
    assert embedding.capabilities.embeddings.max_dimensions == 3072
  end

  test "local Google Vertex metadata captures Gemini Embedding 2" do
    {_provider, models} = local_provider_and_models(:google_vertex)
    embedding = Map.fetch!(models, "gemini-embedding-2")

    assert embedding.name == "Gemini Embedding 2"
    assert embedding.limits.context == 8192
    assert embedding.cost.input == 0.20
    assert embedding.cost.image == 0.45
    assert embedding.cost.audio == 6.50
    assert embedding.cost.input_video == 12.00
    assert embedding.modalities.input == [:text, :image, :video, :audio, :pdf]
    assert embedding.modalities.output == [:embedding]
    refute embedding.capabilities.chat
    assert embedding.capabilities.embeddings.min_dimensions == 128
    assert embedding.capabilities.embeddings.max_dimensions == 3072
  end

  test "local Google overrides capture Gemini 3.8 Flash metadata" do
    {_provider, models} = google_provider_and_models()
    model = Map.fetch!(models, "gemini-3.8-flash")

    assert model.name == "Gemini 3.8 Flash"
    assert model.doc_url == "https://ai.google.dev/gemini-api/docs/models/gemini-3.8-flash"
    assert model.release_date == "2026-09-02"
    assert model.knowledge == "2026-03"
    assert model.limits.context == 1_048_576
    assert model.limits.input == 1_048_576
    assert model.limits.output == 65_536
    assert model.cost.input == 0.75
    assert model.cost.output == 3.75
    assert model.cost.cache_read == 0.075
    assert pricing_rate(model, "token.input.batch") == 0.375
    assert pricing_rate(model, "token.output.batch") == 1.875
    assert pricing_rate(model, "token.cache_read.batch") == 0.0375
    assert model.modalities.input == [:text, :image, :video, :audio, :pdf]
    assert model.modalities.output == [:text]
    assert model.capabilities.reasoning.enabled
    assert model.capabilities.reasoning.effort.supported
    assert model.capabilities.reasoning.effort.values == ["low", "medium", "high"]
    assert model.capabilities.tools.enabled
    assert model.capabilities.json.schema
    assert model.capabilities.caching.type == "explicit"
    assert model.capabilities.batch.supported
    assert model.capabilities.code_execution.supported
    assert model.lifecycle.status == "active"
    assert model.extra.availability == "general"
  end

  test "local Google overrides capture Gemini 4 Argon metadata" do
    {_provider, models} = google_provider_and_models()
    model = Map.fetch!(models, "gemini-4-argon")

    assert model.name == "Gemini 4 Argon"
    assert model.family == "gemini"
    assert model.doc_url == "https://ai.google.dev/gemini-api/docs/models/gemini-4-argon"
    assert model.release_date == "2026-10-13"
    assert model.last_updated == "2026-10-13"
    assert model.knowledge == "2026-03"
    assert model.limits.context == 1_048_576
    assert model.limits.input == 1_048_576
    assert model.limits.output == 1_048_576
    assert model.cost.input == 2.0
    assert model.cost.output == 10.0
    assert model.cost.cache_read == 0.1
    assert pricing_component(model, "pricing.batch").multiplier == 0.5
    assert pricing_component(model, "pricing.flex").multiplier == 0.5
    assert pricing_component(model, "pricing.priority").multiplier == 1.8
    assert model.modalities.input == [:text, :image, :video, :audio, :pdf]
    assert model.modalities.output == [:text]
    assert model.capabilities.reasoning.enabled
    assert model.capabilities.reasoning.effort.supported
    assert model.capabilities.reasoning.effort.values == ["low", "medium", "high"]
    assert model.capabilities.reasoning.effort.default == "medium"
    assert model.capabilities.tools.enabled
    assert model.capabilities.json.schema
    assert model.capabilities.caching.type == "implicit"
    assert model.capabilities.batch.supported
    assert model.capabilities.code_execution.supported
    assert model.lifecycle.status == "deprecated"
    assert model.extra.availability == "general"
    assert model.extra.long_decode
    assert model.extra.default_synchronous_output_limit == 65_536
    refute model.extra.explicit_caching
    refute model.extra.live_api

    priced_model = Pricing.apply_offer_pricing(model, nil)

    for {context, expected_modifier} <- [
          {[api: "generate_content", service_tier: "standard"], nil},
          {[api: "batch", service_tier: "standard"], "pricing.batch"},
          {[api: "generate_content", service_tier: "flex"], "pricing.flex"},
          {[api: "generate_content", service_tier: "priority"], "pricing.priority"}
        ] do
      assert {:ok, %{components: components, unresolved: [], errors: []}} =
               PricingValidation.select_components(
                 priced_model,
                 Keyword.put(context, :pricing_period, "introductory")
               )

      modifier_ids =
        components
        |> Enum.filter(&(&1.kind == "other"))
        |> Enum.map(& &1.id)

      assert modifier_ids == List.wrap(expected_modifier)
      assert Enum.count(components, &(&1.kind == "token")) == 3
    end
  end

  test "local Google overrides capture Gemini 4 Carbon metadata" do
    {_provider, models} = google_provider_and_models()
    model = Map.fetch!(models, "gemini-4-carbon")

    assert model.name == "Gemini 4 Carbon"
    assert model.family == "gemini"
    assert model.aliases == []
    assert model.doc_url == "https://aistudio.google.com/docs/models/gemini-4-carbon"
    assert model.release_date == "2026-11-10"
    assert model.last_updated == "2026-11-10"
    assert model.knowledge == "2026-03"
    assert model.limits.context == 1_048_576
    assert model.limits.input == 1_048_576
    assert model.limits.output == 1_048_576
    assert model.cost.input == 2.0
    assert model.cost.output == 10.0
    assert model.cost.cache_read == 0.1
    assert pricing_component(model, "pricing.batch").multiplier == 0.5
    assert pricing_component(model, "pricing.flex").multiplier == 0.5
    assert pricing_component(model, "pricing.priority").multiplier == 1.8
    assert model.modalities.input == [:text, :image, :video, :audio, :pdf]
    assert model.modalities.output == [:text]
    assert model.capabilities.reasoning.enabled
    assert model.capabilities.reasoning.effort.supported
    assert model.capabilities.reasoning.effort.values == ["low", "medium", "high"]
    assert model.capabilities.reasoning.effort.default == "medium"
    assert model.capabilities.tools.enabled
    assert model.capabilities.json.schema
    assert model.capabilities.caching.type == "implicit"
    assert model.capabilities.batch.supported
    assert model.capabilities.code_execution.supported
    assert model.lifecycle.status == "active"
    assert model.extra.availability == "general"
    assert model.extra.long_decode
    assert model.extra.default_synchronous_output_limit == 65_536
    assert model.extra.computer_use == "supported"
    assert model.extra.sampling_parameters_ignored
    refute model.extra.explicit_caching
    refute model.extra.live_api
    assert model.extra.pricing.sources_checked_at == "2026-11-10"
    assert model.extra.pricing.introductory_pricing_ends == "2026-11-30"
    assert model.extra.pricing.standard_pricing_starts == "2026-12-01"
    assert model.extra.pricing.maps_free_monthly_allowance == 5_000
    assert model.extra.pricing.maps_allowance_scope == "shared_across_gemini_3_and_newer"
    refute model.extra.pricing.free_tier

    assert "https://deepmind.google/models/model-cards/gemini-4-carbon/" in model.extra.source_urls
  end

  test "local Google overrides capture Gemini 4 Hydrogen metadata" do
    {_provider, models} = google_provider_and_models()
    model = Map.fetch!(models, "gemini-4-hydrogen")

    assert model.name == "Gemini 4 Hydrogen"
    assert model.family == "gemini"
    assert model.doc_url == "https://aistudio.google.com/docs/models/gemini-4-hydrogen"
    assert model.release_date == "2026-11-12"
    assert model.last_updated == "2026-11-13"
    assert model.knowledge == "2026-03"
    assert model.limits.context == 1_048_576
    assert model.limits.input == 1_048_576
    assert model.limits.output == 1_048_576
    assert model.cost.input == 1.5
    assert model.cost.output == 7.5
    assert model.cost.cache_read == 0.075
    assert pricing_component(model, "pricing.batch").multiplier == 0.5
    assert pricing_component(model, "pricing.flex").multiplier == 0.5
    assert pricing_component(model, "pricing.priority").multiplier == 1.8
    assert model.modalities.input == [:text, :image, :video, :audio, :pdf]
    assert model.modalities.output == [:text]
    assert model.capabilities.reasoning.enabled
    assert model.capabilities.reasoning.effort.values == ["low", "medium", "high", "xhigh"]
    assert model.capabilities.reasoning.effort.default == "high"
    assert model.capabilities.tools.enabled
    assert model.capabilities.json.schema
    assert model.capabilities.caching.type == "implicit"
    assert model.capabilities.batch.supported
    assert model.capabilities.code_execution.supported
    assert model.lifecycle.status == "active"
    assert model.extra.long_decode
    assert model.extra.default_synchronous_output_limit == 65_536
    assert model.extra.computer_use == "supported"
    assert model.extra.sampling_parameters_ignored
    refute model.extra.explicit_caching
    refute model.extra.live_api
    assert model.extra.pricing.cache_write_starts == "2027-01-12"
    assert model.extra.pricing.cache_write == 1.875
    assert model.extra.pricing.free_tier

    assert "https://deepmind.google/models/model-cards/gemini-4-hydrogen/" in model.extra.source_urls
  end

  test "Argon has executable text and object contracts without a remote cache" do
    {provider, models} = google_provider_and_models()
    model = Map.fetch!(models, "gemini-4-argon")
    enriched = ExecutionContract.enrich_model(model, ExecutionContract.enrich_provider(provider))

    refute enriched.catalog_only
    assert enriched.execution.text.family == "google_generate_content"
    assert enriched.execution.object.family == "google_generate_content"
    refute enriched.extra.long_decode_requires_background
    assert enriched.extra.long_decode_interactions_requires_background
    assert enriched.extra.long_decode_generate_content_continuation
  end

  test "Carbon has executable text and object contracts without a remote cache" do
    {provider, models} = google_provider_and_models()
    model = Map.fetch!(models, "gemini-4-carbon")
    enriched = ExecutionContract.enrich_model(model, ExecutionContract.enrich_provider(provider))

    refute enriched.catalog_only
    assert enriched.execution.text.family == "google_generate_content"
    assert enriched.execution.object.family == "google_generate_content"
    assert "generateContent" in enriched.extra.supported_generation_methods
    refute enriched.extra.long_decode_requires_background
    refute enriched.extra.long_decode_interactions_requires_background
    assert enriched.extra.long_decode_generate_content_continuation
  end

  test "Hydrogen has executable text and object contracts without a remote cache" do
    {provider, models} = google_provider_and_models()
    model = Map.fetch!(models, "gemini-4-hydrogen")
    enriched = ExecutionContract.enrich_model(model, ExecutionContract.enrich_provider(provider))

    refute enriched.catalog_only
    assert enriched.execution.text.family == "google_generate_content"
    assert enriched.execution.object.family == "google_generate_content"
    assert "generateContent" in enriched.extra.supported_generation_methods
    refute enriched.extra.long_decode_requires_background
    refute enriched.extra.long_decode_interactions_requires_background
    assert enriched.extra.long_decode_generate_content_continuation
  end

  test "Hydrogen selects standard, Batch, Flex, and Priority pricing" do
    {provider, models} = google_provider_and_models()
    model = Map.fetch!(models, "gemini-4-hydrogen")
    model = Pricing.apply_offer_pricing(model, nil)
    [model] = LLMDB.Archive.apply_catalog_pricing([provider], [model])

    for {context, factor} <- [
          {[api: "generate_content", service_tier: "standard"], 1.0},
          {[api: "batch", service_tier: "priority"], 0.5},
          {[api: "generate_content", service_tier: "flex"], 0.5},
          {[api: "generate_content", service_tier: "priority"], 1.8}
        ] do
      assert {:ok, selection} = PricingValidation.select_components(model, context)

      tokens = Enum.filter(selection.components, &(&1.kind == "token"))
      assert length(tokens) == 3
      modifiers = Enum.filter(selection.components, &(&1.kind == "other"))
      actual_factor = Enum.reduce(modifiers, 1.0, &(&1.multiplier * &2))
      assert_in_delta actual_factor, factor, 1.0e-9

      for {meter, rate} <-
            Enum.zip(~w(input_tokens output_tokens cache_read_tokens), [1.5, 7.5, 0.075]) do
        component = Enum.find(tokens, &(&1.meter == meter))
        assert_in_delta component.rate * actual_factor, rate * factor, 1.0e-9
      end
    end
  end

  test "Argon selects both price periods and models Search and Maps pricing" do
    assert_gemini_4_price_periods("gemini-4-argon")
  end

  test "Carbon selects both price periods and models Search and Maps pricing" do
    assert_gemini_4_price_periods("gemini-4-carbon")
  end

  defp assert_gemini_4_price_periods(model_id) do
    {provider, models} = google_provider_and_models()
    model = Map.fetch!(models, model_id)
    model = Pricing.apply_offer_pricing(model, nil)
    [model] = LLMDB.Archive.apply_catalog_pricing([provider], [model])

    for {period, rates} <- [{"introductory", [2.0, 10.0, 0.1]}, {"standard", [4.0, 20.0, 0.2]}],
        {context, factor} <- [
          {[api: "generate_content", service_tier: "standard"], 1.0},
          {[api: "batch", service_tier: "priority"], 0.5},
          {[api: "generate_content", service_tier: "flex"], 0.5},
          {[api: "generate_content", service_tier: "priority"], 1.8}
        ] do
      assert {:ok, selection} =
               PricingValidation.select_components(
                 model,
                 Keyword.put(context, :pricing_period, period)
               )

      tokens = Enum.filter(selection.components, &(&1.kind == "token"))
      assert length(tokens) == 3
      modifiers = Enum.filter(selection.components, &(&1.kind == "other"))
      actual_factor = Enum.reduce(modifiers, 1.0, &(&1.multiplier * &2))
      assert_in_delta actual_factor, factor, 1.0e-9

      for {meter, rate} <- Enum.zip(~w(input_tokens output_tokens cache_read_tokens), rates) do
        component = Enum.find(tokens, &(&1.meter == meter))
        assert_in_delta component.rate * actual_factor, rate * factor, 1.0e-9
      end

      [search] = Enum.filter(selection.components, &(&1.id == "tool.web_search"))
      assert search.rate == 14.0
      assert search.unit == "query"
      assert search.meter == "web_search_queries"
      assert search.per == 1000

      [maps] = Enum.filter(selection.components, &(&1.id == "tool.google_maps"))
      assert maps.rate == 14.0
      assert maps.unit == "query"
      assert maps.tool == "google_maps"
      assert maps.meter == "google_maps_queries"
      assert maps.per == 1000
    end

    assert model.extra.pricing.maps_free_monthly_allowance == 5_000
    assert model.extra.pricing.maps_allowance_scope == "shared_across_gemini_3_and_newer"

    assert {:error, %{unresolved: unresolved}} =
             PricingValidation.select_components(model,
               api: "generate_content",
               service_tier: "standard"
             )

    assert length(unresolved) == 6

    assert {:error, %{errors: errors}} =
             PricingValidation.select_components(model,
               api: "generate_content",
               service_tier: "standard",
               pricing_period: "unknown"
             )

    assert Enum.any?(errors, &(&1.code == :missing_rate_for_group))
  end

  defp google_provider_and_models, do: local_provider_and_models(:google)

  defp local_provider_and_models(provider_id) do
    {:ok, data} = Local.load(%{dir: @local_dir})
    local = Map.fetch!(data, Atom.to_string(provider_id))
    provider = local |> Map.delete(:models) |> Map.put(:id, provider_id) |> Provider.new!()

    models =
      local.models
      |> Normalize.normalize_models()
      |> Enum.map(&Model.new!/1)
      |> Map.new(&{&1.id, &1})

    {provider, models}
  end

  defp pricing_rate(model, component_id) do
    model
    |> pricing_component(component_id)
    |> Map.fetch!(:rate)
  end

  defp pricing_component(model, component_id) do
    Enum.find(model.pricing.components, &(&1.id == component_id))
  end
end
