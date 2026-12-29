defmodule LLMDB.Test.CatalogCache do
  @moduledoc false
  # Read-only catalogs that many tests inspect. Each is built once per test run
  # and kept in :persistent_term, so concurrent tests read it without copying.

  alias LLMDB.{Archive, Loader, Packaged}
  alias LLMDB.Snapshot.Builder
  alias LLMDB.Sources.Local
  alias LLMDB.Test.Index

  @doc "The checked-in sources in `priv/llm_db/local`, as `Local.load/1` returns them."
  def load_local do
    cached(:local, fn -> Local.load(%{dir: "priv/llm_db/local"}) end)
  end

  @doc "The packaged snapshot file decoded as plain JSON, without migration or validation."
  def packaged_json do
    cached(:packaged_json, fn -> Packaged.snapshot_path() |> File.read!() |> Jason.decode!() end)
  end

  @doc "The packaged snapshot file as `LLMDB.Archive.decode/1` returns it."
  def packaged_archive do
    cached(:packaged_archive, fn ->
      {:ok, archive} = Archive.decode(File.read!(Packaged.snapshot_path()))
      archive
    end)
  end

  @doc "The decoded packaged snapshot, as `LLMDB.Packaged.snapshot/0` returns it."
  def packaged_snapshot, do: cached(:packaged_snapshot, &Packaged.snapshot/0)

  @doc "The packaged snapshot loaded with `opts`, as `LLMDB.Loader.load(opts)` returns it."
  def packaged_catalog(opts \\ []) do
    if opts == [] do
      cached(:packaged_catalog, fn -> load!(packaged_snapshot(), []) end)
    else
      load!(packaged_snapshot(), opts)
    end
  end

  @doc "The default packaged catalog as an index for `LLMDB.Test.Index.install!/1`."
  def packaged_index, do: cached(:packaged_index, fn -> Index.build!(packaged_catalog()) end)

  @doc """
  A snapshot built from the test-configured sources, written to disk and read
  back. Returns the build artifact with the decoded document under `:document`.
  """
  def built_snapshot do
    cached(:built_snapshot, fn ->
      dir =
        Path.join(System.tmp_dir!(), "llm_db_test_build_#{System.unique_integer([:positive])}")

      {:ok, artifact} = Builder.build(output_dir: dir)
      %{snapshot_path: path} = Builder.write!(artifact)
      policy = Application.get_env(:llm_db, :integrity_policy, :strict)
      {:ok, document} = LLMDB.Snapshot.read(path, integrity_policy: policy)
      File.rm_rf!(dir)
      Map.put(artifact, :document, document)
    end)
  end

  @doc "The built snapshot loaded with `opts`, as `Loader.load(snapshot_source: {:file, path})` returns it."
  def built_catalog(opts \\ []) do
    if opts == [] do
      cached(:built_catalog, fn -> load!(built_snapshot().document, []) end)
    else
      load!(built_snapshot().document, opts)
    end
  end

  defp load!(document, opts) do
    {:ok, catalog} = Loader.load_document(document, opts)
    catalog
  end

  defp cached(name, compute) do
    key = {__MODULE__, name}

    case :persistent_term.get(key, :missing) do
      :missing -> :global.trans({key, self()}, fn -> compute_once(key, compute) end)
      value -> value
    end
  end

  # Another test may have computed the value while this one waited for the lock.
  defp compute_once(key, compute) do
    case :persistent_term.get(key, :missing) do
      :missing ->
        value = compute.()
        :persistent_term.put(key, value)
        value

      value ->
        value
    end
  end
end
