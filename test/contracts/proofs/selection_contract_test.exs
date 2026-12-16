defmodule LLMDB.SelectionContractTest do
  use Covenant.Case, component: "llmdb.selection", async: false

  alias LLMDB.Test.ContractFixture

  @offer {:openai, "vendor/model:stable"}

  setup do
    ContractFixture.install()
  end

  @tag obligation: "llmdb.selection.I1"
  test "selection and candidate lists agree for defaults, requirements and an empty result" do
    [first | _] = LLMDB.candidates()
    assert {:ok, ^first} = LLMDB.select()
    assert [@offer] = LLMDB.candidates(scope: :openai, require: [chat: true])
    assert {:ok, @offer} = LLMDB.select(scope: :openai, require: [chat: true])
    assert [] = LLMDB.candidates(scope: :openai, require: [rerank: true])
    assert {:error, :no_match} = LLMDB.select(scope: :openai, require: [rerank: true])
  end
end
