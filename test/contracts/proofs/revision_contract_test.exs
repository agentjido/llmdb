defmodule LLMDB.RevisionContractTest do
  use Covenant.Case, component: "llmdb.revision", async: false

  alias LLMDB.Test.ContractFixture

  @id "vendor/model:stable"

  setup do
    ContractFixture.install()
  end

  @tag obligation: "llmdb.revision.I1"
  test "the revision comes from the same bundled index as the model" do
    options = [match: :exact, catalog: :base, with_revision: true]
    assert {:ok, %LLMDB.Model{id: @id}, revision} = LLMDB.model(:openai, @id, options)
    assert revision == LLMDB.loaded_catalog_revision()
    assert revision.snapshot_id == String.duplicate("a", 64)
    assert {:error, :not_found} = LLMDB.model(:openai, "absent", options)
  end
end
