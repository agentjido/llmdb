defmodule LLMDB.ArchiveTest do
  use ExUnit.Case, async: true

  alias LLMDB.{Archive, Model, Provider, Snapshot}

  test "a legacy list and a nested release preserve the same offer and modalities" do
    provider = %{"id" => "openai", "name" => "OpenAI"}
    model = %{"id" => "one", "provider" => "openai", "modalities" => %{"input" => ["text"]}}
    legacy = %{"providers" => [provider], "models" => [model]}
    nested = Map.put(provider, "models", %{"one" => Map.delete(model, "provider")})
    current = %{"version" => 2, "providers" => %{"openai" => nested}}

    assert {:ok, ^legacy} = Snapshot.prepare(legacy, integrity_policy: :off)

    assert {:ok, {[%Provider{} = owner], [%Model{} = offer], nil, nil} = rows} =
             Archive.snapshot_items(legacy)

    assert offer.provider == :openai
    assert offer.modalities.input == [:text]
    assert {:ok, ^rows} = Archive.snapshot_items(current)
    assert {:ok, ^rows} = Archive.snapshot_items(%{providers: [owner], models: [offer]})

    assert {:ok, ^rows} =
             Archive.snapshot_items(%{
               version: 2,
               providers: %{openai: %{id: :openai, name: "OpenAI", models: %{"one" => offer}}}
             })
  end

  test "provider and offer keys must agree before publication" do
    provider = %{"id" => "openai", "models" => %{"one" => %{"id" => "one"}}}
    doc = %{"version" => 2, "providers" => %{"openai" => provider}}
    assert :ok = Snapshot.verify_offer_identity(doc)
    assert {:error, :invalid_snapshot_format} = Snapshot.verify_offer_identity(%{})

    assert {:error, {:invalid_provider_id, "openai"}} =
             Snapshot.verify_offer_identity(put_in(doc, ["providers", "openai", "id"], "other"))

    assert {:error, {:invalid_provider_models, "openai"}} =
             Snapshot.verify_offer_identity(put_in(doc, ["providers", "openai", "models"], []))

    assert {:error, {:invalid_offer_identity, "openai", "one"}} =
             Snapshot.verify_offer_identity(
               put_in(doc, ["providers", "openai", "models", "one", "provider"], "other")
             )

    for {item, id} <- [{%{"id" => "Invalid name"}, "Invalid name"}, {:bad, nil}] do
      assert {:error, {:invalid_provider_id, ^id}} =
               Snapshot.prepare(%{"providers" => [item], "models" => []}, integrity_policy: :off)
    end
  end

  test "a damaged row identifies the affected type and the original error" do
    for {row, reason} <- [{123, :invalid_provider}, {%{id: 123}, {:invalid_provider_id, 123}}] do
      assert {:error, {:invalid_snapshot_item, :provider, ^reason}} =
               Archive.snapshot_items(%{providers: [row], models: []})
    end

    for {row, reason} <- [
          {123, :invalid_model},
          {%{id: "one", provider: :openai, modalities: %{input: [42]}}, {:invalid_modality, 42}}
        ] do
      assert {:error, {:invalid_snapshot_item, :model, ^reason}} =
               Archive.snapshot_items(%{providers: [], models: [row]})
    end

    for bad <- [nil, %{}, %{providers: :invalid, models: []}] do
      assert {:error, :invalid_snapshot_format} = Archive.snapshot_items(bad)
    end
  end

  test "integrity and schema errors are reported before an invalid snapshot is used" do
    assert {:error, :missing_snapshot_id} = Snapshot.verify(%{"snapshot_id" => 3})

    assert {:error, {:invalid_integrity_policy, :other}} =
             Snapshot.prepare(%{}, integrity_policy: :other)

    source = %{
      version: 2,
      generated_at: "2026-12-01T00:00:00Z",
      providers: %{openai: %{id: :openai, models: %{}}}
    }

    assert Snapshot.counts(source) == %{provider_count: 1, model_count: 0}
    assert Snapshot.counts(%{}) == %{provider_count: 0, model_count: 0}

    assert_raise ArgumentError, ~r/unsupported snapshot schema/, fn ->
      Snapshot.from_engine_snapshot(source, schema_version: 999)
    end

    assert Snapshot.build_path() == Path.join(Snapshot.build_dir(), Snapshot.snapshot_filename())

    assert Snapshot.build_meta_path() ==
             Path.join(Snapshot.build_dir(), Snapshot.snapshot_meta_filename())
  end
end
