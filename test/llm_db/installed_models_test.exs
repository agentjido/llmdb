defmodule LLMDB.InstalledModelsTest do
  use ExUnit.Case, async: false

  alias LLMDB.{LoadError, Snapshot, Store}

  @app :llmdb_offer_test
  @id "us.amazon.ergo-1.0"
  @spec_id "amazon_bedrock:#{@id}"
  @model %{"provider" => "amazon_bedrock", "id" => @id, "limits" => %{"context" => 1_000_000}}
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
    Store.clear!()

    on_exit(fn ->
      :code.del_path(code_path)
      restore_env(:installed_models, previous)
      restore_env(:snapshot_source, previous_source)
      restore_env(:catalog_lookup, previous_lookup)
      restore_env(:skip_packaged_load, previous_skip)
      Store.clear!()
      {:ok, _} = LLMDB.load()
    end)

    path = Path.join(models_path, "ergo.json")
    File.write!(path, definition())
    %{offer_file: path, models_path: models_path, tmp_dir: tmp_dir}
  end

  @tag :tmp_dir
  test "loads an installed offer and rejects a duplicate after a base update", context do
    old = write_catalog(context.tmp_dir, "old", %{})
    upgraded = write_catalog(context.tmp_dir, "upgraded", %{@id => @model})
    Application.put_env(:llm_db, :snapshot_source, {:file, old})

    assert {:ok, %{id: @id, limits: %{context: 1_000_000}}} = LLMDB.model(@spec_id)

    assert {:ok, %{id: @id}, %{snapshot_id: @revision, generated_at: nil}} =
             LLMDB.model(:amazon_bedrock, @id, match: :exact, with_revision: true)

    assert {:ok, _} = LLMDB.load(deny: %{amazon_bedrock: [@id]})
    assert {:error, :not_found} = LLMDB.model(@spec_id)

    file = context.offer_file

    assert {:error, {:installed_model_file, ^file, {:bundled_offer, {:amazon_bedrock, @id}}}} =
             LLMDB.load(snapshot_source: {:file, upgraded}, deny: %{amazon_bedrock: [@id]})

    assert File.read!(file) == definition()

    Application.put_env(:llm_db, :snapshot_source, {:file, upgraded})
    Store.clear!()

    message =
      "#{@spec_id} is already in the base catalog. Remove priv/llm_db/models/ergo.json from the application source and rebuild."

    assert_raise LoadError, message, fn ->
      LLMDB.model(@spec_id)
    end

    File.rm!(file)
    assert {:ok, %{id: @id}} = LLMDB.model(@spec_id)
  end

  unless File.regular?(Path.expand("../../priv/llm_db/catalog.cdb", __DIR__)) do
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

    id = "gpt-oss-120b"
    File.rm!(context.offer_file)
    assert {:error, :not_found} = LLMDB.model(:albert, id)

    attrs = %{
      "provider" => "albert",
      "id" => id,
      "aliases" => ["openweight-large"],
      "catalog_only" => true
    }

    File.write!(context.offer_file, definition(attrs))
    Store.clear!()

    assert {:ok, %{id: ^id, catalog_only: true} = installed} = LLMDB.model(:albert, id)
    assert {:ok, ^installed} = LLMDB.model("albert:openweight-large")

    assert {:ok, ^installed, %{snapshot_id: @revision, generated_at: nil}} =
             LLMDB.model(:albert, id, match: :exact, with_revision: true)

    assert installed in LLMDB.models(:albert)
    assert LLMDB.snapshot() == nil

    File.write!(context.offer_file, definition(%{"provider" => "openai", "id" => "gpt-6.2-sol"}))
    Store.clear!()

    assert_raise LoadError, ~r/openai:gpt-6\.2-sol is already in the base catalog/, fn ->
      LLMDB.model("openai:gpt-6.2-sol")
    end

    File.rm!(context.offer_file)
    assert {:ok, %{id: "gpt-6.2-sol"}} = LLMDB.model("openai:gpt-6.2-sol")
    assert LLMDB.snapshot() == nil
  end

  @tag :tmp_dir
  test "rejects display metadata and double installs", context do
    old = write_catalog(context.tmp_dir, "old", %{})

    File.write!(
      context.offer_file,
      definition() |> Jason.decode!() |> Map.delete("$schema") |> Jason.encode!()
    )

    assert {:error, {:installed_model_file, _, :invalid_model_definition}} =
             LLMDB.load(snapshot_source: {:file, old})

    File.write!(context.offer_file, definition())
    File.write!(Path.join(context.models_path, "second-ergo.json"), definition())

    assert {:error, {:installed_model_file, _, {:duplicate_offer, {:amazon_bedrock, @id}, _}}} =
             LLMDB.load(snapshot_source: {:file, old})
  end

  defp write_catalog(dir, name, models) do
    path = Path.join(dir, "#{name}.json")

    document = %{
      "schema_version" => Snapshot.schema_version(),
      "version" => 2,
      "generated_at" => "2026-12-01T00:00:00Z",
      "providers" => %{
        "amazon_bedrock" => %{"id" => "amazon_bedrock", "models" => models},
        "openai" => %{
          "id" => "openai",
          "models" => %{"example" => %{"id" => "example", "provider" => "openai"}}
        }
      }
    }

    Snapshot.write!(path, Map.put(document, "snapshot_id", Snapshot.snapshot_id(document)))

    path
  end

  defp definition(attrs \\ @model) do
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
