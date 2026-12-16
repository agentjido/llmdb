defmodule LLMDB.Snapshot.SQLite do
  @moduledoc false

  alias LLMDB.{Loader, Snapshot}
  alias LLMDB.History.Reader
  alias LLMDB.Snapshot.SQLite.History

  @schema_version 1
  @application_id 0x4C4C4D44
  @count_names [:providers, :offers, :aliases, :capabilities, :revisions, :events, :lineage]
  @capabilities [
    chat: [:chat],
    embeddings: [:embeddings],
    rerank: [:rerank],
    reasoning: [:reasoning, :enabled],
    tool_calls: [:tools, :enabled],
    streaming: [:streaming, :text]
  ]

  @doc false
  @spec build(Path.t(), Path.t(), Path.t()) ::
          {:ok,
           %{
             path: Path.t(),
             snapshot_id: String.t(),
             history_id: String.t(),
             counts: map(),
             schema_version: pos_integer(),
             sha256: String.t(),
             bytes: non_neg_integer()
           }}
          | {:error, term()}
  def build(snapshot_path, history_dir, output_path) do
    snapshot_path = Path.expand(snapshot_path)
    output_path = Path.expand(output_path)

    with :ok <- validate_output(output_path, snapshot_path),
         {:ok, sqlite} <- sqlite_executable(),
         {:ok, %{"providers" => providers} = snapshot} when is_map(providers) <-
           Snapshot.read(snapshot_path, integrity_policy: :strict),
         {:ok, catalog} <-
           Loader.load_document(snapshot, allow: :all, deny: %{}, custom: %{}, prefer: []),
         {:ok, raw} <- raw_rows(providers, catalog),
         {:ok, history} <- History.read(history_dir, snapshot) do
      write_artifact(sqlite, output_path, snapshot, catalog, raw, history)
    else
      {:error, _} = error -> error
      {:ok, _} -> {:error, :nested_snapshot_required}
    end
  rescue
    exception in File.Error -> {:error, exception}
  end

  defp validate_output(output, input) do
    if output != input and Path.extname(output) in [".sqlite", ".sqlite3"] do
      :ok
    else
      {:error, :invalid_sqlite_output_path}
    end
  end

  defp sqlite_executable do
    case System.find_executable("sqlite3") do
      nil -> {:error, :sqlite3_unavailable}
      sqlite -> {:ok, sqlite}
    end
  end

  defp raw_rows(providers, catalog) do
    raw_providers =
      Map.new(providers, fn {key, body} -> {body["id"] || key, Map.delete(body, "models")} end)

    rows =
      for {provider_key, provider} <- providers,
          {source_id, model} <- provider["models"] do
        {{provider["id"] || provider_key, model["id"] || source_id}, {source_id, model}}
      end

    models = Map.new(rows)
    effective_keys = Map.keys(catalog.models_by_key) |> MapSet.new(&string_key/1)
    provider_keys = MapSet.new(catalog.providers, &Atom.to_string(&1.id))

    if map_size(models) == length(rows) and MapSet.new(Map.keys(models)) == effective_keys and
         map_size(raw_providers) == map_size(providers) and
         MapSet.new(Map.keys(raw_providers)) == provider_keys do
      {:ok, %{providers: raw_providers, models: models}}
    else
      {:error, :snapshot_catalog_identity_mismatch}
    end
  end

  defp write_artifact(sqlite, output, snapshot, catalog, raw, history) do
    directory = Path.dirname(output)
    suffix = :crypto.strong_rand_bytes(12) |> Base.url_encode64(padding: false)
    staging = Path.join(directory, ".llmdb-sqlite-#{suffix}")

    with :ok <- File.mkdir_p(directory),
         :ok <- File.mkdir(staging) do
      try do
        database = Path.join(staging, "catalog.sqlite")
        counts = write_script!(staging, snapshot, catalog, raw, history)

        with {:ok, _} <- command(sqlite, ["catalog.sqlite", ".read catalog.sql"], cd: staging),
             :ok <-
               verify_database(sqlite, database, snapshot["snapshot_id"], history.hash, counts),
             :ok <- File.chmod(database, 0o444),
             bytes = File.stat!(database).size,
             digest = file_sha256(database),
             :ok <- File.rename(database, output) do
          {:ok,
           %{
             path: output,
             snapshot_id: snapshot["snapshot_id"],
             history_id: history.hash,
             counts: Map.new(Enum.zip(@count_names, counts)),
             schema_version: @schema_version,
             sha256: digest,
             bytes: bytes
           }}
        end
      after
        File.rm_rf(staging)
      end
    end
  end

  defp write_script!(staging, snapshot, catalog, raw, history) do
    File.open!(Path.join(staging, "catalog.sql"), [:write, :binary, :delayed_write], fn file ->
      IO.binwrite(file, schema())

      insert(file, "catalog", [
        @schema_version,
        snapshot["snapshot_id"],
        snapshot["schema_version"],
        snapshot["generated_at"],
        history.hash,
        Snapshot.encode(history.meta)
      ])

      catalog.providers
      |> Enum.sort_by(& &1.id)
      |> Enum.each(fn provider ->
        id = Atom.to_string(provider.id)

        insert(file, "providers", [
          id,
          Snapshot.encode(Map.from_struct(provider)),
          Snapshot.encode(Map.fetch!(raw.providers, id))
        ])
      end)

      models = catalog.models_by_key |> Enum.sort_by(fn {key, _} -> string_key(key) end)

      {alias_count, capability_count} =
        Enum.reduce(models, {0, 0}, fn {{provider, id} = key, model}, {aliases, capabilities} ->
          provider_name = Atom.to_string(provider)
          {source_id, raw_model} = Map.fetch!(raw.models, string_key(key))

          insert(file, "offers", [
            provider_name,
            id,
            source_id,
            model.retired,
            Snapshot.encode(Map.from_struct(model)),
            Snapshot.encode(raw_model)
          ])

          alias_names = model.aliases |> Enum.uniq() |> Enum.sort()

          Enum.each(alias_names, fn name ->
            resolved = Map.fetch!(catalog.aliases_by_key, {provider, name}) == id
            insert(file, "aliases", [provider_name, name, id, resolved])
          end)

          enabled =
            Enum.filter(@capabilities, fn {name, path} ->
              capability_enabled?(name, get_in(model.capabilities || %{}, path))
            end)

          Enum.each(enabled, fn {name, _path} ->
            insert(file, "offer_capabilities", [Atom.to_string(name), provider_name, id])
          end)

          {aliases + length(alias_names), capabilities + length(enabled)}
        end)

      write_history(file, history)
      IO.binwrite(file, "COMMIT;\n")

      [
        length(catalog.providers),
        length(models),
        alias_count,
        capability_count,
        length(history.revisions),
        length(history.events),
        length(history.lineage)
      ]
    end)
  end

  defp write_history(file, history) do
    history.revisions
    |> Enum.with_index(1)
    |> Enum.each(fn {{record, observation}, index} ->
      insert(file, "revisions", [
        index,
        record["snapshot_id"],
        record["parent_snapshot_id"],
        record["captured_at"],
        Snapshot.encode(record),
        Snapshot.encode(observation)
      ])
    end)

    Enum.each(history.events, fn event ->
      [provider, model_id] = String.split(event["model_key"], ":", parts: 2)

      insert(file, "events", [
        event["event_id"],
        Map.fetch!(history.event_revisions, Reader.observation_key(event)),
        provider,
        model_id,
        event["lineage_key"],
        event["captured_at"],
        event["type"],
        Snapshot.encode(event)
      ])
    end)

    Enum.each(history.lineage, fn {provider, id, key, checkpoint_key} ->
      insert(file, "lineage", [provider, id, key, checkpoint_key])
    end)
  end

  defp string_key({provider, id}), do: {Atom.to_string(provider), id}

  defp capability_enabled?(:embeddings, value) when is_map(value), do: map_size(value) > 0
  defp capability_enabled?(_name, value), do: value == true

  defp file_sha256(path) do
    path
    |> File.stream!(64 * 1024)
    |> Enum.reduce(:crypto.hash_init(:sha256), &:crypto.hash_update(&2, &1))
    |> :crypto.hash_final()
    |> Base.encode16(case: :lower)
  end

  defp insert(file, table, values) do
    IO.binwrite(file, [
      "INSERT INTO ",
      table,
      " VALUES (",
      Enum.intersperse(Enum.map(values, &sql_value/1), ","),
      ");\n"
    ])
  end

  defp sql_value(nil), do: "NULL"
  defp sql_value(false), do: "0"
  defp sql_value(true), do: "1"
  defp sql_value(value) when is_integer(value), do: Integer.to_string(value)
  defp sql_value(value) when is_binary(value), do: ["CAST(X'", Base.encode16(value), "' AS TEXT)"]

  defp verify_database(sqlite, database, snapshot_id, history_id, counts) do
    with {:ok, "ok"} <- command(sqlite, ["-readonly", database, "PRAGMA integrity_check"]),
         {:ok, ""} <- command(sqlite, ["-readonly", database, "PRAGMA foreign_key_check"]),
         {:ok, json} <- command(sqlite, ["-readonly", database, check_sql()]),
         {:ok,
          [@schema_version, @application_id, @schema_version, ^snapshot_id, ^history_id | ^counts]} <-
           Jason.decode(json) do
      :ok
    else
      {:error, _} = error -> error
      _ -> {:error, :sqlite_verification_failed}
    end
  end

  defp command(sqlite, args, opts \\ []) do
    flags = ["-batch", "-bail", "-noheader", "-init", "/dev/null"]

    case System.cmd(sqlite, flags ++ args,
           stderr_to_stdout: true,
           cd: Keyword.get(opts, :cd, File.cwd!())
         ) do
      {output, 0} -> {:ok, String.trim(output)}
      {output, _status} -> {:error, {:sqlite3, String.trim(output)}}
    end
  end

  defp check_sql do
    """
    SELECT json_array(
      (SELECT user_version FROM pragma_user_version),
      (SELECT application_id FROM pragma_application_id),
      schema_version, snapshot_id, history_id,
      (SELECT count(*) FROM providers), (SELECT count(*) FROM offers),
      (SELECT count(*) FROM aliases), (SELECT count(*) FROM offer_capabilities),
      (SELECT count(*) FROM revisions), (SELECT count(*) FROM events),
      (SELECT count(*) FROM lineage)
    ) FROM catalog;
    """
  end

  defp schema do
    """
    PRAGMA application_id = #{@application_id};
    PRAGMA user_version = #{@schema_version};
    PRAGMA foreign_keys = on;
    BEGIN;
    CREATE TABLE catalog (
      schema_version INTEGER PRIMARY KEY CHECK(schema_version = #{@schema_version}),
      snapshot_id TEXT NOT NULL, source_schema_version INTEGER NOT NULL,
      source_generated_at TEXT, history_id TEXT NOT NULL,
      history_meta TEXT NOT NULL CHECK(json_valid(history_meta))
    );
    CREATE TABLE providers (
      id TEXT PRIMARY KEY, body TEXT NOT NULL CHECK(json_valid(body)),
      raw_body TEXT NOT NULL CHECK(json_valid(raw_body))
    ) WITHOUT ROWID;
    CREATE TABLE offers (
      provider TEXT NOT NULL REFERENCES providers(id), id TEXT NOT NULL, source_id TEXT NOT NULL,
      retired INTEGER NOT NULL CHECK(retired IN (0, 1)),
      body TEXT NOT NULL CHECK(json_valid(body)), raw_body TEXT NOT NULL CHECK(json_valid(raw_body)),
      PRIMARY KEY (provider, id)
    );
    CREATE INDEX offers_by_provider_and_retirement ON offers(provider, retired, id);
    CREATE TABLE aliases (
      provider TEXT NOT NULL, name TEXT NOT NULL, id TEXT NOT NULL,
      resolved INTEGER NOT NULL CHECK(resolved IN (0, 1)), PRIMARY KEY (provider, name, id),
      FOREIGN KEY (provider, id) REFERENCES offers(provider, id)
    ) WITHOUT ROWID;
    CREATE UNIQUE INDEX resolved_alias ON aliases(provider, name) WHERE resolved = 1;
    CREATE TABLE offer_capabilities (
      capability TEXT NOT NULL, provider TEXT NOT NULL, id TEXT NOT NULL,
      PRIMARY KEY (capability, provider, id),
      FOREIGN KEY (provider, id) REFERENCES offers(provider, id)
    ) WITHOUT ROWID;
    CREATE TABLE revisions (
      sequence INTEGER PRIMARY KEY, snapshot_id TEXT NOT NULL, parent_snapshot_id TEXT,
      captured_at TEXT NOT NULL, body TEXT NOT NULL CHECK(json_valid(body)),
      observation TEXT NOT NULL CHECK(json_valid(observation))
    );
    CREATE INDEX revisions_by_snapshot ON revisions(snapshot_id);
    CREATE TABLE events (
      id TEXT PRIMARY KEY, revision INTEGER NOT NULL REFERENCES revisions(sequence),
      provider TEXT NOT NULL, model_id TEXT NOT NULL, lineage_key TEXT NOT NULL,
      captured_at TEXT NOT NULL, kind TEXT NOT NULL, body TEXT NOT NULL CHECK(json_valid(body))
    );
    CREATE INDEX recent_events ON events(captured_at DESC, id DESC);
    CREATE INDEX events_by_lineage ON events(lineage_key, captured_at, id);
    CREATE INDEX events_by_model ON events(provider, model_id, captured_at, id);
    CREATE TABLE lineage (
      provider TEXT NOT NULL, id TEXT NOT NULL, lineage_key TEXT NOT NULL,
      checkpoint_lineage_key TEXT, PRIMARY KEY (provider, id)
    ) WITHOUT ROWID;
    """
  end
end
