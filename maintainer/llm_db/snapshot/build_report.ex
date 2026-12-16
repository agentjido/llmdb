defmodule LLMDB.Snapshot.BuildReport do
  @moduledoc false

  alias LLMDB.Snapshot

  @doc "Check the candidate, baseline and cache revisions, then record additions and removals."
  @spec verify(LLMDB.Snapshot.Builder.artifact(), map(), Path.t() | nil, Path.t() | nil) ::
          :ok | {:error, term()}
  def verify(_artifact, _inputs, nil, _baseline_path), do: :ok

  def verify(artifact, inputs, report_path, baseline_path) do
    caches = cache_revisions(DateTime.utc_now())

    with {:ok, baseline} <- Snapshot.read(baseline_path, integrity_policy: :strict),
         {:ok, candidate} <- Snapshot.prepare(artifact.snapshot, integrity_policy: :strict),
         :ok <- Snapshot.verify_offer_identity(candidate) do
      changes = changes(baseline, candidate)
      failures = Enum.filter(caches, &(&1.status != "verified_cache"))

      report =
        Map.merge(inputs, %{
          report_version: 1,
          baseline_snapshot_id: baseline["snapshot_id"],
          snapshot_id: artifact.snapshot_id,
          caches: caches,
          changes: changes,
          status: if(failures == [], do: "verified", else: "blocked")
        })

      Snapshot.write!(report_path, report)

      if failures == [], do: :ok, else: {:error, {:invalid_cache_revisions, failures}}
    else
      {:error, error} -> reject(report_path, inputs, {:snapshot_verification_failed, error})
    end
  end

  @doc "Record the blocked publication and return the original error."
  @spec reject(Path.t() | nil, map(), term()) :: {:error, term()}
  def reject(nil, inputs, :incomplete_catalog), do: {:error, {:incomplete_catalog, inputs}}
  def reject(nil, _inputs, error), do: {:error, error}

  def reject(report_path, inputs, error) do
    report =
      Map.merge(inputs, %{
        report_version: 1,
        status: "blocked",
        error: inspect(error),
        caches: cache_revisions(DateTime.utc_now())
      })

    Snapshot.write!(report_path, report)
    {:error, error}
  end

  defp changes(baseline, candidate) do
    previous = offers(baseline)
    current = offers(candidate)
    previous_ids = previous |> Map.keys() |> MapSet.new()
    current_ids = current |> Map.keys() |> MapSet.new()
    removed = previous_ids |> MapSet.difference(current_ids) |> Enum.sort()

    %{
      additions:
        current_ids |> MapSet.difference(previous_ids) |> Enum.sort() |> Enum.map(&identity/1),
      removals: Enum.map(removed, &removal(&1, previous, current)),
      removed_providers:
        Enum.sort(Map.keys(baseline["providers"]) -- Map.keys(candidate["providers"])),
      offline_distribution_changes: []
    }
  end

  defp offers(%{"providers" => providers}) do
    Map.new(
      for {provider, row} <- providers, {id, model} <- Map.get(row, "models", %{}) do
        {{provider, id}, model}
      end
    )
  end

  defp identity({provider, id}), do: %{provider: provider, id: id}

  defp removal({provider, id} = key, previous, current) do
    row = Map.fetch!(previous, key)
    replacement = get_in(row, ["lifecycle", "replacement"])

    target =
      case is_binary(replacement) && String.split(replacement, ":", parts: 2) do
        [other_provider, model_id] -> {other_provider, model_id}
        [model_id] -> {provider, model_id}
        false -> nil
      end

    reason =
      cond do
        Map.has_key?(current, target) -> %{reason: "replacement", replacement: identity(target)}
        row["retired"] == true -> %{reason: "confirmed_retirement"}
        true -> %{reason: "source_absence"}
      end

    Map.merge(%{provider: provider, id: id, aliases: row["aliases"] || []}, reason)
  end

  defp cache_revisions(now) do
    "priv/llm_db/{remote,upstream}/*.json"
    |> Path.wildcard()
    |> Enum.reject(&String.ends_with?(&1, ".manifest.json"))
    |> Enum.map(&cache_revision(&1, now))
  end

  defp cache_revision(path, now) do
    manifest_path = String.replace_suffix(path, ".json", ".manifest.json")

    with {:ok, content} <- File.read(path),
         sha256 = Base.encode16(:crypto.hash(:sha256, content), case: :lower),
         {:ok, manifest_json} <- File.read(manifest_path),
         {:ok, %{"sha256" => ^sha256, "downloaded_at" => downloaded_at}} <-
           Jason.decode(manifest_json),
         {:ok, downloaded, _offset} <- DateTime.from_iso8601(downloaded_at) do
      %{
        path: path,
        sha256: sha256,
        downloaded_at: downloaded_at,
        age_seconds: DateTime.diff(now, downloaded),
        status: "verified_cache"
      }
    else
      _error -> %{path: path, status: "unverified_cache"}
    end
  end
end
