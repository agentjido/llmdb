defmodule LLMDB.ObligationsTest do
  use ExUnit.Case, async: false

  alias LLMDB.{Model, Provider}
  alias LLMDB.Test.Index

  @id "vendor/model:stable"
  @offer {:openai, @id}

  setup do
    Index.clear!()
    provider = Provider.new!(%{id: :openai, name: "Test provider"})

    model =
      Model.new!(%{provider: :openai, id: @id, aliases: ["short"], capabilities: %{chat: true}})

    other =
      Model.new!(%{
        provider: :openai,
        id: "embed",
        capabilities: %{chat: false, embeddings: true}
      })

    Index.put!(
      %{providers: [provider], models_by_key: %{@offer => model, {:openai, "embed"} => other}},
      []
    )

    :ok
  end

  @tag obligation: "llmdb.lookup.I1"
  test "aliases resolve without changing canonical identity" do
    assert {:ok, %Model{provider: :openai, id: @id} = row} = LLMDB.model("openai:short")
    assert {:ok, ^row} = LLMDB.model(:openai, @id, match: :exact)
    assert {:error, :not_found} = LLMDB.model(:openai, "short", match: :exact)
    assert LLMDB.allowed?(row)
    assert_raise ArgumentError, fn -> LLMDB.model(:openai, @id, match: :alias) end
  end

  @tag obligation: "llmdb.revision.I1"
  test "the revision comes from the same bundled index as the model" do
    options = [match: :exact, catalog: :base, with_revision: true]
    assert {:ok, %Model{id: @id}, revision} = LLMDB.model(:openai, @id, options)
    assert revision == LLMDB.loaded_catalog_revision()
    assert revision.snapshot_id == String.duplicate("a", 64)
    assert {:error, :not_found} = LLMDB.model(:openai, "absent", options)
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
