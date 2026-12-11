defmodule LLMDB.Packaged do
  @moduledoc false

  alias LLMDB.Snapshot

  def snapshot_path, do: Snapshot.packaged_path()

  def snapshot do
    case Snapshot.read(snapshot_path(), integrity_policy: :warn) do
      {:ok, snapshot} -> snapshot
      {:error, _reason} -> nil
    end
  end
end
