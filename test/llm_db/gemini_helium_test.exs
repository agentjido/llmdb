defmodule LLMDB.GeminiHeliumTest do
  use ExUnit.Case, async: false

  alias LLMDB.{PackagedLookup, Pricing, Store}

  @levels ~w(minimal low medium high xhigh)
  @meters ~w(input_tokens output_tokens cache_read_tokens)

  setup do
    Store.clear!()
    PackagedLookup.clear()
    on_exit(&PackagedLookup.clear/0)
    :ok
  end

  test "both catalog entries preserve the Helium ID, shared window and effort controls" do
    for provider <- [:google, :google_vertex] do
      assert {:ok, model} = LLMDB.model("#{provider}:gemini-helium")
      assert model.provider == provider
      assert model.id == "gemini-helium"
      assert model.provider_model_id == "gemini-helium"
      assert model.name == "Gemini Helium"
      assert model.lifecycle.status == "active"
      assert model.limits == %{context: 1_048_576, input: 1_048_576, output: 1_048_576}
      assert model.extra["shared_context_window"]
      assert model.extra["long_decode"]
      assert model.extra["output_segment_limit"] == 65_536
      assert model.extra["default_synchronous_output_limit"] == 65_536
      assert model.extra["long_decode_generate_content_continuation"]
      assert model.modalities.input == [:text, :image, :video, :audio, :pdf]
      assert model.modalities.output == [:text]

      reasoning = model.capabilities.reasoning
      assert reasoning.enabled
      assert reasoning.effort == %{supported: true, values: @levels, default: "high"}
      refute reasoning[:token_budget]
      assert model.extra["reasoning_options"] == [%{"type" => "effort", "values" => @levels}]
      assert model.capabilities.tools.enabled
      assert model.capabilities.json.native
      assert model.capabilities.json.schema
      assert model.capabilities.code_execution.supported
      assert model.capabilities.batch.supported
      assert model.capabilities.caching.type == "implicit"
      assert model.extra["explicit_caching"] == false
      assert model.extra["implicit_cache_min_tokens"] == 4096
      assert %{input: 1.5, output: 7.5, cache_read: 0.075} = model.cost
      refute model.cost[:cache_write]
      assert model.extra["pricing"]["cache_write_starts"] == "2027-01-12"
    end
  end

  test "Google supports generateContent and Flex while Vertex retains its own access rules" do
    assert {:ok, google} = LLMDB.model("google:gemini-helium")
    refute google.catalog_only
    assert google.extra["pricing"]["free_tier"]
    assert google.extra["experimental"]["modes"]["flex"]["apis"] == ["interactions"]

    for operation <- [:text, :object] do
      contract = google.execution[operation]
      assert contract.supported
      assert contract.family == "google_generate_content"
      assert contract.path == "/models/{provider_model_id}:generateContent"
      assert (contract[:provider_model_id] || google.provider_model_id) == "gemini-helium"
    end

    assert {:ok, vertex} = LLMDB.model("google_vertex:gemini-helium")
    assert vertex.catalog_only
    refute vertex.execution
    assert vertex.extra["access"] == "verified_enterprise"
    assert vertex.extra["supported_regions"] == ["global", "us"]
    refute vertex.extra["experimental"]["modes"]["flex"]
    refute vertex.extra["pricing"]["free_tier"]
  end

  test "Google bills tokens by service tier and charges separately for grounding" do
    assert {:ok, model} = LLMDB.model("google:gemini-helium")
    assert_rates(model, [api: "generate_content", service_tier: "standard"], [1.5, 7.5, 0.075])
    assert_rates(model, [api: "interactions", service_tier: "flex"], [0.75, 3.75, 0.0375])
    assert_rates(model, [api: "interactions", service_tier: "priority"], [2.7, 13.5, 0.135])
    assert_rates(model, [api: "batch", service_tier: "flex"], [0.75, 3.75, 0.0375])
  end

  test "Vertex applies regional rates and the global Deferred discount" do
    assert {:ok, model} = LLMDB.model("google_vertex:gemini-helium")

    for {api, tier, region, rates} <- [
          {"generate_content", "standard", "global", [1.5, 7.5, 0.075]},
          {"generate_content", "standard", "us", [1.65, 8.25, 0.0825]},
          {"generate_content", "priority", "global", [2.7, 13.5, 0.135]},
          {"generate_content", "priority", "us", [2.97, 14.85, 0.1485]},
          {"batch", "standard", "global", [0.75, 3.75, 0.0375]},
          {"batch", "standard", "us", [0.825, 4.125, 0.04125]},
          {"interactions", "deferred", "global", [0.75, 3.75, 0.0375]}
        ] do
      assert_rates(model, [api: api, service_tier: tier, region: region], rates)
    end
  end

  defp assert_rates(model, context, expected) do
    meters = @meters ++ ~w(web_search_queries google_maps_queries)

    assert {:ok, %{currency: "USD", rates: rates}} =
             Pricing.resolve(model, meters: meters, context: context)

    for {meter, rate} <- Enum.zip(@meters, expected) do
      assert rates[meter].per == 1_000_000
      assert_in_delta rates[meter].rate, rate, 1.0e-9
    end

    for meter <- ~w(web_search_queries google_maps_queries) do
      assert %{unit: "query", per: 1000, rate: 14.0} = rates[meter]
    end
  end
end
