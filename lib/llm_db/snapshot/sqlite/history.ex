defmodule LLMDB.Snapshot.SQLite.History do
  @moduledoc false

  alias LLMDB.History.{Diff, Reader}
  alias LLMDB.Snapshot

  def read(directory, snapshot) do
    snapshot_id = snapshot["snapshot_id"]

    with {:ok, %{meta: meta, snapshots: revisions, events: events}} <- Reader.read(directory),
         {:ok, state} <- read_json(directory, Snapshot.history_state_filename()),
         {:ok, latest} <- read_json(directory, Snapshot.latest_filename()),
         {:ok, %{"snapshots" => observations}} <-
           read_json(directory, Snapshot.snapshot_index_filename()),
         :ok <- validate_head(snapshot, meta, state, latest, revisions, observations),
         {:ok, event_revisions} <- event_revisions(revisions, observations) do
      history_meta = Map.delete(meta, "snapshot_index_path")

      {:ok,
       %{
         meta: history_meta,
         revisions: Enum.zip(revisions, observations),
         events: events,
         event_revisions: event_revisions,
         lineage: lineage_records(state["previous_lineage_by_key"], events),
         hash: history_hash(history_meta, revisions, observations, state, events)
       }}
    else
      {:error, reason} -> {:error, {:history, reason}}
      _ -> {:error, {:history, {:invalid_checkpoint, snapshot_id}}}
    end
  end

  def revision_key(record),
    do: {record["snapshot_id"], record["captured_at"], record["source_commit"]}

  defp validate_head(snapshot, meta, state, latest, revisions, observations)
       when is_map(state) and is_map(latest) and is_list(observations) do
    id = snapshot["snapshot_id"]
    last = List.last(revisions, %{})
    first = List.first(revisions, %{})
    counts = Snapshot.counts(snapshot)
    state_models = state["previous_models"]
    current_lineage = state["previous_lineage_by_key"]

    cond do
      state["checkpoint_schema_version"] != 1 ->
        {:error, :unsupported_checkpoint}

      Enum.any?([meta, state], &(&1["to_snapshot_id"] != id)) or last["snapshot_id"] != id or
          revision_key(latest) != revision_key(last) ->
        {:error, {:checkpoint_revision_mismatch, id}}

      meta["from_snapshot_id"] != first["snapshot_id"] or
        meta["snapshots_written"] != length(revisions) or
        state["observation_count"] != length(revisions) or
          length(observations) != length(revisions) ->
        {:error, :checkpoint_observation_count_mismatch}

      last["model_count"] != counts.model_count or last["provider_count"] != counts.provider_count ->
        {:error, :checkpoint_catalog_count_mismatch}

      not is_map(state_models) or state_models != normalized_models(snapshot) or
          last["digest"] != Diff.snapshot_digest(state_models) ->
        {:error, :checkpoint_catalog_digest_mismatch}

      not valid_lineage?(current_lineage, state_models) ->
        {:error, :invalid_checkpoint_lineage}

      true ->
        :ok
    end
  end

  defp validate_head(_snapshot, _meta, _state, _latest, _revisions, _observations),
    do: {:error, :invalid_checkpoint}

  defp normalized_models(snapshot) do
    for {provider_key, provider} <- snapshot["providers"],
        {source_id, model} <- provider["models"],
        provider_id = provider["id"] || provider_key,
        into: %{} do
      body =
        model
        |> Map.put_new("id", source_id)
        |> Map.put_new("provider", provider_id)
        |> Diff.normalize()

      {"#{provider_id}:#{source_id}", body}
    end
  end

  defp valid_lineage?(lineage, models) when is_map(lineage) do
    map_size(lineage) == map_size(models) and
      Enum.all?(lineage, fn {model_key, lineage_key} ->
        is_binary(lineage_key) and lineage_key != "" and Map.has_key?(models, model_key)
      end)
  end

  defp valid_lineage?(_lineage, _models), do: false

  defp event_revisions(revisions, observations) do
    indexed = Enum.with_index(revisions, 1)
    event_sources = Enum.filter(indexed, fn {record, _index} -> record["event_count"] > 0 end)

    revision_indexes =
      Map.new(event_sources, fn {record, index} -> {revision_key(record), index} end)

    cond do
      map_size(revision_indexes) != length(event_sources) ->
        {:error, :duplicate_history_revision}

      Enum.map(revisions, &revision_key/1) != Enum.map(observations, &revision_key/1) ->
        {:error, :history_revision_index_mismatch}

      true ->
        {:ok, revision_indexes}
    end
  end

  defp lineage_records(checkpoint_lineage, events) do
    latest_event_lineage =
      Map.new(events, fn event -> {event["model_key"], event["lineage_key"]} end)

    checkpoint_lineage
    |> Map.merge(latest_event_lineage)
    |> Enum.sort()
    |> Enum.map(fn {model_key, lineage_key} ->
      [provider, id] = String.split(model_key, ":", parts: 2)
      {provider, id, lineage_key, checkpoint_lineage[model_key]}
    end)
  end

  defp history_hash(meta, revisions, observations, state, events) do
    header = %{
      "meta" => meta,
      "revisions" => revisions,
      "observations" => observations,
      "checkpoint_lineage" => state["previous_lineage_by_key"],
      "checkpoint_lineage_digest" => state["lineage_overrides_digest"]
    }

    events
    |> Enum.reduce(hash_record(:crypto.hash_init(:sha256), header), fn event, context ->
      hash_record(context, event)
    end)
    |> :crypto.hash_final()
    |> Base.encode16(case: :lower)
  end

  defp hash_record(context, record),
    do: :crypto.hash_update(context, [Snapshot.encode(record), "\n"])

  defp read_json(directory, filename) do
    with {:ok, encoded} <- File.read(Path.join(directory, filename)), do: Jason.decode(encoded)
  end
end
