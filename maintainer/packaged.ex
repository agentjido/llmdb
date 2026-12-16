defmodule LLMDB.Packaged do
  @moduledoc false

  alias LLMDB.Snapshot

  @doc "Return the source checkout's packaged snapshot path."
  @spec snapshot_path() :: Path.t()
  def snapshot_path, do: Snapshot.packaged_path()

  @doc "Read the packaged snapshot with integrity warnings and return nil on a read error."
  @spec snapshot() :: map() | nil
  def snapshot do
    case Snapshot.read(snapshot_path(), integrity_policy: :warn) do
      {:ok, snapshot} -> snapshot
      {:error, _reason} -> nil
    end
  end
end
