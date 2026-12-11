Code.require_file("shared_etf.exs", __DIR__)

defmodule LLMDB.Build.Catalog do
  @moduledoc false

  import Bitwise
  alias LLMDB.{Archive, CDB, Model, ModelResolver, Snapshot}
  alias LLMDB.Build.SharedETF
  alias LLMDB.Generated.ProviderRegistry.Source

  @history Path.join(__DIR__, "historical_providers.json")
  @offline_policy Path.join(__DIR__, "offline-catalog.json")
  @deflate Path.join(__DIR__, "catalog.deflate-dict")
  @table_size 2_048

  def build!(snapshot, output) do
    {:ok, document} = Snapshot.read(snapshot, integrity_policy: :strict)
    {:ok, {providers, originals, generated_at, revision}} = Archive.snapshot_items(document)
    {_current, historical, ^revision} = Source.load_catalog!(snapshot, @history, nil)
    %{"offline" => offline} = @offline_policy |> File.read!() |> Jason.decode!()

    priced = Archive.apply_catalog_pricing(providers, originals)

    {:ok, as_of, _offset} = DateTime.from_iso8601(generated_at)
    bundled = Enum.filter(priced, &offline?(&1, offline, as_of))

    write!(
      providers,
      {originals, priced},
      bundled,
      revision,
      generated_at,
      Enum.map(historical, &elem(&1, 0)),
      output
    )
  end

  @doc false
  def offline?(model, offline, as_of) do
    case get_in(offline, [Atom.to_string(model.provider), model.id]) do
      true -> true
      false -> false
      nil -> not model.catalog_only or (legacy_route?(model) and not Model.retired?(model, as_of))
    end
  end

  # Single-offer downloads omit the legacy routing metadata ReqLLM uses for these offers.
  defp legacy_route?(%Model{provider: :azure, extra: extra}) when is_map(extra) do
    protocol = get_in(extra, ["wire", "protocol"]) || extra["wire_protocol"]
    protocol in ["openai_responses", "openai_codex_responses"]
  end

  defp legacy_route?(%Model{provider: :google_vertex, extra: %{"family" => family}} = model)
       when is_binary(family) do
    id = model.provider_model_id || model.id
    not String.starts_with?(id, ["claude-", "gemini-", "mistral-", "codestral"])
  end

  defp legacy_route?(_model), do: false

  @doc false
  def write!(providers, {originals, priced}, bundled, revision, generated_at, previous, output) do
    names = Enum.map(providers, &Atom.to_string(&1.id))
    rows = records(providers, bundled)

    # Keep the reference numbers used to train the preset DEFLATE dictionary.
    source_prices =
      for {original, final} <- Enum.zip(originals, priced),
          original.pricing !== final.pricing,
          into: %{},
          do: {{original.provider, original.id}, original.pricing}

    shared = SharedETF.dictionary(values(records(providers, priced)) ++ [source_prices], 4_096)
    table = SharedETF.table(shared, values(rows))
    indices = Map.new(shared)
    dictionary = File.read!(@deflate)

    routed_providers =
      Enum.map(providers, &%{&1 | alias_of: ModelResolver.provider_alias_of(&1.id, &1.alias_of)})

    routes =
      {ModelResolver.index_provider_lookup_ids(routed_providers),
       ModelResolver.prefix_rules(routed_providers)}

    keys = [
      {"format", <<7::little-32>>},
      {"revision", revision},
      {"providers", SharedETF.encode({names, previous, generated_at})},
      {"dictionary", :erlang.term_to_binary(table, [:deterministic, {:compressed, 6}])},
      {"deflate-dict", dictionary},
      {"routing", :erlang.term_to_binary(routes, [:deterministic, {:compressed, 6}])}
    ]

    atomic_write!(output, cdb(keys ++ encode_rows(rows, indices, dictionary)))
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
          {CDB.key("l", name), Map.get(provider_lists, provider.id, [])}
        ]
      end)
  end

  defp values(rows), do: Enum.map(rows, &elem(&1, 1))

  defp compact(%module{} = value) do
    defaults = module.__struct__()

    :maps.filter(
      fn key, field -> key == :__struct__ or Map.fetch!(defaults, key) !== field end,
      value
    )
  end

  defp encode_rows(rows, indices, dictionary) do
    z = :zlib.open()

    try do
      :ok = :zlib.deflateInit(z, 6)

      Enum.map(rows, fn {key, value} ->
        bytes = value |> SharedETF.pack(indices) |> SharedETF.encode()

        encoded =
          if byte_size(bytes) >= 64 do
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

    {tables, _} =
      Enum.map_reduce(0..255, end_of_rows, fn number, position ->
        entries = Map.get(buckets, number, [])
        count = length(entries) * 2
        directory_entry = <<position::little-32, count::little-32>>
        {{directory_entry, table(Enum.reverse(entries), count)}, position + count * 8}
      end)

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
