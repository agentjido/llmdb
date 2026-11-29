defmodule LLMDB.Snapshot.Slices do
  @moduledoc false

  # A snapshot document read one provider at a time.
  #
  # A snapshot is one JSON object whose `providers` member holds every provider
  # with its models. Decoding it whole makes a term several times the file's
  # size live at once, before a single struct is built. This module finds where
  # each provider's object begins and ends in the bytes, without decoding
  # anything, so a reader can decode, check and use one provider and drop it
  # before the next.
  #
  # `open/1` takes only what it can read exactly as `LLMDB.Snapshot.decode/2`
  # would: a nested (version 2) document in the canonical schema, with no
  # repeated key at the levels it walks. Anything else is `:unsupported`, and
  # the caller reads the document whole. The bytes the scan steps over are
  # every provider's object, each decoded by `Jason` in `reduce/4`, so no part
  # of the document is accepted on the scanner's word alone.

  alias LLMDB.{Digest, Snapshot}

  @enforce_keys [:content, :header, :providers]
  defstruct [:content, :header, :providers]

  @type t :: %__MODULE__{
          content: binary(),
          header: %{optional(String.t()) => term()},
          providers: [{String.t(), non_neg_integer(), pos_integer()}]
        }

  @doc """
  Finds the providers in a snapshot's JSON. The header is every other
  top-level member, decoded.
  """
  @spec open(binary()) :: {:ok, t()} | :unsupported
  def open(content) when is_binary(content) do
    with {:ok, members, providers} <- scan_document(content),
         {:ok, header} <- decode_members(content, members),
         true <- sliceable?(header) do
      {:ok, %__MODULE__{content: content, header: header, providers: ranges(providers)}}
    else
      _other -> :unsupported
    end
  end

  # What `Snapshot.decode/2` passes through unchanged and the loader reads as a
  # nested document: version 2, the canonical schema version or none, and a
  # generation time.
  defp sliceable?(header) do
    header["version"] == 2 and
      Map.get(header, "schema_version") in [nil, Snapshot.schema_version()] and
      Map.has_key?(header, "generated_at")
  end

  defp ranges(members) do
    members
    |> Enum.map(fn {id, {start, length}} -> {id, start, length} end)
    |> Enum.sort_by(&elem(&1, 0))
  end

  @doc "The provider ids, in the document's canonical (sorted) order."
  @spec provider_ids(t()) :: [String.t()]
  def provider_ids(%__MODULE__{providers: providers}), do: Enum.map(providers, &elem(&1, 0))

  @doc """
  Decodes one provider after another, in sorted order, calling
  `fun.(id, provider, acc)` with each; a decoded provider is garbage as soon
  as `fun` returns without keeping it.

  With `verify: true` every provider is also fed to the snapshot's digest as it
  is decoded, and the result carries the document's computed snapshot ID, the
  one `Snapshot.snapshot_id/1` computes from the whole document.

  `:unsupported` when a provider's bytes don't decode to an object.
  """
  @spec reduce(t(), acc, (String.t(), map(), acc -> acc), keyword()) ::
          {:ok, acc, String.t() | nil} | :unsupported
        when acc: term()
  def reduce(%__MODULE__{} = slices, acc, fun, opts \\ []) when is_function(fun, 3) do
    digest = if Keyword.get(opts, :verify, false), do: open_digest(slices)

    slices.providers
    |> Enum.reduce_while({acc, digest}, fn {id, start, length}, {acc, digest} ->
      case decode(slices.content, start, length) do
        {:ok, provider} when is_map(provider) ->
          {:cont, {fun.(id, provider, acc), feed_provider(digest, id, provider)}}

        _other ->
          {:halt, :unsupported}
      end
    end)
    |> case do
      :unsupported -> :unsupported
      {acc, nil} -> {:ok, acc, nil}
      {acc, digest} -> {:ok, acc, close_digest(digest, slices)}
    end
  end

  # The digest's canonical form is `{:map, entries}` with the entries sorted by
  # key (`Snapshot.__digest_node__/2`), so the document is fed as its hashed
  # members before "providers", then each provider, then the members after.
  defp open_digest(slices) do
    {before, _after} = hashed_members(slices)

    Digest.init()
    |> Digest.open(:map, length(before) + 1 + length(elem(hashed_members(slices), 1)))
    |> feed_members(before)
    |> Digest.key("providers")
    |> Digest.open(:map, length(slices.providers))
  end

  defp feed_provider(nil, _id, _provider), do: nil

  defp feed_provider(digest, id, provider) do
    digest |> Digest.key(id) |> Digest.feed(provider, &Snapshot.__digest_node__/1)
  end

  defp close_digest(digest, slices) do
    {_before, later} = hashed_members(slices)

    digest
    |> Digest.close()
    |> feed_members(later)
    |> Digest.close()
    |> Digest.final()
  end

  defp feed_members(digest, members) do
    Enum.reduce(members, digest, fn {key, value}, digest ->
      digest |> Digest.key(key) |> Digest.feed(value, &Snapshot.__digest_node__/1)
    end)
  end

  defp hashed_members(%__MODULE__{header: header}) do
    header
    |> Enum.reject(fn {key, _value} -> Snapshot.__hash_excluded__?(key) end)
    |> Enum.sort_by(&elem(&1, 0))
    |> Enum.split_with(fn {key, _value} -> key < "providers" end)
  end

  defp decode_members(content, members) do
    Enum.reduce_while(members, {:ok, %{}}, fn {key, {start, length}}, {:ok, header} ->
      case decode(content, start, length) do
        {:ok, value} -> {:cont, {:ok, Map.put(header, key, value)}}
        _error -> {:halt, :error}
      end
    end)
  end

  # Copying the strings keeps a decoded provider from holding the whole file.
  defp decode(content, start, length) do
    content |> binary_part(start, length) |> Jason.decode(strings: :copy)
  end

  ## The scanner

  # The document's members other than "providers", and the providers' own
  # members, each as `%{key => {start, length}}` of its value's bytes, found in
  # one pass. `:error` unless the content is one object and whitespace whose
  # "providers" member is an object, both well formed at their own level (the
  # values are stepped over, not checked) and neither naming a key twice.
  defp scan_document(content) do
    {members, finish} = object(content, skip_space(content, 0), :document)

    with true <- skip_space(content, finish) == byte_size(content),
         {:ok, providers} when is_map(providers) <- Map.fetch(members, "providers") do
      {:ok, Map.delete(members, "providers"), providers}
    else
      _other -> :error
    end
  catch
    :malformed -> :error
  end

  # The object at `position`: its members and the position just past it.
  defp object(content, position, place) do
    if byte(content, position) != ?{, do: throw(:malformed)
    members(content, skip_space(content, position + 1), {%{}, place}, :first)
  end

  defp members(content, position, {seen, _place} = acc, expect) do
    case {byte(content, position), expect} do
      {?}, expect} when expect in [:first, :separator] -> {seen, position + 1}
      {?,, :separator} -> member(content, skip_space(content, position + 1), acc)
      {?", :first} -> member(content, position, acc)
      _other -> throw(:malformed)
    end
  end

  defp member(content, position, {seen, place}) do
    key_end = string_end(content, position)
    colon = skip_space(content, key_end)
    if byte(content, colon) != ?:, do: throw(:malformed)
    start = skip_space(content, colon + 1)

    case Jason.decode(binary_part(content, position, key_end - position), strings: :copy) do
      {:ok, key} when is_binary(key) and not is_map_key(seen, key) ->
        {value, finish} = value(content, start, key, place)

        members(
          content,
          skip_space(content, finish),
          {Map.put(seen, key, value), place},
          :separator
        )

      _other ->
        throw(:malformed)
    end
  end

  # The providers are scanned as they are met, so the document is walked once.
  defp value(content, start, "providers", :document), do: object(content, start, :providers)

  defp value(content, start, _key, _place) do
    finish = value_end(content, start)
    {{start, finish - start}, finish}
  end

  defp value_end(content, position) do
    case byte(content, position) do
      ?" -> string_end(content, position)
      open when open in [?{, ?[] -> nested_end(content, position + 1, 1)
      _scalar -> scalar_end(content, position)
    end
  end

  # `position` is the opening quote; the result is just past the closing one.
  defp string_end(content, position) do
    case content do
      <<_::binary-size(^position), ?", rest::binary>> -> in_string(rest, position + 1)
      _other -> throw(:malformed)
    end
  end

  # These two walk most of the document a byte at a time, so they match on the
  # rest of the binary and count, which the VM does without copying.
  defp in_string(<<?\\, _escaped, rest::binary>>, position), do: in_string(rest, position + 2)
  defp in_string(<<?", _rest::binary>>, position), do: position + 1
  defp in_string(<<_byte, rest::binary>>, position), do: in_string(rest, position + 1)
  defp in_string(<<>>, _position), do: throw(:malformed)

  defp nested_end(content, position, depth) do
    <<_::binary-size(^position), rest::binary>> = content
    in_nested(rest, position, depth)
  end

  defp in_nested(_rest, position, 0), do: position

  defp in_nested(<<?", rest::binary>>, position, depth),
    do: in_nested_string(rest, position + 1, depth)

  defp in_nested(<<open, rest::binary>>, position, depth) when open in [?{, ?[],
    do: in_nested(rest, position + 1, depth + 1)

  defp in_nested(<<close, rest::binary>>, position, depth) when close in [?}, ?]],
    do: in_nested(rest, position + 1, depth - 1)

  defp in_nested(<<_byte, rest::binary>>, position, depth),
    do: in_nested(rest, position + 1, depth)

  defp in_nested(<<>>, _position, _depth), do: throw(:malformed)

  defp in_nested_string(<<?\\, _escaped, rest::binary>>, position, depth),
    do: in_nested_string(rest, position + 2, depth)

  defp in_nested_string(<<?", rest::binary>>, position, depth),
    do: in_nested(rest, position + 1, depth)

  defp in_nested_string(<<_byte, rest::binary>>, position, depth),
    do: in_nested_string(rest, position + 1, depth)

  defp in_nested_string(<<>>, _position, _depth), do: throw(:malformed)

  defp scalar_end(content, position) do
    if position < byte_size(content) and
         :binary.at(content, position) not in [?,, ?}, ?], ?\s, ?\n, ?\t, ?\r] do
      scalar_end(content, position + 1)
    else
      position
    end
  end

  defp skip_space(content, position) do
    if position < byte_size(content) and :binary.at(content, position) in [?\s, ?\n, ?\t, ?\r] do
      skip_space(content, position + 1)
    else
      position
    end
  end

  defp byte(content, position) when position < byte_size(content),
    do: :binary.at(content, position)

  defp byte(_content, _position), do: throw(:malformed)
end
