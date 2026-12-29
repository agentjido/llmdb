defmodule LLMDB.PackagedIndexTest do
  use ExUnit.Case, async: true

  alias LLMDB.{CDB, Model}
  alias LLMDB.Generated.ProviderRegistry, as: Registry
  alias LLMDB.Sources.Remote
  alias LLMDB.Test.CatalogCache

  @index_path Application.app_dir(:llm_db, "priv/llm_db/catalog.cdb")

  unless File.regular?(@index_path) do
    @moduletag skip: "Build the packaged index before compiling the catalog"
  end

  test "the offline index includes every offer in the source snapshot" do
    original = CatalogCache.packaged_archive()
    assert Registry.revision() == original.snapshot_id
    assert Enum.map(LLMDB.providers(), & &1.id) == Enum.map(original.providers, & &1.id)
    assert {:ok, db} = CDB.with_open(@index_path, &CDB.prepare/1)

    for provider <- original.providers do
      assert CDB.value(db, CDB.key("p", Atom.to_string(provider.id))) === provider
    end

    for {{provider, name}, id} <- LLMDB.ModelResolver.index_aliases(original.models) do
      assert CDB.value(db, CDB.key("a", Atom.to_string(provider), name)) == id
    end

    expected = Map.new(original.models, &{{&1.provider, &1.id}, &1})

    models = LLMDB.models()
    assert length(models) == map_size(expected)
    assert Map.new(models, &{{&1.provider, &1.id}, &1}) == expected

    for {{provider, id}, model} <- expected do
      assert {:ok, ^model} = LLMDB.model(provider, id, match: :exact)
    end
  end

  test "the default catalog includes both Ergo profiles with their execution metadata" do
    for id <- ["global.amazon.ergo-1.0", "us.amazon.ergo-1.0"] do
      assert {:ok, %Model{provider: :amazon_bedrock, id: ^id, catalog_only: true}} =
               LLMDB.model("amazon_bedrock:#{id}")
    end

    assert LLMDB.loaded_catalog_revision().snapshot_id == Registry.revision()
  end

  test "bundles offers that need legacy Azure and Vertex routing metadata" do
    assert {:ok, %{extra: %{"wire_protocol" => "openai_responses"}}} =
             LLMDB.model("azure:gpt-5.4-mini")

    assert {:ok, upstream} =
             Remote.load("https://models.dev/api.json",
               cache_dir: "priv/llm_db/upstream",
               cache_key: "models-dev"
             )

    models =
      for {"deepseek-ai/" <> _ = id, row} <- upstream["google-vertex"]["models"], do: {id, row}

    assert models != []

    for {id, row} <- models do
      assert %{"family" => family} = row
      assert family == "deepseek" or String.starts_with?(family, "deepseek-")

      assert {:ok, %{id: ^id, extra: %{"family" => ^family}}} =
               LLMDB.model(:google_vertex, id, match: :exact)
    end
  end

  test "catalog-only entries stay available under their own provider" do
    assert {:ok, %Model{id: "gpt-4o"}} = LLMDB.model("openai:gpt-4o")
    assert {:ok, %Model{id: "gpt-4o-2024-05-13"}} = LLMDB.model("openai:gpt-4o-2024-05-13")

    assert {:ok, %Model{provider: :openrouter, id: "openai/gpt-4o"}} =
             LLMDB.model("openrouter:openai/gpt-4o")

    assert {:ok, %Model{provider: :google, id: "gemini-2.5-flash-lite"}} =
             LLMDB.model("google:gemini-2.5-flash-lite")

    assert {:ok, %Model{provider: :google_vertex, catalog_only: true}} =
             LLMDB.model("google_vertex:gemini-2.5-flash-lite")
  end
end
