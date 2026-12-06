defmodule LLMDB.History.Bundle do
  @moduledoc """
  Snapshot-store helpers for local history bundles.

  Direct use is documentation-deprecated. Use `mix llm_db.history.rebuild` to
  create a bundle and `mix llm_db.history.sync` to install one.
  """
  alias LLMDB.{History.Reader, Snapshot}

  @generated_output [
    "events",
    "snapshots.ndjson",
    "meta.json",
    Snapshot.snapshot_index_filename(),
    Snapshot.latest_filename(),
    Snapshot.history_state_filename(),
    ".incremental-transaction"
  ]

  @spec history_dir(String.t() | nil) :: String.t()
  def history_dir(path \\ nil) do
    path
    |> Kernel.||(Application.get_env(:llm_db, :history_dir, "priv/llm_db/history"))
    |> expand_path()
  end

  @spec read_meta(String.t() | nil) :: {:ok, map()} | {:error, term()}
  def read_meta(path \\ nil) do
    with {:ok, content} <-
           with_checkpoint(history_dir(path), &File.read(Path.join(&1, "meta.json"))) do
      Jason.decode(content)
    end
  end

  @doc false
  def with_checkpoint(path, read) do
    case read.(path) do
      {:error, reason} when reason in [:enoent, :history_unavailable] ->
        with {:ok, output} <- resolve_output(path, false),
             {:ok, _data} = previous <- read.(previous_checkpoint(output)) do
          previous
        else
          # The active path can reappear while the previous checkpoint is being removed.
          _other -> read.(path)
        end

      result ->
        result
    end
  end

  @spec bundle(keyword()) ::
          {:ok, %{archive_path: String.t(), metadata_path: String.t(), metadata: map()}}
          | {:error, term()}
  defdelegate bundle(opts \\ []), to: LLMDB.Maintenance.History.BundleWriter

  @spec install_archive(String.t(), String.t() | nil) :: :ok | {:error, term()}
  def install_archive(archive_path, destination \\ nil) when is_binary(archive_path) do
    suffix = :crypto.strong_rand_bytes(12) |> Base.url_encode64(padding: false)

    with {:ok, output_dir} <- resolve_output(history_dir(destination)),
         :ok <- File.mkdir_p(Path.dirname(output_dir)),
         install_dir = "#{output_dir}.install-#{suffix}",
         :ok <- File.mkdir(install_dir) do
      try do
        with :ok <- extract(archive_path, install_dir),
             {:ok, _verified} <- Reader.read(install_dir) do
          promote(install_dir, output_dir)
        end
      after
        File.rm_rf(install_dir)
      end
    end
  end

  defp extract(archive_path, install_dir) do
    :erl_tar.extract(String.to_charlist(archive_path), [
      :compressed,
      {:cwd, String.to_charlist(install_dir)}
    ])
  end

  defp promote(install_dir, output_dir) do
    lock_dir = install_lock(output_dir)
    backup_dir = previous_checkpoint(output_dir)

    with :ok <- File.mkdir(lock_dir) do
      try do
        case File.ls(output_dir) do
          {:ok, entries} ->
            with {:ok, %{mode: mode}} <- File.stat(output_dir),
                 :ok <- File.chmod(install_dir, 0o700),
                 :ok <- preserve_local_files(entries, output_dir, install_dir),
                 :ok <- File.chmod(install_dir, Bitwise.band(mode, 0o7777)),
                 :ok <- File.rename(output_dir, backup_dir) do
              replace(install_dir, output_dir, backup_dir)
            end

          {:error, :enoent} ->
            File.rename(install_dir, output_dir)

          {:error, _reason} = error ->
            error
        end
      after
        File.rmdir(lock_dir)
      end
    end
  end

  defp preserve_local_files(entries, output_dir, install_dir) do
    Enum.reduce_while(entries -- @generated_output, :ok, fn name, :ok ->
      case File.cp_r(Path.join(output_dir, name), Path.join(install_dir, name),
             on_conflict: fn _source, _destination -> false end
           ) do
        {:ok, _copied} -> {:cont, :ok}
        {:error, reason, path} -> {:halt, {:error, {:preserve_history_file, path, reason}}}
      end
    end)
  end

  defp replace(install_dir, output_dir, backup_dir) do
    case File.rename(install_dir, output_dir) do
      :ok ->
        File.rm_rf(backup_dir)
        :ok

      {:error, reason} = error ->
        case File.rename(backup_dir, output_dir) do
          :ok -> error
          {:error, rollback} -> {:error, {:history_restore_failed, backup_dir, reason, rollback}}
        end
    end
  end

  defp install_lock(path), do: path <> ".installing"
  defp previous_checkpoint(path), do: Path.join(install_lock(path), "previous")

  defp resolve_output(path, check_target? \\ true, links \\ 40)
  defp resolve_output(_path, _check_target?, 0), do: {:error, :eloop}

  defp resolve_output(path, check_target?, links) do
    case File.read_link(path) do
      {:ok, target} ->
        with :ok <- check_link_target(path, check_target?) do
          resolve_output(Path.expand(target, Path.dirname(path)), check_target?, links - 1)
        end

      {:error, reason} when reason in [:einval, :enoent] ->
        {:ok, path}

      {:error, _reason} = error ->
        error
    end
  end

  defp check_link_target(_path, false), do: :ok

  defp check_link_target(path, true) do
    with {:ok, _stat} <- File.stat(path), do: :ok
  end

  defp expand_path(path) when is_binary(path) do
    if Path.type(path) == :absolute do
      path
    else
      Path.expand(path)
    end
  end
end
