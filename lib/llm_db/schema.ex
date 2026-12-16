defmodule LLMDB.Schema do
  @moduledoc false

  # Zoi builds map types from maps. Their enumeration order can vary between
  # compilers. Sort only distinct literal keys, since overlapping key types
  # depend on their order. Keep keyword entries last for valid Elixir syntax.
  @doc "Build a stable typespec for a Zoi schema without changing the validation rules."
  @spec type_spec(Zoi.schema()) :: Macro.t()
  def type_spec(schema) do
    schema
    |> Zoi.type_spec()
    |> Macro.postwalk(&sort_fields/1)
  end

  defp sort_fields({:%{}, meta, fields} = node) do
    keys = Enum.map(fields, &literal_key/1)

    if :unknown in keys or Enum.uniq(keys) != keys do
      node
    else
      {:%{}, meta, Enum.sort_by(fields, fn {key, _} -> {is_atom(key), Macro.to_string(key)} end)}
    end
  end

  defp sort_fields(node), do: node

  defp literal_key({key, _}) when is_atom(key), do: {:key, key}

  defp literal_key({{kind, _, [key]}, _}) when kind in [:required, :optional] and is_atom(key),
    do: {:key, key}

  defp literal_key(_field), do: :unknown
end
