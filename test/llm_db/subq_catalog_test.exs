defmodule LLMDB.SubQCatalogTest do
  use ExUnit.Case, async: false

  alias LLMDB.Test.Index

  setup do
    on_exit(&LLMDB.PackagedLookup.clear/0)
    catalog = LLMDB.Test.CatalogCache.packaged_catalog()
    Index.put!(catalog, [])
    ids = for {{:subq, id}, _} <- catalog.models_by_key, do: id
    {:ok, snapshot_ids: ids}
  end

  test "lists all SubQ models from the snapshot", %{snapshot_ids: snapshot_ids} do
    assert {:ok, provider} = LLMDB.provider(:subq)
    assert provider.runtime.base_url == "https://api.subq.ai/v1"
    assert %{type: "bearer", env: ["SUBQ_API_KEY"]} = provider.runtime.auth

    ids = Enum.map(LLMDB.models(:subq), & &1.id)
    assert "subq-savant-1.4" in ids
    assert "subq-snap-1.2" in ids
    assert Enum.sort(ids) == Enum.sort(snapshot_ids)
  end

  test "the Snap alias resolves to the Decisions endpoint only" do
    assert {:ok, snap} = LLMDB.model("subq:subq-snap-latest")
    assert snap.id == "subq-snap-1.2"
    assert snap.limits.context == 393_216
    assert snap.cost.input == 0.04
    assert snap.cost.output == 0.0
    assert snap.modalities.output == [:decisions]
    assert snap.capabilities.evaluate
    refute snap.capabilities.chat
    refute snap.capabilities.streaming.text
    refute snap.catalog_only

    assert Map.keys(snap.execution) == [:evaluate]

    assert %{
             supported: true,
             family: "subq_decisions",
             wire_protocol: "subq_decisions",
             path: "/systemone",
             provider_model_id: "subq-snap-1.2"
           } = snap.execution.evaluate
  end

  test "the Savant alias resolves to both documented generation endpoints" do
    assert {:ok, savant} = LLMDB.model("subq:subq-savant-latest")
    assert savant.id == "subq-savant-1.4"
    assert savant.limits.context == 4_000_000
    assert %{input: 0.1, cache_read: 0.01, output: 0.5} = savant.cost
    assert savant.extra["availability"] == "preview"
    assert savant.extra["supported_endpoints"] == ["/v1/chat/completions", "/v1/responses"]
    assert savant.capabilities.reasoning.effort.default == "high"
    assert savant.capabilities.json.schema
    assert savant.capabilities.tools.enabled
    refute savant.catalog_only

    assert Enum.sort(Map.keys(savant.execution)) == [:object, :text]

    for operation <- [:text, :object] do
      assert %{supported: true, wire_protocol: "openai_chat", path: "/chat/completions"} =
               savant.execution[operation]
    end
  end
end
