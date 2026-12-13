defmodule LLMDB.Build.SharedETF do
  def encode(value), do: :erlang.term_to_binary(value, [:deterministic])

  def dictionary(values, max_entries) do
    candidates =
      values
      |> Enum.reduce(%{}, &count/2)
      |> Enum.flat_map(fn
        {value, occurrences} when occurrences >= 3 ->
          size = :erlang.external_size(value) - 1
          savings = occurrences * (size - 7) - size
          if savings > 15, do: [{savings, encode(value), value}], else: []

        _ ->
          []
      end)
      |> Enum.sort(:desc)
      |> Enum.take(max_entries)
      |> Enum.map(&elem(&1, 2))

    candidate_set = MapSet.new(candidates)
    used = Enum.reduce(values, MapSet.new(), &mark_used(&1, candidate_set, &2))

    candidates
    |> Enum.filter(&MapSet.member?(used, &1))
    |> Enum.with_index()
  end

  def table(dictionary, values) do
    terms = Enum.map(dictionary, &elem(&1, 0))
    candidates = MapSet.new(terms)
    used = Enum.reduce(values, MapSet.new(), &mark_used(&1, candidates, &2))

    terms
    |> Enum.map(fn value -> if MapSet.member?(used, value), do: value end)
    |> List.to_tuple()
  end

  def pack(value, dictionary) do
    case Map.fetch(dictionary, value) do
      {:ok, index} -> {index}
      :error -> map_children(value, &pack(&1, dictionary))
    end
  end

  defp count(value, counts)
       when is_map(value) or is_list(value) or is_binary(value) or is_atom(value) do
    counts =
      case value do
        text when is_binary(text) and byte_size(text) < 4 -> counts
        [] -> counts
        map when is_map(map) and map_size(map) == 0 -> counts
        other -> Map.update(counts, other, 1, &(&1 + 1))
      end

    reduce_children(value, counts, &count/2)
  end

  defp count(_value, counts), do: counts

  defp mark_used(value, candidates, used) do
    if MapSet.member?(candidates, value) do
      MapSet.put(used, value)
    else
      reduce_children(value, used, &mark_used(&1, candidates, &2))
    end
  end

  defp reduce_children(value, acc, fun) when is_map(value) do
    :maps.fold(fn key, child, tail -> fun.(child, fun.(key, tail)) end, acc, value)
  end

  defp reduce_children(value, acc, fun) when is_list(value), do: Enum.reduce(value, acc, fun)
  defp reduce_children(_value, acc, _fun), do: acc

  defp map_children(value, fun) when is_map(value),
    do: Map.new(:maps.to_list(value), fn {key, child} -> {fun.(key), fun.(child)} end)

  defp map_children(value, fun) when is_list(value), do: Enum.map(value, fun)
  defp map_children(value, _fun), do: value
end
