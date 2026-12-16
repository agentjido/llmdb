defmodule LLMDB.Schema.TypeSpecTest do
  use ExUnit.Case, async: true

  alias LLMDB.Schema

  test "nested literal fields have a stable order and retain their required flags" do
    first = quote do: %{z: %{required(:b) => integer(), optional(:a) => binary()}, a: atom()}
    second = quote do: %{a: atom(), z: %{optional(:a) => binary(), required(:b) => integer()}}
    assert normalize(first) == second
    assert normalize(second) == second
  end

  test "overlapping map keys retain their original precedence" do
    broad = quote do: %{required(:id) => binary(), optional(atom()) => term()}
    duplicate = quote do: %{required(:id) => binary(), optional(:id) => integer()}
    assert normalize(broad) == broad
    assert normalize(duplicate) == duplicate
  end

  defp normalize(spec), do: Schema.type_spec(Zoi.any(typespec: spec))
end
