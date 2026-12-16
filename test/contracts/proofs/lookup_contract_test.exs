defmodule LLMDB.LookupContractTest do
  use Covenant.Case, component: "llmdb.lookup", async: false

  alias LLMDB.Test.ContractFixture

  alias LLMDB.Model
  @id "vendor/model:stable"

  setup do
    ContractFixture.install()
  end

  @tag obligation: "llmdb.lookup.I1"
  test "aliases resolve without changing canonical identity" do
    assert {:ok, %Model{provider: :openai, id: @id} = row} = LLMDB.model("openai:short")
    assert {:ok, ^row} = LLMDB.model(:openai, @id, match: :exact)
    assert {:error, :not_found} = LLMDB.model(:openai, "short", match: :exact)
    assert LLMDB.allowed?(row)
    assert_raise ArgumentError, fn -> LLMDB.model(:openai, @id, match: :alias) end
  end
end
