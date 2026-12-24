defmodule ModelSelector do
  @moduledoc false
  def select(prefer) do
    case LLMDB.select(prefer: prefer, require: [chat: true]) do
      {:ok, {provider, id}} -> resolve(provider, id)
      _ -> {:error, :no_match}
    end
  end

  def resolve(provider, name) do
    with {:ok, %{id: id, capabilities: %{chat: true}}} <- LLMDB.model(provider, name),
         {:ok, _, rev} <- LLMDB.model(provider, id, match: :exact, with_revision: true) do
      {:ok, provider, id, rev}
    else
      _ -> {:error, :no_match}
    end
  end
end
