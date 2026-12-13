defmodule LLMDB.CDB do
  @moduledoc false

  import Bitwise

  @header_size 2048
  @metadata_size 106
  @record_window 256

  @spec with_open(Path.t(), (map() -> result)) ::
          {:ok, result} | {:error, term()}
        when result: term()
  def with_open(path, fun) do
    with {:ok, bytes} <- File.read(path),
         {:ok, db} <- open(bytes) do
      {:ok, fun.(db)}
    end
  catch
    {__MODULE__, reason} -> {:error, {:invalid_cdb, reason}}
  end

  def read_verified(_path, nil), do: {:error, :missing_catalog_checksum}

  def read_verified(path, digest) do
    with {:ok, input} <- File.read(path),
         ^digest <- :crypto.hash(:sha256, input) do
      open(input)
    else
      {:error, _reason} = error -> error
      _digest -> {:error, :catalog_checksum}
    end
  end

  defp open(input) when is_binary(input) do
    size = byte_size(input)
    prefix_size = @header_size + @metadata_size
    <<header::binary-size(@header_size), metadata::binary>> = read!(input, 0, prefix_size)
    <<data_end::little-32, _::binary>> = header

    if data_end < prefix_size or not valid_tables?(header, data_end, size),
      do: invalid!(:directory)

    {:ok, %{input: input, header: header, data_end: data_end, revision: revision!(metadata)}}
  catch
    {__MODULE__, reason} -> {:error, {:invalid_cdb, reason}}
  end

  # The writer starts the record area with the format and revision records.
  # Validate both from the header read without probing their hash tables.
  defp revision!(
         <<6::little-32, 8::little-32, format::binary-size(14), 8::little-32, 68::little-32,
           revision::binary-size(76)>>
       ) do
    case {checked_value(format, "format", 6), checked_value(revision, "revision", 8)} do
      {<<7::little-32>>, revision} when is_binary(revision) -> revision
      _ -> invalid!(:format)
    end
  end

  defp revision!(_), do: invalid!(:format)

  defp valid_tables?(<<>>, next, size), do: next == size

  defp valid_tables?(<<next::little-32, count::little-32, rest::binary>>, next, size)
       when count * 8 <= size - next,
       do: valid_tables?(rest, next + count * 8, size)

  defp valid_tables?(_, _, _), do: false

  @spec key(binary(), binary()) :: binary()
  def key(kind, provider), do: <<kind::binary, 0, provider::binary>>

  @spec key(binary(), binary(), binary()) :: binary()
  def key(kind, provider, id), do: <<kind::binary, 0, provider::binary, 0, id::binary>>

  @spec get(map(), binary()) :: binary() | nil
  def get(db, key) do
    hash = hash(key, 5381)
    entry = band(hash, 255) * 8
    <<_::binary-size(^entry), table::little-32, count::little-32, _::binary>> = db.header

    if count > 0 do
      probe(db, key, hash, table, count, rem(bsr(hash, 8), count), count)
    end
  end

  def prepare(db) do
    Enum.each(
      [LLMDB.Model, LLMDB.Provider, LLMDB.Generated.ValidModalities],
      &Code.ensure_loaded!/1
    )

    Map.merge(db, %{
      shared: decode(get(db, "dictionary")),
      deflate: get(db, "deflate-dict"),
      routing: decode(get(db, "routing"))
    })
  end

  def value(db, key) do
    case get(db, key) do
      nil -> nil
      <<0, bytes::binary>> -> restore(bytes, db.shared)
      <<1, bytes::binary>> -> restore(inflate(bytes, db.deflate), db.shared)
      _value -> invalid!(:encoding)
    end
  end

  defp restore(bytes, table) do
    case unpack(decode(bytes), table) do
      %{__struct__: LLMDB.Model} = attrs ->
        struct(LLMDB.Model, Map.delete(attrs, :__struct__))

      %{__struct__: LLMDB.Provider} = attrs ->
        struct(LLMDB.Provider, Map.delete(attrs, :__struct__))

      value ->
        value
    end
  end

  defp unpack({index}, table), do: elem(table, index)

  defp unpack(map, table) when is_map(map),
    do:
      :maps.from_list(
        Enum.map(:maps.to_list(map), fn {k, v} -> {unpack(k, table), unpack(v, table)} end)
      )

  defp unpack(list, table) when is_list(list), do: Enum.map(list, &unpack(&1, table))
  defp unpack(value, _table), do: value

  defp decode(bytes) do
    :erlang.binary_to_term(bytes, [:safe])
  rescue
    ArgumentError -> invalid!(:term)
  end

  defp inflate(bytes, dictionary) do
    z = :zlib.open()

    try do
      :ok = :zlib.inflateInit(z)
      {:need_dictionary, _adler, prefix} = :zlib.safeInflate(z, bytes)
      :ok = :zlib.inflateSetDictionary(z, dictionary)
      IO.iodata_to_binary([prefix | inflate_rest(z)])
    after
      :zlib.close(z)
    end
  end

  defp inflate_rest(z) do
    case :zlib.safeInflate(z, <<>>) do
      {:finished, data} -> data
      {:continue, data} -> [data | inflate_rest(z)]
    end
  end

  defp probe(_, _, _, _, _, _, 0), do: nil

  defp probe(db, key, hash, table, count, slot, remaining) do
    case read!(db.input, table + slot * 8, 8) do
      <<_::little-32, 0::little-32>> ->
        nil

      <<^hash::little-32, position::little-32>> ->
        case record(db, key, position) do
          nil -> probe(db, key, hash, table, count, rem(slot + 1, count), remaining - 1)
          value -> value
        end

      _ ->
        probe(db, key, hash, table, count, rem(slot + 1, count), remaining - 1)
    end
  end

  defp record(db, key, position)
       when position >= @header_size and position <= db.data_end - 8 do
    window = min(@record_window, db.data_end - position)

    <<key_size::little-32, value_size::little-32, payload::binary>> =
      read!(db.input, position, window)

    length = key_size + value_size

    if value_size < 4 or length > db.data_end - position - 8,
      do: invalid!(:record_size)

    payload =
      if byte_size(payload) >= length,
        do: binary_part(payload, 0, length),
        else: read!(db.input, position + 8, length)

    checked_value(payload, key, key_size)
  end

  defp record(_db, _key, _position), do: invalid!(:record_position)

  defp checked_value(payload, key, key_size) do
    <<stored_key::binary-size(^key_size), checksum::little-32, value::binary>> = payload

    if checksum != :erlang.crc32(:erlang.crc32(stored_key), value), do: invalid!(:checksum)
    if stored_key == key, do: value
  end

  defp hash(<<>>, acc), do: acc

  defp hash(<<byte, rest::binary>>, acc),
    do: hash(rest, band(bxor(acc * 33, byte), 0xFFFFFFFF))

  defp read!(bytes, offset, count) when offset + count <= byte_size(bytes),
    do: binary_part(bytes, offset, count)

  defp read!(_bytes, _offset, _count), do: invalid!(:short_read)

  defp invalid!(reason), do: throw({__MODULE__, reason})
end
