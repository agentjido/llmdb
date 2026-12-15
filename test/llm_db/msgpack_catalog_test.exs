defmodule LLMDB.MsgpackCatalogTest do
  use ExUnit.Case, async: true

  alias LLMDB.{Build.Catalog, CDB, Snapshot, Snapshot.Builder}

  @moduletag :tmp_dir

  test "one validated input produces repeatable MessagePack records without a JSON file", %{
    tmp_dir: dir
  } do
    extra = %{"opaque" => [%{"id" => "custom", "value" => nil}, false, -0.0]}

    model = %{
      id: "a/b:c",
      provider: :openai,
      aliases: ["alias"],
      extra: extra,
      cost: %{input: 1.25, output: 3.5},
      capabilities: %{chat: true}
    }

    source = {LLMDB.Sources.Config, %{overrides: %{providers: [%{id: :openai}], models: [model]}}}
    {:ok, artifact} = Builder.build(sources: [source], output_dir: dir)
    path = Path.join(dir, "catalog.cdb")
    assert :ok = Catalog.build!(artifact.snapshot, path)
    bytes = File.read!(path)
    assert :ok = Catalog.build!(artifact.snapshot, path)
    assert File.read!(path) == bytes
    assert File.ls!(dir) == ["catalog.cdb"]

    assert {:ok, :ok} =
             CDB.with_open(path, fn base ->
               assert base.revision == artifact.snapshot_id
               assert <<8::little-32>> = CDB.get(base, "format")
               assert [["openai"], _, _] = Msgpax.unpack!(CDB.get(base, "providers"))
               assert [%{"openai" => ["openai"]}, _] = Msgpax.unpack!(CDB.get(base, "routing"))
               assert nil == CDB.get(base, "dictionary")
               assert <<0, alias_bytes::binary>> = CDB.get(base, CDB.key("a", "openai", "alias"))
               assert Msgpax.unpack!(alias_bytes) == model.id
               key = CDB.key("m", "openai", model.id)
               assert <<1, compressed::binary>> = CDB.get(base, key)
               row = inflate(compressed, CDB.get(base, "deflate-dict")) |> Msgpax.unpack!()
               assert row["provider"] == "openai"
               assert row["extra"] === extra
               assert [_ | _] = row["pricing"]["components"]
               refute Map.has_key?(row, "__struct__")

               assert get_in(artifact.snapshot, [
                        "providers",
                        "openai",
                        "models",
                        model.id,
                        "pricing"
                      ]) == nil

               assert CDB.value(CDB.prepare(base), key).extra === extra
               :ok
             end)
  end

  test "a bad input cannot replace the last valid output", %{tmp_dir: dir} do
    path = Path.join(dir, "catalog.cdb")
    snapshot = Jason.decode!(File.read!("test/fixtures/snapshots/catalog-v1.json"))
    Catalog.build!(snapshot, path)
    original = File.read!(path)

    assert_raise MatchError, fn ->
      Catalog.build!(Map.put(snapshot, "providers", %{}), path)
    end

    assert File.read!(path) == original

    wrong =
      put_in(
        snapshot,
        ["providers", "test_provider_alpha", "models", "configured-model", "id"],
        "wrong"
      )

    assert_raise MatchError, fn ->
      Catalog.build!(Map.put(wrong, "snapshot_id", Snapshot.snapshot_id(wrong)), path)
    end

    assert File.read!(path) == original
  end

  defp inflate(bytes, dictionary) do
    z = :zlib.open()

    try do
      :ok = :zlib.inflateInit(z)
      {:need_dictionary, _, []} = :zlib.safeInflate(z, bytes)
      :ok = :zlib.inflateSetDictionary(z, dictionary)
      :zlib.inflate(z, <<>>) |> IO.iodata_to_binary()
    after
      :zlib.close(z)
    end
  end
end
