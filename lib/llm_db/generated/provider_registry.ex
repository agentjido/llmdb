defmodule LLMDB.Generated.ProviderRegistry.Source do
  @moduledoc false

  alias LLMDB.CDB

  @provider_id_regex ~r/\A[a-z0-9][a-z0-9_:-]{0,63}\z/
  @max_providers 2_048

  @doc "Read the revision and bounded provider registry from a compiled catalog."
  @spec from_catalog(Path.t()) :: {:ok, {String.t(), map()}} | {:error, term()}
  def from_catalog(path) do
    CDB.with_open(path, fn db ->
      [current, historical, _generated_at] = CDB.providers(db)
      {providers, previous} = split_ids!(current, historical)
      ids = Map.new(providers, fn {_, id} -> {id, :current} end)
      past = Map.new(previous, fn {_, id} -> {id, :historical} end)
      {db.revision, Map.merge(ids, past)}
    end)
  end

  @doc "Validate the provider IDs and partition them into current and historical IDs."
  @spec from_inputs!([String.t()], Path.t()) :: {[{String.t(), atom()}], [{String.t(), atom()}]}
  def from_inputs!(names, history_path) do
    split_ids!(names, read_history_ids!(history_path))
  end

  defp split_ids!(current, historical) do
    current_set = MapSet.new(current)

    (current ++ historical)
    |> Enum.uniq()
    |> compile_ids!()
    |> Enum.split_with(fn {id, _atom} -> MapSet.member?(current_set, id) end)
  end

  defp read_history_ids!(history_path) do
    case history_path |> File.read!() |> Jason.decode!() do
      %{"version" => 1, "sources" => sources} when is_list(sources) ->
        Enum.flat_map(sources, &history_source_ids!/1)

      _ ->
        raise ArgumentError, "invalid trusted historical provider registry: #{history_path}"
    end
  end

  defp history_source_ids!(%{"snapshot_id" => revision, "provider_ids" => ids})
       when is_binary(revision) and is_list(ids) do
    if Regex.match?(~r/\A[a-f0-9]{64}\z/, revision) do
      ids
    else
      raise ArgumentError, "invalid source snapshot ID in trusted historical provider registry"
    end
  end

  defp history_source_ids!(_),
    do: raise(ArgumentError, "invalid source in trusted historical provider registry")

  defp compile_ids!(ids) do
    if length(ids) > @max_providers do
      raise ArgumentError,
            "trusted provider registry input exceeds the #{@max_providers}-provider limit"
    end

    Enum.each(ids, fn provider_id ->
      unless is_binary(provider_id) and Regex.match?(@provider_id_regex, provider_id) do
        raise ArgumentError,
              "invalid provider ID in trusted provider registry input: #{inspect(provider_id)}"
      end
    end)

    ids |> Enum.sort() |> Enum.map(&{&1, String.to_atom(&1)})
  end
end

defmodule LLMDB.Generated.ProviderRegistry do
  @moduledoc false

  # The Mix compiler validates the names from the packaged CDB and embeds
  # the bounded set of atoms and revision in llm_db.app. Never intern a
  # provider supplied by a runtime file or a lookup.
  defp registry do
    case Application.get_env(:llm_db, :provider_registry) do
      nil ->
        Application.load(:llm_db)
        Application.get_env(:llm_db, :provider_registry, {nil, %{}})

      registry ->
        registry
    end
  end

  @doc false
  @spec revision() :: String.t() | nil
  def revision, do: elem(registry(), 0)

  defp providers, do: elem(registry(), 1)

  @doc "Return the existing provider atom only for an ID in the current catalog."
  @spec fetch(String.t()) :: {:ok, atom()} | :error
  def fetch(id) when is_binary(id) do
    providers = providers()

    with {:ok, atom} <- existing_atom(id),
         :current <- Map.get(providers, atom) do
      {:ok, atom}
    else
      _ -> :error
    end
  end

  @doc "Resolve a current or historical provider ID when decoding a snapshot."
  @spec fetch_snapshot(String.t()) :: {:ok, atom()} | :error
  def fetch_snapshot(id) when is_binary(id) do
    providers = providers()

    with {:ok, atom} <- existing_atom(id),
         true <- Map.has_key?(providers, atom) do
      {:ok, atom}
    else
      _ -> :error
    end
  end

  defp existing_atom(id) do
    {:ok, :erlang.binary_to_existing_atom(id, :utf8)}
  rescue
    ArgumentError -> :error
  end
end
