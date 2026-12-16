defmodule LLMDB.Test.ContractFixture do
  @moduledoc false
  alias LLMDB.{Model, Provider}
  alias LLMDB.Test.Index

  @id "vendor/model:stable"
  @offer {:openai, @id}

  def install do
    Index.clear!()
    provider = Provider.new!(%{id: :openai, name: "Test provider"})

    model =
      Model.new!(%{provider: :openai, id: @id, aliases: ["short"], capabilities: %{chat: true}})

    other =
      Model.new!(%{
        provider: :openai,
        id: "embed",
        capabilities: %{chat: false, embeddings: true}
      })

    Index.put!(
      %{providers: [provider], models_by_key: %{@offer => model, {:openai, "embed"} => other}},
      []
    )

    :ok
  end
end
