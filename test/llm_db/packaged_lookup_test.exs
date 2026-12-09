defmodule LLMDB.PackagedLookupTest do
  use ExUnit.Case, async: false

  alias LLMDB.{Archive, CDB, Model, PackagedLookup, Provider}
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
    assert [%Model{id: "claude-sonnet-5-5@default"}] = LLMDB.models(:google_vertex_anthropic)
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

  test "bundled records and aliases match the eligible offers in the full snapshot" do
    assert {:ok, original} = Archive.decode(File.read!(LLMDB.Packaged.snapshot_path()))
    %{"offline" => offline} = @offline_policy |> File.read!() |> Jason.decode!()

    {:ok, as_of, _offset} = DateTime.from_iso8601(original.generated_at)

    expected =
      Enum.filter(original.models, &apply(LLMDB.Build.Catalog, :offline?, [&1, offline, as_of]))

    assert Registry.revision() == original.snapshot_id
    assert Enum.map(LLMDB.providers(), & &1.id) == Enum.map(original.providers, & &1.id)
    expected = Map.new(expected, &{{&1.provider, &1.id}, &1})

    assert Map.new(LLMDB.models(), &{{&1.provider, &1.id}, &1}) == expected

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

    assert {:ok, %{extra: %{"family" => "deepseek"}}} =
             LLMDB.model("google_vertex:deepseek-ai/deepseek-v3.2-maas")
  end

  test "provider lifecycle decisions apply only to the applicable offers" do
    assert {:ok, %Model{id: "gpt-4o"}} = LLMDB.model("openai:gpt-4o")
    assert {:error, :not_found} = LLMDB.model("openai:gpt-4o-2024-05-13")

    assert {:ok, %Model{provider: :openrouter, id: "openai/gpt-4o"}} =
             LLMDB.model("openrouter:openai/gpt-4o")

    assert {:ok, %Model{provider: :google, id: "gemini-2.5-flash-lite"}} =
             LLMDB.model("google:gemini-2.5-flash-lite")

    assert {:error, :not_found} = LLMDB.model("google_vertex:gemini-2.5-flash-lite")
  end

  defp restore_env(key, nil), do: Application.delete_env(:llm_db, key)
  defp restore_env(key, value), do: Application.put_env(:llm_db, key, value)
end
