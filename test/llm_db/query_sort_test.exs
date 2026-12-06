defmodule LLMDB.QuerySortTest do
  use ExUnit.Case, async: false

  alias LLMDB.{Catalog, Model, Provider}

  setup do
    Catalog.clear!()
    on_exit(&Catalog.clear!/0)

    providers = [
      Provider.new!(%{id: :google_vertex, name: "Google Vertex"}),
      Provider.new!(%{id: :google_vertex_anthropic, name: "Vertex Anthropic"})
    ]

    model =
      Model.new!(%{
        id: "claude-model",
        provider: :google_vertex_anthropic,
        extra: %{llmfit: %{parameters_raw: 10_000_000_000}}
      })

    catalog =
      Catalog.build(providers, [model], [model],
        filters: %{allow: :all, deny: %{}},
        prefer: [:google_vertex],
        loaded_at: "2026-08-11T00:00:00Z",
        digest: "query-sort-test"
      )

    Catalog.put!(catalog, source: :test)
    :ok
  end

  test "sorted candidates preserve the requested provider route" do
    assert LLMDB.candidates(scope: :google_vertex, sort_by: :total_parameters) == [
             {:google_vertex, "claude-model"}
           ]

    assert LLMDB.candidates(sort_by: :total_parameters) == [
             {:google_vertex, "claude-model"},
             {:google_vertex_anthropic, "claude-model"}
           ]
  end

  test "sorted selection preserves the requested provider route" do
    assert LLMDB.select(scope: :google_vertex, sort_by: :total_parameters) ==
             {:ok, {:google_vertex, "claude-model"}}
  end

  test "reads all provider candidates from the original revision during replacement" do
    providers =
      Enum.map([:openai, :anthropic], &Provider.new!(%{id: &1, name: Atom.to_string(&1)}))

    build = fn model_id ->
      models = Enum.map(providers, &Model.new!(%{id: model_id, provider: &1.id}))

      Catalog.build(providers, models, models,
        filters: %{allow: :all, deny: %{}},
        prefer: [:openai, :anthropic],
        loaded_at: "2026-08-11T00:00:00Z",
        digest: model_id
      )
    end

    old_catalog = build.("old")
    new_catalog = build.("new")
    Catalog.put!(old_catalog, source: :test)

    :meck.new(Catalog, [:passthrough, :no_link])
    on_exit(fn -> :meck.unload(Catalog) end)

    replace = fn models, provider ->
      if provider == :openai, do: Catalog.put!(new_catalog, source: :test)
      models
    end

    :meck.expect(Catalog, :models, fn provider ->
      :meck.passthrough([provider]) |> replace.(provider)
    end)

    :meck.expect(Catalog, :models, fn catalog, provider ->
      :meck.passthrough([catalog, provider]) |> replace.(provider)
    end)

    assert LLMDB.candidates() == [openai: "old", anthropic: "old"]
    assert LLMDB.candidates() == [openai: "new", anthropic: "new"]

    Catalog.put!(old_catalog, source: :test)
    assert Enum.map(LLMDB.models(), & &1.id) == ["old", "old"]
  end
end
