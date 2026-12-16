defmodule LLMDB.CatalogViewsTest do
  use ExUnit.Case, async: false

  alias LLMDB.{Catalog, Loader, Model, Provider, Snapshot, Store}
  alias LLMDB.ReqLLMCompat.Loader, as: CompatLoader

  @document %{
    "schema_version" => 1,
    "version" => 2,
    "generated_at" => "2026-08-17T00:00:00Z",
    "providers" => %{}
  }
  @custom %{
    local: [
      name: "Local",
      models: %{
        "chat" => %{aliases: ["default"], modalities: %{input: ["text"], output: ["text"]}},
        "hidden" => %{name: "Internal"}
      }
    ]
  }

  setup do
    previous = Catalog.get()
    previous_view = Store.get()
    Catalog.clear!()
    Store.clear!()

    on_exit(fn ->
      Catalog.clear!()
      Store.clear!()
      if previous, do: Catalog.put!(previous.snapshot, previous.opts)
      if previous_view, do: Store.put!(previous_view.snapshot, previous_view.opts)
    end)
  end

  test "a filtered overlay retains the base models and exposes the same aliases in each index" do
    assert {:ok, view} =
             Loader.load_document(@document,
               custom: @custom,
               allow: %{local: ["chat"]},
               prefer: [:local]
             )

    assert length(view.base_models) == 2
    assert [%{id: "chat", modalities: %{input: [:text], output: [:text]}}] = view.models.local
    assert :ok = Catalog.load(fn -> Catalog.put!(view, prefer: [:local]) end)
    assert Catalog.epoch() > 0
    assert Catalog.last_opts() == [prefer: [:local]]
    assert Catalog.prefer(Catalog.read_snapshot!()) == [:local]
    assert Catalog.provider_exists?(:local)
    refute Catalog.provider_exists?(:missing)
    assert {:ok, %Provider{id: :local} = provider} = Catalog.provider_struct(:local)
    assert Catalog.provider_structs() == [provider]
    assert {:error, :not_found} = Catalog.provider_struct(:missing)
    assert {:ok, %Model{id: "chat"} = model} = Catalog.model_struct(:local, "default")
    assert [^model] = Catalog.model_structs(:local)
    assert {:ok, {:local, "chat", _}} = Catalog.resolve_model(:local, "default")
    assert {:ok, {:local, "chat", _}} = Catalog.resolve_bare("default")
    assert {:ok, %{id: "chat"}} = Catalog.request_model(view, :local, "chat")

    assert {:error, {:not_found, :local, "hidden"}} =
             Catalog.request_model(view, :local, "hidden")

    assert {:error, :not_found} = Catalog.model_struct(:local, "hidden")
    assert {"chat", nil} = Catalog.strip_prefix(:local, "chat")
  end

  test "older catalog layouts resolve the same bare model and alias without a precomputed index" do
    model = %{id: "chat", provider: :local, aliases: ["default"]}
    entry = {:local, "chat", model}

    for layout <- [
          %{models: %{local: [model]}},
          %{models_by_provider: %{local: [model]}},
          %{models_by_key: %{{:local, "chat"} => model}},
          %{__llm_db_resolutions_by_model_id__: %{"default" => [entry]}}
        ] do
      assert {:ok, ^entry} = Catalog.resolve_bare(layout, "default")
    end

    assert {:error, :not_found} = Catalog.resolve_bare(%{}, "default")
    assert {:error, :not_found} = Catalog.resolve_bare(nil, "default")
    assert {:error, :not_found} = Catalog.resolve_model(nil, :local, "chat")
    assert [] = Catalog.models(%{models: []}, :local)
    assert [] = Catalog.providers(nil)
    assert [] = Catalog.prefer(nil)
    refute Catalog.provider_exists?(nil, :local)
  end

  test "reported errors distinguish bad sources, invalid modalities and filters that remove all offers" do
    assert {:error, :invalid_snapshot_source} = Loader.load(snapshot_source: :other)

    assert {:error, :invalid_latest_snapshot} =
             Loader.load(snapshot_source: {:github_releases, [snapshot_index: []]})

    assert {:error, message} =
             Loader.load_document(@document, custom: @custom, allow: %{local: ["unmatched"]})

    assert message =~ "filters eliminated all models"
    assert message =~ "local"
    invalid = %{local: [models: %{"chat" => %{modalities: %{"input" => ["not-a-modality"]}}}]}

    assert_raise ArgumentError, ~r/Invalid custom model/, fn ->
      Loader.load_document(@document, custom: invalid)
    end
  end

  @tag :tmp_dir
  test "a cached GitHub release and a local snapshot produce the same source identity", %{
    tmp_dir: dir
  } do
    id = Snapshot.snapshot_id(@document)
    path = Path.join([dir, "snapshots", id <> ".json"])
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, Snapshot.encode(Map.put(@document, "snapshot_id", id)))
    opts = %{"ref" => id, cache_dir: dir, snapshot_index: []}
    assert {:ok, local} = Loader.load(snapshot_source: path)
    assert {:ok, remote} = Loader.load(snapshot_source: {:github_releases, opts})
    assert local.meta.source_snapshot_id == id
    assert remote.meta.digest == local.meta.digest
  end

  test "an explicit empty compatibility catalog replaces the current view and remembers its settings" do
    assert Store.epoch() == 0
    assert Store.last_opts() == []
    assert {:ok, empty} = LLMDB.load_empty(prefer: [:local])
    assert Store.epoch() > 0
    assert Store.last_opts() == [prefer: [:local]]
    assert empty.providers == []
    assert [] = LLMDB.models()

    assert {:error, {:unsupported_legacy_options, [:snapshot_source]}} =
             LLMDB.load(snapshot_source: :other)

    assert Store.snapshot() == empty
  end

  test "the compatibility loader supports provider lists, globs, regexes and overlapping overrides" do
    custom =
      put_in(@custom, [:local, :models, "chat", :modalities], %{input: [:text], output: [:text]})

    assert {:ok, view} =
             CompatLoader.load(custom: custom, allow: [:local], deny: %{local: [~r/^hid/]})

    assert [%{id: "chat"}] = view.models.local
    assert {:error, :legacy_filters_removed_all_models} = CompatLoader.load(allow: :none)
    assert {:ok, filtered} = CompatLoader.load(custom: custom, allow: %{local: ["ch*"]})
    assert filtered.models == view.models
    [model | _] = LLMDB.models(:openai)

    patch = %{
      "openai" => [name: "Override", models: %{model.id => %{name: "Custom", aliases: ["added"]}}]
    }

    assert {:ok, merged} = CompatLoader.load(custom: patch, allow: [:openai])
    assert merged.providers_by_id.openai.name == "Override"
    updated = Map.fetch!(merged.models_by_key, {:openai, model.id})
    assert updated.name == "Custom"
    assert "added" in updated.aliases
    assert Enum.all?(model.aliases || [], &(&1 in updated.aliases))
  end

  @tag :tmp_dir
  test "lazy loading can recover from a missing snapshot and reuses a successful load", %{
    tmp_dir: dir
  } do
    assert Catalog.epoch() == 0
    assert Catalog.last_opts() == []
    path = Path.join(dir, "catalog.json")
    set_config(:snapshot_source, {:file, path})
    set_config(:skip_packaged_load, true)
    refute Catalog.read_snapshot!()
    assert {:error, :not_found} = Catalog.provider(nil, :openai)
    assert [] = Catalog.models(nil, :openai)
    Application.put_env(:llm_db, :skip_packaged_load, false)
    assert {:error, :enoent} = Catalog.ensure_loaded()
    assert_raise LLMDB.LoadError, fn -> Catalog.read_snapshot!() end

    source = %{
      version: 2,
      generated_at: "2026-12-01T00:00:00Z",
      providers: %{
        openai: %{id: :openai, name: "Test", models: %{"chat" => %{id: "chat"}}}
      }
    }

    Snapshot.write!(path, Snapshot.from_engine_snapshot(source))
    assert :ok = Catalog.ensure_loaded()
    epoch = Catalog.epoch()
    File.rm!(path)
    assert {:ok, %Model{id: "chat"}} = Catalog.model_struct(:openai, "chat")
    assert Catalog.epoch() == epoch
    assert epoch > 0
  end

  test "raw rows in a legacy view convert to typed records without a reload" do
    opts = [filters: %{allow: :all, deny: %{}}, loaded_at: "2026-12-01T00:00:00Z", digest: "test"]
    assert Catalog.provider_structs(Catalog.empty(opts)) == []
    raw = %{provider: :openai, id: "one", aliases: ["short"]}
    view = Catalog.build([%{id: :openai, name: "OpenAI"}], [raw], [raw], opts)
    Catalog.put!(view, opts)
    assert {:ok, %Provider{id: :openai} = provider} = Catalog.provider_struct(:openai)
    assert [^provider] = Catalog.provider_structs()
    assert {:ok, %Model{id: "one"} = row} = Catalog.model_struct(:openai, "short")
    assert [^row] = Catalog.model_structs(:openai)
    assert Catalog.provider_alias_of(:google_vertex_anthropic, nil) == :google_vertex
  end

  defp set_config(key, value) do
    previous = Application.fetch_env(:llm_db, key)
    Application.put_env(:llm_db, key, value)

    on_exit(fn ->
      case previous do
        {:ok, original} -> Application.put_env(:llm_db, key, original)
        :error -> Application.delete_env(:llm_db, key)
      end
    end)
  end
end
