defmodule LLMDB.Snapshot.SQLiteTest do
  use ExUnit.Case, async: true

  alias LLMDB.{History.Rebuilder, Loader, Snapshot, Snapshot.SQLite}

  @sqlite System.find_executable("sqlite3")
  @moduletag :tmp_dir
  if is_nil(@sqlite), do: @moduletag(skip: "requires the sqlite3 CLI")

  setup %{tmp_dir: dir} do
    earlier = snapshot(%{"old" => model("old")})

    current =
      snapshot(%{
        "other" =>
          model("other", %{
            "aliases" => ["shared"],
            "retired" => true,
            "capabilities" => %{"chat" => false, "embeddings" => %{"max_dimensions" => 1024}}
          }),
        "models/new'a" =>
          model("models/new'a", %{
            "aliases" => ["old", "shared"],
            "capabilities" => %{"chat" => true},
            "cost" => %{"input" => 0.25}
          })
      })

    snapshots = Map.new([earlier, current], &{&1["snapshot_id"], &1})
    previous_id = earlier["snapshot_id"]
    current_id = current["snapshot_id"]

    observations = [
      %{"snapshot_id" => previous_id, "captured_at" => "2026-11-01T08:00:00Z"},
      %{
        "snapshot_id" => current_id,
        "parent_snapshot_id" => previous_id,
        "captured_at" => "2026-11-02T08:00:00Z"
      }
    ]

    history_dir = Path.join(dir, "history")

    assert {:ok, %{events_written: 4}} =
             Rebuilder.rebuild(
               observations: observations,
               output_dir: history_dir,
               snapshot_loader: &Map.fetch(snapshots, &1)
             )

    snapshot_path = Path.join(dir, "snapshot.json")
    Snapshot.write!(snapshot_path, current)

    %{
      snapshot_path: snapshot_path,
      snapshot: current,
      history_dir: history_dir,
      output: Path.join(dir, "catalog.sqlite")
    }
  end

  test "exports exact offers, effective prices, aliases, revisions and lineage", context do
    %{snapshot_path: path, snapshot: source, history_dir: history, output: output} = context
    assert {:ok, manifest} = SQLite.build(path, history, output)
    assert manifest.schema_version == 1
    assert manifest.snapshot_id == source["snapshot_id"]
    assert manifest.bytes == File.stat!(output).size

    assert manifest.sha256 ==
             Base.encode16(:crypto.hash(:sha256, File.read!(output)), case: :lower)

    assert %{offers: 2, providers: 2, aliases: 3, revisions: 2, events: 4, lineage: 3} =
             manifest.counts

    assert {:ok, effective} = Loader.load_document(source, allow: :all, deny: %{}, custom: %{})
    model = effective.models_by_key[{:openai, "models/new'a"}]
    alias_winner = effective.aliases_by_key[{:openai, "shared"}]

    assert query(output, "SELECT id FROM providers ORDER BY id") == ["anthropic", "openai"]

    assert query(output, "SELECT body, raw_body FROM offers WHERE id = 'models/new''a'") == [
             %{
               "body" => Snapshot.encode(Map.from_struct(model)),
               "raw_body" =>
                 Snapshot.encode(source["providers"]["openai"]["models"]["models/new'a"])
             }
           ]

    assert query(output, "SELECT id FROM offers WHERE retired = 1") == ["other"]

    assert query(output, "SELECT id FROM aliases WHERE name = 'shared' AND resolved = 1") == [
             alias_winner
           ]

    assert query(output, "SELECT id FROM offer_capabilities WHERE capability = 'chat'") == [
             "models/new'a"
           ]

    assert query(output, "SELECT id FROM offers WHERE id = 'old'") == []

    assert query(output, """
           SELECT kind FROM events
           WHERE lineage_key = (SELECT lineage_key FROM lineage WHERE provider = 'openai' AND id = 'old')
           ORDER BY captured_at, id
           """) == ["introduced", "introduced", "removed"]

    assert query(output, "SELECT history_id FROM catalog") == [manifest.history_id]

    assert query(
             output,
             "SELECT id FROM offer_capabilities WHERE capability = 'embeddings' ORDER BY id"
           ) == ["other"]

    assert {:ok, rebuilt} = SQLite.build(path, history, output)
    assert rebuilt.sha256 == manifest.sha256
    assert rebuilt.history_id == manifest.history_id
  end

  test "preserves the prior output when the checkpoint or history is invalid", context do
    %{snapshot_path: path, history_dir: history, output: output} = context
    File.write!(output, "prior artifact")
    state_path = Path.join(history, Snapshot.history_state_filename())
    state = File.read!(state_path)

    state_path
    |> Snapshot.write!(Map.put(Jason.decode!(state), "to_snapshot_id", "wrong-revision"))

    assert {:error, {:history, {:checkpoint_revision_mismatch, _}}} =
             SQLite.build(path, history, output)

    assert File.read!(output) == "prior artifact"

    File.write!(state_path, state)
    index_path = Path.join(history, Snapshot.snapshot_index_filename())
    index = File.read!(index_path)
    [first, _latest] = Jason.decode!(index)["snapshots"]
    Snapshot.write!(index_path, %{"snapshots" => [first, 42]})

    assert {:error, {:history, :history_revision_index_mismatch}} =
             SQLite.build(path, history, output)

    assert File.read!(output) == "prior artifact"

    File.write!(index_path, index)
    File.write!(Path.join(history, "events/2026.ndjson"), "\nnot-json\n", [:append])

    assert {:error, {:history, _}} = SQLite.build(path, history, output)
    assert File.read!(output) == "prior artifact"
  end

  defp snapshot(models) do
    Snapshot.from_engine_snapshot(%{
      version: 2,
      generated_at: "2026-11-01T08:00:00Z",
      providers: %{
        "anthropic" => %{"id" => "anthropic", "name" => "Anthropic", "models" => %{}},
        "openai" => %{"id" => "openai", "name" => "OpenAI", "models" => models}
      }
    })
  end

  defp model(id, attrs \\ %{}), do: Map.merge(%{"id" => id, "provider" => "openai"}, attrs)

  defp query(path, sql) do
    {body, 0} =
      System.cmd(@sqlite || "sqlite3", ["-batch", "-bail", "-readonly", "-json", path, sql])

    case Jason.decode(body) do
      {:ok, [%{} = first | _] = rows} when map_size(first) == 1 ->
        Enum.map(rows, fn row -> row |> Map.values() |> hd() end)

      {:ok, rows} ->
        rows

      {:error, _} when body == "" ->
        []
    end
  end
end
