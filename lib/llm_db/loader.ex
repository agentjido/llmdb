defmodule LLMDB.Loader do
  @moduledoc """
  Handles loading and merging of packaged snapshots with runtime customization.

  Phase 2 of LLMDB: Load the packaged snapshot, apply custom overlays,
  compile filters, and build indexes for runtime queries.

  This module encapsulates all snapshot loading logic, keeping the main
  LLMDB module focused on the query API.
  """

  alias LLMDB.{
    Catalog,
    Digest,
    Engine,
    Merge,
    Model,
    Packaged,
    Prepared,
    Pricing,
    Provider,
    Runtime,
    Snapshot,
    Validate
  }

  alias LLMDB.Generated.{ProviderRegistry, ValidModalities}
  alias LLMDB.Snapshot.{ReleaseStore, Slices}

  require Logger

  @shared_model_fields ~w(limits cost pricing modalities capabilities lifecycle execution extra tags)a

  @known_snapshot_keys [
    :alias_of,
    :aliases,
    :applies_to,
    :applies_when,
    :audio,
    :auth,
    :base_url,
    :batch,
    :cache_read,
    :cache_write,
    :caching,
    :capabilities,
    :catalog_only,
    :charge_scope,
    :chat,
    :citations,
    :code_execution,
    :components,
    :config_schema,
    :context,
    :context_management,
    :cost,
    :currency,
    :default,
    :default_dimensions,
    :default_headers,
    :default_query,
    :default_type,
    :deprecated,
    :deprecated_at,
    :derives_from,
    :disable_supported,
    :doc,
    :doc_url,
    :effort,
    :embed,
    :embeddings,
    :enabled,
    :encrypted_supported,
    :env,
    :evaluate,
    :exclude_models,
    :excluded_cost_components,
    :excludes_when,
    :execution,
    :extra,
    :family,
    :features,
    :forced_choice,
    :header_name,
    :headers,
    :id,
    :image,
    :input,
    :input_audio,
    :input_video,
    :json,
    :knowledge,
    :kind,
    :last_updated,
    :lifecycle,
    :limits,
    :max,
    :max_dimensions,
    :merge,
    :meter,
    :min,
    :min_dimensions,
    :modalities,
    :mode,
    :model,
    :multiplier,
    :name,
    :native,
    :notes,
    :object,
    :output,
    :output_audio,
    :output_video,
    :parallel,
    :path,
    :per,
    :pricing,
    :pricing_defaults,
    :provider,
    :provider_model_id,
    :query_name,
    :rate,
    :rate_group,
    :rate_group_policy,
    :raw_output_supported,
    :realtime,
    :reasoning,
    :release_date,
    :replacement,
    :request,
    :required,
    :rerank,
    :retired,
    :retires_at,
    :role,
    :runtime,
    :schema,
    :size_class,
    :source,
    :speech,
    :status,
    :storage,
    :streaming,
    :strict,
    :summary_supported,
    :supported,
    :tags,
    :text,
    :thinking,
    :token_budget,
    :tool,
    :tool_calls,
    :tools,
    :training,
    :transcription,
    :transport,
    :type,
    :types,
    :unit,
    :value,
    :values,
    :video,
    :wire_protocol
  ]

  @known_snapshot_keys_by_name Map.new(@known_snapshot_keys, &{Atom.to_string(&1), &1})
  @known_snapshot_key_set MapSet.new(@known_snapshot_keys)
  @opaque_snapshot_keys MapSet.new([
                          :applies_when,
                          :default,
                          :default_headers,
                          :default_query,
                          :excludes_when,
                          :extra
                        ])

  @doc """
  Loads the packaged snapshot and applies runtime configuration.

  This is the main entry point for Phase 2 (runtime) loading. It:
  1. Loads the packaged snapshot
  2. Normalizes providers/models from v1 or v2 format
  3. Merges custom providers/models overlay
  4. Compiles and applies filters
  5. Builds indexes for O(1) queries
  6. Returns snapshot ready for Store

  ## Parameters

  - `opts` - Keyword list passed to Runtime.compile/1

  ## Returns

  - `{:ok, snapshot}` - Successfully loaded and prepared snapshot
  - `{:error, :no_snapshot}` - No packaged snapshot available
  - `{:error, term}` - Other errors

  ## Examples

      {:ok, snapshot} = Loader.load()

      {:ok, snapshot} = Loader.load(
        allow: [:openai],
        custom: %{
          local: [
            models: %{"llama-3" => %{capabilities: %{chat: true}}}
          ]
        }
      )
  """
  @spec load(keyword()) :: {:ok, map()} | {:error, term()}
  def load(opts \\ []) do
    with {:ok, base} <- load_base(opts, :filters, nil),
         filtered_models <- Engine.apply_filters(base.models, base.runtime.filters),
         :ok <- validate_not_empty(filtered_models, base.runtime) do
      {:ok, base |> build_snapshot(filtered_models) |> defer(base.deferred, base.unread, opts)}
    end
  end

  # Everything before the filters: the source's providers and models, the
  # custom overlay, pricing and shared fields. `selection` says which
  # providers' models to read when the source can be read a provider at a time:
  # `:filters` for those the allow and deny rules can let through, or
  # `{:except, ids}` for all but those. `unread` names the bytes an
  # earlier load left providers of, which the source must still be.
  defp load_base(opts, selection, unread) do
    with {:ok, {providers, models, generated_at, source_snapshot_id, deferred, unread, prepared}} <-
           load_packaged(opts, selection, unread),
         runtime <- Runtime.compile(opts ++ [provider_ids: Enum.map(providers, & &1.id)]),
         {providers2, models2} <- merge_custom({providers, models}, runtime.custom),
         :ok <- warn_unknown_providers(runtime.unknown, providers2),
         models3 <- Pricing.apply_cost_components(models2),
         models4 <- Pricing.apply_provider_defaults(providers2, models3),
         shared_models <- share_model_fields(models4, String.to_integer(System.otp_release())) do
      {:ok,
       %{
         providers: providers2,
         models: shared_models,
         runtime: runtime,
         generated_at: generated_at,
         source_snapshot_id: source_snapshot_id,
         deferred: deferred,
         unread: unread,
         prepared: prepared
       }}
    end
  end

  # A load that left providers' models unread says so in the catalog, with the
  # options to read them by and the SHA-256 of the document's bytes as the load
  # read them: `LLMDB.Runtime.apply/2` widens a filter onto them through
  # `__widen__/2`, which reads the source again and takes it only when it is
  # still those bytes. A source replaced or removed since the load would give a
  # catalog of two snapshots, so widening onto unread providers is refused then
  # (`:snapshot_source_changed`) until a new load. A catalog with every
  # provider read carries no mark.
  defp defer(snapshot, [], _unread, _opts), do: snapshot

  defp defer(snapshot, deferred, unread, opts) do
    Map.put(snapshot, :__llm_db_deferred__, %{providers: deferred, opts: opts, unread: unread})
  end

  @doc false
  @spec __widen__(%{providers: [atom()], opts: keyword(), unread: %{sha256: binary()}}, [atom()]) ::
          {:ok, %{base_models: [Model.t()], deferred: [atom()]}} | {:error, term()}
  def __widen__(%{providers: deferred, opts: opts, unread: unread}, needed)
      when is_list(needed) do
    with {:ok, base} <- load_base(opts, {:except, deferred -- needed}, unread) do
      {:ok, %{base_models: base.models, deferred: base.deferred}}
    end
  end

  @doc """
  Builds an empty snapshot with no providers or models.

  Used as a fallback when no packaged snapshot is available.

  ## Examples

      {:ok, snapshot} = Loader.load_empty()
  """
  @spec load_empty(keyword()) :: {:ok, map()}
  def load_empty(opts \\ []) do
    runtime = Runtime.compile(opts)

    snapshot =
      Catalog.empty(
        filters: runtime.filters,
        prefer: runtime.prefer,
        source_generated_at: nil,
        source_snapshot_id: nil,
        loaded_at: DateTime.utc_now() |> DateTime.to_iso8601(),
        digest: compute_digest([], [], runtime)
      )

    {:ok, snapshot}
  end

  @doc """
  Computes a digest for a snapshot configuration.

  Used to detect if a reload would result in the same snapshot,
  enabling idempotent load operations.

  ## Parameters

  - `providers` - List of provider maps
  - `base_models` - List of all models before filtering
  - `runtime` - Runtime configuration map

  ## Returns

  Lowercase SHA-256 semantic fingerprint.
  """
  @spec compute_digest(list(), list(), map()) :: String.t()
  def compute_digest(providers, base_models, runtime) do
    compute_digest(providers, base_models, runtime, %{
      source_generated_at: nil,
      source_snapshot_id: nil
    })
  end

  @doc false
  @spec compute_digest(list(), list(), map(), map()) :: String.t()
  def compute_digest(providers, base_models, runtime, source_metadata) do
    semantic_catalog = %{
      version: 2,
      providers: Enum.sort_by(providers, & &1.id),
      models: Enum.sort_by(base_models, &{&1.provider, &1.id}),
      filters: runtime.filters,
      prefer: runtime.prefer,
      source: source_metadata
    }

    Digest.sha256(semantic_catalog, &__digest_node__/1)
  end

  # The canonical form `compute_digest/4` hashes (`LLMDB.Digest`). Maps become
  # sorted entries so digest stability does not depend on the OTP 24.1+
  # `:deterministic` option or on a map's internal representation; tagged
  # composite values preserve distinctions between maps, lists and tuples while
  # removing VM-specific representation details. A wide map, list or tuple is
  # walked node by node, its map keys canonicalized eagerly (keys are small);
  # anything else is canonicalized whole.
  @doc false
  @spec __digest_node__(term(), non_neg_integer()) ::
          {:leaf, term()}
          | {:map, :llm_db_digest_map, [{term(), term()}]}
          | {:items, :llm_db_digest_list | :llm_db_digest_tuple, list()}
  def __digest_node__(term, fanout \\ Digest.fanout()) do
    cond do
      is_struct(term, Regex) ->
        {:leaf, canonical_digest_term(term)}

      is_map(term) and Digest.large?(term, fanout) ->
        {:map, :llm_db_digest_map, digest_entries(term)}

      is_list(term) and Digest.large?(term, fanout) ->
        {:items, :llm_db_digest_list, term}

      is_tuple(term) and Digest.large?(term, fanout) ->
        {:items, :llm_db_digest_tuple, Tuple.to_list(term)}

      true ->
        {:leaf, canonical_digest_term(term)}
    end
  end

  defp digest_entries(map) do
    map
    |> Map.to_list()
    |> Enum.map(fn {key, value} -> {canonical_digest_term(key), value} end)
    |> Enum.sort_by(fn {key, _value} -> :erlang.term_to_binary(key) end)
  end

  defp canonical_digest_term(%Regex{source: source, opts: opts}) do
    {:llm_db_digest_regex, source, canonical_digest_term(opts)}
  end

  defp canonical_digest_term(term) when is_map(term) do
    entries =
      term
      |> Map.to_list()
      |> Enum.map(fn {key, value} ->
        {canonical_digest_term(key), canonical_digest_term(value)}
      end)
      |> Enum.sort_by(fn {key, _value} -> :erlang.term_to_binary(key) end)

    {:llm_db_digest_map, entries}
  end

  defp canonical_digest_term(term) when is_list(term) do
    {:llm_db_digest_list, Enum.map(term, &canonical_digest_term/1)}
  end

  defp canonical_digest_term(term) when is_tuple(term) do
    {:llm_db_digest_tuple, term |> Tuple.to_list() |> Enum.map(&canonical_digest_term/1)}
  end

  defp canonical_digest_term(term), do: term

  # Private helpers
  defp load_packaged(opts, selection, nil) do
    source = snapshot_source(opts)

    with :read <- load_prepared(source, opts, selection, nil),
         :whole <- load_slices(source, opts, selection),
         {:ok, snapshot} <- load_snapshot_document(source) do
      whole(snapshot)
    end
  end

  # The source read again for the providers a load left, when it is still the
  # bytes that load read and checked under its policy: from prepared structs
  # when they are current and were prepared from those bytes, else from the
  # source itself.
  defp load_packaged(opts, selection, %{sha256: sha256}) do
    source = snapshot_source(opts)

    case load_prepared(source, opts, selection, sha256) do
      :read -> reread(source, sha256, opts, selection)
      loaded -> loaded
    end
  end

  defp reread(source, sha256, opts, selection) do
    with {:ok, content} <- source_content(source),
         true <- :crypto.hash(:sha256, content) == sha256 do
      with :whole <- read_content(content, source, :off, opts, selection),
           {:ok, snapshot} <- Snapshot.decode(content, integrity_policy: integrity_policy()) do
        whole(snapshot)
      end
    else
      _changed -> {:error, :snapshot_source_changed}
    end
  end

  defp whole(snapshot) do
    with {:ok, {providers, models, generated_at, snapshot_id}} <-
           deserialize_snapshot_document(snapshot) do
      {:ok, {providers, models, generated_at, snapshot_id, [], nil, nil}}
    end
  end

  # The packaged snapshot's structs as the `llm_db_prepared` compiler wrote
  # them (`LLMDB.Prepared`): the output of reading the snapshot, so nothing is
  # decoded or validated here, and only the providers the selection takes are
  # read from disk. `:read` when there are no current prepared files, or any
  # of them doesn't read: the snapshot is read instead. `sha256`, when a
  # widening asks, is the packaged file's the load read: files prepared from
  # other bytes are not that load's. An integrity policy that isn't one is
  # the snapshot reader's to refuse.
  defp load_prepared(:packaged, opts, selection, sha256) do
    with true <- Prepared.enabled?(),
         policy when policy in [:strict, :warn, :off] <- integrity_policy(),
         {:ok, manifest} <- Prepared.open(),
         true <- sha256 in [nil, manifest.source.sha256] do
      read_prepared(manifest, opts, selection)
    else
      _other -> :read
    end
  rescue
    _error -> :read
  catch
    :read -> :read
  end

  defp load_prepared(_source, _opts, _selection, _sha256), do: :read

  defp read_prepared(manifest, opts, selection) do
    read? = selector(selection, opts, Enum.map(manifest.providers, & &1.id))
    {read, left} = Enum.split_with(manifest.providers, &read?.(&1.id))
    models = Map.new(read, &{&1.id, prepared_models(manifest, &1.id)})
    sha256 = manifest.source.sha256

    {:ok,
     {manifest.providers, Enum.flat_map(manifest.providers, &Map.get(models, &1.id, [])),
      manifest.source.generated_at, manifest.source.snapshot_id, Enum.map(left, & &1.id),
      if(left != [], do: %{sha256: sha256}), sha256}}
  end

  defp prepared_models(manifest, provider) do
    case Prepared.models(manifest, provider) do
      {:ok, models} -> models
      :error -> throw(:read)
    end
  end

  # The packaged snapshot read and checked under the strict policy, with its
  # bytes: what `LLMDB.Prepared.build/2` writes down.
  @doc false
  @spec __read_packaged__() ::
          {:ok, binary(), {[Provider.t()], [Model.t()], String.t() | nil, String.t() | nil}}
          | {:error, term()}
  def __read_packaged__ do
    with {:ok, content} <- packaged_content(),
         {:ok, slices} <- open_slices(content),
         {:ok, {providers, models, generated_at, snapshot_id, [], nil, nil}} <-
           read_all_slices(slices) do
      {:ok, content, {providers, models, generated_at, snapshot_id}}
    end
  end

  # A compile-embedded snapshot has no file to read.
  defp packaged_content do
    case Packaged.read() do
      {:ok, content} -> {:ok, content}
      _no_file -> {:error, :no_packaged_file}
    end
  end

  defp open_slices(content) do
    with :unsupported <- Slices.open(content), do: {:error, :unsupported_snapshot}
  end

  # Every model is validated: the files stand in for that at every later load.
  defp read_all_slices(slices) do
    read_slices(slices, false, :strict, [], {:except, []})
  rescue
    error -> {:error, error}
  catch
    :whole -> {:error, :invalid_snapshot}
  end

  # A source that is JSON bytes on disk is read one provider at a time
  # (`LLMDB.Snapshot.Slices`): each provider is decoded, fed to the snapshot's
  # digest, turned into structs and dropped before the next, so the decoded
  # document is never held whole, and the models no rule can let through are
  # dropped with it.
  #
  # What the whole-document reader would refuse or keep is refused or kept
  # here. A model belongs to the provider it names, which the entry it is
  # under only supplies when it names none, so the rules are asked of each
  # model's own provider. And every model is validated: the models of a
  # provider no rule can let through are turned into structs all the same and
  # then dropped, which keeps the memory and gives up the time. Only the
  # packaged snapshot's are left undecoded (`trusted?`): the library's build
  # validated them and nests every model under its own provider, which is
  # checked here on the decoded maps; an entry with a model that names
  # another provider is turned into structs like any other source's.
  #
  # This path answers only when it has nothing to report: anything it doesn't
  # read exactly as the whole-document path would (another document shape, an
  # integrity mismatch under any policy, an item that doesn't validate) is
  # `:whole`, and that path reads the source again and gives its own result or
  # error. `config :llm_db, slice_loading: false` turns it off.
  defp load_slices(source, opts, selection) do
    with true <- Application.get_env(:llm_db, :slice_loading, true),
         policy when policy in [:strict, :warn, :off] <- integrity_policy(),
         {:ok, content} <- source_content(source) do
      read_content(content, source, policy, opts, selection)
    else
      _other -> :whole
    end
  end

  defp read_content(content, source, policy, opts, selection) do
    case Slices.open(content) do
      {:ok, slices} -> read_slices(slices, source == :packaged, policy, opts, selection)
      :unsupported -> :whole
    end
  rescue
    _error -> :whole
  catch
    :whole -> :whole
  end

  defp source_content(:packaged), do: Packaged.read()
  defp source_content({:file, path}) when is_binary(path), do: File.read(path)
  defp source_content(path) when is_binary(path), do: File.read(path)
  defp source_content(_other), do: :error

  defp read_slices(slices, trusted?, policy, opts, selection) do
    ids = Map.new(Slices.provider_ids(slices), &{&1, provider_atom!(&1)})
    read? = selector(selection, opts, Map.values(ids))
    {read, computed_id} = read_in_worker(slices, policy, read?, trusted?)

    if policy != :off and computed_id != snapshot_snapshot_id(slices.header), do: throw(:whole)

    # The whole-document path lists providers in the decoded map's own order,
    # and each provider's models in the reverse of theirs.
    order = ids |> Enum.reduce([], fn {id, _atom}, acc -> [id | acc] end) |> Enum.reverse()
    entries = Enum.map(order, &Map.fetch!(read, &1))

    deferred = entries |> Enum.flat_map(&elem(&1, 2)) |> Enum.uniq()

    {:ok,
     {Enum.map(entries, &elem(&1, 0)), Enum.flat_map(entries, &elem(&1, 1)),
      slices.header["generated_at"], snapshot_snapshot_id(slices.header), deferred,
      if(deferred != [], do: %{sha256: :crypto.hash(:sha256, slices.content)}), nil}}
  end

  # Each provider is decoded, digested and turned into structs in a process of
  # its own for the whole read, which sends back only the structs. A decoded
  # provider is garbage a moment later, and garbage made beside the growing
  # list of structs gets that list copied again and again by the collector:
  # here the garbage has a heap to itself, with nothing else on it to copy, and
  # the heap goes when the read is done. The process is monitored, not linked;
  # if it stops for any reason the whole-document reader takes over.
  defp read_in_worker(slices, policy, read?, trusted?) do
    caller = self()
    tag = make_ref()

    {pid, monitor} =
      spawn_monitor(fn ->
        result =
          try do
            Slices.reduce(
              slices,
              :ok,
              fn id, document, :ok ->
                if not Process.alive?(caller), do: throw(:caller_down)
                send(caller, {tag, id, read_provider(id, document, read?, trusted?)})
                :ok
              end,
              verify: policy != :off
            )
          rescue
            _error -> :unsupported
          catch
            :whole -> :unsupported
            :caller_down -> :caller_down
          end

        if result != :caller_down, do: send(caller, {tag, :done, result})
      end)

    collect_read(pid, monitor, tag, %{})
  end

  defp collect_read(pid, monitor, tag, read) do
    receive do
      {^tag, :done, {:ok, :ok, computed_id}} ->
        Process.demonitor(monitor, [:flush])
        {read, computed_id}

      {^tag, :done, :unsupported} ->
        Process.demonitor(monitor, [:flush])
        throw(:whole)

      {^tag, id, entry} ->
        collect_read(pid, monitor, tag, Map.put(read, id, entry))

      {:DOWN, ^monitor, :process, ^pid, _reason} ->
        throw(:whole)
    end
  end

  # `{provider, models, deferred}`: the entry's provider, its models whose own
  # provider is to be read, and the providers of the ones left.
  defp read_provider(id, document, read?, trusted?) do
    with true <- Snapshot.__provider_entry__?(id, document),
         {:ok, [provider]} <- deserialize_json_atoms([map_delete(document, :models)], :provider) do
      if trusted? and not read?.(provider.id) and own_models?(id, document) do
        {provider, [], [provider.id]}
      else
        read_provider_models(provider, provider_models(id, document), read?)
      end
    else
      _other -> throw(:whole)
    end
  end

  defp read_provider_models(provider, models, read?) do
    case deserialize_json_atoms(models, :model) do
      {:ok, models} ->
        {read, left} = Enum.split_with(models, &read?.(&1.provider))
        {provider, read, left |> Enum.map(& &1.provider) |> Enum.uniq()}

      _error ->
        throw(:whole)
    end
  end

  # Whether every model under the entry is the entry's own: it names the
  # entry's provider or none.
  defp own_models?(id, document) do
    case get_value(document, :models) do
      models when is_map(models) ->
        Enum.all?(models, fn {_model_id, model} ->
          is_map(model) and get_value(model, :provider) in [nil, id]
        end)

      _other ->
        true
    end
  end

  defp provider_models(id, document) do
    case get_value(document, :models) do
      models when is_map(models) ->
        models
        |> Enum.map(fn {_model_id, model} -> map_put_new(model, :provider, id) end)
        |> Enum.reverse()

      _other ->
        []
    end
  end

  defp provider_atom!(id) do
    case provider_atom(id) do
      {:ok, atom} -> atom
      {:error, _reason} -> throw(:whole)
    end
  end

  defp selector({:except, ids}, _opts, _provider_ids), do: &(&1 not in ids)

  defp selector(:filters, opts, provider_ids) do
    filters = Runtime.compile(opts ++ [provider_ids: provider_ids]).filters
    &Engine.provider_passes?(&1, filters)
  end

  defp deserialize_snapshot_document(
         %{version: 2, providers: nested_providers, generated_at: generated_at} = snapshot
       ) do
    {providers, models} = flatten_nested_providers(nested_providers)
    deserialize_snapshot_items(providers, models, generated_at, snapshot_snapshot_id(snapshot))
  end

  defp deserialize_snapshot_document(
         %{"version" => 2, "providers" => nested_providers, "generated_at" => generated_at} =
           snapshot
       ) do
    {providers, models} = flatten_nested_providers(nested_providers)
    deserialize_snapshot_items(providers, models, generated_at, snapshot_snapshot_id(snapshot))
  end

  defp deserialize_snapshot_document(
         %{providers: providers, models: models, generated_at: generated_at} = snapshot
       )
       when is_list(providers) and is_list(models) do
    deserialize_snapshot_items(providers, models, generated_at, snapshot_snapshot_id(snapshot))
  end

  defp deserialize_snapshot_document(
         %{"providers" => providers, "models" => models, "generated_at" => generated_at} =
           snapshot
       )
       when is_list(providers) and is_list(models) do
    deserialize_snapshot_items(providers, models, generated_at, snapshot_snapshot_id(snapshot))
  end

  defp deserialize_snapshot_document(%{providers: providers, models: models} = snapshot)
       when is_list(providers) and is_list(models) do
    deserialize_snapshot_items(providers, models, nil, snapshot_snapshot_id(snapshot))
  end

  defp deserialize_snapshot_document(%{"providers" => providers, "models" => models} = snapshot)
       when is_list(providers) and is_list(models) do
    deserialize_snapshot_items(providers, models, nil, snapshot_snapshot_id(snapshot))
  end

  defp deserialize_snapshot_document(_snapshot), do: {:error, :invalid_snapshot_format}

  defp deserialize_snapshot_items(providers, models, generated_at, snapshot_id) do
    with {:ok, providers} <- deserialize_json_atoms(providers, :provider),
         {:ok, models} <- deserialize_json_atoms(models, :model) do
      {:ok, {providers, models, generated_at, snapshot_id}}
    end
  end

  defp flatten_nested_providers(nested_providers) when is_map(nested_providers) do
    {providers, all_models} =
      Enum.reduce(nested_providers, {[], []}, fn {_provider_id, provider_data},
                                                 {acc_providers, acc_models} ->
        # Extract provider without models key
        provider = map_delete(provider_data, :models)

        # Get provider ID as string for models
        provider_id_str =
          case get_value(provider_data, :id) do
            a when is_atom(a) -> Atom.to_string(a)
            s when is_binary(s) -> s
          end

        # Extract models and ensure they have provider field
        models =
          case get_value(provider_data, :models) do
            models when is_map(models) ->
              Enum.map(models, fn {_model_id, model_data} ->
                map_put_new(model_data, :provider, provider_id_str)
              end)

            _ ->
              []
          end

        {[provider | acc_providers], models ++ acc_models}
      end)

    {Enum.reverse(providers), Enum.reverse(all_models)}
  end

  defp deserialize_json_atoms(items, :provider) do
    deserialize_items(items, &normalize_provider_item/1, &Provider.new/1, :provider)
  end

  defp deserialize_json_atoms(items, :model) do
    deserialize_items(items, &normalize_model_item/1, &Model.new/1, :model)
  end

  defp deserialize_items(items, normalize, validate, type) do
    Enum.reduce_while(items, {:ok, []}, fn item, {:ok, acc} ->
      with {:ok, normalized} <- normalize.(item),
           {:ok, value} <- validate.(normalized) do
        {:cont, {:ok, [value | acc]}}
      else
        {:error, reason} -> {:halt, {:error, {:invalid_snapshot_item, type, reason}}}
      end
    end)
    |> case do
      {:ok, values} -> {:ok, Enum.reverse(values)}
      error -> error
    end
  end

  defp deserialize_modality_list(list) when is_list(list) do
    Enum.reduce_while(list, {:ok, []}, fn modality, {:ok, acc} ->
      case ValidModalities.fetch(modality) do
        {:ok, atom} -> {:cont, {:ok, [atom | acc]}}
        :error -> {:halt, {:error, {:unknown_modality, modality}}}
      end
    end)
    |> case do
      {:ok, modalities} -> {:ok, Enum.reverse(modalities)}
      error -> error
    end
  end

  defp merge_custom({providers, models}, %{providers: [], models: []}) do
    # No custom overlay
    {providers, models}
  end

  defp merge_custom({providers, models}, custom) do
    custom_providers = validate_custom_overlays!(custom.providers, :provider)
    custom_models = validate_custom_overlays!(custom.models, :model)

    merged_providers =
      providers
      |> Merge.merge_providers(custom_providers)
      |> revalidate_merged!(&Validate.validate_provider/1, "custom provider")

    merged_models =
      models
      |> Merge.merge_models(custom_models, %{})
      |> revalidate_merged!(&Validate.validate_model/1, "custom model")

    {merged_providers, merged_models}
  end

  defp validate_custom_overlays!(items, :provider) when is_list(items) do
    Enum.map(items, fn provider ->
      with {:ok, normalized} <- normalize_provider_item(provider) do
        validate_custom_overlay!(
          normalized,
          &Validate.validate_provider_overlay/1,
          "custom provider"
        )
      else
        {:error, reason} -> raise ArgumentError, "Invalid custom provider: #{inspect(reason)}"
      end
    end)
  end

  defp validate_custom_overlays!(items, :model) when is_list(items) do
    Enum.map(items, fn model ->
      with {:ok, normalized} <- normalize_model_item(model) do
        validate_custom_overlay!(normalized, &Validate.validate_model_overlay/1, "custom model")
      else
        {:error, reason} -> raise ArgumentError, "Invalid custom model: #{inspect(reason)}"
      end
    end)
  end

  defp validate_custom_overlay!(item, validator, label) do
    case validator.(item) do
      {:ok, overlay} ->
        overlay

      {:error, reason} ->
        raise ArgumentError, "Invalid #{label}: #{inspect(reason)}"
    end
  end

  defp revalidate_merged!(items, validator, label) when is_list(items) do
    Enum.map(items, fn item ->
      case validator.(item) do
        {:ok, validated} ->
          validated

        {:error, reason} ->
          raise ArgumentError, "Invalid #{label} after merge: #{inspect(reason)}"
      end
    end)
  end

  defp warn_unknown_providers([], _providers), do: :ok

  defp warn_unknown_providers(unknown_providers, providers) do
    provider_ids_set = MapSet.new(providers, & &1.id)

    Logger.warning(
      "llm_db: unknown provider(s) in filter: #{inspect(unknown_providers)}. " <>
        "Known providers: #{inspect(MapSet.to_list(provider_ids_set))}. " <>
        "Check spelling or remove unknown providers from configuration."
    )

    :ok
  end

  defp validate_not_empty(filtered_models, runtime) do
    if runtime.filters.allow != :all and filtered_models == [] do
      {:error,
       "llm_db: filters eliminated all models. Check :llm_db filter configuration. " <>
         "allow: #{summarize_filter(runtime.raw_allow)}, deny: #{summarize_filter(runtime.raw_deny)}. " <>
         "Use allow: :all to widen filters or remove deny patterns."}
    else
      :ok
    end
  end

  # Older Erlang releases treat positive and negative zero as the same map key.
  defp share_model_fields(models, otp_release) when otp_release < 27, do: models

  # Reuse equal immutable values in the catalog copied to persistent_term.
  defp share_model_fields(models, _otp_release) do
    {models, _values} =
      Enum.map_reduce(models, %{}, fn model, values ->
        Enum.reduce(@shared_model_fields, {model, values}, fn field, {model, values} ->
          value = Map.fetch!(model, field)

          case Map.fetch(values, value) do
            {:ok, shared} -> {Map.put(model, field, shared), values}
            :error -> {model, Map.put(values, value, value)}
          end
        end)
      end)

    models
  end

  defp build_snapshot(base, filtered_models) do
    source = %{
      source_generated_at: base.generated_at,
      source_snapshot_id: base.source_snapshot_id
    }

    Catalog.build(base.providers, filtered_models, base.models,
      filters: base.runtime.filters,
      prefer: base.runtime.prefer,
      source_generated_at: base.generated_at,
      source_snapshot_id: base.source_snapshot_id,
      loaded_at: DateTime.utc_now() |> DateTime.to_iso8601(),
      digest: digest(base, source)
    )
  end

  defp digest(%{prepared: nil} = base, source) do
    compute_digest(base.providers, base.models, base.runtime, source)
  end

  # Prepared structs are the packaged file's, and the file is named by the
  # SHA-256 the load checked: with the providers read, the custom overlay, the
  # filters and the code's version that says what the catalog holds, without
  # hashing eleven thousand models to say it again.
  defp digest(%{prepared: content_sha256} = base, source) do
    read = base.providers |> Enum.map(& &1.id) |> Kernel.--(base.deferred) |> Enum.sort()

    Digest.sha256(
      %{
        version: 3,
        content: content_sha256,
        code: Prepared.version(),
        read: read,
        custom: base.runtime.custom,
        filters: base.runtime.filters,
        prefer: base.runtime.prefer,
        source: source
      },
      &__digest_node__/1
    )
  end

  defp summarize_filter(:all), do: ":all"

  defp summarize_filter(filter) when is_map(filter) and map_size(filter) == 0 do
    "%{}"
  end

  defp summarize_filter(filter) when is_map(filter) do
    keys = Map.keys(filter) |> Enum.take(5)

    if map_size(filter) > 5 do
      "#{inspect(keys)} ... (#{map_size(filter)} providers total)"
    else
      inspect(filter)
    end
  end

  defp snapshot_source(opts) do
    base = LLMDB.Config.get()
    Keyword.get(opts, :snapshot_source, base.snapshot_source)
  end

  defp load_snapshot_document(:packaged), do: Packaged.load()

  defp load_snapshot_document({:file, path}) when is_binary(path) do
    Snapshot.read(path, integrity_policy: integrity_policy())
  end

  defp load_snapshot_document({:github_releases, store_opts}) do
    {ref, overrides} = release_ref_and_overrides(store_opts)

    case ReleaseStore.fetch_snapshot(ref, overrides) do
      {:ok, %{snapshot: snapshot}} -> {:ok, snapshot}
      {:error, reason} -> {:error, reason}
    end
  end

  defp load_snapshot_document(other) when is_binary(other),
    do: load_snapshot_document({:file, other})

  defp load_snapshot_document(_), do: Packaged.load()

  defp integrity_policy do
    Application.get_env(:llm_db, :integrity_policy, :strict)
  end

  defp release_ref_and_overrides(store_opts) do
    normalized =
      cond do
        is_map(store_opts) -> store_opts
        Keyword.keyword?(store_opts) -> Enum.into(store_opts, %{})
        true -> %{}
      end

    ref =
      Map.get(normalized, :ref) ||
        Map.get(normalized, "ref") ||
        :latest

    overrides =
      normalized
      |> Map.delete(:ref)
      |> Map.delete("ref")

    {ref, overrides}
  end

  defp snapshot_snapshot_id(snapshot) when is_map(snapshot) do
    snapshot["snapshot_id"] || snapshot[:snapshot_id]
  end

  defp provider_atom(provider) when is_atom(provider), do: {:ok, provider}

  defp provider_atom(provider) when is_binary(provider) do
    case ProviderRegistry.fetch(provider) do
      {:ok, atom} ->
        {:ok, atom}

      :error ->
        try do
          {:ok, String.to_existing_atom(provider)}
        rescue
          ArgumentError -> {:error, {:unknown_provider_id, provider}}
        end
    end
  end

  defp provider_atom(provider), do: {:error, {:invalid_provider_id, provider}}

  defp normalize_provider_item(provider) do
    case provider do
      %Provider{} ->
        {:ok, provider}

      provider when is_map(provider) ->
        with {:ok, normalized_id} <- provider_atom(get_value(provider, :id)) do
          {:ok,
           provider
           |> atomize_known_keys()
           |> Map.put(:id, normalized_id)}
        end

      _other ->
        {:error, :invalid_provider}
    end
  end

  @doc false
  def normalize_metadata_model(%{"provider" => provider} = model) when is_binary(provider) do
    with {:ok, provider} <- ProviderRegistry.fetch(provider) do
      model |> Map.put("provider", provider) |> normalize_model_item()
    end
  end

  defp normalize_model_item(%Model{} = model), do: {:ok, model}

  defp normalize_model_item(model) when is_map(model) do
    with {:ok, normalized_provider} <- provider_atom(get_value(model, :provider)),
         {:ok, normalized_model} <- normalize_model_modalities(model) do
      {:ok,
       normalized_model
       |> atomize_known_keys()
       |> Map.put(:provider, normalized_provider)}
    end
  end

  defp normalize_model_item(_model), do: {:error, :invalid_model}

  defp normalize_model_modalities(model) do
    case get_value(model, :modalities) do
      modalities when is_map(modalities) ->
        with {:ok, normalized} <- maybe_normalize_modality(modalities, :input),
             {:ok, normalized} <- maybe_normalize_modality(normalized, :output) do
          {:ok, put_value(model, :modalities, normalized)}
        end

      _other ->
        {:ok, model}
    end
  end

  defp maybe_normalize_modality(modalities, key) do
    case get_value(modalities, key) do
      list when is_list(list) ->
        with {:ok, normalized} <- deserialize_modality_list(list) do
          {:ok, put_value(modalities, key, normalized)}
        end

      _other ->
        {:ok, modalities}
    end
  end

  defp get_value(map, key) when is_map(map) do
    Map.get(map, key, Map.get(map, Atom.to_string(key)))
  end

  defp put_value(%_{} = struct, key, value), do: Map.put(struct, key, value)

  defp put_value(map, key, value) when is_map(map) do
    cond do
      Map.has_key?(map, key) -> Map.put(map, key, value)
      Map.has_key?(map, Atom.to_string(key)) -> Map.put(map, Atom.to_string(key), value)
      true -> Map.put(map, key, value)
    end
  end

  defp map_put_new(%_{} = struct, key, value), do: Map.put_new(struct, key, value)

  defp map_put_new(map, key, value) when is_map(map) do
    cond do
      Map.has_key?(map, key) -> map
      Map.has_key?(map, Atom.to_string(key)) -> map
      true -> Map.put(map, key, value)
    end
  end

  defp map_delete(%_{} = struct, key), do: Map.delete(struct, key)

  defp map_delete(map, key) when is_map(map) do
    map
    |> Map.delete(key)
    |> Map.delete(Atom.to_string(key))
  end

  defp atomize_known_keys(%_{} = struct), do: struct

  defp atomize_known_keys(map) when is_map(map) do
    Map.new(map, fn {key, value} ->
      normalized_key = normalize_known_key(key)

      normalized_value =
        cond do
          MapSet.member?(@opaque_snapshot_keys, normalized_key) -> value
          MapSet.member?(@known_snapshot_key_set, normalized_key) -> atomize_known_keys(value)
          true -> value
        end

      {normalized_key, normalized_value}
    end)
  end

  defp atomize_known_keys(list) when is_list(list), do: Enum.map(list, &atomize_known_keys/1)
  defp atomize_known_keys(value), do: value

  defp normalize_known_key(key) when is_atom(key), do: key

  defp normalize_known_key(key) when is_binary(key) do
    Map.get(@known_snapshot_keys_by_name, key, key)
  end
end
