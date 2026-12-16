defmodule LLMDB.CDBTest do
  use ExUnit.Case, async: false

  alias LLMDB.CDB

  @moduletag :tmp_dir
  @catalog Path.expand("../../priv/llm_db/catalog.cdb", __DIR__)

  test "file identity, missing files and directory errors have separate results", %{tmp_dir: dir} do
    path = Path.join(dir, "sample.cdb")
    assert {:error, :missing_catalog_checksum} = CDB.verify(<<>>, nil)
    assert {:error, :enoent} = CDB.with_open(path, & &1.revision)
    <<_first::little-32, rest::binary>> = File.read!(@catalog)
    invalid = <<0::little-32, rest::binary>>
    File.write!(path, invalid)
    assert {:error, :catalog_checksum} = CDB.verify(invalid, <<0::256>>)

    assert {:error, {:invalid_cdb, :directory}} =
             CDB.verify(invalid, :crypto.hash(:sha256, invalid))
  end

  test "a damaged metadata record cannot supply a revision", %{tmp_dir: dir} do
    path = Path.join(dir, "invalid.cdb")
    # The 256 table entries are followed by the format and revision records.
    <<header::binary-size(2048), size::little-32, rest::binary>> = File.read!(@catalog)
    File.write!(path, <<header::binary, size + 1::little-32, rest::binary>>)
    assert {:error, {:invalid_cdb, :format}} = CDB.with_open(path, & &1.revision)
  end

  test "a corrupted dictionary is rejected before the reader can decode any offers", %{
    tmp_dir: dir
  } do
    assert {:ok, dictionary} = CDB.with_open(@catalog, &CDB.get(&1, "deflate-dict"))
    bytes = File.read!(@catalog)
    {at, _} = :binary.match(bytes, dictionary)
    <<prefix::binary-size(^at), byte, rest::binary>> = bytes
    path = Path.join(dir, "dictionary.cdb")
    File.write!(path, <<prefix::binary, Bitwise.bxor(byte, 1), rest::binary>>)
    assert {:error, {:invalid_cdb, :checksum}} = CDB.with_open(path, &CDB.prepare/1)
  end
end
