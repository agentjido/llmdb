defmodule LLMDB.CDB do
  @moduledoc false

  import Bitwise

  @header_size 2048
  @page_limit 65_536

  @spec with_open({:file, Path.t()} | {:embedded, binary()}, (map() -> result)) ::
          {:ok, result} | {:error, term()}
        when result: term()
  def with_open({:embedded, data}, fun) do
    run({:embedded, data}, byte_size(data), fun)
  end

  def with_open({:file, path}, fun) do
    with {:ok, file} <- :file.open(path, [:read, :raw, :binary]) do
      try do
        with {:ok, size} <- :file.position(file, :eof), do: run(file, size, fun)
      after
        :file.close(file)
      end
    end
  end

  defp run(input, size, fun) do
    header = read!(input, 0, @header_size)
    <<data_end::little-32, _::binary>> = header

    if data_end < @header_size or not valid_tables?(header, data_end, size),
      do: invalid!(:directory)

    db = %{input: input, header: header, data_end: data_end}
    if get(db, "format") != <<1::little-32>>, do: invalid!(:format)
    {:ok, fun.(db)}
  catch
    {__MODULE__, reason} -> {:error, {:invalid_cdb, reason}}
  end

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
    <<key_size::little-32, value_size::little-32>> = read!(db.input, position, 8)

    if value_size < 4 or key_size + value_size > db.data_end - position - 8,
      do: invalid!(:record_size)

    <<stored_key::binary-size(^key_size), checksum::little-32, value::binary>> =
      read!(db.input, position + 8, key_size + value_size)

    if checksum != :erlang.crc32(:erlang.crc32(stored_key), value), do: invalid!(:checksum)
    if stored_key == key, do: value
  end

  defp record(_db, _key, _position), do: invalid!(:record_position)

  defp hash(<<>>, acc), do: acc

  defp hash(<<byte, rest::binary>>, acc),
    do: hash(rest, band(bxor(acc * 33, byte), 0xFFFFFFFF))

  defp read!({:embedded, data}, offset, count) when offset + count <= byte_size(data),
    do: binary_part(data, offset, count)

  defp read!({:embedded, _}, _, _), do: invalid!(:short_read)

  defp read!(file, offset, count) do
    case :file.pread(file, offset, count) do
      {:ok, value} when byte_size(value) == count -> value
      {:error, reason} -> invalid!({:read, reason})
      _ -> invalid!(:short_read)
    end
  end

  @spec json(binary() | nil) :: term()
  def json(value) when is_binary(value) do
    case Jason.decode(value, strings: :copy) do
      {:ok, item} -> item
      {:error, _} -> invalid!(:json)
    end
  end

  def json(nil), do: invalid!(:missing_record)

  @spec metadata(map()) :: map()
  def metadata(db) do
    case json(get(db, "meta")) do
      %{"format" => 1, "snapshot" => snapshot, "provider_ids" => ids, "block_count" => count} =
          meta
      when is_map(snapshot) and is_list(ids) and is_integer(count) and count >= 0 ->
        meta

      _ ->
        invalid!(:format)
    end
  end

  @spec page(map(), non_neg_integer()) :: [map()]
  def page(db, number) do
    with data when is_binary(data) <- get(db, <<?b, number::little-32>>),
         expanded when byte_size(expanded) <= @page_limit <- inflate(data),
         rows when is_list(rows) <- json(expanded) do
      rows
    else
      _ -> invalid!(:block)
    end
  end

  defp inflate(data) do
    :zlib.gunzip(data)
  rescue
    ErlangError -> invalid!(:compression)
  end

  @spec model(map(), binary() | nil) :: map() | nil
  def model(_db, nil), do: nil

  def model(db, <<block::little-32, index::little-32>>) do
    case db |> page(block) |> Enum.at(index) do
      row when is_map(row) -> row
      _ -> invalid!(:model_reference)
    end
  end

  def model(_db, _ref), do: invalid!(:model_reference)

  @spec snapshot(map()) :: map()
  def snapshot(db) do
    %{"snapshot" => snapshot, "provider_ids" => ids, "block_count" => count} = metadata(db)

    providers =
      Map.new(ids, fn id ->
        details = json(get(db, key("p", id)))
        {id, Map.put(details, "models", %{})}
      end)

    providers =
      Enum.reduce(0..(count - 1)//1, providers, fn block, acc ->
        Enum.reduce(page(db, block), acc, fn %{"provider" => provider, "id" => id} = model,
                                             providers ->
          update_in(providers, [Access.key!(provider), "models"], &Map.put(&1, id, model))
        end)
      end)

    Map.put(snapshot, "providers", providers)
  end

  defp invalid!(reason), do: throw({__MODULE__, reason})
end
