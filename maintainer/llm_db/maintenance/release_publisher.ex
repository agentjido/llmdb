defmodule LLMDB.Maintenance.ReleasePublisher do
  @moduledoc false

  alias LLMDB.{Snapshot, Snapshot.ReleaseStore}

  @release_page_size 100
  @generation_publish_attempts 2
  @retained_generations 2

  @doc "Publish the snapshot index and latest entry as one release generation."
  @spec publish_snapshot_index([String.t()], keyword() | map()) ::
          {:ok, String.t()} | {:error, term()}
  def publish_snapshot_index(asset_paths, overrides) when is_list(asset_paths) do
    cfg = ReleaseStore.config(overrides)

    with :ok <- ensure_gh_available(),
         {:ok, asset_paths} <- validate_asset_paths(asset_paths),
         {:ok, sources} <-
           named_asset_sources(asset_paths, %{
             "index" => Snapshot.snapshot_index_filename(),
             "latest" => Snapshot.latest_filename()
           }) do
      publish_versioned_release(
        cfg.index_tag,
        cfg.repo,
        "Snapshot catalog index",
        generation_id(),
        ReleaseStore.catalog_asset_specs(),
        sources
      )
    end
  end

  @doc "Ensure the tagged release contains the snapshot and its matching metadata."
  @spec ensure_snapshot_release(String.t(), String.t(), String.t(), keyword() | map()) ::
          {:ok, String.t()} | {:error, term()}
  def ensure_snapshot_release(snapshot_path, meta_path, snapshot_id, overrides) do
    with :ok <- ensure_gh_available(),
         {:ok, asset_paths} <- validate_asset_paths([snapshot_path, meta_path]) do
      case ReleaseStore.find_snapshot_entry(snapshot_id, overrides) do
        {:ok, entry} ->
          {:ok, entry["tag"]}

        {:error, :not_found} ->
          create_release(
            ReleaseStore.snapshot_tag(snapshot_id),
            ReleaseStore.config(overrides).repo,
            "Snapshot #{snapshot_id}",
            asset_paths
          )

        {:error, reason} ->
          {:error, reason}
      end
    end
  end

  @doc "Publish the archive and metadata for the specified history revision."
  @spec publish_history_release([String.t()], String.t(), keyword() | map()) ::
          {:ok, String.t()} | {:error, term()}
  def publish_history_release(asset_paths, snapshot_id, overrides)
      when is_list(asset_paths) and is_binary(snapshot_id) do
    cfg = ReleaseStore.config(overrides)

    with :ok <- ensure_gh_available(),
         {:ok, asset_paths} <- validate_asset_paths(asset_paths),
         {:ok, sources} <-
           named_asset_sources(asset_paths, %{
             "archive" => Snapshot.history_archive_filename(),
             "meta" => Snapshot.history_meta_filename()
           }) do
      publish_versioned_release(
        cfg.history_tag,
        cfg.repo,
        "Latest model history",
        generation_id(snapshot_id),
        ReleaseStore.history_asset_specs(),
        sources
      )
    end
  end

  defp ensure_gh_available do
    case System.find_executable("gh") do
      nil -> {:error, "gh CLI is required to publish snapshot artifacts"}
      _ -> :ok
    end
  end

  defp validate_asset_paths(paths) do
    missing_paths = Enum.reject(paths, &File.exists?/1)

    cond do
      paths == [] -> {:error, :no_release_assets}
      missing_paths == [] -> {:ok, paths}
      true -> {:error, {:missing_release_assets, missing_paths}}
    end
  end

  defp named_asset_sources(asset_paths, expected_names) do
    sources =
      Map.new(expected_names, fn {key, filename} ->
        {key, Enum.find(asset_paths, &(Path.basename(&1) == filename))}
      end)

    case Enum.find(sources, fn {_key, path} -> is_nil(path) end) do
      nil -> {:ok, sources}
      {key, nil} -> {:error, {:missing_named_release_asset, key}}
    end
  end

  defp create_release(tag, repo, title, asset_paths) do
    # `gh release create` uses a draft while it uploads the supplied assets. It
    # publishes the release only after all uploads succeed.
    args =
      ["release", "create", tag]
      |> Kernel.++(asset_paths)
      |> Kernel.++(["--repo", repo, "--title", title, "--notes", ""])

    case run_gh(args) do
      {:ok, _output} -> {:ok, tag}
      {:error, reason} -> {:error, reason}
    end
  end

  defp publish_versioned_release(base_tag, repo, title, generation, asset_specs, sources) do
    do_publish_versioned_release(
      base_tag,
      repo,
      title,
      generation,
      asset_specs,
      sources,
      @generation_publish_attempts
    )
  end

  defp do_publish_versioned_release(
         base_tag,
         repo,
         title,
         generation,
         asset_specs,
         sources,
         attempts_left
       ) do
    staging_dir =
      Path.join(
        System.tmp_dir!(),
        "llm_db-release-assets-#{System.unique_integer([:positive])}"
      )

    File.mkdir_p!(staging_dir)

    staged_paths =
      Map.new(asset_specs, fn {key, {prefix, suffix}} ->
        staged_path = Path.join(staging_dir, "#{prefix}#{generation}#{suffix}")
        File.cp!(Map.fetch!(sources, key), staged_path)
        {key, staged_path}
      end)

    try do
      tag = "#{base_tag}-#{generation}"

      case create_release(tag, repo, title, Map.values(staged_paths)) do
        {:ok, ^tag} ->
          with :ok <- prune_generation_releases(base_tag, repo, tag) do
            {:ok, tag}
          end

        {:error, reason} when attempts_left > 1 ->
          if immutable_release_error?(reason) do
            replacement_generation = "#{generation}-#{generation_id()}"

            do_publish_versioned_release(
              base_tag,
              repo,
              title,
              replacement_generation,
              asset_specs,
              sources,
              attempts_left - 1
            )
          else
            {:error, reason}
          end

        {:error, reason} ->
          {:error, reason}
      end
    after
      File.rm_rf!(staging_dir)
    end
  end

  defp immutable_release_error?(reason) when is_binary(reason) do
    String.contains?(reason, "HTTP 422") and
      String.contains?(String.downcase(reason), "immutable release")
  end

  defp prune_generation_releases(base_tag, repo, published_tag) do
    args = [
      "release",
      "list",
      "--repo",
      repo,
      "--limit",
      Integer.to_string(@release_page_size),
      "--json",
      "tagName,isDraft,publishedAt"
    ]

    with {:ok, output} <- run_gh(args),
         {:ok, releases} when is_list(releases) <- Jason.decode(output) do
      releases
      |> Enum.reject(& &1["isDraft"])
      |> Enum.filter(fn release ->
        tag = release["tagName"]
        is_binary(tag) and tag != published_tag and String.starts_with?(tag, "#{base_tag}-")
      end)
      |> Enum.sort_by(&{&1["publishedAt"] || "", &1["tagName"]}, :desc)
      |> Enum.drop(@retained_generations - 1)
      |> Enum.reduce_while(:ok, fn release, :ok ->
        tag = release["tagName"]

        case run_gh(["release", "delete", tag, "--repo", repo, "--yes", "--cleanup-tag"]) do
          {:ok, _output} -> {:cont, :ok}
          {:error, reason} -> {:halt, {:error, reason}}
        end
      end)
    else
      {:ok, _other} -> {:error, :invalid_release_list}
      {:error, reason} -> {:error, reason}
    end
  end

  defp run_gh(args) do
    case System.cmd("gh", args, stderr_to_stdout: true) do
      {output, 0} -> {:ok, output}
      {output, _code} -> {:error, String.trim(output)}
    end
  end

  defp generation_id(snapshot_id \\ nil) do
    timestamp =
      System.system_time(:millisecond)
      |> Integer.to_string()
      |> String.pad_leading(16, "0")

    unique =
      System.unique_integer([:positive, :monotonic])
      |> Integer.to_string()
      |> String.pad_leading(20, "0")

    [timestamp, unique, snapshot_id && String.slice(snapshot_id, 0, 12)]
    |> Enum.reject(&is_nil/1)
    |> Enum.join("-")
  end
end
