defmodule LLMDB.Generated.ProviderRegistry.Source do
  @moduledoc false

  alias LLMDB.CDB

  @provider_id_regex ~r/\A[a-z0-9][a-z0-9_:-]{0,63}\z/
  @max_providers 2_048

  @spec load!(String.t()) :: [{String.t(), atom()}]
  def load!(snapshot_path) when is_binary(snapshot_path) do
    %{providers: providers} = read_snapshot!(snapshot_path)
    providers |> Map.keys() |> compile_ids!()
  end

  @spec load_with_history!(String.t(), String.t()) ::
          {[{String.t(), atom()}], [{String.t(), atom()}]}
  def load_with_history!(snapshot_path, history_path) do
    {providers, historical, _revision} = load_catalog!(snapshot_path, history_path, nil)
    {providers, historical}
  end

  @doc false
  def load_catalog!(snapshot_path, history_path, catalog_path) do
    if File.regular?(snapshot_path) do
      %{providers: providers, revision: revision} = read_snapshot!(snapshot_path)
      split_ids!(Map.keys(providers), read_history_ids!(history_path), revision)
    else
      {:ok, {current, historical, revision}} =
        CDB.with_open(catalog_path, fn db ->
          {current, historical, _generated_at} =
            db |> CDB.get("providers") |> :erlang.binary_to_term([:safe])

          {current, historical, db.revision}
        end)

      split_ids!(current, historical, revision)
    end
  end

  defp split_ids!(current, historical, revision) do
    current_set = MapSet.new(current)

    {providers, historical} =
      (current ++ historical)
      |> Enum.uniq()
      |> compile_ids!()
      |> Enum.split_with(fn {id, _atom} -> MapSet.member?(current_set, id) end)

    {providers, historical, revision}
  end

  defp read_snapshot!(snapshot_path) do
    snapshot = snapshot_path |> File.read!() |> Jason.decode!()
    providers = Map.fetch!(snapshot, "providers")

    unless is_map(providers) do
      raise ArgumentError,
            "trusted provider registry input must contain a providers object: #{snapshot_path}"
    end

    %{providers: providers, revision: snapshot["snapshot_id"]}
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

  alias LLMDB.Generated.ProviderRegistry.Source

  @snapshot_path Path.expand("../../../priv/llm_db/snapshot.json", __DIR__)
  @history_path Path.expand("../../../maintainer/historical_providers.json", __DIR__)
  @catalog_path Path.join(Path.dirname(@snapshot_path), "catalog.cdb")
  if File.exists?(@snapshot_path) do
    @external_resource @snapshot_path
    @external_resource @history_path
  else
    @external_resource @catalog_path
  end

  {providers, historical_providers, revision} =
    Source.load_catalog!(@snapshot_path, @history_path, @catalog_path)

  @providers Map.new(
               Enum.map(providers, fn {_id, atom} -> {atom, :current} end) ++
                 Enum.map(historical_providers, fn {_id, atom} -> {atom, :historical} end)
             )
  @revision revision

  @doc false
  def revision, do: @revision

  @spec fetch(String.t()) :: {:ok, atom()} | :error
  def fetch(id) when is_binary(id) do
    with {:ok, atom} <- existing_atom(id),
         :current <- Map.get(@providers, atom) do
      {:ok, atom}
    else
      _ -> :error
    end
  end

  @spec fetch_snapshot(String.t()) :: {:ok, atom()} | :error
  def fetch_snapshot(id) when is_binary(id) do
    with {:ok, atom} <- existing_atom(id),
         true <- Map.has_key?(@providers, atom) do
      {:ok, atom}
    else
      _ -> :error
    end
  end

  @spec list() :: [atom()]
  def list, do: Enum.sort(for {atom, :current} <- @providers, do: atom)

  defp existing_atom(id) do
    {:ok, :erlang.binary_to_existing_atom(id, :utf8)}
  rescue
    ArgumentError -> :error
  end
end
