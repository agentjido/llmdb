defmodule LLMDB.InstalledModelsTest do
  use ExUnit.Case, async: false

  alias LLMDB.{LoadError, PackagedLookup}

  @app :llmdb_offer_test
  @revision String.duplicate("a", 64)

  setup %{tmp_dir: tmp_dir} do
    app_path = Path.join(tmp_dir, "llmdb_offer_test-1.0")
    code_path = Path.join(app_path, "ebin") |> String.to_charlist()
    models_path = Path.join(app_path, "priv/llm_db/models")
    File.mkdir_p!(code_path)
    File.mkdir_p!(models_path)
    true = :code.add_patha(code_path)

    previous = Application.get_env(:llm_db, :installed_models)
    previous_source = Application.get_env(:llm_db, :snapshot_source)
    previous_lookup = Application.get_env(:llm_db, :catalog_lookup)
    previous_skip = Application.get_env(:llm_db, :skip_packaged_load)
    Application.put_env(:llm_db, :installed_models, @app)
    Application.put_env(:llm_db, :catalog_lookup, :indexed)
    Application.put_env(:llm_db, :skip_packaged_load, false)
    PackagedLookup.clear()

    on_exit(fn ->
      :code.del_path(code_path)
      restore_env(:installed_models, previous)
      restore_env(:snapshot_source, previous_source)
      restore_env(:catalog_lookup, previous_lookup)
      restore_env(:skip_packaged_load, previous_skip)
      PackagedLookup.clear()
    end)

    path = Path.join(models_path, "offer.json")
    %{offer_file: path, models_path: models_path, tmp_dir: tmp_dir}
  end

  unless File.regular?(Application.app_dir(:llm_db, "priv/llm_db/catalog.cdb")) do
    @tag skip: "Build the packaged index before compiling the catalog"
  end

  @tag :tmp_dir
  test "reads installed offers through the packaged index and rejects bundled duplicates",
       context do
    policy = Application.get_env(:llm_db, :integrity_policy)
    path = Application.get_env(:llm_db, :snapshot_path)
    Application.put_env(:llm_db, :integrity_policy, :strict)
    Application.delete_env(:llm_db, :snapshot_path)

    on_exit(fn ->
      restore_env(:integrity_policy, policy)
      restore_env(:snapshot_path, path)
    end)

    id = "test-offer-outside-catalog"
    assert {:error, :not_found} = LLMDB.model(:albert, id)

    attrs = %{
      "provider" => "albert",
      "id" => id,
      "aliases" => ["test-offer-alias"],
      "catalog_only" => true
    }

    File.write!(context.offer_file, definition(attrs))
    PackagedLookup.clear()

    assert {:ok, %{id: ^id, catalog_only: true} = installed} = LLMDB.model(:albert, id)
    assert {:ok, ^installed} = LLMDB.model("albert:test-offer-alias")

    assert {:ok, ^installed, %{snapshot_id: @revision, generated_at: nil}} =
             LLMDB.model(:albert, id, match: :exact, with_revision: true)

    assert installed in LLMDB.models(:albert)

    File.write!(context.offer_file, definition(%{"provider" => "openai", "id" => "gpt-6.2-sol"}))
    PackagedLookup.clear()

    assert_raise LoadError, ~r/openai:gpt-6\.2-sol is already in the base catalog/, fn ->
      LLMDB.model("openai:gpt-6.2-sol")
    end

    File.rm!(context.offer_file)
    assert {:ok, %{id: "gpt-6.2-sol"}} = LLMDB.model("openai:gpt-6.2-sol")
  end

  defp definition(attrs) do
    Jason.encode!(%{
      "$schema" => "https://llmcatalog.dev/schemas/model/v1.json",
      "schema_version" => 1,
      "snapshot_id" => @revision,
      "model" => attrs
    })
  end

  defp restore_env(key, nil), do: Application.delete_env(:llm_db, key)
  defp restore_env(key, value), do: Application.put_env(:llm_db, key, value)
end
