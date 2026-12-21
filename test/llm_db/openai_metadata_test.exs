defmodule LLMDB.OpenAIMetadataTest do
  use ExUnit.Case, async: true

  alias LLMDB.Build.Normalize
  alias LLMDB.Catalog
  alias LLMDB.Loader
  alias LLMDB.Model
  alias LLMDB.Packaged
  alias LLMDB.Pricing
  alias LLMDB.Snapshot.Builder
  alias LLMDB.Sources.Local

  @local_dir "priv/llm_db/local"

  test "GPT-6.3 Astra exposes persistent reasoning separately from fixed effort" do
    model = openai_model("gpt-6.3-astra")

    assert model.provider_model_id == "gpt-6.3-astra"
    assert model.limits == %{context: 1_050_000, input: 922_000, output: 128_000}
    assert model.modalities == %{input: [:text, :image, :audio], output: [:text]}
    assert model.extra.wire.protocol == "openai_responses"
    assert model.extra.responses.video_understanding_tool == "video_read"
    assert model.capabilities.tools.enabled
    assert model.capabilities.reasoning.effort.values == ~w(low medium high xhigh max)

    mode = model.extra.experimental["modes"]["persistent"]
    assert mode["supported"]
    assert mode["status"] == "beta"
    assert mode["apis"] == ["responses"]
    assert mode["constraints"]["omit"] == ["reasoning.effort"]

    assert mode["provider"]["body"] == %{
             "reasoning" => %{"experimental" => %{"persistent" => %{"deadline" => "24h"}}},
             "tools" => [%{"type" => "clock"}]
           }
  end

  test "GPT-6.3 Astra selects rates by context length and cache lifetime" do
    model = openai_model("gpt-6.3-astra")
    assert model.extra.pricing.mode_multipliers == %{batch: 0.5, fast: 2.0}
    refute Enum.any?(model.pricing.components, &match?(%{mode: "ultrafast"}, &1))

    for {tokens, ttl, input, output, read, write} <- [
          {272_000, "30m", 8.0, 40.0, 0.4, 10.0},
          {272_000, "12h", 8.0, 40.0, 0.4, 20.0},
          {272_001, "30m", 16.0, 60.0, 0.8, 20.0},
          {272_001, "12h", 16.0, 60.0, 0.8, 40.0}
        ] do
      selection =
        Pricing.components_for(model,
          input_tokens: tokens,
          cache_ttl: ttl,
          api: "responses",
          service_tier: "default",
          regional_processing: false
        )

      assert selection.unresolved == []
      assert Enum.map(selection.components, & &1.rate) == [input, output, read, write]
    end
  end

  @tag :tmp_dir
  test "Healthcare pricing resolves by exact ID without advertising an execution route", %{
    tmp_dir: dir
  } do
    assert {:ok, artifact} = Builder.build(output_dir: dir)
    %{snapshot_path: path} = Builder.write!(artifact)
    assert {:ok, catalog} = Loader.load(snapshot_source: {:file, path})

    for id <- ~w(gpt-6.2-astra-healthcare gpt-6.2-sol-healthcare gpt-6-astra-healthcare) do
      assert {:ok, {:openai, ^id, model}} = Catalog.resolve_model(catalog, :openai, id)
      assert model.catalog_only
      assert model.provider_model_id == id
      assert model.aliases == []

      for operation <- [:text, :object] do
        entry = model.execution[operation]
        assert entry.supported == false
        assert is_nil(entry[:path])
        assert is_nil(entry[:family])
        assert is_nil(entry[:wire_protocol])
      end
    end

    unknown = "gpt-6.2-astra-healthcare-example"

    assert {:error, :not_found} =
             Catalog.resolve_model(catalog, :openai, unknown)
  end

  test "Healthcare configurations use the published Standard and Fast rates for the full request" do
    meters = ~w(input_tokens output_tokens cache_read_tokens)

    for {id, short, long} <- [
          {"gpt-6.2-astra-healthcare", [8.0, 40.0, 0.4], [16.0, 60.0, 0.8]},
          {"gpt-6.2-sol-healthcare", [2.0, 10.0, 0.1], [4.0, 15.0, 0.2]},
          {"gpt-6-astra-healthcare", [10.0, 50.0, 1.0], [20.0, 75.0, 2.0]}
        ] do
      model = openai_model(id)
      assert model.extra.pricing.promotion =~ "at least through December 31, 2026"
      assert [model.cost.input, model.cost.output, model.cost.cache_read] == short

      for {tokens, prices} <- [{272_000, short}, {272_001, long}],
          {tier, factor} <- [{"default", 1}, {"fast", 2}] do
        context = [
          input_tokens: tokens,
          service_tier: tier,
          api: "responses",
          regional_processing: false
        ]

        assert {:ok, %{currency: "USD", rates: rates}} =
                 Pricing.resolve(model, meters: meters, context: context)

        for {meter, price} <- Enum.zip(meters, prices) do
          assert %{per: 1_000_000, unit: "token", charge_scope: "full_request", rate: rate} =
                   rates[meter]

          assert rate == price * factor
        end
      end
    end
  end

  test "Healthcare cache writes require a published rate for the model, tier and lifetime" do
    for {id, short, long} <- [
          {"gpt-6.2-astra-healthcare", [10.0, 20.0], [20.0, 40.0]},
          {"gpt-6.2-sol-healthcare", [2.5, 5.0], [5.0, 10.0]}
        ] do
      model = openai_model(id)

      for {tokens, prices} <- [{272_000, short}, {272_001, long}],
          {ttl, price} <- Enum.zip(["30m", "12h"], prices) do
        context = [
          input_tokens: tokens,
          cache_ttl: ttl,
          service_tier: "default",
          api: "responses",
          regional_processing: false
        ]

        assert {:ok, %{rates: %{"cache_write_tokens" => %{rate: ^price}}}} =
                 Pricing.resolve(model, meters: ["cache_write_tokens"], context: context)

        assert {:error, {:missing_rate, "cache_write_tokens"}} =
                 Pricing.resolve(model,
                   meters: ["cache_write_tokens"],
                   context: Keyword.put(context, :service_tier, "fast")
                 )
      end
    end
  end

  test "Healthcare configurations leave unlisted meters and tiers unpriced" do
    model = openai_model("gpt-6-astra-healthcare")

    context = [
      input_tokens: 1_000,
      service_tier: "default",
      cache_ttl: "30m",
      api: "responses",
      regional_processing: false
    ]

    assert {:error, {:missing_rate, "cache_write_tokens"}} =
             Pricing.resolve(model, meters: ["cache_write_tokens"], context: context)

    for change <- [[api: "batch"], [service_tier: "flex"]] do
      assert {:error, {:missing_rate, "input_tokens"}} =
               Pricing.resolve(model,
                 meters: ["input_tokens"],
                 context: Keyword.merge(context, change)
               )
    end

    assert {:ok, %{rates: %{"input_tokens" => %{rate: 11.0}}}} =
             Pricing.resolve(model,
               meters: ["input_tokens"],
               context: Keyword.put(context, :regional_processing, true)
             )
  end

  test "Daybreak models expose their context windows and Responses tool support" do
    cyber = openai_model("gpt-5.6-cyber")
    preview = openai_model("gpt-5.5-cyber-preview")

    for model <- [cyber, preview] do
      assert model.provider_model_id == model.id
      assert model.limits.context == 400_000
      assert model.limits.output == 128_000
      assert model.capabilities.tools.enabled
      assert model.extra.wire.protocol == "openai_responses"
    end

    assert cyber.limits.input == 272_000

    assert %{status: "deprecated", retires_at: "2027-02-01", replacement: "gpt-5.6-cyber"} =
             preview.lifecycle
  end

  test "Terra 6.1 records documented limits, modalities, and Responses tool calling" do
    model = openai_model("gpt-6.1-terra")

    assert model.provider_model_id == "gpt-6.1-terra"
    assert model.name == "GPT-6.1 Terra"
    assert model.release_date == "2026-10-26"
    assert model.knowledge == "2026-06-01"
    assert model.limits == %{context: 1_050_000, input: 922_000, output: 128_000}
    assert model.modalities == %{input: [:text, :image], output: [:text]}
    assert model.capabilities.reasoning.effort.values == ~w(none low medium high xhigh max)
    assert model.capabilities.reasoning.effort.default == "medium"
    assert model.capabilities.tools.enabled
    assert model.capabilities.json.schema
    assert model.capabilities.json.strict
    assert model.capabilities.streaming.text
    assert model.capabilities.batch.supported
    assert model.capabilities.code_execution.supported
    assert model.capabilities.context_management.supported
    assert model.capabilities.context_management.features == ["compact"]
    assert model.extra.tool_calling_endpoint == "/v1/responses"
    assert model.extra.wire.protocol == "openai_responses"
  end

  test "packaged Terra 6.1 supports structured output over Responses" do
    model = Packaged.snapshot()["providers"]["openai"]["models"]["gpt-6.1-terra"]

    assert model["provider_model_id"] == "gpt-6.1-terra"
    assert model["limits"]["input"] == 922_000
    assert "text" in model["modalities"]["input"]
    assert "image" in model["modalities"]["input"]
    assert model["modalities"]["output"] == ["text"]
    assert model["capabilities"]["json"]["schema"]
    assert model["capabilities"]["json"]["strict"]

    assert model["cost"] == %{
             "input" => 1.0,
             "output" => 5.0,
             "cache_read" => 0.05,
             "cache_write" => 1.25
           }

    for operation <- ["text", "object"] do
      assert model["execution"][operation] == %{
               "family" => "openai_responses_compatible",
               "path" => "/responses",
               "supported" => true,
               "wire_protocol" => "openai_responses"
             }
    end
  end

  test "Astra metadata records documented limits and general access" do
    model = astra_model()

    assert model.provider_model_id == "gpt-6-astra"
    assert model.name == "GPT-6 Astra"
    assert model.release_date == "2026-09-03"
    assert model.knowledge == "2026-04-30"
    assert model.aliases == []
    assert model.limits == %{context: 1_050_000, input: 922_000, output: 128_000}
    assert model.modalities == %{input: [:text, :image], output: [:text]}
    assert model.extra.availability == "general"
    assert model.extra.availability_updated == "2026-09-29"
    assert model.extra.availability_note =~ "all API users"
    assert model.extra.wire.protocol == "openai_responses"
    assert model.extra.tool_calling_endpoint == "/v1/responses"

    assert model.capabilities.reasoning.enabled
    assert model.capabilities.reasoning.effort.supported
    assert model.capabilities.reasoning.effort.values == ["low", "medium", "high", "xhigh", "max"]
    assert is_nil(model.capabilities.reasoning.effort[:default])
    assert model.capabilities.tools.enabled
    assert model.capabilities.json.schema
    assert model.capabilities.streaming.text
    assert model.capabilities.batch.supported
    assert model.capabilities.code_execution.supported
  end

  test "Astra pricing selects one full-request rate per meter at the 272K boundary" do
    model = astra_model()
    assert model.cost == %{input: 10.0, output: 50.0, cache_read: 1.0, cache_write: 12.5}

    for {input_tokens, suffix, expected_rates} <- [
          {272_000, "",
           %{"input" => 10.0, "output" => 50.0, "cache_read" => 1.0, "cache_write" => 12.5}},
          {272_001, ".long_context",
           %{"input" => 20.0, "output" => 75.0, "cache_read" => 2.0, "cache_write" => 25.0}}
        ] do
      selection =
        Pricing.components_for(model,
          input_tokens: input_tokens,
          api: "responses",
          service_tier: "default",
          regional_processing: false
        )

      assert selection.unresolved == []
      assert length(selection.components) == 4

      for component <- selection.components do
        meter =
          component.id |> String.replace_prefix("token.", "") |> String.replace_suffix(suffix, "")

        assert component.id == "token." <> meter <> suffix
        assert component.rate == Map.fetch!(expected_rates, meter)
        assert component.per == 1_000_000
        assert component.mode == "standard"
        assert component.charge_scope == "full_request"
        assert component.source == "provider_docs"
      end
    end
  end

  test "Astra preserves legacy extra multipliers alongside canonical modifier components" do
    model = astra_model()

    assert model.extra.pricing.mode_multipliers ==
             %{batch: 0.5, flex: 0.5, fast: 2.0, priority: 2.0, ultrafast: 6.0}

    assert model.extra.pricing.mode_multiplier_scope =~ "both short and long context"
    assert model.extra.pricing.fast_mode_unavailable_data_residency == ["eu"]
    modifiers = Enum.filter(model.pricing.components, &(&1.kind == "other"))
    assert length(modifiers) == 6
    assert Enum.all?(modifiers, &(&1.applies_to == ["token.*"]))
  end

  test "packaged Astra metadata preserves general access and the Responses contract" do
    model = Packaged.snapshot()["providers"]["openai"]["models"]["gpt-6-astra"]

    assert is_map(model)
    assert model["extra"]["availability"] == "general"
    assert model["limits"] == %{"context" => 1_050_000, "input" => 922_000, "output" => 128_000}
    assert model["aliases"] == []
    assert length(model["pricing"]["components"]) == 14
    assert model["extra"]["pricing"]["mode_multipliers"]["fast"] == 2.0

    for operation <- ["text", "object"] do
      assert model["execution"][operation]["family"] == "openai_responses_compatible"
      assert model["execution"][operation]["wire_protocol"] == "openai_responses"
      assert model["execution"][operation]["path"] == "/responses"
    end
  end

  test "Luna metadata enables Decisions evaluation" do
    model = openai_model("gpt-6-luna")

    assert model.capabilities.evaluate
  end

  test "packaged Luna metadata preserves the Decisions execution contract" do
    model = Packaged.snapshot()["providers"]["openai"]["models"]["gpt-6-luna"]

    assert model["capabilities"]["evaluate"]
    assert model["execution"]["evaluate"]["family"] == "openai_decisions"
    assert model["execution"]["evaluate"]["wire_protocol"] == "openai_decisions"
    assert model["execution"]["evaluate"]["path"] == "/decisions"
    assert model["execution"]["evaluate"]["provider_model_id"] == "gpt-6-luna"

    for operation <- ["text", "object"] do
      assert model["execution"][operation]["family"] == "openai_responses_compatible"
    end
  end

  defp astra_model do
    openai_model("gpt-6-astra")
  end

  defp openai_model(id) do
    {:ok, data} = Local.load(%{dir: @local_dir})

    data["openai"].models
    |> Normalize.normalize_models()
    |> Enum.find(&(&1.id == id))
    |> Model.new!()
  end
end
