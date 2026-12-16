defmodule LLMDB.Build.Catalog do
  @moduledoc false

  import Bitwise
  alias LLMDB.{CDB, Model, ModelResolver, Pricing, Provider, Snapshot}
  alias LLMDB.Generated.ProviderRegistry.Source
  alias LLMDB.Generated.ValidModalities

  @history Path.expand("../../historical_providers.json", __DIR__)
  @dictionary_size 32_768
  @table_size 2_048

  @doc "Validate identities, apply provider pricing and write the MessagePack CDB."
  @spec build!(map(), Path.t()) :: :ok
  def build!(%{version: 2, providers: nested} = catalog, output) do
    # The publication ID covers the original prices, before applying defaults.
    revision =
      catalog |> Map.put_new(:schema_version, Snapshot.schema_version()) |> Snapshot.snapshot_id()

    if Map.get(catalog, :snapshot_id, revision) != revision,
      do: raise(ArgumentError, "catalog snapshot ID mismatch")

    # Check provider identity before building the registry.
    rows =
      Map.new(nested, fn {id, provider} ->
        if id != provider.id, do: raise(ArgumentError, "invalid provider identity")
        {Atom.to_string(id), provider}
      end)

    {_, previous} = Source.from_inputs!(Map.keys(rows), @history)

    providers =
      for {_, row} <- rows, do: row |> Map.from_struct() |> Map.delete(:models) |> Provider.new!()

    models = Enum.flat_map(rows, fn {_, row} -> offers(row) end)

    write!(
      providers,
      models,
      revision,
      catalog.generated_at,
      Enum.map(previous, &elem(&1, 0)),
      output
    )
  end

  defp offers(provider) do
    Enum.reduce(provider.models, [], fn {id, model}, acc ->
      unless is_binary(id) and id != "" and model.id == id and model.provider == provider.id,
        do: raise(ArgumentError, "invalid offer identity: #{provider.id}:#{id}")

      # Apply the public constructor's ID and execution defaults after enrichment.
      offer = Model.new!(Map.from_struct(model))

      for key <- [:input, :output],
          modality <- get_in(offer.modalities, [key]) || [],
          not ValidModalities.member?(modality) do
        raise ArgumentError, "unknown modality: #{inspect(modality)}"
      end

      [Pricing.apply_offer_pricing(offer, provider.pricing_defaults) | acc]
    end)
  end

  @doc false
  @spec write!([Provider.t()], [Model.t()], String.t(), String.t() | nil, [String.t()], Path.t()) ::
          :ok
  def write!(providers, models, revision, generated_at, previous, output) do
    names = Enum.map(providers, &Atom.to_string(&1.id))
    rows = records(providers, models) |> Enum.map(fn {key, value} -> {key, encode(value)} end)
    dictionary = dictionary(rows)

    routed_providers =
      Enum.map(providers, &%{&1 | alias_of: ModelResolver.provider_alias_of(&1.id, &1.alias_of)})

    routes =
      [
        Map.delete(ModelResolver.index_provider_lookup_ids(routed_providers), nil),
        ModelResolver.prefix_rules(routed_providers)
      ]

    keys = [
      {"format", <<CDB.version()::little-32>>},
      {"revision", revision},
      {"providers", encode([Enum.sort(names), previous, generated_at])},
      {"deflate-dict", dictionary},
      {"routing", encode(routes)}
    ]

    atomic_write!(output, cdb(keys ++ encode_rows(rows, dictionary)))
  end

  defp records(providers, models) do
    provider_lists = Enum.group_by(models, & &1.provider, & &1.id)

    for(
      model <- models,
      do: {CDB.key("m", Atom.to_string(model.provider), model.id), compact(model)}
    ) ++
      for(
        {{provider, name}, id} <- Enum.sort(ModelResolver.index_aliases(models)),
        do: {CDB.key("a", Atom.to_string(provider), name), id}
      ) ++
      Enum.flat_map(providers, fn provider ->
        name = Atom.to_string(provider.id)

        [
          {CDB.key("p", name), compact(provider)},
          {CDB.key("l", name), Enum.sort(Map.get(provider_lists, provider.id, []))}
        ]
      end)
  end

  defp compact(%module{} = value) do
    defaults = module.__struct__()

    value
    |> Map.from_struct()
    |> Map.reject(fn {key, field} -> Map.fetch!(defaults, key) === field end)
  end

  # Preserve map order across OTP versions. Msgpax handles all scalar and
  # array types. Its default map encoder uses the VM's enumeration order.
  defp encode(value), do: value |> ordered() |> Msgpax.pack!(iodata: false)

  defp ordered(map) when is_map(map) do
    # Overlays can supply the same metadata with atom and string keys.
    pairs = map |> Enum.map(fn {k, v} -> {to_string(k), v} end) |> Enum.uniq() |> Enum.sort()

    if length(Enum.uniq_by(pairs, &elem(&1, 0))) != length(pairs),
      do: raise(ArgumentError, "duplicate MessagePack key")

    data = Enum.map(pairs, fn {k, v} -> [Msgpax.pack!(k), Msgpax.pack!(ordered(v))] end)
    Msgpax.Fragment.new([map_header(length(pairs)), data])
  end

  defp ordered(list) when is_list(list), do: Enum.map(list, &ordered/1)
  defp ordered(other), do: other

  defp map_header(n) when n < 16, do: 0x80 + n
  defp map_header(n) when n < 65_536, do: <<0xDE, n::16>>
  defp map_header(n), do: <<0xDF, n::32>>

  # Sample model records at even intervals. Store the dictionary once so
  # each lookup can inflate a single record with no external files.
  defp dictionary(rows) do
    models = for {<<"m", 0, _::binary>>, value} <- rows, do: value

    bytes =
      models
      |> Enum.take_every(max(div(length(models), 64), 1))
      |> IO.iodata_to_binary()

    size = min(byte_size(bytes), @dictionary_size)
    binary_part(bytes, byte_size(bytes) - size, size)
  end

  defp encode_rows(rows, dictionary) do
    z = :zlib.open()

    try do
      :ok = :zlib.deflateInit(z, 6)

      Enum.map(rows, fn {key, bytes} ->
        encoded =
          if byte_size(bytes) >= 64 and dictionary != "" do
            _adler = :zlib.deflateSetDictionary(z, dictionary)
            packed = z |> :zlib.deflate(bytes, :finish) |> IO.iodata_to_binary()
            :ok = :zlib.deflateReset(z)
            if byte_size(packed) < byte_size(bytes), do: [1, packed], else: [0, bytes]
          else
            [0, bytes]
          end

        {key, IO.iodata_to_binary(encoded)}
      end)
    after
      :zlib.close(z)
    end
  end

  defp cdb(records) do
    {rows, buckets, end_of_rows} =
      Enum.reduce(records, {[], %{}, @table_size}, fn {key, value}, {rows, buckets, position} ->
        hash = hash(key, 5381)
        bucket = band(hash, 255)
        checksum = :erlang.crc32(:erlang.crc32(key), value)
        sizes = <<byte_size(key)::little-32, byte_size(value) + 4::little-32>>
        row = [sizes, key, <<checksum::little-32>>, value]
        buckets = Map.update(buckets, bucket, [{hash, position}], &[{hash, position} | &1])
        {[row | rows], buckets, position + IO.iodata_length(row)}
      end)

    {tables, end_position} =
      Enum.map_reduce(0..255, end_of_rows, fn number, position ->
        entries = Map.get(buckets, number, [])
        count = length(entries) * 2
        directory_entry = <<position::little-32, count::little-32>>
        {{directory_entry, table(Enum.reverse(entries), count)}, position + count * 8}
      end)

    if end_position >= 1 <<< 32,
      do: raise(ArgumentError, "catalog exceeds the CDB 32-bit size limit")

    {directory, tables} = Enum.unzip(tables)
    [directory, Enum.reverse(rows), tables]
  end

  defp table([], 0), do: []

  defp table(entries, count) do
    occupied =
      Enum.reduce(entries, %{}, fn {hash, offset}, occupied ->
        place(occupied, rem(bsr(hash, 8), count), count, {hash, offset})
      end)

    for index <- 0..(count - 1) do
      {hash, offset} = Map.get(occupied, index, {0, 0})
      <<hash::little-32, offset::little-32>>
    end
  end

  defp place(occupied, index, count, entry) do
    if Map.has_key?(occupied, index),
      do: place(occupied, rem(index + 1, count), count, entry),
      else: Map.put(occupied, index, entry)
  end

  defp hash(<<>>, acc), do: acc
  defp hash(<<byte, rest::binary>>, acc), do: hash(rest, band(bxor(acc * 33, byte), 0xFFFFFFFF))

  defp atomic_write!(path, contents) do
    File.mkdir_p!(Path.dirname(path))

    temp =
      path <> "." <> System.pid() <> "." <> Integer.to_string(System.unique_integer([:positive]))

    try do
      File.write!(temp, contents, [:exclusive])
      File.rename!(temp, path)
    after
      File.rm(temp)
    end
  end
end
