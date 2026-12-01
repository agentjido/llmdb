defmodule LLMDB.LoaderSlicesTest do
  # Reads a source one provider at a time (`LLMDB.Snapshot.Slices`) and checks
  # the catalog against the whole-document reader's, which `slice_loading:
  # false` selects.
  use ExUnit.Case, async: false

  import ExUnit.CaptureLog

  alias LLMDB.{Loader, Runtime, Snapshot}

  setup do
    original = Application.get_all_env(:llm_db)
    # The packaged snapshot is read here, not its prepared structs.
    Application.put_env(:llm_db, :prepared, false)

    on_exit(fn ->
      for {key, _value} <- Application.get_all_env(:llm_db),
          do: Application.delete_env(:llm_db, key)

      Application.put_all_env(llm_db: original)
    end)

    :ok
  end

  defp load(slices?, opts) do
    Application.put_env(:llm_db, :slice_loading, slices?)
    Loader.load(opts)
  end

  defp load!(slices?, opts) do
    {:ok, catalog} = load(slices?, opts)
    catalog
  end

  # A catalog without the time it was loaded at.
  defp timeless(catalog), do: Map.update!(catalog, :meta, &Map.delete(&1, :loaded_at))

  # What queries read. Compiled filters hold regexes, which never compare
  # equal across two compilations, so they are compared as written.
  defp view(catalog) do
    catalog
    |> Map.drop([:base_models, :meta, :__llm_db_deferred__])
    |> Map.update!(:filters, &inspect/1)
  end

  defp deferred(catalog), do: get_in(catalog, [:__llm_db_deferred__, :providers]) || []

  describe "the packaged snapshot" do
    test "loads to the catalog the whole document gives" do
      whole = load!(false, [])
      sliced = load!(true, [])

      assert timeless(sliced) == timeless(whole)
      assert deferred(sliced) == []
    end

    test "under an allow list, reads the allowed providers' models alone" do
      opts = [allow: [:openai, :anthropic]]
      whole = load!(false, opts)
      sliced = load!(true, opts)

      assert view(sliced) == view(whole)
      assert sliced.providers == whole.providers

      assert sliced.base_models ==
               Enum.filter(whole.base_models, &(&1.provider in [:openai, :anthropic]))

      assert Enum.sort(deferred(sliced)) ==
               Enum.sort(Enum.map(whole.providers, & &1.id) -- [:openai, :anthropic])

      assert deferred(whole) == []
    end

    test "reads a provider any of whose models a pattern could allow, and leaves one denied whole" do
      opts = [
        allow: %{openai: ["gpt-4*"], anthropic: :all, google: :all},
        deny: %{google: :all, anthropic: ["*opus*"]}
      ]

      whole = load!(false, opts)
      sliced = load!(true, opts)

      assert view(sliced) == view(whole)

      assert sliced.base_models |> Enum.map(& &1.provider) |> Enum.uniq() |> Enum.sort() == [
               :anthropic,
               :openai
             ]

      assert :google in deferred(sliced)
    end

    test "a custom overlay is merged the same way" do
      opts = [
        allow: [:openai, :slices_custom],
        custom: %{
          slices_custom: [name: "Custom", models: %{"local-1" => %{capabilities: %{chat: true}}}],
          openai: [models: %{"gpt-4o" => %{name: "Overridden"}}],
          mistral: [models: %{"left-out" => %{capabilities: %{chat: true}}}]
        }
      ]

      whole = load!(false, opts)
      sliced = load!(true, opts)

      assert view(sliced) == view(whole)
      assert sliced.models_by_key[{:openai, "gpt-4o"}].name == "Overridden"
      assert Map.has_key?(sliced.models_by_key, {:slices_custom, "local-1"})
    end

    test "filters that let nothing through fail as they did" do
      opts = [allow: %{openai: ["no-such-model-*"]}]

      assert {:error, message} = load(true, opts)
      assert {:error, ^message} = load(false, opts)
      assert message =~ "filters eliminated all models"
    end
  end

  describe "widening a filter at runtime" do
    setup do
      opts = [allow: [:openai]]
      %{whole: load!(false, opts), sliced: load!(true, opts)}
    end

    test "onto providers the load left reads them from the source", %{
      whole: whole,
      sliced: sliced
    } do
      overrides = %{filter: %{allow: %{openai: :all, mistral: ["mistral-*"]}, deny: %{}}}

      assert {:ok, from_whole} = Runtime.apply(whole, overrides)
      assert {:ok, from_sliced} = Runtime.apply(sliced, overrides)

      assert view(from_sliced) == view(from_whole)
      assert from_sliced.models[:mistral] != []
      assert :mistral not in deferred(from_sliced)
      assert length(deferred(from_sliced)) == length(deferred(sliced)) - 1
    end

    test "to everything leaves the catalog a full load gives", %{whole: whole, sliced: sliced} do
      overrides = %{filter: %{allow: :all, deny: %{}}}

      assert {:ok, from_whole} = Runtime.apply(whole, overrides)
      assert {:ok, from_sliced} = Runtime.apply(sliced, overrides)

      assert view(from_sliced) == view(from_whole)
      assert from_sliced.base_models == from_whole.base_models
      refute Map.has_key?(from_sliced, :__llm_db_deferred__)
    end

    test "within what was read rereads nothing", %{sliced: sliced} do
      assert {:ok, narrowed} =
               Runtime.apply(sliced, %{filter: %{allow: %{openai: ["gpt-4*"]}, deny: %{}}})

      assert narrowed.base_models == sliced.base_models
      assert deferred(narrowed) == deferred(sliced)
      assert narrowed.models[:openai] != []
    end

    test "that lets nothing through fails as it did", %{whole: whole, sliced: sliced} do
      overrides = %{filter: %{allow: %{mistral: ["no-such-model-*"]}, deny: %{}}}

      assert {:error, message} = Runtime.apply(sliced, overrides)
      assert {:error, ^message} = Runtime.apply(whole, overrides)
    end
  end

  describe "a file source" do
    setup do
      document = fixture()

      path =
        Path.join(System.tmp_dir!(), "llm-db-slices-#{System.unique_integer([:positive])}.json")

      on_exit(fn -> File.rm(path) end)
      %{document: document, path: path}
    end

    test "loads the same compact or pretty-printed", %{document: document, path: path} do
      for content <- [Snapshot.encode(document), Jason.encode!(document, pretty: true)] do
        File.write!(path, content)
        opts = [snapshot_source: {:file, path}]

        assert timeless(load!(true, opts)) == timeless(load!(false, opts))

        assert deferred(load!(true, opts ++ [allow: [:test_provider_alpha]])) == [
                 :test_provider_beta
               ]
      end
    end

    test "that fails its checksum is refused, warned about or loaded by the policy, as it was", %{
      document: document,
      path: path
    } do
      File.write!(path, document |> Snapshot.encode() |> String.replace("Alpha", "Alphb"))
      opts = [snapshot_source: {:file, path}]

      Application.put_env(:llm_db, :integrity_policy, :strict)
      assert {:error, {:snapshot_id_mismatch, _}} = error = load(true, opts)
      assert load(false, opts) == error

      Application.put_env(:llm_db, :integrity_policy, :warn)

      assert capture_log(fn ->
               assert timeless(load!(true, opts)) == timeless(load!(false, opts))
             end) =~
               "snapshot checksum check failed"

      Application.put_env(:llm_db, :integrity_policy, :off)

      assert capture_log(fn ->
               assert timeless(load!(true, opts)) == timeless(load!(false, opts))
             end) == ""

      assert load!(true, opts).providers_by_id.test_provider_alpha.name == "Alphb"
    end

    test "with an invalid item gives the whole-document reader's error", %{
      document: document,
      path: path
    } do
      broken =
        put_in(document, ["providers", "test_provider_alpha", "models", "alpha-1", "limits"], %{
          "context" => -1
        })

      File.write!(
        path,
        Snapshot.encode(Map.put(broken, "snapshot_id", Snapshot.snapshot_id(broken)))
      )

      opts = [snapshot_source: {:file, path}]

      {error, log} = with_log(fn -> load(true, opts) end)
      assert {:error, {:invalid_snapshot_item, :model, _}} = error
      assert log == ""
      assert load(false, opts) == error
    end

    test "with a provider entry under another id gives the whole-document reader's error", %{
      document: document,
      path: path
    } do
      broken = put_in(document, ["providers", "test_provider_alpha", "id"], "test_provider_beta")

      File.write!(
        path,
        Snapshot.encode(Map.put(broken, "snapshot_id", Snapshot.snapshot_id(broken)))
      )

      opts = [snapshot_source: {:file, path}]

      {error, log} = with_log(fn -> load(true, opts) end)
      assert {:error, {:invalid_provider_id, "test_provider_alpha"}} = error
      assert log == ""
      assert load(false, opts) == error
    end

    test "widening onto unread providers is refused once the file is another or gone", %{
      document: document,
      path: path
    } do
      File.write!(path, Snapshot.encode(document))
      opts = [snapshot_source: {:file, path}, allow: [:test_provider_alpha]]
      whole = load!(false, opts)
      sliced = load!(true, opts)
      overrides = %{filter: %{allow: :all, deny: %{}}}

      assert {:ok, from_whole} = Runtime.apply(whole, overrides)
      assert {:ok, from_sliced} = Runtime.apply(sliced, overrides)
      assert view(from_sliced) == view(from_whole)

      other =
        document
        |> put_in(["providers", "test_provider_alpha", "name"], "Replaced")
        |> put_in(["providers", "test_provider_beta", "models", "beta-1", "name"], "Replaced")

      File.write!(
        path,
        Snapshot.encode(Map.put(other, "snapshot_id", Snapshot.snapshot_id(other)))
      )

      assert {:error, :snapshot_source_changed} = Runtime.apply(sliced, overrides)

      # A filter within what was read needs nothing from the source.
      within = %{filter: %{allow: %{test_provider_alpha: ["alpha-1"]}, deny: %{}}}
      assert {:ok, narrowed} = Runtime.apply(sliced, within)
      assert narrowed.meta.source_snapshot_id == document["snapshot_id"]

      File.rm!(path)
      assert {:error, :snapshot_source_changed} = Runtime.apply(sliced, overrides)
      assert {:ok, _narrowed} = Runtime.apply(sliced, within)

      # The same bytes back, and it widens again.
      File.write!(path, Snapshot.encode(document))
      assert {:ok, again} = Runtime.apply(sliced, overrides)
      assert view(again) == view(from_whole)
    end

    test "a model that names another provider than the entry it is under stays that provider's",
         %{document: document, path: path} do
      moved =
        put_in(document, ["providers", "test_provider_beta", "models", "alpha-3"], %{
          "id" => "alpha-3",
          "provider" => "test_provider_alpha"
        })

      File.write!(
        path,
        Snapshot.encode(Map.put(moved, "snapshot_id", Snapshot.snapshot_id(moved)))
      )

      for allowed <- [:test_provider_alpha, :test_provider_beta] do
        opts = [snapshot_source: {:file, path}, allow: [allowed]]
        whole = load!(false, opts)
        sliced = load!(true, opts)

        assert view(sliced) == view(whole)
        assert deferred(sliced) == [:test_provider_alpha, :test_provider_beta] -- [allowed]

        overrides = %{filter: %{allow: :all, deny: %{}}}
        assert {:ok, from_whole} = Runtime.apply(whole, overrides)
        assert {:ok, from_sliced} = Runtime.apply(sliced, overrides)
        assert view(from_sliced) == view(from_whole)
      end

      assert Map.has_key?(
               load!(true, snapshot_source: {:file, path}, allow: [:test_provider_alpha]).models_by_key,
               {:test_provider_alpha, "alpha-3"}
             )
    end

    test "an invalid item under a provider the filters leave out is still refused", %{
      document: document,
      path: path
    } do
      broken =
        put_in(document, ["providers", "test_provider_beta", "models", "beta-1", "limits"], %{
          "context" => -1
        })

      File.write!(
        path,
        Snapshot.encode(Map.put(broken, "snapshot_id", Snapshot.snapshot_id(broken)))
      )

      opts = [snapshot_source: {:file, path}, allow: [:test_provider_alpha]]

      assert {:error, {:invalid_snapshot_item, :model, _}} = error = load(true, opts)
      assert load(false, opts) == error
    end

    test "in the sparse schema is read whole", %{document: document, path: path} do
      File.write!(path, Snapshot.encode(Snapshot.to_sparse(document)))
      opts = [snapshot_source: {:file, path}, allow: [:test_provider_alpha]]

      assert view(load!(true, opts)) == view(load!(false, opts))
      assert deferred(load!(true, opts)) == []
    end

    test "that is missing fails the same way", %{path: path} do
      opts = [snapshot_source: {:file, path}]

      assert load(true, opts) == load(false, opts)
      assert {:error, :enoent} = load(true, opts)
    end
  end

  test "slice_loading: false reads every provider" do
    assert deferred(load!(false, allow: [:openai])) == []
    assert deferred(load!(true, allow: [:openai])) != []
  end

  defp fixture do
    providers = %{
      "test_provider_alpha" => %{
        "id" => "test_provider_alpha",
        "name" => "Alpha",
        "models" => %{
          "alpha-1" => %{"id" => "alpha-1", "provider" => "test_provider_alpha", "name" => "One"},
          "alpha-2" => %{
            "id" => "alpha-2",
            "provider" => "test_provider_alpha",
            "aliases" => ["a2"]
          }
        }
      },
      "test_provider_beta" => %{
        "id" => "test_provider_beta",
        "name" => "Beta",
        "models" => %{"beta-1" => %{"id" => "beta-1", "provider" => "test_provider_beta"}}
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
