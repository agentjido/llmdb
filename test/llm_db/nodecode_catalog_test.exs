defmodule LLMDB.NodecodeCatalogTest do
  use ExUnit.Case, async: true

  alias LLMDB.{Catalog, Loader, Pricing, Snapshot}
  alias LLMDB.Generated.ProviderRegistry
  alias LLMDB.Maintenance.Pricing, as: MaintenancePricing
  alias LLMDB.Snapshot.Builder
  alias LLMDB.Sources.{Config, ModelsDev, Remote}
  alias LLMDB.Test.CatalogCache

  @moduletag :tmp_dir

  setup_all do
    {:ok, upstream} =
      Remote.load("https://models.dev/api.json",
        cache_dir: "priv/llm_db/upstream",
        cache_key: "models-dev"
      )

    remote = ModelsDev.transform(Map.take(upstream, ["nodecode"]))
    {:ok, local} = CatalogCache.load_local()

    sources =
      for layer <- [remote, local] do
        {Config, %{overrides: %{nodecode: Map.fetch!(layer, "nodecode")}}}
      end

    {:ok, artifact} = Builder.build(sources: sources)
    %{snapshot: artifact.snapshot}
  end

  setup %{snapshot: snapshot, tmp_dir: tmp_dir} do
    path = Path.join(tmp_dir, "snapshot.json")
    Snapshot.write!(path, snapshot)
    {:ok, catalog} = Loader.load(snapshot_source: {:file, path})
    {:ok, model} = Catalog.model(catalog, :nodecode, "nodecode-cyber-v1")
    %{catalog: catalog, model: model}
  end

  test "packages Nodecode's executable OpenAI-compatible runtime contract", ctx do
    assert {:ok, provider} = Catalog.provider(ctx.catalog, :nodecode)
    refute provider.catalog_only
    assert provider.name == "Nodecode"
    assert provider.base_url == "https://api.nodecode.ai/v1"
    assert provider.doc == "https://nodecode.ai/docs/cyber"
    assert provider.env == ["NODECODE_API_KEY"]
    assert provider.runtime.base_url == "https://api.nodecode.ai/v1"
    assert provider.runtime.doc_url == "https://nodecode.ai/docs/cyber"
    assert %{type: "bearer", env: ["NODECODE_API_KEY"]} = provider.runtime.auth
    assert {:ok, :nodecode} = ProviderRegistry.fetch("nodecode")

    packaged = ctx.snapshot["providers"]["nodecode"]
    refute packaged["catalog_only"]
    assert packaged["runtime"]["base_url"] == "https://api.nodecode.ai/v1"
    assert packaged["runtime"]["auth"]["type"] == "bearer"
    assert packaged["runtime"]["auth"]["env"] == ["NODECODE_API_KEY"]
  end

  test "packages nodecode-cyber-v1 with verified execution contracts and capabilities", %{
    model: model
  } do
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

  test "total input selects one cache rate for the full request in each period", %{model: model} do
    assert model.pricing.currency == "USD"
    schedule = model.extra["pricing"]["period_schedule"]
    assert schedule["timezone"] == "Europe/Amsterdam"
    assert schedule["billing_timestamp"] == "request_start"
    assert schedule["weekend"] == [6, 7]
    assert Pricing.apply_offer_pricing(model, nil) == model

    for {period, tokens, input, cached, output} <- [
          {"weekday", 262_144, 0.33, 0.009, 1.32},
          {"weekday", 262_145, 0.33, 0.036, 1.32},
          {"weekend", 262_144, 0.165, 0.0045, 0.66},
          {"weekend", 262_145, 0.165, 0.018, 0.66}
        ] do
      assert {:ok, %{components: rates}} =
               MaintenancePricing.select_components(model,
                 pricing_period: period,
                 input_tokens: tokens,
                 cache_read_tokens: 200_000
               )

      assert length(rates) == 3
      assert Enum.all?(rates, &(&1.per == 1_000_000 and &1.charge_scope == "full_request"))

      assert Map.new(rates, &{&1.meter, &1.rate}) == %{
               "input_tokens" => input,
               "cache_read_tokens" => cached,
               "output_tokens" => output
             }
    end
  end

  test "incomplete billing data cannot select the legacy summary", %{model: model} do
    assert {:error, %{components: [], unresolved: [_ | _]}} =
             MaintenancePricing.select_components(model, input_tokens: 262_145)

    assert {:error, %{unresolved: [_, _]}} =
             MaintenancePricing.select_components(model, pricing_period: "weekday")

    assert {:error, %{components: []}} =
             MaintenancePricing.select_components(model,
               pricing_period: "unknown",
               input_tokens: 1
             )
  end
end
