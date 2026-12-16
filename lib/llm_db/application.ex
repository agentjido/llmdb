defmodule LLMDB.Application do
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    LLMDB.PackagedLookup.start_cache()
    Finch.start_link(name: LLMDB.Finch)
  end
end
