defmodule LLMDB.Test.Index do
  @moduledoc false
  alias LLMDB.Build.Catalog
  alias LLMDB.{CDB, Model, PackagedLookup, Provider}

  def clear!, do: PackagedLookup.clear()

  def put!(snapshot, _opts), do: snapshot |> build!() |> install!()

  @doc "Make a built index the catalog that LLMDB reads until the test exits."
  def install!(db) do
    ExUnit.Callbacks.on_exit(__MODULE__, &clear!/0)
    :persistent_term.put({PackagedLookup, :catalog}, db)
  end

  @doc "Write a catalog snapshot to an in-memory packaged index."
  def build!(snapshot) do
    revision = String.duplicate("a", 64)

    providers =
      Enum.map(
        snapshot[:providers] || Map.values(snapshot.providers_by_id),
        &struct(Provider, Map.delete(&1, :__struct__))
      )

    models =
      Enum.map(snapshot.models_by_key, fn {{provider, id}, attrs} ->
        aliases =
          for {{^provider, name}, ^id} <- Map.get(snapshot, :aliases_by_key, %{}),
              do: name

        struct(
          Model,
          Map.merge(Map.delete(attrs, :__struct__), %{
            id: id,
            provider: provider,
            aliases: Map.get(attrs, :aliases) || aliases
          })
        )
      end)

    directory =
      Path.join(
        System.tmp_dir!(),
        "llmdb-test-#{System.pid()}-#{System.unique_integer([:positive])}"
      )

    path = Path.join(directory, "test.cdb")
    File.mkdir!(directory)

    try do
      Catalog.write!(providers, models, revision, nil, [], path)

      {:ok, db} = CDB.with_open(path, &CDB.prepare/1)
      provider_ids = Enum.map(providers, & &1.id)

      Map.merge(db, %{
        generation: make_ref(),
        providers: provider_ids,
        provider_ids: MapSet.new(provider_ids),
        generated_at: nil
      })
    after
      File.rm_rf!(directory)
    end
  end
end
