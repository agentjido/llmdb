defmodule LLMDB.History do
  @moduledoc """
  Read-only runtime access to generated model history artifacts.

  History is loaded from `priv/llm_db/history` (or `config :llm_db, :history_dir`).
  NDJSON files are parsed into one immutable index published atomically through
  `:persistent_term` for fast timeline/recent lookups without a cache process.

  The cache uses one bounded key. Reloading replaces that key and therefore has
  the normal `:persistent_term` global-GC update cost. Reads of a verified
  generation remain lock-free. A failed replacement leaves that generation
  available.
  """

  alias LLMDB.History.{Bundle, Reader}

  @cache_key {__MODULE__, :index}
  @load_resource {__MODULE__, :index_load}
  @max_limit 500

  @type event :: map()

  @doc """
  Returns `true` when history artifacts are available and readable.
  """
  @spec available?() :: boolean()
  def available? do
    case ensure_loaded() do
      {:ok, _} -> true
      _ -> false
    end
  end

  @doc """
  Returns parsed history metadata from `meta.json`.
  """
  @spec meta() :: {:ok, map()} | {:error, :history_unavailable | term()}
  def meta do
    with {:ok, index} <- ensure_loaded() do
      {:ok, index.meta}
    else
      {:error, _reason} -> {:error, :history_unavailable}
    end
  end

  @doc """
  Returns all timeline events for a model, lineage-aware and ordered by
  `captured_at` then `event_id` ascending.
  """
  @spec timeline(atom() | String.t(), String.t()) :: {:ok, [event()]} | {:error, term()}
  def timeline(provider, model_id) when is_binary(model_id) do
    with {:ok, events, _meta} <- timeline_with_meta(provider, model_id), do: {:ok, events}
  end

  @doc """
  Returns the model timeline and metadata from the same verified history generation.
  """
  @spec timeline_with_meta(atom() | String.t(), String.t()) ::
          {:ok, [event()], map()} | {:error, term()}
  def timeline_with_meta(provider, model_id) when is_binary(model_id) do
    with {:ok, provider_str} <- normalize_provider(provider),
         {:ok, index} <- ensure_loaded() do
      model_key = provider_str <> ":" <> model_id
      lineage_key = Map.get(index.lineage_by_model, model_key, model_key)

      events =
        Map.get(index.lineage_index, lineage_key) ||
          Map.get(index.model_index, model_key, [])

      {:ok, events, index.meta}
    end
  end

  @doc """
  Returns most recent events globally, ordered by `captured_at` then `event_id` descending.

  Limit is capped to #{@max_limit}.
  """
  @spec recent(pos_integer()) :: {:ok, [event()]} | {:error, term()}
  def recent(limit) do
    with {:ok, events, _meta} <- recent_with_meta(limit), do: {:ok, events}
  end

  @doc """
  Returns recent events and metadata from the same verified history generation.
  """
  @spec recent_with_meta(pos_integer()) :: {:ok, [event()], map()} | {:error, term()}
  def recent_with_meta(limit) when is_integer(limit) and limit > 0 do
    with {:ok, index} <- ensure_loaded() do
      {:ok, Enum.take(index.recent_events, min(limit, @max_limit)), index.meta}
    end
  end

  def recent_with_meta(_), do: {:error, :invalid_limit}

  @doc false
  @spec clear_cache() :: :ok
  def clear_cache do
    with_load_lock(fn ->
      :persistent_term.erase(@cache_key)
      :ok
    end)
  end

  @doc false
  @spec reload() :: {:ok, :loaded} | {:error, term()}
  def reload do
    with_load_lock(fn ->
      with {:ok, _index} <- load_current(:reload), do: {:ok, :loaded}
    end)
  end

  defp normalize_provider(provider) when is_atom(provider), do: {:ok, Atom.to_string(provider)}

  defp normalize_provider(provider) when is_binary(provider) do
    trimmed = String.trim(provider)

    if trimmed == "" do
      {:error, :bad_provider}
    else
      {:ok, trimmed}
    end
  end

  defp normalize_provider(_), do: {:error, :bad_provider}

  defp ensure_loaded do
    dir = history_dir()
    ready = cache()

    case checkpoint_signature(dir) do
      {:ok, signature} ->
        case cached_index(ready, {dir, signature}) do
          :stale -> with_load_lock(fn -> load_current(:lazy) end)
          result -> result
        end

      {:error, reason} ->
        last_verified(ready, dir, reason)
    end
  end

  defp with_load_lock(fun), do: :global.trans({@load_resource, self()}, fun, [node()])

  defp cache, do: :persistent_term.get(@cache_key, %{})

  defp cached_index(%{verified: {generation, index}}, generation), do: {:ok, index}

  defp cached_index(%{failed: {generation, reason}} = cache, {dir, _} = generation),
    do: last_verified(cache, dir, reason)

  defp cached_index(_cache, _generation), do: :stale

  defp last_verified(%{verified: {{dir, _}, index}}, dir, _reason), do: {:ok, index}
  defp last_verified(_cache, _dir, reason), do: {:error, reason}

  defp load_current(mode) do
    dir = history_dir()
    ready = cache()

    case checkpoint_signature(dir) do
      {:ok, signature} ->
        generation = {dir, signature}

        case if(mode == :lazy, do: cached_index(ready, generation), else: :stale) do
          :stale -> load_generation(ready, generation, mode)
          result -> result
        end

      {:error, reason} when mode == :lazy ->
        last_verified(ready, dir, reason)

      {:error, _reason} = error ->
        error
    end
  end

  defp checkpoint_signature(dir) do
    Bundle.with_checkpoint(dir, fn path ->
      with {:ok, signature} <- Reader.signature(path), do: {:ok, {path, signature}}
    end)
  end

  defp load_generation(cache, {dir, _signature} = generation, mode) do
    result =
      with {:ok, verified, data} <- read_generation(generation),
           true <- history_dir() == dir do
        {:ok, verified, build_index(data)}
      else
        false -> {:error, :history_changed_during_read}
        {:error, _reason} = error -> error
      end

    case result do
      {:ok, verified, index} ->
        :persistent_term.put(@cache_key, %{verified: {verified, index}})
        {:ok, index}

      {:error, reason} ->
        :persistent_term.put(@cache_key, Map.put(cache, :failed, {generation, reason}))
        if mode == :lazy, do: last_verified(cache, dir, reason), else: result
    end
  end

  defp read_generation({dir, {path, signature}} = generation) do
    case Reader.read(path, signature) do
      {:ok, data} ->
        {:ok, generation, data}

      {:error, _reason} = error ->
        # Promotion can move either checkpoint between the inspection and the read.
        with {:ok, {next_path, next_signature} = next} <- checkpoint_signature(dir),
             true <- next != {path, signature},
             {:ok, data} <- Reader.read(next_path, next_signature) do
          {:ok, {dir, next}, data}
        else
          _other -> error
        end
    end
  end

  defp build_index(%{meta: meta, events: events}) do
    model_index = Enum.group_by(events, & &1["model_key"])
    lineage_index = Enum.group_by(events, & &1["lineage_key"])

    lineage_by_model =
      Map.new(model_index, fn {model_key, events} ->
        {model_key, List.last(events)["lineage_key"]}
      end)

    %{
      meta: meta,
      model_index: model_index,
      lineage_index: lineage_index,
      lineage_by_model: lineage_by_model,
      recent_events: Enum.reverse(events)
    }
  end

  defp history_dir do
    Application.get_env(
      :llm_db,
      :history_dir,
      Application.app_dir(:llm_db, "priv/llm_db/history")
    )
  end
end
