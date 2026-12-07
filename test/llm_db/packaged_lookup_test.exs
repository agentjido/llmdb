defmodule LLMDB.PackagedLookupTest do
  use ExUnit.Case, async: false

  alias LLMDB.{Catalog, CDB, Model, Provider, Store}
  alias LLMDB.Generated.ProviderRegistry, as: Registry

  @index_path Path.expand("../../priv/llm_db/catalog.cdb", __DIR__)
  @offline_policy Path.expand("../../maintainer/offline-catalog.json", __DIR__)

  unless File.regular?(@index_path) do
    @moduletag skip: "Build the packaged index before compiling the catalog"
  end

  setup_all do
    assert is_binary(Application.get_env(:llm_db, :catalog_sha256))
    :ok
  end

  setup do
    original_lookup = Application.get_env(:llm_db, :catalog_lookup)
    original_policy = Application.get_env(:llm_db, :integrity_policy)
    original_snapshot_path = Application.get_env(:llm_db, :snapshot_path)
    original_skip = Application.get_env(:llm_db, :skip_packaged_load)
    original_filter = Application.get_env(:llm_db, :filter)
    original_custom = Application.get_env(:llm_db, :custom)

    Store.clear!()
    Application.delete_env(:llm_db, :catalog_lookup)
    Application.put_env(:llm_db, :integrity_policy, :strict)
    Application.put_env(:llm_db, :skip_packaged_load, false)
    Application.delete_env(:llm_db, :snapshot_path)

    on_exit(fn ->
      restore_env(:catalog_lookup, original_lookup)
      restore_env(:integrity_policy, original_policy)
      restore_env(:snapshot_path, original_snapshot_path)
      restore_env(:skip_packaged_load, original_skip)
      restore_env(:filter, original_filter)
      restore_env(:custom, original_custom)
      Store.clear!()
    end)

    :ok
  end

  test "default catalog resolves exact names, aliases, and misses in strict mode" do
    assert {:ok, %Model{provider: :openai, id: "gpt-6.2-sol"} = exact} =
             LLMDB.model("openai:gpt-6.2-sol")

    assert {:ok, %Model{id: "claude-haiku-4-5-20251001"}} =
             LLMDB.model("anthropic:claude-haiku-4-5")

    assert {:error, {:not_found, :openai, "nonexistent-model-xyz"}} =
             LLMDB.model("openai:nonexistent-model-xyz", request: true)

    assert {:error, {:not_found, :amazon_bedrock, "openai:nonexistent-model-xyz"}} =
             LLMDB.model("openai:nonexistent-model-xyz@amazon.bedrock", request: true)

    assert {:error, :unknown_provider} = LLMDB.model("unknown_provider:gpt-4")
    assert {:error, :not_found} = LLMDB.model("openai:nonexistent-model-xyz")
    assert {:error, :not_found} = LLMDB.model(:unknown_provider, "gpt-4")
    assert {:error, :invalid_format} = LLMDB.model("gpt-4")

    assert {:ok, %Provider{id: :openai}} = LLMDB.provider(:openai)
    assert {:error, :not_found} = LLMDB.provider(:unknown_provider)

    assert {:ok, ^exact, %{snapshot_id: revision}} =
             LLMDB.model(:openai, "gpt-6.2-sol", match: :exact, with_revision: true)

    assert revision == Registry.revision()
    assert LLMDB.snapshot() == nil

    Application.put_env(:llm_db, :catalog_lookup, :json)
    assert {:ok, ^exact} = LLMDB.model("openai:gpt-6.2-sol", request: true)

    assert {:error, {:not_found, :openai, "nonexistent-model-xyz"}} =
             LLMDB.model("openai:nonexistent-model-xyz", request: true)
  end

  test "index lists provider models and supplies scoped queries without a full catalog" do
    assert {:ok, :openai} = LLMDB.Spec.parse_provider("openai")
    assert [%Provider{} | _] = providers = LLMDB.providers()
    assert [%Model{} | _] = models = LLMDB.models(:openai)
    assert {:ok, %Provider{alias_of: :google_vertex}} = LLMDB.provider(:google_vertex_anthropic)
    vertex_models = LLMDB.models(:google_vertex)
    assert LLMDB.models(:google_vertex_anthropic) == vertex_models

    candidates = LLMDB.candidates(scope: :openai, require: [chat: true])
    assert [{:openai, _} | _] = candidates
    assert LLMDB.snapshot() == nil

    Application.put_env(:llm_db, :catalog_lookup, :json)
    assert LLMDB.providers() == providers
    assert LLMDB.models(:openai) == models
    assert LLMDB.models(:google_vertex) == vertex_models
    assert LLMDB.candidates(scope: :openai, require: [chat: true]) == candidates
  end

  test "loads the bundled catalog for filters and custom providers" do
    Application.put_env(:llm_db, :filter, %{allow: %{openai: ["gpt-6.2-sol"]}})
    assert {:ok, _} = LLMDB.model("openai:gpt-6.2-sol")
    assert {:ok, _} = LLMDB.provider(:openai)
    assert LLMDB.snapshot()
    Store.clear!()

    Application.delete_env(:llm_db, :filter)
    Application.put_env(:llm_db, :custom, %{local: [name: "Local", models: %{}]})
    assert {:ok, _} = LLMDB.model("openai:gpt-6.2-sol")
    assert {:ok, _} = LLMDB.provider(:openai)
    assert LLMDB.snapshot()
    Store.clear!()
  end

  test "rejects a corrupted CDB for point lookups and explicit loads" do
    original = File.read!(@index_path)

    try do
      File.write!(@index_path, "not-a-valid-cdb")
      assert {:error, {:invalid_cdb, _}} = CDB.with_open(@index_path, fn _ -> :ok end)
      assert {:error, :catalog_checksum} = LLMDB.model("openai:gpt-6.2-sol")
      assert {:error, :catalog_checksum} = LLMDB.load()
    after
      File.write!(@index_path, original)
    end
  end

  test "bundled records and aliases match the eligible offers in the full snapshot" do
    assert {:ok, original} =
             LLMDB.Loader.load(snapshot_source: {:file, LLMDB.Packaged.snapshot_path()})

    %{"offline" => offline} = @offline_policy |> File.read!() |> Jason.decode!()

    expected =
      Enum.filter(original.base_models, fn model ->
        provider_policy = Map.get(offline, Atom.to_string(model.provider), %{})
        Map.get(provider_policy, model.id, not model.catalog_only)
      end)

    assert {:ok, packaged} = LLMDB.Loader.load()
    assert packaged.meta.source_snapshot_id == original.meta.source_snapshot_id
    assert packaged.providers == original.providers
    assert packaged.base_models === expected
    assert packaged.aliases_by_key == Catalog.index_aliases(expected)
  end

  test "the default catalog includes both Ergo profiles with their execution metadata" do
    for id <- ["global.amazon.ergo-1.0", "us.amazon.ergo-1.0"] do
      assert {:ok, %Model{provider: :amazon_bedrock, id: ^id, catalog_only: true}} =
               LLMDB.model("amazon_bedrock:#{id}")
    end

    assert LLMDB.snapshot() == nil
  end

  test "a flagged offer and its alias are still available from the explicit full snapshot" do
    assert {:error, :not_found} = LLMDB.model("openai:gpt-3.5-turbo")
    assert {:error, :not_found} = LLMDB.model("openai:gpt-3.5-turbo-completions")
    assert {:error, :not_found} = LLMDB.model(:openai, "gpt-3.5-turbo", match: :exact)

    assert {:ok, _} = LLMDB.load(snapshot_source: {:file, LLMDB.Packaged.snapshot_path()})
    assert {:ok, %Model{id: "gpt-3.5-turbo"} = model} = LLMDB.model("openai:gpt-3.5-turbo")
    assert {:ok, ^model} = LLMDB.model("openai:gpt-3.5-turbo-completions")
  end

  test "catalog-only offers and their aliases are available in the full snapshot" do
    routed_id = "global.anthropic.claude-haiku-4-5-20251001-v1:0"
    routed_spec = "amazon_bedrock:#{routed_id}"

    assert {:error, :not_found} = LLMDB.model(routed_spec)
    assert {:ok, %Provider{id: :albert}} = LLMDB.provider(:albert)
    assert {:error, :not_found} = LLMDB.model("albert:gpt-oss-120b")
    assert {:error, :not_found} = LLMDB.model("albert:openweight-large")

    assert {:ok, _} = LLMDB.load(snapshot_source: {:file, LLMDB.Packaged.snapshot_path()})

    assert {:ok, %Model{id: "gpt-oss-120b", catalog_only: true} = model} =
             LLMDB.model("albert:gpt-oss-120b")

    assert {:ok, ^model} = LLMDB.model("albert:openweight-large")

    assert {:ok, %Model{provider_model_id: ^routed_id, catalog_only: true}} =
             LLMDB.model(routed_spec, request: true)
  end

  test "provider lifecycle decisions apply only to the applicable offers" do
    assert {:error, :not_found} = LLMDB.model("openai:gpt-4o")

    assert {:ok, %Model{provider: :openrouter, id: "openai/gpt-4o"}} =
             LLMDB.model("openrouter:openai/gpt-4o")

    assert {:ok, %Model{provider: :google, id: "gemini-2.5-flash-lite"}} =
             LLMDB.model("google:gemini-2.5-flash-lite")

    assert {:error, :not_found} = LLMDB.model("google_vertex:gemini-2.5-flash-lite")
  end

  defp restore_env(key, nil), do: Application.delete_env(:llm_db, key)
  defp restore_env(key, value), do: Application.put_env(:llm_db, key, value)
end
