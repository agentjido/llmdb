defmodule LLMDB.CDB do
  @moduledoc false

  import Bitwise

  @version 8
  @doc "Return the supported catalog format version."
  @spec version() :: pos_integer()
  def version, do: @version

  @header_size 2048
  @metadata_size 106
  @record_window 256

  @doc "Run a reader on the catalog file and return any directory or record error."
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

  @doc "Verify the catalog bytes against the expected SHA-256 digest before opening the index."
  @spec verify(binary(), binary() | nil) :: {:ok, map()} | {:error, term()}
  def verify(_input, nil), do: {:error, :missing_catalog_checksum}

  def verify(input, digest) do
    if :crypto.hash(:sha256, input) == digest,
      do: open(input),
      else: {:error, :catalog_checksum}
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
      {<<@version::little-32>>, revision} when is_binary(revision) -> revision
      _ -> invalid!(:format)
    end
  end

  defp revision!(_), do: invalid!(:format)

  defp valid_tables?(<<>>, next, size), do: next == size

  defp valid_tables?(<<next::little-32, count::little-32, rest::binary>>, next, size)
       when count * 8 <= size - next,
       do: valid_tables?(rest, next + count * 8, size)

  defp valid_tables?(_, _, _), do: false

  @doc "Encode the record kind and provider as a lookup key."
  @spec key(binary(), binary()) :: binary()
  def key(kind, provider), do: <<kind::binary, 0, provider::binary>>

  @doc "Encode the record kind, provider and exact model ID as a lookup key."
  @spec key(binary(), binary(), binary()) :: binary()
  def key(kind, provider, id), do: <<kind::binary, 0, provider::binary, 0, id::binary>>

  @doc "Return the raw record bytes or nil for a missing key."
  @spec get(map(), binary()) :: binary() | nil
  def get(db, key) do
    hash = hash(key, 5381)
    entry = band(hash, 255) * 8
    <<_::binary-size(^entry), table::little-32, count::little-32, _::binary>> = db.header

    if count > 0 do
      probe(db, key, hash, table, count, rem(bsr(hash, 8), count), count)
    end
  end

  @doc "Read current and historical provider names and the catalog generation time."
  @spec providers(map()) :: list()
  def providers(db) do
    case decode(get(db, "providers")) do
      [names, previous, _time] = data when is_list(names) and is_list(previous) -> data
      _ -> invalid!(:providers)
    end
  end

  @doc "Load the routing tables and the compression dictionary for indexed reads."
  @spec prepare(map()) :: map()
  def prepare(db) do
    {aliases, prefixes} =
      case decode(get(db, "routing")) do
        [aliases, prefixes] when is_map(aliases) and is_map(prefixes) -> {aliases, prefixes}
        _ -> invalid!(:routing)
      end

    lookup =
      Map.new(aliases, fn {name, ids} -> {existing!(name), Enum.map(ids, &existing!/1)} end)

    rules = Map.new(prefixes, fn {name, values} -> {existing!(name), values} end)
    Map.merge(db, %{deflate: get(db, "deflate-dict"), routing: {lookup, rules}})
  end

  @doc "Decode one MessagePack record, or return nil on a miss."
  @spec value(map(), binary()) :: term()
  def value(db, key) do
    case get(db, key) do
      nil -> nil
      <<0, bytes::binary>> -> restore(key, decode(bytes))
      <<1, bytes::binary>> -> restore(key, decode(inflate(bytes, db.deflate)))
      _value -> invalid!(:encoding)
    end
  end

  defp restore(<<"m", 0, _::binary>>, %{"provider" => provider} = attrs) do
    struct(LLMDB.Model, LLMDB.ModelJSON.normalize_model(attrs, existing!(provider)))
  end

  defp restore(<<"p", 0, _::binary>>, %{"id" => id} = attrs) do
    struct(LLMDB.Provider, Map.put(LLMDB.ModelJSON.atomize_known_keys(attrs), :id, existing!(id)))
  end

  defp restore(<<"a", 0, _::binary>>, id) when is_binary(id), do: id
  defp restore(<<"l", 0, _::binary>>, ids) when is_list(ids), do: ids
  defp restore(_, _), do: invalid!(:record)

  defp existing!(name) when is_binary(name) do
    String.to_existing_atom(name)
  rescue
    ArgumentError -> invalid!(:provider)
  end

  defp existing!(_), do: invalid!(:provider)

  defp decode(bytes) when is_binary(bytes) do
    case Msgpax.unpack(bytes) do
      {:ok, term} -> term
      {:error, _} -> invalid!(:msgpack)
    end
  end

  defp decode(_), do: invalid!(:missing_record)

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
