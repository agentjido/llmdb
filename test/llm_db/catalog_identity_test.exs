defmodule LLMDB.CatalogIdentityTest do
  use ExUnit.Case, async: false

  alias LLMDB.{Model, Snapshot, Store}

  @fixture Path.expand("../fixtures/snapshots/catalog-identity.json", __DIR__)
  @source {:file, @fixture}

  setup do
    Store.clear!()
    on_exit(&Store.clear!/0)
    :ok
  end

  test "reads exact canonical identity, aliases and source revision from the shared fixture" do
    assert {:ok, %{"snapshot_id" => snapshot_id, "generated_at" => generated_at}} =
             Snapshot.read(@fixture)

    assert LLMDB.loaded_catalog_revision() == nil

    assert {:error, :not_found} =
             LLMDB.model(:openai, "gateway/model:beta", match: :exact, with_revision: true)

    assert {:ok, _} = LLMDB.load(snapshot_source: @source)

    assert %{snapshot_id: ^snapshot_id, generated_at: ^generated_at} =
             revision = LLMDB.loaded_catalog_revision()

    assert {:ok, %Model{id: "gateway/model:beta", provider_model_id: "upstream-model:v1"} = model,
            ^revision} =
             LLMDB.model(:openai, "gateway/model:beta", match: :exact, with_revision: true)

    assert {:ok, ^model} = LLMDB.model("openai:gateway/model:beta")
    assert {:ok, ^model} = LLMDB.model("gateway/model:beta@openai")
    assert {:ok, ^model} = LLMDB.model({"openai", "gateway/latest:beta"})

    for id <- ["gateway/latest:beta", "legacy-wire-key", "upstream-model:v1"] do
      assert {:error, :not_found} = LLMDB.model(:openai, id, match: :exact, with_revision: true)
    end

    assert {:ok, %Model{id: "gpt-4-deprecated"}, ^revision} =
             LLMDB.model(:openai, "gpt-4-deprecated", match: :exact, with_revision: true)

    assert {:ok, %Model{id: "gpt-4-demo", pricing: %{components: [_ | _]}}} =
             LLMDB.model("openai:gpt-4-deprecated")

    assert {:error, :ambiguous} = LLMDB.Spec.resolve("shared")
    assert {:ok, %{id: :mistral}} = LLMDB.provider(:mistral)
    assert [] = LLMDB.models(:mistral)
  end

  test "applies the documented nested filter and gives top-level options precedence" do
    overrides = %{
      filter: %{
        allow: %{openai: ["gpt-4*", "gpt-3.5*"], anthropic: :all},
        deny: %{openai: ["*-deprecated"]}
      },
      prefer: [:anthropic, :openai]
    }

    assert {:ok, catalog} = LLMDB.load(snapshot_source: @source, runtime_overrides: overrides)
    assert catalog.prefer == [:anthropic, :openai]
    assert [%Model{id: "gpt-4-demo"}] = LLMDB.models(:openai)
    assert [%Model{id: "shared"}] = LLMDB.models(:anthropic)

    assert {:error, :not_found} =
             LLMDB.model(:openai, "gpt-4-deprecated", match: :exact, with_revision: true)

    assert {:ok, %Model{id: "gpt-4-deprecated"}} =
             LLMDB.model(:openai, "gpt-4-deprecated", match: :exact, catalog: :base)

    assert {:ok, catalog} =
             LLMDB.load(
               snapshot_source: @source,
               runtime_overrides: overrides,
               allow: [:openai],
               deny: %{},
               prefer: [:openai],
               custom: %{openai: [models: %{"local" => %{capabilities: %{chat: true}}}]}
             )

    assert catalog.prefer == [:openai]
    assert [] = LLMDB.models(:anthropic)

    assert {:ok, %Model{id: "gpt-4-deprecated"}, _} =
             LLMDB.model(:openai, "gpt-4-deprecated", match: :exact, with_revision: true)

    assert {:ok, %Model{id: "local", capabilities: %{chat: true}}, _} =
             LLMDB.model(:openai, "local", match: :exact, with_revision: true)
  end

  test "prepares a resolver with alias precedence without changing the loaded catalog" do
    assert {:ok, _} = LLMDB.load(snapshot_source: @source, allow: [:anthropic])
    assert {:ok, resolver} = LLMDB.prepare_model_resolver(snapshot_source: @source)
    assert {:ok, %Model{id: "gpt-4-demo"}} = resolver.("openai:gpt-4-deprecated")
    assert {:error, :unknown_model} = resolver.("anthropic:missing")

    assert {:error, :not_found} =
             LLMDB.model(:openai, "gpt-4-demo", match: :exact, with_revision: true)

    assert {:ok, %Model{family: "gpt-4o", provider_model_id: "gpt-4o-mini"}} =
             Model.new_inline(%{provider: :openai, id: "gpt-4o-mini"})
  end

  test "rejects mismatched identity for publication while retaining legacy file reads" do
    assert {:ok, document} = Snapshot.read(@fixture)

    assert {:error, {:invalid_offer_identity, "openai", "legacy-wire-key"}} =
             Snapshot.verify_offer_identity(document)

    models = get_in(document, ["providers", "openai", "models"])
    {row, models} = Map.pop!(models, "legacy-wire-key")
    models = Map.put(models, row["id"], row)
    canonical = put_in(document, ["providers", "openai", "models"], models)
    assert :ok = Snapshot.verify_offer_identity(canonical)

    assert {:error, {:invalid_offer_identity, "openai", "gateway/model:beta"}} =
             canonical
             |> put_in(["providers", "openai", "models", row["id"], "provider"], "anthropic")
             |> Snapshot.verify_offer_identity()
  end
end
