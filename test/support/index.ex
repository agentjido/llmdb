defmodule LLMDB.Test.Index do
  @moduledoc false
  alias LLMDB.{CDB, Model, PackagedLookup, Provider}

  def clear!, do: PackagedLookup.clear()

  def put!(snapshot, _opts) do
    ExUnit.Callbacks.on_exit(__MODULE__, &clear!/0)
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
      apply(LLMDB.Build.Catalog, :write!, [
        providers,
        {models, models},
        models,
        revision,
        nil,
        [],
        path
      ])

      {:ok, db} = CDB.with_open(path, &CDB.prepare/1)
      provider_ids = Enum.map(providers, & &1.id)

      db =
        Map.merge(db, %{
          providers: provider_ids,
          provider_ids: MapSet.new(provider_ids),
          generated_at: nil
        })

      :persistent_term.put({PackagedLookup, :catalog}, db)
    after
      File.rm_rf!(directory)
    end
  end
end
