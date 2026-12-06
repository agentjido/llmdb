defmodule LLMDB.Generated.ProviderRegistry.Source do
  @moduledoc false

  alias LLMDB.{Loader, Snapshot}

  @provider_id_regex ~r/\A[a-z0-9][a-z0-9_:-]{0,63}\z/
  @max_providers 2_048

  @spec load!(String.t()) :: [{String.t(), atom()}]
  def load!(snapshot_path) when is_binary(snapshot_path) do
    {providers, _revision} = read_snapshot!(snapshot_path)
    providers |> Map.keys() |> compile_ids!()
  end

  @spec load_with_history!(String.t(), String.t()) ::
          {[{String.t(), atom()}], [{String.t(), atom()}]}
  def load_with_history!(snapshot_path, history_path) do
    {providers, historical, _revision} = load_catalog!(snapshot_path, history_path)
    {providers, historical}
  end

  @doc false
  def load_catalog!(snapshot_path, history_path) do
    {raw, revision} = read_snapshot!(snapshot_path)
    {providers, historical} = catalog_providers!(raw, history_path)
    {providers, historical, revision}
  end

  @doc false
  def compile_catalog!(registry, snapshot_path, history_path, prepare_index?, env) do
    {raw, revision} = read_snapshot!(snapshot_path)
    {providers, historical} = catalog_providers!(raw, history_path)
    details = if prepare_index?, do: prepare_provider_details(providers, raw), else: %{}

    compile_packaged!(registry, providers, revision, details, env)
    {providers, historical, revision}
  end

  defp catalog_providers!(raw, history_path) do
    current_ids = Map.keys(raw)
    historical_ids = read_history_ids!(history_path)
    current = MapSet.new(current_ids)

    (current_ids ++ historical_ids)
    |> Enum.uniq()
    |> compile_ids!()
    |> Enum.split_with(fn {id, _atom} -> MapSet.member?(current, id) end)
  end

  defp compile_packaged!(registry, providers, revision, details, env) do
    bucket_count = 32

    providers_by_bucket =
      Enum.group_by(providers, fn {name, _atom} -> rem(:erlang.crc32(name), bucket_count) end)

    buckets =
      for number <- 0..(bucket_count - 1) do
        module = Module.concat(registry, "Bucket#{number}")
        entries = Map.new(Map.get(providers_by_bucket, number, []))
        prepared = Map.take(details, Map.keys(entries))

        Module.create(
          module,
          quote do
            @moduledoc false
            @entries unquote(Macro.escape(entries))
            @prepared unquote(Macro.escape(prepared))

            def fetch(id), do: Map.fetch(@entries, id)

            if map_size(@prepared) > 0 do
              def provider_details(id), do: Map.fetch(@prepared, id)
            else
              def provider_details(_id), do: :error
            end
          end,
          env
        )

        module
      end

    Module.create(
      registry,
      quote do
        @moduledoc false
        @revision unquote(revision)
        @buckets unquote(Macro.escape(List.to_tuple(buckets)))

        def revision, do: @revision

        def fetch(id) when is_binary(id), do: bucket(id).fetch(id)

        def provider_details(id) when is_binary(id), do: bucket(id).provider_details(id)

        defp bucket(id), do: elem(@buckets, rem(:erlang.crc32(id), tuple_size(@buckets)))
      end,
      env
    )
  end

  defp prepare_provider_details(providers, raw) do
    Enum.reduce(providers, %{}, fn {name, id}, acc ->
      details = raw |> Map.fetch!(name) |> Map.delete("models")

      with %{"id" => ^name} <- details,
           {:ok, normalized} <- Loader.prepare_indexed_provider(%{details | "id" => id}) do
        digest = :crypto.hash(:sha256, Snapshot.encode(details))
        Map.put(acc, name, {digest, normalized})
      else
        _other -> acc
      end
    end)
  end

  defp read_snapshot!(snapshot_path) do
    snapshot = snapshot_path |> File.read!() |> Jason.decode!()
    providers = Map.fetch!(snapshot, "providers")

    unless is_map(providers) do
      raise ArgumentError,
            "trusted provider registry input must contain a providers object: #{snapshot_path}"
    end

    {providers, Map.get(snapshot, "snapshot_id")}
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
  @history_path Path.join(__DIR__, "historical_providers.json")
  @index_path Path.join(Path.dirname(@snapshot_path), "catalog-lookup.cdb")
  @external_resource @snapshot_path
  @external_resource @history_path
  @external_resource @index_path

  # Provider atoms are created while compiling the trusted package artifact,
  # never from a runtime snapshot. This preserves the atom-based public API
  # without allowing untrusted JSON to grow the VM atom table. Compilation
  # fails closed if the package artifact is absent or malformed so a final
  # build cannot silently ship an empty registry.
  embedded? = Application.compile_env(:llm_db, :compile_embed, false)

  {providers, historical_providers, revision} =
    Source.compile_catalog!(
      Module.concat(__MODULE__, "Packaged"),
      @snapshot_path,
      @history_path,
      not embedded? and File.regular?(@index_path),
      __ENV__
    )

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
