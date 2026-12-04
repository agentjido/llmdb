defmodule LLMDB.CatalogWatcher do
  @moduledoc """
  An opt-in supervised process that reloads a local snapshot produced by
  `mix llm_db.refresh` when its file changes.

  Start one watcher per node. Pass the same absolute `:directory` to the watcher
  and the refresh task. The default `:interval` is 30 seconds, in milliseconds.
  Reloads preserve the last successful load options. Use `:load_opts` to set
  explicit overrides such as `:allow` or `:custom`.
  """

  use GenServer

  require Logger

  alias LLMDB.{Catalog, Refresh}

  @doc "Starts the watcher under the application's supervisor."
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts), do: GenServer.start_link(__MODULE__, opts)

  @impl GenServer
  def init(opts) do
    directory = opts |> Keyword.fetch!(:directory) |> Path.expand()
    interval = Keyword.get(opts, :interval, 30_000)
    load_opts = Keyword.get(opts, :load_opts, [])

    if is_integer(interval) and interval > 0 do
      state = %{
        path: Refresh.snapshot_path(directory),
        interval: interval,
        opts: load_opts,
        seen: nil
      }

      {:ok, state, {:continue, :load}}
    else
      {:stop, :invalid_interval}
    end
  end

  @impl GenServer
  def handle_continue(:load, state), do: check_snapshot(state)

  @impl GenServer
  def handle_info(:check_snapshot, state), do: check_snapshot(state)

  defp check_snapshot(state) do
    state =
      case File.stat(state.path, time: :posix) do
        {:ok, %{inode: inode, mtime: mtime, size: size}} ->
          identity = {inode, mtime, size}
          if identity == state.seen, do: state, else: reload(state, identity)

        {:error, :enoent} ->
          state

        {:error, reason} ->
          Logger.warning("LLMDB catalog watcher could not stat snapshot: #{inspect(reason)}")
          state
      end

    Process.send_after(self(), :check_snapshot, state.interval)
    {:noreply, state}
  end

  defp reload(state, identity) do
    opts =
      Catalog.last_opts()
      |> Keyword.merge(state.opts)
      |> Keyword.merge(snapshot_source: {:file, state.path}, integrity_policy: :strict)

    case LLMDB.load(opts) do
      {:ok, _} ->
        %{state | seen: identity}

      {:error, reason} ->
        Logger.warning("LLMDB catalog watcher rejected snapshot: #{inspect(reason)}")
        %{state | seen: identity}
    end
  end
end
