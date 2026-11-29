defmodule LLMDB.Snapshot.SlicesTest do
  use ExUnit.Case, async: true

  alias LLMDB.Snapshot
  alias LLMDB.Snapshot.Slices

  defp document(providers \\ providers()) do
    %{
      "version" => 2,
      "schema_version" => 1,
      "generated_at" => "2026-11-29T00:00:00Z",
      "providers" => providers
    }
    |> then(&Map.put(&1, "snapshot_id", Snapshot.snapshot_id(&1)))
  end

  defp providers do
    %{
      "beta" => %{"id" => "beta", "name" => "B \"quoted\" \\ {brace} [bracket]", "models" => %{}},
      "alpha" => %{
        "id" => "alpha",
        "name" => "Alpha",
        "models" => %{
          "m-1" => %{
            "id" => "m-1",
            "extra" => %{
              "note" => "a } in a string, and a \\\" too",
              "list" => [1, [2, %{"x" => nil}]]
            }
          },
          "m-2" => %{"id" => "m-2", "cost" => %{"input" => 1.5e-6}}
        }
      }
    }
  end

  defp collect(slices, opts \\ []) do
    Slices.reduce(slices, [], fn id, provider, acc -> [{id, provider} | acc] end, opts)
  end

  describe "open/1 and reduce/4" do
    test "reads every provider as the whole document decodes it, in sorted order" do
      document = document()

      for content <- [
            Jason.encode!(document),
            Jason.encode!(document, pretty: true),
            "\n " <> Snapshot.encode(document) <> " \n"
          ] do
        assert {:ok, slices} = Slices.open(content)
        assert Slices.provider_ids(slices) == ["alpha", "beta"]
        assert slices.header == Map.delete(document, "providers")

        assert {:ok, read, nil} = collect(slices)
        assert Enum.reverse(read) == Enum.sort(document["providers"])
      end
    end

    test "computes the snapshot ID the whole document has" do
      document = document() |> Map.put("unhashed_extra", %{"kept" => [1, 2]})
      document = Map.put(document, "snapshot_id", Snapshot.snapshot_id(document))

      assert {:ok, slices} = Slices.open(Jason.encode!(document))
      assert {:ok, _read, id} = collect(slices, verify: true)
      assert id == document["snapshot_id"]
      assert id == Snapshot.snapshot_id(document)
    end

    test "computes the packaged snapshot's ID" do
      content = File.read!(LLMDB.Packaged.snapshot_path())

      assert {:ok, slices} = Slices.open(content)

      assert {:ok, count, id} =
               Slices.reduce(slices, 0, fn _id, _provider, n -> n + 1 end, verify: true)

      assert count == length(slices.providers)
      assert id == slices.header["snapshot_id"]
    end

    test "a changed byte changes the computed ID" do
      content = document() |> Jason.encode!() |> String.replace("Alpha", "Alphb")

      assert {:ok, slices} = Slices.open(content)
      assert {:ok, _read, id} = collect(slices, verify: true)
      assert id != slices.header["snapshot_id"]
    end

    test "a document with no providers" do
      assert {:ok, slices} = Slices.open(Jason.encode!(document(%{})))
      assert {:ok, [], id} = collect(slices, verify: true)
      assert id == slices.header["snapshot_id"]
    end
  end

  describe "what it leaves to the whole-document reader" do
    test "other document shapes" do
      nested = document()

      for document <- [
            Map.put(nested, "schema_version", Snapshot.sparse_schema_version()),
            Map.put(nested, "version", 1),
            Map.delete(nested, "generated_at"),
            Map.delete(nested, "providers"),
            Map.put(nested, "providers", []),
            %{"providers" => [], "models" => []},
            [nested]
          ] do
        assert Slices.open(Jason.encode!(document)) == :unsupported
      end
    end

    test "content that is not exactly one JSON object" do
      content = Jason.encode!(document())

      for changed <- [
            "",
            "   ",
            content <> "x",
            content <> ",",
            content <> content,
            binary_part(content, 0, byte_size(content) - 1),
            binary_part(content, 0, div(byte_size(content), 2)),
            String.replace(content, ~s("version":2), ~s("version" 2)),
            String.replace(content, ~s("schema_version":1,), ~s("schema_version":1)),
            String.replace(content, ~s("version":2), ~s(version:2)),
            <<0xFF>> <> content
          ] do
        assert changed != content
        assert Slices.open(changed) == :unsupported
      end
    end

    test "a key named twice, in the document or among the providers" do
      assert Slices.open(~s({"version":2,"version":2,"generated_at":null,"providers":{}})) ==
               :unsupported

      assert Slices.open(
               ~s({"version":2,"generated_at":null,"providers":{"a":{"id":"a"},"a":{"id":"a"}}})
             ) ==
               :unsupported

      assert Slices.open(~s({"version":2,"generated_at":null,"providers":{},"providers":{}})) ==
               :unsupported
    end

    test "a provider that is not an object, or doesn't decode" do
      for provider <- [~s("text"), "3", "[]", ~s({"id": tru}), ~s({"id":"a",})] do
        content = ~s({"version":2,"generated_at":null,"providers":{"a":#{provider}}})

        case Slices.open(content) do
          :unsupported -> :ok
          {:ok, slices} -> assert collect(slices) == :unsupported
        end
      end
    end
  end
end
