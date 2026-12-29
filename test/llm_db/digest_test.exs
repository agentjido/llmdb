defmodule LLMDB.DigestTest do
  use ExUnit.Case, async: true

  alias LLMDB.{Digest, Loader, Snapshot}

  # The eager forms the streamed digests replace. A digest must keep hashing the
  # bytes `term_to_binary/1` produces for these, or every published snapshot ID
  # stops verifying.
  defmodule Reference do
    def snapshot_id(payload), do: payload |> snapshot_term() |> hash()
    def loader_digest(catalog), do: catalog |> loader_term() |> hash()

    defp hash(term) do
      term
      |> :erlang.term_to_binary()
      |> then(&:crypto.hash(:sha256, &1))
      |> Base.encode16(case: :lower)
    end

    defp snapshot_term(value) when is_map(value) do
      entries =
        value
        |> Enum.map(fn {key, nested} -> {key, snapshot_term(nested)} end)
        |> Enum.sort_by(fn {key, _nested} -> key end)

      {:map, entries}
    end

    defp snapshot_term(value) when is_list(value), do: {:list, Enum.map(value, &snapshot_term/1)}
    defp snapshot_term(value), do: value

    defp loader_term(%Regex{source: source, opts: opts}) do
      {:llm_db_digest_regex, source, loader_term(opts)}
    end

    defp loader_term(term) when is_map(term) do
      entries =
        term
        |> Map.to_list()
        |> Enum.map(fn {key, value} -> {loader_term(key), loader_term(value)} end)
        |> Enum.sort_by(fn {key, _value} -> :erlang.term_to_binary(key) end)

      {:llm_db_digest_map, entries}
    end

    defp loader_term(term) when is_list(term),
      do: {:llm_db_digest_list, Enum.map(term, &loader_term/1)}

    defp loader_term(term) when is_tuple(term) do
      {:llm_db_digest_tuple, term |> Tuple.to_list() |> Enum.map(&loader_term/1)}
    end

    defp loader_term(term), do: term
  end

  # Every fanout: the default, which encodes each model as one leaf, and zero,
  # which walks every map, list and tuple node by node.
  @fanouts [Digest.fanout(), 0]

  describe "Snapshot.snapshot_id/1" do
    test "hashes what the eager canonical form hashed" do
      for document <- documents() do
        assert Snapshot.snapshot_id(document) == Reference.snapshot_id(payload(document))
      end
    end

    test "still verifies the packaged snapshot" do
      document = packaged_document()

      assert Snapshot.snapshot_id(document) == document["snapshot_id"]
    end

    test "hashes generated documents as the eager form did, at every fanout" do
      for seed <- 1..200, fanout <- @fanouts do
        term = generate(seed, &generate_json_term/1)

        assert Digest.sha256(term, &Snapshot.__digest_node__(&1, fanout)) ==
                 Reference.snapshot_id(term),
               "seed #{seed}, fanout #{fanout}: #{inspect(term, limit: 30)}"
      end
    end
  end

  describe "Loader.compute_digest/4" do
    test "hashes what the eager canonical form hashed" do
      snapshot = LLMDB.Test.CatalogCache.packaged_catalog()
      runtime = LLMDB.Runtime.compile(provider_ids: Enum.map(snapshot.providers, & &1.id))

      semantic_catalog = %{
        version: 2,
        providers: Enum.sort_by(snapshot.providers, & &1.id),
        models: Enum.sort_by(snapshot.base_models, &{&1.provider, &1.id}),
        filters: runtime.filters,
        prefer: runtime.prefer,
        source: %{source_generated_at: nil, source_snapshot_id: nil}
      }

      assert Loader.compute_digest(snapshot.providers, snapshot.base_models, runtime) ==
               Reference.loader_digest(semantic_catalog)
    end

    test "hashes generated terms, tuples and regexes included, as the eager form did, at every fanout" do
      for seed <- 1..200, fanout <- @fanouts do
        term = generate(seed, &generate_term/1)

        assert Digest.sha256(term, &Loader.__digest_node__(&1, fanout)) ==
                 Reference.loader_digest(term),
               "seed #{seed}, fanout #{fanout}: #{inspect(term, limit: 30)}"
      end
    end
  end

  describe "the external term format's one non-compositional shape" do
    test "a list of bytes hashes as STRING_EXT, as a longer or a mixed list does not" do
      lists = [
        [],
        [1, 2, 3],
        [0, 255],
        [256],
        [1, :a],
        [1.0],
        List.duplicate(7, 65_535),
        List.duplicate(7, 65_536)
      ]

      for list <- lists do
        assert Digest.sha256(list, &Snapshot.__digest_node__(&1, 0)) ==
                 Reference.snapshot_id(list)

        assert Digest.sha256(list, &Loader.__digest_node__(&1, 0)) ==
                 Reference.loader_digest(list)
      end
    end

    test "a document larger than one hash chunk hashes the same at every fanout" do
      document =
        Map.new(1..20_000, fn i ->
          {"key-#{i}", %{"value" => String.duplicate("x", 100), "n" => i}}
        end)

      for fanout <- @fanouts do
        assert Digest.sha256(document, &Snapshot.__digest_node__(&1, fanout)) ==
                 Reference.snapshot_id(document)
      end
    end
  end

  defp documents do
    [
      %{},
      %{"a" => 1},
      %{"b" => %{"d" => [1, 2, 3], "c" => nil}, "a" => [%{}, [], "", 1.5, true]},
      %{"providers" => %{"p" => %{"models" => %{"m" => %{"cost" => %{"input" => 0.000001}}}}}},
      Map.take(packaged_document(), ["providers", "version", "schema_version"])
    ]
  end

  # What `Snapshot.snapshot_id/1` hashes of a document: string keys, the
  # excluded keys gone.
  defp payload(document) do
    document
    |> Map.new(fn {key, value} -> {to_string(key), value} end)
    |> Map.drop(["snapshot_id", "generated_at", "captured_at", "integration_suite_version"])
  end

  defp packaged_document do
    LLMDB.Packaged.snapshot_path() |> File.read!() |> Jason.decode!()
  end

  defp generate(seed, generator) do
    :rand.seed(:exsss, {seed, seed, seed})
    generator.(4)
  end

  # Terms a JSON document decodes to.
  defp generate_json_term(0), do: generate_scalar()

  defp generate_json_term(depth) do
    case :rand.uniform(4) do
      1 ->
        Map.new(1..:rand.uniform(4), fn _ -> {generate_key(), generate_json_term(depth - 1)} end)

      2 ->
        Enum.map(1..:rand.uniform(4), fn _ -> generate_json_term(depth - 1) end)

      3 ->
        Enum.map(1..:rand.uniform(4), fn _ -> :rand.uniform(256) - 1 end)

      4 ->
        generate_scalar()
    end
  end

  # Terms a runtime configuration can hold: atoms, tuples, regexes too.
  defp generate_term(0), do: generate_scalar()

  defp generate_term(depth) do
    case :rand.uniform(7) do
      1 -> Map.new(1..:rand.uniform(4), fn _ -> {generate_term(1), generate_term(depth - 1)} end)
      2 -> Enum.map(1..:rand.uniform(4), fn _ -> generate_term(depth - 1) end)
      3 -> Enum.map(1..:rand.uniform(4), fn _ -> :rand.uniform(256) - 1 end)
      4 -> List.to_tuple(Enum.map(1..:rand.uniform(4), fn _ -> generate_term(depth - 1) end))
      5 -> ~r/gpt-4.*/i
      6 -> Enum.random([:openai, :anthropic, nil, true, false])
      7 -> generate_scalar()
    end
  end

  defp generate_key, do: Enum.random(["a", "b", "id", "models", "ünïcode", ""])

  defp generate_scalar do
    case :rand.uniform(6) do
      1 -> :rand.uniform(1_000_000) - 500_000
      2 -> :rand.uniform() * 100
      3 -> Enum.random(["", "s", "gpt-4o", String.duplicate("long", 100)])
      4 -> nil
      5 -> Enum.random([true, false])
      6 -> :rand.uniform(256) - 1
    end
  end
end
