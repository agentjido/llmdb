defmodule LLMDB.History.Reader do
  @moduledoc false

  @type signature :: {binary(), tuple() | nil, [{String.t(), tuple()}]}

  @doc "Read the metadata and file stamps needed to detect a concurrent history update."
  @spec signature(String.t()) :: {:ok, signature()} | {:error, term()}
  def signature(dir) do
    paths = dir |> Path.join("events/*.ndjson") |> Path.wildcard() |> Enum.sort()

    with false <- File.exists?(Path.join(dir, ".incremental-transaction")),
         {:ok, meta_json} <- File.read(Path.join(dir, "meta.json")),
         {:ok, snapshots} <- optional_signature(Path.join(dir, "snapshots.ndjson")),
         {:ok, events} <- event_signatures(paths) do
      {:ok, {meta_json, snapshots, events}}
    else
      true -> {:error, :history_update_in_progress}
      {:error, :enoent} -> {:error, :history_unavailable}
      {:error, _reason} = error -> error
    end
  end

  @doc "Read and validate a consistent set of local history files."
  @spec read(String.t()) :: {:ok, map()} | {:error, term()}
  def read(dir) do
    with {:ok, signature} <- signature(dir), do: read(dir, signature)
  end

  @doc "Read history only if it still matches the expected file signature."
  @spec read(String.t(), signature()) :: {:ok, map()} | {:error, term()}
  def read(dir, {meta_json, snapshots_stat, event_stats} = expected) do
    paths = Enum.map(event_stats, &elem(&1, 0))

    with {:ok, meta} <- Jason.decode(meta_json),
         :ok <- verify_version(meta),
         {:ok, events} <- read_rows(paths, &normalize_event/1),
         :ok <- verify_event_counts(meta, paths, events),
         {:ok, snapshots} <- read_snapshots(dir, snapshots_stat),
         :ok <- verify_snapshots(meta, snapshots, events),
         {:ok, ^expected} <- signature(dir) do
      events = Enum.sort_by(events, &{&1["captured_at"], &1["event_id"]})
      {:ok, %{meta: meta, events: events, snapshots: snapshots || []}}
    else
      {:ok, _changed_signature} -> {:error, :history_changed_during_read}
      {:error, _reason} = error -> error
    end
  end

  @doc "Identify an observation by snapshot ID, source commit and capture time."
  @spec observation_key(term()) :: {String.t() | nil, String.t() | nil, String.t() | nil} | nil
  def observation_key(row) when is_map(row),
    do: {row["snapshot_id"], row["source_commit"], row["captured_at"]}

  def observation_key(_), do: nil

  defp read_snapshots(_dir, nil), do: {:ok, nil}

  defp read_snapshots(dir, _signature) do
    read_rows([Path.join(dir, "snapshots.ndjson")], &validate_snapshot/1)
  end

  defp read_rows(paths, validate) do
    Enum.reduce_while(paths, {:ok, []}, fn path, {:ok, rows} ->
      case read_rows(path, validate, rows) do
        {:ok, _rows} = result -> {:cont, result}
        {:error, _reason} = error -> {:halt, error}
      end
    end)
    |> case do
      {:ok, rows} -> {:ok, Enum.reverse(rows)}
      error -> error
    end
  end

  defp read_rows(path, validate, rows) do
    path
    |> File.stream!()
    |> Stream.with_index(1)
    |> Enum.reduce_while({:ok, rows}, fn {line, number}, {:ok, acc} ->
      with {:ok, row} <- Jason.decode(line),
           {:ok, row} <- validate.(row) do
        {:cont, {:ok, [row | acc]}}
      else
        {:error, reason} ->
          {:halt, {:error, {:invalid_history_record, path, number, reason}}}
      end
    end)
  rescue
    error in [File.Error, IO.StreamError] -> {:error, error}
  end

  defp normalize_event(event) do
    with :ok <- verify_version(event),
         true <- identifier?(event["event_id"]) and identifier?(event["type"]),
         true <- valid_timestamp?(event["captured_at"]),
         {:ok, model_key} <- event_model_key(event),
         lineage_key <- event["lineage_key"] || model_key,
         true <- model_key?(lineage_key),
         changes <- Map.get(event, "changes", []),
         true <- is_list(changes) and Enum.all?(changes, &is_map/1) do
      {:ok, Map.merge(event, %{"model_key" => model_key, "lineage_key" => lineage_key})}
    else
      _invalid -> {:error, :invalid_event}
    end
  end

  defp event_model_key(event) do
    provider = event["provider"]
    model_id = event["model_id"]
    key = event["model_key"] || join_model_key(provider, model_id)

    case split_model_key(key) do
      {key_provider, key_id} when provider in [nil, key_provider] and model_id in [nil, key_id] ->
        {:ok, key}

      _other ->
        {:error, :invalid_model_key}
    end
  end

  defp join_model_key(provider, id) when is_binary(provider) and is_binary(id),
    do: provider <> ":" <> id

  defp join_model_key(_provider, _id), do: nil

  defp model_key?(key), do: not is_nil(split_model_key(key))

  defp split_model_key(key) when is_binary(key) do
    case String.split(key, ":", parts: 2) do
      [provider, id] when provider != "" and id != "" -> {provider, id}
      _other -> nil
    end
  end

  defp split_model_key(_key), do: nil

  defp validate_snapshot(snapshot) do
    with :ok <- verify_version(snapshot),
         true <- identifier?(snapshot["snapshot_id"]),
         true <- valid_timestamp?(snapshot["captured_at"]),
         count when is_integer(count) and count >= 0 <- snapshot["event_count"] do
      {:ok, snapshot}
    else
      _invalid -> {:error, :invalid_snapshot_observation}
    end
  end

  defp verify_version(map) when is_map(map) do
    case Map.get(map, "schema_version", 1) do
      1 -> :ok
      _other -> {:error, :unsupported_history_schema}
    end
  end

  defp verify_version(_), do: {:error, :invalid_history_shape}

  defp identifier?(value), do: is_binary(value) and value != ""

  defp valid_timestamp?(value) when is_binary(value),
    do: match?({:ok, _utc, _offset}, DateTime.from_iso8601(value))

  defp valid_timestamp?(_value), do: false

  defp verify_event_counts(meta, paths, events) do
    count = length(events)

    with :ok <- verify_meta(meta, "event_count", count),
         :ok <- verify_meta(meta, "events_written", count),
         :ok <- verify_meta(meta, "year_files", Enum.map(paths, &Path.basename/1)),
         true <- MapSet.size(MapSet.new(events, & &1["event_id"])) == count do
      :ok
    else
      false -> {:error, :duplicate_history_event_id}
      {:error, _reason} = error -> error
    end
  end

  defp verify_snapshots(%{"snapshot_index_path" => path}, nil, _events) when is_binary(path),
    do: {:error, :history_snapshots_missing}

  defp verify_snapshots(_meta, nil, _events), do: :ok

  defp verify_snapshots(meta, snapshots, events) do
    with :ok <- verify_meta(meta, "snapshots_written", length(snapshots)),
         :ok <-
           verify_meta(
             meta,
             "unique_snapshots_written",
             MapSet.size(MapSet.new(snapshots, & &1["snapshot_id"]))
           ),
         :ok <-
           verify_meta(meta, "from_snapshot_id", (List.first(snapshots) || %{})["snapshot_id"]),
         :ok <- verify_meta(meta, "to_snapshot_id", (List.last(snapshots) || %{})["snapshot_id"]),
         :ok <- verify_observation_events(snapshots, events) do
      :ok
    end
  end

  defp verify_observation_events(snapshots, events) do
    expected =
      Enum.reduce(snapshots, %{}, fn snapshot, counts ->
        case snapshot["event_count"] do
          0 -> counts
          count -> Map.update(counts, observation_key(snapshot), count, &(&1 + count))
        end
      end)

    if expected == Enum.frequencies_by(events, &observation_key/1),
      do: :ok,
      else: {:error, :history_snapshot_event_count_mismatch}
  end

  defp verify_meta(meta, field, actual) do
    case Map.fetch(meta, field) do
      :error -> :ok
      {:ok, ^actual} -> :ok
      {:ok, expected} -> {:error, {:history_metadata_mismatch, field, expected, actual}}
    end
  end

  defp file_signature(path) do
    case File.stat(path, time: :posix) do
      {:ok, %{type: :regular} = stat} ->
        {:ok, {stat.major_device, stat.inode, stat.size, stat.ctime, stat.mtime}}

      {:ok, _stat} ->
        {:error, {:invalid_history_file, path}}

      {:error, _reason} = error ->
        error
    end
  end

  defp optional_signature(path) do
    case file_signature(path) do
      {:error, :enoent} -> {:ok, nil}
      result -> result
    end
  end

  defp event_signatures(paths) do
    Enum.reduce_while(paths, {:ok, []}, fn path, {:ok, stats} ->
      case file_signature(path) do
        {:ok, stat} -> {:cont, {:ok, [{path, stat} | stats]}}
        {:error, _reason} = error -> {:halt, error}
      end
    end)
    |> case do
      {:ok, stats} -> {:ok, Enum.reverse(stats)}
      error -> error
    end
  end
end
