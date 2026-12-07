defmodule LLMDB.CatalogIdentityTest do
  use ExUnit.Case, async: false

  alias LLMDB.Snapshot

  @fixture Path.expand("../fixtures/snapshots/catalog-identity.json", __DIR__)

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
