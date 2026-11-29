defmodule LLMDB.PreparedTest do
  # The packaged snapshot's structs, prepared into a directory of the test's
  # own (`:prepared_dir`), and catalogs loaded from them against catalogs the
  # loader reads from the snapshot.
  use ExUnit.Case, async: false

  alias LLMDB.{Loader, Prepared, Runtime, Snapshot}
  alias Mix.Tasks.Compile.LlmDbPrepared

  setup_all do
    dir = Path.join(System.tmp_dir!(), "llm-db-prepared-#{System.unique_integer([:positive])}")
    :ok = Prepared.build(dir)
    on_exit(fn -> File.rm_rf(dir) end)
    %{built: dir}
  end

  setup %{built: built} do
    original = Application.get_all_env(:llm_db)
    dir = Path.join(System.tmp_dir!(), "llm-db-prepared-#{System.unique_integer([:positive])}")
    File.cp_r!(built, dir)
    Application.put_env(:llm_db, :prepared_dir, dir)

    on_exit(fn ->
      File.rm_rf(dir)

      for {key, _value} <- Application.get_all_env(:llm_db),
          do: Application.delete_env(:llm_db, key)

      Application.put_all_env(llm_db: original)
    end)

    %{dir: dir}
  end

  defp load!(prepared?, opts \\ []) do
    Application.put_env(:llm_db, :prepared, prepared?)
    {:ok, catalog} = Loader.load(opts)
    catalog
  end

  # A catalog without what names the load: the time, and the digest, which a
  # prepared load takes from the packaged file's hash instead of the models.
  defp content(catalog) do
    catalog
    |> Map.update!(:meta, &Map.drop(&1, [:loaded_at, :digest]))
    |> Map.update!(:filters, &inspect/1)
  end

  defp prepared?(catalog), do: catalog.meta.digest != load!(false, last_opts()).meta.digest
  defp last_opts, do: Process.get(:last_opts, [])

  defp both(opts) do
    Process.put(:last_opts, opts)
    {load!(true, opts), load!(false, opts)}
  end

  describe "build/2" do
    test "writes a manifest and a file of models for every provider", %{dir: dir} do
      assert Prepared.current?(dir)
      assert {:ok, manifest} = Prepared.open(dir, Prepared.version(), :strict)

      read = load!(false)
      # The catalog adds provider aliases to the records it is given.
      assert Enum.map(manifest.providers, & &1.id) == Enum.map(read.providers, & &1.id)
      assert map_size(manifest.models) == length(read.providers)
      assert manifest.source.snapshot_id == read.meta.source_snapshot_id

      assert manifest.source.sha256 ==
               :crypto.hash(:sha256, File.read!(LLMDB.Packaged.snapshot_path()))

      for provider <- [:openai, :anthropic] do
        assert {:ok, [_ | _] = models} = Prepared.models(manifest, dir, provider, :strict)
        assert Enum.all?(models, &(&1.provider == provider))
      end
    end

    test "writes nothing readable when the directory can't be made" do
      file =
        Path.join(System.tmp_dir!(), "llm-db-prepared-file-#{System.unique_integer([:positive])}")

      File.write!(file, "")
      on_exit(fn -> File.rm(file) end)

      assert {:error, _reason} = Prepared.build(Path.join(file, "prepared"))
    end
  end

  describe "a load from prepared structs" do
    test "gives the catalog the snapshot gives" do
      {prepared, read} = both([])

      assert content(prepared) == content(read)
      assert prepared?(prepared)
    end

    test "reads only the providers the filters can let through" do
      {prepared, read} =
        both(allow: %{openai: ["gpt-4*"], anthropic: :all, google: :all}, deny: %{google: :all})

      assert content(prepared) == content(read)

      assert prepared.base_models |> Enum.map(& &1.provider) |> Enum.uniq() |> Enum.sort() == [
               :anthropic,
               :openai
             ]

      assert prepared?(prepared)
    end

    test "merges a custom overlay the same way" do
      {prepared, read} =
        both(
          allow: [:openai, :prepared_custom],
          custom: %{
            prepared_custom: [
              name: "Custom",
              models: %{"local-1" => %{capabilities: %{chat: true}}}
            ],
            openai: [models: %{"gpt-4o" => %{name: "Overridden"}}]
          }
        )

      assert content(prepared) == content(read)
      assert prepared.models_by_key[{:openai, "gpt-4o"}].name == "Overridden"
      assert prepared?(prepared)
    end

    test "widens onto providers it left as a read of the snapshot does" do
      {prepared, read} = both(allow: [:openai])
      overrides = %{filter: %{allow: %{openai: :all, mistral: :all}, deny: %{}}}

      assert {:ok, from_prepared} = Runtime.apply(prepared, overrides)
      assert {:ok, from_read} = Runtime.apply(read, overrides)

      assert content(from_prepared) == content(from_read)
      assert from_prepared.models[:mistral] != []
    end

    test "names its catalog by what was loaded" do
      digest = fn opts -> load!(true, opts).meta.digest end

      assert digest.([]) == digest.([])
      assert digest.(allow: [:openai]) == digest.(allow: [:openai])

      different = [
        [],
        [allow: [:openai]],
        [allow: [:openai, :anthropic]],
        [allow: [:openai], prefer: [:openai]],
        [allow: [:openai], custom: %{openai: [models: %{"gpt-4o" => %{name: "Overridden"}}]}]
      ]

      digests = Enum.map(different, digest)
      assert Enum.uniq(digests) == digests
    end

    test "is refused by the filters that let nothing through, as a read is" do
      opts = [allow: %{openai: ["no-such-model-*"]}]

      Application.put_env(:llm_db, :prepared, true)
      assert {:error, message} = Loader.load(opts)
      Application.put_env(:llm_db, :prepared, false)
      assert {:error, ^message} = Loader.load(opts)
    end
  end

  describe "prepared structs that are not current" do
    test "a model file that isn't the manifest's: the snapshot is read", %{dir: dir} do
      {:ok, manifest} = Prepared.open(dir, Prepared.version(), :strict)
      {name, _sha256} = manifest.models.openai
      File.write!(Path.join(dir, name), :erlang.term_to_binary([]))

      {loaded, read} = both([])
      assert content(loaded) == content(read)
      refute prepared?(loaded)

      # A provider the load doesn't read doesn't have its file opened.
      {loaded, read} = both(allow: [:anthropic])
      assert content(loaded) == content(read)
      assert prepared?(loaded)
    end

    test "a manifest entry with a non-basename model path is rejected", %{dir: dir} do
      {:ok, manifest} = Prepared.open(dir, Prepared.version(), :strict)
      {name, sha256} = manifest.models.openai

      for bad_name <- ["../#{Path.basename(dir)}/#{name}", Path.join(dir, name), "sub/0.etf"] do
        tampered = put_in(manifest.models.openai, {bad_name, sha256})
        assert :error = Prepared.models(tampered, dir, :openai, :strict)
        assert :error = Prepared.models(tampered, dir, :openai, :off)
      end
    end

    test "a model file that doesn't decode: the snapshot is read", %{dir: dir} do
      {:ok, manifest} = Prepared.open(dir, Prepared.version(), :strict)
      {name, _sha256} = manifest.models.openai
      File.write!(Path.join(dir, name), "not a term")
      Application.put_env(:llm_db, :integrity_policy, :off)

      {loaded, read} = both(allow: [:openai])
      assert content(loaded) == content(read)
      refute prepared?(loaded)
    end

    test "a manifest from another version, format or code: the snapshot is read", %{dir: dir} do
      path = Path.join(dir, "manifest.etf")
      manifest = path |> File.read!() |> :erlang.binary_to_term()

      for changed <- [
            %{manifest | version: "0.0.0"},
            %{manifest | format: manifest.format + 1},
            %{manifest | builders: "other code"}
          ] do
        File.write!(path, :erlang.term_to_binary(changed))

        refute Prepared.current?(dir)
        {loaded, read} = both(allow: [:openai])
        assert content(loaded) == content(read)
        refute prepared?(loaded)
      end
    end

    test "a packaged file that changed since: the snapshot is read", %{dir: dir} do
      other = Path.join(dir, "other-snapshot.json")
      document = other_snapshot()
      File.write!(other, Snapshot.encode(document))
      Application.put_env(:llm_db, :snapshot_path, other)

      refute Prepared.current?(dir)

      Application.put_env(:llm_db, :prepared, true)
      assert {:ok, loaded} = Loader.load([])
      assert Enum.map(loaded.providers, & &1.id) == [:test_provider_alpha]
      assert loaded.meta.source_snapshot_id == document["snapshot_id"]
    end

    test "no directory at all: the snapshot is read", %{dir: dir} do
      File.rm_rf!(dir)

      refute Prepared.current?(dir)
      {loaded, read} = both(allow: [:openai])
      assert content(loaded) == content(read)
      refute prepared?(loaded)
    end

    test "prepared: false: the snapshot is read", %{dir: dir} do
      assert Prepared.current?(dir)
      Process.put(:last_opts, [])

      refute prepared?(load!(false))
      refute Prepared.enabled?()
    end

    test "another snapshot source is never answered from prepared structs" do
      path =
        Path.join(
          System.tmp_dir!(),
          "llm-db-prepared-source-#{System.unique_integer([:positive])}.json"
        )

      File.write!(path, Snapshot.encode(other_snapshot()))
      on_exit(fn -> File.rm(path) end)

      Application.put_env(:llm_db, :prepared, true)
      assert {:ok, loaded} = Loader.load(snapshot_source: {:file, path})
      assert Enum.map(loaded.providers, & &1.id) == [:test_provider_alpha]
    end
  end

  describe "mix compile.llm_db_prepared" do
    test "prepares once, then finds nothing to do, and cleans up", %{dir: dir} do
      File.rm_rf!(dir)

      assert {:ok, []} = LlmDbPrepared.run([])
      assert Prepared.current?(dir)
      assert LlmDbPrepared.manifests() == [Path.join(dir, "manifest.etf")]

      assert {:noop, []} = LlmDbPrepared.run([])

      assert :ok = LlmDbPrepared.clean()
      refute File.exists?(dir)
    end

    test "does nothing when prepared structs are turned off", %{dir: dir} do
      File.rm_rf!(dir)
      Application.put_env(:llm_db, :prepared, false)

      assert {:noop, []} = LlmDbPrepared.run([])
      refute File.exists?(dir)
    end
  end

  defp other_snapshot do
    providers = %{
      "test_provider_alpha" => %{
        "id" => "test_provider_alpha",
        "name" => "Alpha",
        "models" => %{"alpha-1" => %{"id" => "alpha-1", "provider" => "test_provider_alpha"}}
      }
    }

    %{
      "version" => 2,
      "schema_version" => 1,
      "generated_at" => "2026-11-29T00:00:00Z",
      "providers" => providers
    }
    |> then(&Map.put(&1, "snapshot_id", Snapshot.snapshot_id(&1)))
  end
end
