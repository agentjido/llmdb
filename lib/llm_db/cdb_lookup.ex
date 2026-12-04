defmodule LLMDB.CDBLookup do
  @moduledoc false

  alias LLMDB.{CDB, Loader, ModelResolver}

  def provider_exists?(source, id) do
    open!(source, fn db -> CDB.get(db, CDB.key("p", Atom.to_string(id))) != nil end)
  end

  def provider(source, id, aliases) do
    open!(source, fn db ->
      case read_provider(db, id, aliases) do
        nil -> {:error, :not_found}
        provider -> {:ok, provider}
      end
    end)
  end

  def prefixes(source, id, aliases) do
    open!(source, fn db -> provider_prefixes(read_provider(db, id, aliases), id) end)
  end

  def resolve(source, provider_id, id, aliases) do
    open!(source, fn db ->
      provider = read_provider(db, provider_id, aliases)
      prefixes = provider_prefixes(provider, provider_id)

      lookup = fn lookup_id, mode ->
        fetch(db, provider, lookup_id, mode) ||
          Enum.find_value(related(db, provider_id, aliases), fn related_id ->
            fetch(db, read_provider(db, related_id, aliases), lookup_id, mode)
          end)
      end

      case ModelResolver.resolve_model(id, prefixes, lookup) do
        {:ok, {_actual, canonical_id, model}} ->
          {:ok, {provider_id, canonical_id, %{model | provider: provider_id}}}

        error ->
          error
      end
    end)
  catch
    {__MODULE__, :shared_alias} -> :load_full_catalog
  end

  defp provider_prefixes(nil, _id), do: []

  defp provider_prefixes(provider, id),
    do: Map.get(ModelResolver.prefix_rules([provider]), id, [])

  defp related(db, id, aliases) do
    declared =
      case CDB.get(db, CDB.key("r", Atom.to_string(id))) do
        nil -> []
        record -> Enum.map(CDB.json(record), &String.to_existing_atom/1)
      end

    explicit = for {child, ^id} <- aliases, do: child
    inherited = Enum.reject(declared, &Map.has_key?(aliases, &1))
    children = Enum.uniq(explicit ++ inherited)

    if length(children) > 1 do
      names = CDB.metadata(db)["provider_ids"]
      ids = Map.new(names, &{&1, nil})

      for {name, _} <- ids,
          child = String.to_existing_atom(name),
          child in children,
          do: child
    else
      children
    end
  end

  defp read_provider(db, id, aliases) do
    case CDB.get(db, CDB.key("p", Atom.to_string(id))) do
      nil ->
        nil

      item ->
        case Loader.decode_packaged_provider(CDB.json(item)) do
          {:ok, provider} -> %{provider | alias_of: Map.get(aliases, id, provider.alias_of)}
          {:error, reason} -> raise LLMDB.LoadError, reason: reason
        end
    end
  end

  defp fetch(_db, nil, _id, _mode), do: nil

  defp fetch(db, provider, id, mode) do
    name = Atom.to_string(provider.id)
    alias = if mode != :canonical, do: CDB.get(db, CDB.key("a", name, id))

    if match?(<<_::binary-size(8), 0::little-32>>, alias),
      do: throw({__MODULE__, :shared_alias})

    reference = alias || CDB.get(db, CDB.key("m", name, id))

    case CDB.model(db, reference) do
      nil ->
        nil

      %{"provider" => ^name, "id" => stored_id} = raw ->
        if stored_id != id and (is_nil(alias) or id not in (raw["aliases"] || [])) do
          raise LLMDB.LoadError, reason: {:invalid_cdb, :model_identity}
        end

        case Loader.decode_packaged_model(raw, provider) do
          {:ok, model} -> {provider.id, model.id, model}
          {:error, reason} -> raise LLMDB.LoadError, reason: reason
        end

      _ ->
        raise LLMDB.LoadError, reason: {:invalid_cdb, :model_identity}
    end
  end

  defp open!(source, fun) do
    case CDB.with_open(source, fun) do
      {:ok, result} -> result
      {:error, reason} -> raise LLMDB.LoadError, reason: reason
    end
  end
end
