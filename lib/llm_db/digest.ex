defmodule LLMDB.Digest do
  @moduledoc false

  # SHA-256 of a canonical term's external term format, computed while walking
  # the term instead of after building a copy of it.
  #
  # `LLMDB.Snapshot.snapshot_id/1` and `LLMDB.Loader.compute_digest/4` both
  # hash `:erlang.term_to_binary/1` of a canonical form of their document: maps
  # become tagged tuples of sorted entries, lists tagged tuples of items, so the
  # digest does not depend on a map's internal layout. Building that canonical
  # form eagerly copies the whole document, and encoding it copies it again, so
  # each digest of the packaged catalog (13 MB of JSON, 11,000 models) allocated
  # around 200 MiB of garbage and took half a second.
  #
  # The external term format is compositional: a tuple is its header followed
  # by each element's encoding, and a non-empty list is its header, each item's
  # encoding and a tail marker. So a wide canonical node can be fed to the hash
  # as its header bytes followed by its children, one at a time, and the bytes
  # hashed are exactly those `term_to_binary/1` would have produced for the
  # eager canonical term. A node that is not wide (`large?/2`) is canonicalized
  # and encoded whole, as before, so the walk makes a few thousand encodings of
  # a model each rather than millions of a scalar each.
  #
  # One list shape is not compositional: a list of integers 0..255 shorter than
  # 65,536 items encodes as `STRING_EXT`. Such a list is encoded whole.
  #
  # The hash is fed in chunks of about a mebibyte, so the walk never holds more
  # than one chunk of encoded bytes and one node's canonical form.

  @version 131
  @small_tuple_ext 104
  @nil_ext 106
  @list_ext 108
  @flush_bytes 1_048_576
  @string_ext_max_length 65_535
  @fanout 64

  @typedoc """
  A node function describes one node of a term's canonical form:

  - `{:leaf, canonical}`: a term in its canonical form, hashed as
    `term_to_binary/1` encodes it, for a node `large?/2` doesn't hold for;
  - `{:map, tag, entries}`: the canonical `{tag, entries}` of a wide map, the
    entries `{key, value}` already sorted, each key already canonical (keys are
    small), each value still raw;
  - `{:items, tag, items}`: the canonical `{tag, items}` of a wide list or
    tuple, the items still raw.
  """
  @type node_fun ::
          (term() ->
             {:leaf, term()} | {:map, atom(), [{term(), term()}]} | {:items, atom(), list()})

  @typedoc "A digest in progress: the hash, the bytes not yet fed to it, and their size."
  @opaque state :: {:crypto.hash_state(), iodata(), non_neg_integer()}

  @doc "Lowercase hex SHA-256 of the external term format of `term`'s canonical form."
  @spec sha256(term(), node_fun()) :: String.t()
  def sha256(term, node_fun) when is_function(node_fun, 1) do
    init() |> feed(term, node_fun) |> final()
  end

  # The same digest, driven from outside: a caller that holds a document in
  # pieces (`LLMDB.Snapshot.Slices`) opens the canonical maps itself and feeds
  # each value as it has it, so no more than one piece is ever decoded.
  #
  #     init()
  #     |> open(:map, 2)
  #     |> key("a") |> feed(a, node_fun)
  #     |> key("b") |> feed(b, node_fun)
  #     |> close()
  #     |> final()
  #
  # hashes what `sha256(%{"a" => a, "b" => b}, node_fun)` hashes, for a node
  # function whose maps are `{:map, entries}` sorted by key.

  @doc "Starts a digest."
  @spec init() :: state()
  def init, do: {:crypto.hash_init(:sha256), [<<@version>>], 1}

  @doc "Feeds one term's canonical form."
  @spec feed(state(), term(), node_fun()) :: state()
  def feed(state, term, node_fun) when is_function(node_fun, 1), do: walk(term, node_fun, state)

  @doc "Opens the canonical `{tag, entries}` of a map with `count` entries, each then given by `key/2` and a value."
  @spec open(state(), atom(), non_neg_integer()) :: state()
  def open(state, tag, 0), do: push(state, tagged_pair_header(tag))

  def open(state, tag, count) when is_integer(count) and count > 0 do
    push(state, [tagged_pair_header(tag), <<@list_ext, count::32>>])
  end

  @doc "Opens one `{key, value}` entry; the key is canonical already, and the value follows."
  @spec key(state(), term()) :: state()
  def key(state, key), do: push(state, [<<@small_tuple_ext, 2>>, encoding(key)])

  @doc "Closes the entries `open/3` opened."
  @spec close(state()) :: state()
  def close(state), do: push(state, <<@nil_ext>>)

  @doc "The digest of everything fed, as lowercase hex."
  @spec final(state()) :: String.t()
  def final({hash, buffer, _size}) do
    hash
    |> :crypto.hash_update(buffer)
    |> :crypto.hash_final()
    |> Base.encode16(case: :lower)
  end

  @doc "The number of entries from which a node function should walk a map, list or tuple node by node."
  @spec fanout() :: pos_integer()
  def fanout, do: @fanout

  @doc """
  Whether a map, list or tuple is wide: it has `fanout` entries or more, or one
  of its entries does. A catalog's top level is small but holds the providers;
  a provider is small but holds its models; a model holds only small maps.
  """
  @spec large?(term(), non_neg_integer()) :: boolean()
  def large?(term, fanout) when is_map(term) do
    map_size(term) >= fanout or term |> Map.values() |> Enum.any?(&wide?(&1, fanout))
  end

  def large?(term, fanout) when is_list(term) do
    length(term) >= fanout or Enum.any?(term, &wide?(&1, fanout))
  end

  def large?(term, fanout) when is_tuple(term), do: large?(Tuple.to_list(term), fanout)
  def large?(_term, _fanout), do: false

  defp wide?(term, fanout) when is_map(term), do: map_size(term) >= fanout
  defp wide?(term, fanout) when is_list(term), do: length(term) >= fanout
  defp wide?(term, fanout) when is_tuple(term), do: tuple_size(term) >= fanout
  defp wide?(_term, _fanout), do: false

  defp walk(term, node_fun, state) do
    case node_fun.(term) do
      {:leaf, leaf} -> push(state, encoding(leaf))
      {:map, tag, entries} -> entries(state, tag, entries, node_fun)
      {:items, tag, items} -> items(state, tag, items, node_fun)
    end
  end

  # `{tag, entries}`, each entry `{key, value}` a 2-tuple whose key is
  # canonical already.
  defp entries(state, tag, entries, node_fun) do
    state
    |> push(tagged_pair_header(tag))
    |> list(entries, fn {key, value}, acc ->
      acc
      |> push([<<@small_tuple_ext, 2>>, encoding(key)])
      |> then(&walk(value, node_fun, &1))
    end)
  end

  # `{tag, items}`: a list `term_to_binary/1` would encode as `STRING_EXT` has
  # no per-item encoding to compose from, so it is encoded whole.
  defp items(state, tag, items, node_fun) do
    state = push(state, tagged_pair_header(tag))

    if string_ext?(items, 0) do
      push(state, encoding(items))
    else
      list(state, items, fn item, acc -> walk(item, node_fun, acc) end)
    end
  end

  # `{tag, _}`: a 2-tuple opening with an atom.
  defp tagged_pair_header(tag), do: [<<@small_tuple_ext, 2>>, encoding(tag)]

  defp list(state, [], _fun), do: push(state, <<@nil_ext>>)

  defp list(state, items, fun) do
    state = push(state, <<@list_ext, length(items)::32>>)
    state = Enum.reduce(items, state, fun)
    push(state, <<@nil_ext>>)
  end

  defp string_ext?([], length), do: length <= @string_ext_max_length

  defp string_ext?([item | rest], length) when is_integer(item) and item in 0..255,
    do: string_ext?(rest, length + 1)

  defp string_ext?(_items, _length), do: false

  # A term's encoding without the version byte that opens a whole binary.
  defp encoding(term) do
    <<@version, rest::binary>> = :erlang.term_to_binary(term)
    rest
  end

  defp push({hash, buffer, size}, bytes) do
    size = size + IO.iodata_length(bytes)

    if size >= @flush_bytes do
      {:crypto.hash_update(hash, [buffer, bytes]), [], 0}
    else
      {hash, [buffer, bytes], size}
    end
  end
end
