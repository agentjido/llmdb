defmodule LLMDB.Evals.ModelSelectorTest do
  use ExUnit.Case, async: false
  alias LLMDB.Test.Index

  if File.regular?(Path.join(__DIR__, "reference.ex")),
    do: Code.require_file("reference.ex", __DIR__)

  @moduletag :tmp_dir

  @canonical "vendor/model:stable"
  @region "eu.anthropic.model"
  @base %{snapshot_id: String.duplicate("a", 64), generated_at: nil}
  @installed %{snapshot_id: String.duplicate("b", 64), generated_at: nil}
  @chat %{capabilities: %{chat: true}}
  @embed %{capabilities: %{chat: false, embeddings: true}}

  setup do
    previous = Application.fetch_env(:llm_db, :installed_models)
    registry = Application.fetch_env(:llm_db, :provider_registry)

    Application.put_env(
      :llm_db,
      :provider_registry,
      {@base.snapshot_id, %{openai: :current, amazon_bedrock: :current}}
    )

    on_exit(fn ->
      restore(:installed_models, previous)
      restore(:provider_registry, registry)
      LLMDB.Store.clear!()
      Index.clear!()
    end)

    Application.delete_env(:llm_db, :installed_models)
    LLMDB.Store.clear!()
    Index.clear!()
    :ok
  end

  defp restore(key, :error), do: Application.delete_env(:llm_db, key)
  defp restore(key, {:ok, value}), do: Application.put_env(:llm_db, key, value)

  defp catalog(rows) do
    Index.put!(
      %{
        providers: [%{id: :openai}, %{id: :amazon_bedrock}],
        models_by_key: Map.new(rows)
      },
      []
    )
  end

  defp primary, do: {{:openai, @canonical}, Map.put(@chat, :aliases, ["short"])}
  defp other, do: {{:amazon_bedrock, @region}, @chat}
  defp embed, do: {{:openai, "embed"}, @embed}

  defp deny_openai do
    {:ok, _} = LLMDB.load(allow: :all, deny: %{openai: [@canonical]}, custom: %{})
  end

  test "exports select/1 and resolve/2" do
    assert function_exported?(ModelSelector, :select, 1)
    assert function_exported?(ModelSelector, :resolve, 2)
  end

  test "selects a chat model without a preference" do
    catalog([primary(), embed()])
    assert {:ok, :openai, @canonical, _} = ModelSelector.select([])
  end

  test "respects provider order" do
    catalog([primary(), other()])
    assert {:ok, :amazon_bedrock, @region, _} = ModelSelector.select([:amazon_bedrock, :openai])
    assert {:ok, :openai, @canonical, _} = ModelSelector.select([:openai, :amazon_bedrock])
  end

  test "falls back when the preferred chat model is denied" do
    catalog([primary(), other(), embed()])
    deny_openai()
    assert {:ok, :amazon_bedrock, @region, _} = ModelSelector.select([:openai])
  end

  test "resolves an alias to its canonical ID" do
    catalog([primary()])
    assert {:ok, :openai, @canonical, _} = ModelSelector.resolve(:openai, "short")
  end

  test "prefers a canonical ID over a conflicting alias" do
    catalog([
      other(),
      {{:amazon_bedrock, "anthropic.model"}, Map.put(@embed, :aliases, [@region])}
    ])

    assert {:ok, :amazon_bedrock, @region, _} = ModelSelector.resolve(:amazon_bedrock, @region)
  end

  test "rejects a denied model by alias and by ID" do
    catalog([primary(), other()])
    deny_openai()
    assert {:error, :no_match} = ModelSelector.resolve(:openai, "short")
    assert {:error, :no_match} = ModelSelector.resolve(:openai, @canonical)
  end

  test "returns no match when only embeddings are available" do
    catalog([embed()])
    assert {:error, :no_match} = ModelSelector.select([:openai])
  end

  test "rejects unknown and non-chat models" do
    catalog([primary(), embed()])
    assert {:error, :no_match} = ModelSelector.resolve(:openai, "missing")
    assert {:error, :no_match} = ModelSelector.resolve(:openai, "embed")
  end

  test "returns the source revision of each installed and bundled row", %{tmp_dir: tmp} do
    app = Path.join(tmp, "offer_test-1.0")
    path = Path.join(app, "ebin") |> String.to_charlist()
    File.mkdir_p!(path)
    true = :code.add_patha(path)
    on_exit(fn -> :code.del_path(path) end)
    offers = Path.join(app, "priv/llm_db/models")
    File.mkdir_p!(offers)

    File.write!(
      Path.join(offers, "offer.json"),
      Jason.encode!(%{
        "$schema" => "https://llmcatalog.dev/schemas/model/v1.json",
        "schema_version" => 1,
        "snapshot_id" => @installed.snapshot_id,
        "model" => %{
          "provider" => "openai",
          "id" => "separate",
          "aliases" => ["new-offer"],
          "capabilities" => %{"chat" => true}
        }
      })
    )

    catalog([other(), embed()])
    Application.put_env(:llm_db, :installed_models, :offer_test)

    assert {:ok, _, @installed} =
             LLMDB.model(:openai, "separate", match: :exact, with_revision: true)

    assert {:ok, :openai, "separate", @installed} = ModelSelector.resolve(:openai, "new-offer")
    assert {:ok, :openai, "separate", @installed} = ModelSelector.select([:openai])

    assert {:ok, :amazon_bedrock, @region, @base} =
             ModelSelector.resolve(:amazon_bedrock, @region)

    assert {:ok, :amazon_bedrock, @region, @base} = ModelSelector.select([:amazon_bedrock])
  end
end
