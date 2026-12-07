defmodule LLMDB.PackagedLookupTest do
  use ExUnit.Case, async: false

  import ExUnit.CaptureLog

  alias LLMDB.{CDB, Model, Provider, Store}

  @index_path Path.expand("../../priv/llm_db/catalog-lookup.cdb", __DIR__)
  @snapshot_path Path.expand("../../priv/llm_db/snapshot.json", __DIR__)
  @builder_script Path.expand("../../.github/workflows/scripts/build-lookup-index.mjs", __DIR__)

  setup_all do
    preexisting? = File.exists?(@index_path)

    unless preexisting? do
      case System.find_executable("node") do
        nil ->
          :ok

        node ->
          {_out, 0} = System.cmd(node, [@builder_script, @snapshot_path, @index_path])
      end
    end

    on_exit(fn ->
      unless preexisting? do
        File.rm(@index_path)
      end
    end)

    %{index_available?: File.exists?(@index_path)}
  end

  setup do
    original_lookup = Application.get_env(:llm_db, :catalog_lookup)
    original_policy = Application.get_env(:llm_db, :integrity_policy)
    original_snapshot_path = Application.get_env(:llm_db, :snapshot_path)
    original_skip = Application.get_env(:llm_db, :skip_packaged_load)
    original_filter = Application.get_env(:llm_db, :filter)
    original_custom = Application.get_env(:llm_db, :custom)

    Store.clear!()
    Application.put_env(:llm_db, :catalog_lookup, :indexed)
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

  test "resolves exact, alias, provider, and authoritative misses without loading the catalog", %{
    index_available?: available?
  } do
    if available? do
      Application.put_env(:llm_db, :integrity_policy, :strict)
      assert {:ok, _} = LLMDB.model("openai:gpt-4")
      assert {:ok, _} = LLMDB.provider(:openai)
      assert LLMDB.snapshot()
      Store.clear!()

      Application.put_env(:llm_db, :integrity_policy, :off)

      assert {:ok, %Model{provider: :openai, id: "gpt-4"} = exact} =
               LLMDB.model("openai:gpt-4")

      assert {:ok, ^exact} = LLMDB.model("openai:gpt-4-completions")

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

      routed_spec = "amazon_bedrock:global.anthropic.claude-opus-4-1-20250805-v1:0"

      assert {:ok, %Model{provider_model_id: "global." <> _} = routed} =
               LLMDB.model(routed_spec, request: true)

      assert {:ok, canonical} = LLMDB.model(routed_spec)
      assert LLMDB.snapshot() == nil

      Application.put_env(:llm_db, :integrity_policy, :strict)
      assert {:ok, ^exact} = LLMDB.model("openai:gpt-4", request: true)
      assert {:ok, ^routed} = LLMDB.model(routed_spec, request: true)
      assert {:ok, ^canonical} = LLMDB.model(routed_spec)

      assert {:error, {:not_found, :openai, "nonexistent-model-xyz"}} =
               LLMDB.model("openai:nonexistent-model-xyz", request: true)
    end
  end

  test "falls back to catalog when filters, custom providers, or loaded snapshot are active", %{
    index_available?: available?
  } do
    if available? do
      Application.put_env(:llm_db, :integrity_policy, :off)
      Application.put_env(:llm_db, :filter, %{allow: %{openai: ["gpt-4"]}})
      assert {:ok, _} = LLMDB.model("openai:gpt-4")
      assert {:ok, _} = LLMDB.provider(:openai)
      assert LLMDB.snapshot()
      Store.clear!()

      Application.delete_env(:llm_db, :filter)
      Application.put_env(:llm_db, :custom, %{local: [name: "Local", models: %{}]})
      assert {:ok, _} = LLMDB.model("openai:gpt-4")
      assert {:ok, _} = LLMDB.provider(:openai)
      assert LLMDB.snapshot()
      Store.clear!()
    end
  end

  test "CDB rejects corrupted file bytes and PackagedLookup falls back with a warning", %{
    index_available?: available?
  } do
    if available? do
      original = File.read!(@index_path)

      try do
        File.write!(@index_path, "not-a-valid-cdb")
        assert {:error, {:invalid_cdb, _}} = CDB.with_open(@index_path, fn _ -> :ok end)

        Application.put_env(:llm_db, :integrity_policy, :off)

        log =
          capture_log(fn ->
            assert {:ok, %Model{id: "gpt-4"}} = LLMDB.model("openai:gpt-4")
            assert LLMDB.snapshot()
          end)

        assert log =~ "Packaged lookup index error"
      after
        File.write!(@index_path, original)
      end
    end
  end

  defp restore_env(key, nil), do: Application.delete_env(:llm_db, key)
  defp restore_env(key, value), do: Application.put_env(:llm_db, key, value)
end
