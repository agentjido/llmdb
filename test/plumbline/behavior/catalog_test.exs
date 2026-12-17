defmodule Plumbline.Behavior.CatalogTest do
  use ExUnit.Case, async: false

  alias LLMDB.{Model, Store}
  alias LLMDB.Test.Index

  @id "vendor/model:stable"
  @regional "eu.anthropic.model"
  @offer {:openai, @id}
  @bedrock {:amazon_bedrock, @regional}

  setup do
    Store.clear!()
    on_exit(&Store.clear!/0)
    Index.clear!()

    catalog = %{
      providers: [%{id: :openai}, %{id: :amazon_bedrock}],
      models_by_key: %{
        @offer => %{aliases: ["short"], capabilities: %{chat: true}},
        {:openai, "embed"} => %{capabilities: %{chat: false, embeddings: true}},
        {:amazon_bedrock, "anthropic.model"} => %{
          aliases: [@regional],
          capabilities: %{chat: false},
          cost: %{input: 5}
        },
        @bedrock => %{capabilities: %{chat: true}, cost: %{input: 5.5}}
      }
    }

    Index.put!(catalog, [])
    :ok
  end

  @tag obligation: "llmdb.lookup.I2", scenario: "alias_only"
  test "ordinary lookup resolves an alias and exact lookup requires the full ID" do
    assert {:ok, %Model{provider: :openai, id: @id} = row} = LLMDB.model("openai:short")
    assert {:ok, ^row} = LLMDB.model(:openai, @id, match: :exact)
    assert {:error, :not_found} = LLMDB.model(:openai, "short", match: :exact)
  end

  @tag obligation: "llmdb.lookup.I2", scenario: "regional_collision"
  test "a canonical Bedrock ID takes precedence over the same alias on a base row" do
    assert {:ok, %Model{id: @regional, cost: %{input: 5.5}} = row} =
             LLMDB.model(:amazon_bedrock, @regional, match: :exact)

    assert {:ok, ^row} = LLMDB.model(:amazon_bedrock, @regional)
  end

  @tag obligation: "llmdb.revision.I2", scenario: "base_after_filter"
  test "a filtered reload preserves the bundled row and its source revision" do
    opts = [match: :exact, catalog: :base, with_revision: true]
    revision = LLMDB.loaded_catalog_revision()
    assert revision.snapshot_id == String.duplicate("a", 64)
    assert {:ok, %Model{id: @id} = row, ^revision} = LLMDB.model(:openai, @id, opts)

    assert {:ok, _} = LLMDB.load(allow: :all, deny: %{openai: [@id]}, custom: %{})
    assert {:error, :not_found} = LLMDB.model(:openai, @id, match: :exact)
    assert {:ok, ^row, ^revision} = LLMDB.model(:openai, @id, opts)
    assert LLMDB.loaded_catalog_revision() == revision
  end

  @tag obligation: "llmdb.revision.I2", scenario: "missing_row"
  test "an absent row has no associated revision" do
    opts = [match: :exact, catalog: :base, with_revision: true]
    assert {:error, :not_found} = LLMDB.model(:openai, "missing", opts)
  end

  @tag obligation: "llmdb.selection.I2", scenario: "preferred_chat"
  test "selection returns the first eligible candidate in provider preference order" do
    opts = [prefer: [:amazon_bedrock], require: [chat: true]]
    assert [@bedrock, @offer] = LLMDB.candidates(opts)
    assert {:ok, @bedrock} = LLMDB.select(opts)
  end

  @tag obligation: "llmdb.selection.I2", scenario: "denied_chat"
  test "denying the only scoped chat model also excludes its alias" do
    opts = [scope: :openai, require: [chat: true]]
    assert [@offer] = LLMDB.candidates(opts)
    assert LLMDB.allowed?("openai:short")

    assert {:ok, _} = LLMDB.load(allow: :all, deny: %{openai: [@id]}, custom: %{})
    refute LLMDB.allowed?("openai:short")
    assert LLMDB.allowed?({:openai, "embed"})
    assert [] = LLMDB.candidates(opts)
    assert {:error, :no_match} = LLMDB.select(opts)
  end
end
