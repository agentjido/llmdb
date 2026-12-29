defmodule LLMDB.PackagedLookupTest do
  use ExUnit.Case, async: false

  alias LLMDB.{CDB, Model, PackagedLookup, Provider}
  alias LLMDB.Generated.ProviderRegistry, as: Registry
  alias LLMDB.Test.CatalogCache

  @index_path Application.app_dir(:llm_db, "priv/llm_db/catalog.cdb")

  unless File.regular?(@index_path) do
    @moduletag skip: "Build the packaged index before compiling the catalog"
  end

  setup_all do
    assert is_binary(Application.get_env(:llm_db, :catalog_sha256))
    %{source: CatalogCache.packaged_archive()}
  end

  setup do
    original_lookup = Application.get_env(:llm_db, :catalog_lookup)
    original_policy = Application.get_env(:llm_db, :integrity_policy)
    original_snapshot_path = Application.get_env(:llm_db, :snapshot_path)
    original_skip = Application.get_env(:llm_db, :skip_packaged_load)
    original_filter = Application.get_env(:llm_db, :filter)
    original_custom = Application.get_env(:llm_db, :custom)

    PackagedLookup.clear()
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
      PackagedLookup.clear()
    end)

    :ok
  end

  test "explicit loading retains the revision and respects nested and top-level filters" do
    on_exit(&LLMDB.Store.clear!/0)
    assert {:ok, %{providers: [], models: %{}}} = LLMDB.load_empty()
    assert [] = LLMDB.models()
    empty_epoch = LLMDB.epoch()

    opts = [runtime_overrides: %{filter: %{allow: %{openai: ["gpt-6.3-astra"]}}}]
    assert {:ok, snapshot} = LLMDB.load(opts)
    assert LLMDB.snapshot() == snapshot
    assert snapshot.meta.source_snapshot_id == Registry.revision()
    assert [%Model{id: "gpt-6.3-astra"}] = LLMDB.models()

    epoch = LLMDB.epoch()
    assert epoch > empty_epoch
    assert {:ok, ^snapshot} = LLMDB.load(opts)
    assert LLMDB.epoch() == epoch

    assert {:ok, _} = LLMDB.load(Keyword.put(opts, :allow, %{openai: ["gpt-4.1-mini"]}))
    assert [%Model{id: "gpt-4.1-mini"}] = LLMDB.models()
  end

  test "preloading preserves normalized provider names and the full model ID on a miss" do
    on_exit(&LLMDB.Store.clear!/0)
    assert {:ok, _} = LLMDB.load(allow: [:amazon_bedrock, :openai])

    for provider <- ["amazon.bedrock", "amazon-bedrock", "amazon_bedrock"] do
      assert {:error, {:not_found, :amazon_bedrock, "openai:nonexistent-model-xyz"}} =
               LLMDB.model("openai:nonexistent-model-xyz@" <> provider, request: true)
    end
  end

  test "default catalog resolves exact names, aliases, and misses in strict mode" do
    # Setup removes :snapshot_path, so the source snapshot comes from the application's priv.
    assert LLMDB.Packaged.snapshot_path() ==
             Application.app_dir(:llm_db, "priv/llm_db/snapshot.json")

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
    assert {:error, :unknown_provider} = LLMDB.model(:unknown_provider, "gpt-4")
    assert {:error, :invalid_format} = LLMDB.model("gpt-4")

    assert {:ok, %Provider{id: :openai}} = LLMDB.provider(:openai)
    assert {:error, :not_found} = LLMDB.provider(:unknown_provider)

    assert {:ok, ^exact, %{snapshot_id: revision}} =
             LLMDB.model(:openai, "gpt-6.2-sol", match: :exact, with_revision: true)

    assert revision == Registry.revision()
    assert LLMDB.loaded_catalog_revision().snapshot_id == Registry.revision()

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

    assert Enum.any?(
             LLMDB.models(:google_vertex_anthropic),
             &(&1.id == "claude-sonnet-5-5@default")
           )

    assert Enum.any?(vertex_models, &(&1.id == "claude-sonnet-5-5@default"))
    assert Enum.any?(vertex_models, &(&1.id == "gemini-2.5-pro"))

    candidates = LLMDB.candidates(scope: :openai, require: [chat: true])
    assert [{:openai, _} | _] = candidates
    assert LLMDB.loaded_catalog_revision().snapshot_id == Registry.revision()

    Application.put_env(:llm_db, :catalog_lookup, :json)
    assert LLMDB.providers() == providers
    assert LLMDB.models(:openai) == models
    assert LLMDB.models(:google_vertex) == vertex_models
    assert LLMDB.candidates(scope: :openai, require: [chat: true]) == candidates
  end

  test "selection and ties keep the consumer's snapshot order across preload and filters", %{
    source: source
  } do
    on_exit(&LLMDB.Store.clear!/0)
    groups = Enum.group_by(source.models, & &1.provider)

    expected =
      for provider <- [:openai, :google], into: %{} do
        offers =
          for %{id: id, capabilities: %{chat: true}} <- groups[provider], do: {provider, id}

        assert length(offers) > 2
        {provider, offers}
      end

    LLMDB.Store.clear!()
    assert_order(expected)
    assert {:ok, _} = LLMDB.load()
    assert_order(expected)

    deny = for {provider, [{_, first} | _]} <- expected, into: %{}, do: {provider, [first]}
    assert {:ok, _} = LLMDB.load(allow: Map.keys(expected), deny: deny)
    assert_order(Map.new(expected, fn {provider, [_ | rest]} -> {provider, rest} end))
  end

  defp assert_order(expected_by_provider) do
    for {provider, expected} <- expected_by_provider,
        sort <- [[], [sort_by: :minimum_vram_gb], [sort_by: :minimum_vram_gb, sort_order: :desc]] do
      opts = [scope: provider, require: [chat: true]] ++ sort
      assert LLMDB.candidates(opts) == expected
      assert LLMDB.select(opts) == {:ok, hd(expected)}
    end
  end

  test "cached reads do not bypass a new checksum or revision check" do
    registry = Application.fetch_env!(:llm_db, :provider_registry)
    digest = Application.fetch_env!(:llm_db, :catalog_sha256)

    on_exit(fn ->
      Application.put_env(:llm_db, :catalog_sha256, digest)
      Application.put_env(:llm_db, :provider_registry, registry)
    end)

    assert {:ok, model} = LLMDB.model("openai:gpt-6.3-astra")
    assert {:ok, ^model} = LLMDB.model("openai:gpt-6.3-astra")
    PackagedLookup.clear()
    Application.put_env(:llm_db, :catalog_sha256, <<0::256>>)
    assert {:error, :catalog_checksum} = LLMDB.model("openai:gpt-6.3-astra")
    Application.put_env(:llm_db, :catalog_sha256, digest)
    Application.put_env(:llm_db, :provider_registry, put_elem(registry, 0, "other"))
    assert {:error, :catalog_revision} = LLMDB.model("openai:gpt-6.3-astra")
  end

  test "rejects a corrupted CDB for point lookups and explicit loads" do
    original = File.read!(@index_path)

    try do
      File.write!(@index_path, "not-a-valid-cdb")
      assert {:error, {:invalid_cdb, _}} = CDB.with_open(@index_path, fn _ -> :ok end)
      assert {:error, :catalog_checksum} = LLMDB.model("openai:gpt-6.2-sol")
      assert_raise LLMDB.LoadError, fn -> LLMDB.providers() end
    after
      File.write!(@index_path, original)
    end
  end

  defp restore_env(key, nil), do: Application.delete_env(:llm_db, key)
  defp restore_env(key, value), do: Application.put_env(:llm_db, key, value)
end
