defmodule LLMDB.PackagedLookup do
  @moduledoc false

  alias LLMDB.{Catalog, CDB, Config, Loader, ModelResolver, Normalize, Spec}
  alias LLMDB.Generated.ProviderRegistry.Packaged, as: Registry

  @catalog_dir "priv/llm_db"
  @index_filename "catalog-lookup.cdb"
  @snapshot_filename "snapshot.json"
  @embedded? Application.compile_env(:llm_db, :compile_embed, false)

  def resolve(spec, opts) do
    with false <- @embedded?,
         nil <- Catalog.snapshot(),
         :off <- Application.get_env(:llm_db, :integrity_policy, :strict),
         nil <- Application.get_env(:llm_db, :snapshot_path),
         false <- Application.get_env(:llm_db, :skip_packaged_load, false),
         %{allow: :all, deny: deny, custom: custom, snapshot_source: :packaged} <- Config.get(),
         true <- deny in [%{}, []] and custom == %{},
         {:ok, {provider, id}} <- Spec.parse_spec(spec, opts, &index_provider/1),
         :ok <- verify_atom_provider(spec, provider),
         false <- Catalog.provider_inherits_offers?(provider),
         {:ok, {:ok, model}} <- read(provider, id) do
      {:ok, model}
    else
      _other -> {:error, :requires_catalog}
    end
  end

  defp index_provider(input) do
    with {:ok, key} <- Normalize.normalize_provider_key(input),
         {:ok, provider} <- Registry.fetch(key) do
      {:ok, provider}
    else
      :error -> {:error, :unknown_provider}
      error -> error
    end
  end

  defp verify_atom_provider({provider, _id}, provider) when is_atom(provider) do
    case Registry.fetch(Atom.to_string(provider)) do
      {:ok, ^provider} -> :ok
      :error -> {:error, :unknown_provider}
    end
  end

  defp verify_atom_provider(_spec, _provider), do: :ok

  defp read(provider, id) do
    directory = Application.app_dir(:llm_db, @catalog_dir)
    index_path = Path.join(directory, @index_filename)
    snapshot_path = Path.join(directory, @snapshot_filename)

    CDB.with_open(index_path, fn db ->
      name = Atom.to_string(provider)

      with revision when is_binary(revision) <- Registry.revision(),
           %{revision: ^revision} <- db,
           <<0, provider_json::binary>> <- CDB.get(db, CDB.key("p", name)),
           {:ok, details} <- provider_details(name, provider, provider_json),
           {:ok, snapshot} <- :file.open(snapshot_path, [:read, :raw, :binary]) do
        try do
          resolve_row(db, snapshot, provider, id, details)
        after
          :file.close(snapshot)
        end
      else
        _other -> {:error, :requires_catalog}
      end
    end)
  catch
    {__MODULE__, :invalid_index} -> {:error, :invalid_index}
  end

  defp provider_details(name, provider, payload) do
    with {:ok, {digest, details}} <- Registry.provider_details(name),
         ^digest <- :crypto.hash(:sha256, payload) do
      {:ok, details}
    else
      _miss ->
        case json(payload) do
          {:ok, %{"id" => ^name} = raw} ->
            Loader.prepare_indexed_provider(%{raw | "id" => provider})

          _invalid ->
            {:error, :invalid_provider}
        end
    end
  end

  defp resolve_row(db, snapshot, provider, id, {prefixes, defaults}) do
    name = Atom.to_string(provider)

    lookup = fn lookup_id, mode ->
      indexed_offer(db, snapshot, name, provider, lookup_id, mode)
    end

    with {:ok, {^provider, routed_id, raw_model}} <-
           ModelResolver.resolve_model(id, prefixes, lookup),
         {:ok, model} <-
           Loader.decode_indexed_model(%{raw_model | "provider" => provider}, defaults) do
      {:ok, route_model(model, routed_id, prefixes)}
    end
  end

  defp indexed_offer(db, snapshot, name, provider, id, mode) do
    {exact_span, alias_span} = decode_entry(CDB.get(db, CDB.key("m", name, id)))
    use_alias? = mode == :alias and not is_nil(alias_span)
    span = if use_alias?, do: alias_span, else: exact_span

    case span do
      nil ->
        nil

      <<offset::little-32, length::little-32, checksum::little-32>> when length <= 262_144 ->
        case snapshot |> read_row(offset, length, checksum) |> json() do
          {:ok, %{"id" => canonical_id} = model} when is_binary(canonical_id) ->
            matches_id? =
              if use_alias?, do: id in (model["aliases"] || []), else: id == canonical_id

            if not matches_id? or Map.get(model, "provider", name) != name do
              throw({__MODULE__, :invalid_index})
            end

            {provider, canonical_id, Map.put_new(model, "provider", name)}

          _other ->
            throw({__MODULE__, :invalid_index})
        end

      _other ->
        throw({__MODULE__, :invalid_index})
    end
  end

  defp decode_entry(nil), do: {nil, nil}
  defp decode_entry(<<1, exact::binary-size(12)>>), do: {exact, nil}
  defp decode_entry(<<2, alias_span::binary-size(12)>>), do: {nil, alias_span}

  defp decode_entry(<<3, exact::binary-size(12), alias_span::binary-size(12)>>),
    do: {exact, alias_span}

  defp decode_entry(<<4>>), do: {nil, :ambiguous}
  defp decode_entry(<<5, exact::binary-size(12)>>), do: {exact, :ambiguous}
  defp decode_entry(_), do: throw({__MODULE__, :invalid_index})

  defp read_row(snapshot, offset, length, checksum) do
    with {:ok, row} when byte_size(row) == length <- :file.pread(snapshot, offset, length),
         ^checksum <- :erlang.crc32(row) do
      row
    else
      _other -> throw({__MODULE__, :invalid_index})
    end
  end

  defp json(value), do: Jason.decode(value, strings: :copy)

  defp route_model(model, id, prefixes) do
    case ModelResolver.strip_prefix(id, prefixes) do
      {_base, nil} ->
        model

      {_base, prefix} ->
        {api_id, _rest} = ModelResolver.strip_prefix(model.provider_model_id || id, prefixes)
        %{model | provider_model_id: prefix <> api_id}
    end
  end
end
