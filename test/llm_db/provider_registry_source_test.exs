defmodule LLMDB.ProviderRegistrySourceTest do
  use ExUnit.Case, async: true

  alias LLMDB.Generated.ProviderRegistry.Source

  setup do
    history = write_history!([])
    on_exit(fn -> File.rm!(history) end)
    %{history: history}
  end

  test "loads bounded provider atoms only from a trusted snapshot file", %{history: history} do
    path = write_json!(%{"providers" => %{"registry_test_provider" => %{}}})
    on_exit(fn -> File.rm!(path) end)

    assert {[{"registry_test_provider", :registry_test_provider}], [], nil} =
             Source.load_catalog!(path, history, nil)
  end

  test "fails closed when the trusted snapshot is absent or malformed", %{history: history} do
    missing = Path.join(System.tmp_dir!(), "missing-#{System.unique_integer([:positive])}.json")

    assert_raise File.Error, fn -> Source.load_catalog!(missing, history, nil) end

    malformed = write_json!(%{"not_providers" => %{}})
    on_exit(fn -> File.rm!(malformed) end)

    assert_raise KeyError, fn -> Source.load_catalog!(malformed, history, nil) end
  end

  test "rejects unsafe IDs before creating provider atoms", %{history: history} do
    unsafe_id = "unsafe provider #{System.unique_integer([:positive])}"
    path = write_json!(%{"providers" => %{unsafe_id => %{}}})
    on_exit(fn -> File.rm!(path) end)

    assert_raise ArgumentError, ~r/invalid provider ID/, fn ->
      Source.load_catalog!(path, history, nil)
    end

    assert_raise ArgumentError, fn -> String.to_existing_atom(unsafe_id) end
  end

  test "caps the number of provider atoms compiled from the trusted artifact", %{history: history} do
    providers = Map.new(0..2_048, &{"provider_#{&1}", %{}})
    path = write_json!(%{"providers" => providers})
    on_exit(fn -> File.rm!(path) end)

    assert_raise ArgumentError, ~r/2048-provider limit/, fn ->
      Source.load_catalog!(path, history, nil)
    end
  end

  test "loads historical providers separately and counts their union with current providers" do
    snapshot_path = write_json!(%{"providers" => %{"current_provider" => %{}}})
    history_path = write_history!(["current_provider", "previous_provider"])
    on_exit(fn -> Enum.each([snapshot_path, history_path], &File.rm!/1) end)

    assert {current, historical, nil} = Source.load_catalog!(snapshot_path, history_path, nil)
    assert current == [{"current_provider", :current_provider}]
    assert historical == [{"previous_provider", :previous_provider}]

    other_ids = Enum.map(1..2_048, &"previous_provider_#{&1}")
    too_large = write_history!(other_ids)
    on_exit(fn -> File.rm!(too_large) end)

    assert_raise ArgumentError, ~r/2048-provider limit/, fn ->
      Source.load_catalog!(snapshot_path, too_large, nil)
    end
  end

  test "checks all historical ID syntax before creating provider atoms" do
    snapshot_path = write_json!(%{"providers" => %{}})
    provider = "historical_test_#{System.unique_integer([:positive])}"
    history_path = write_history!([provider, "invalid\n"])
    on_exit(fn -> Enum.each([snapshot_path, history_path], &File.rm!/1) end)

    assert_raise ArgumentError, ~r/invalid provider ID/, fn ->
      Source.load_catalog!(snapshot_path, history_path, nil)
    end

    assert_raise ArgumentError, fn -> String.to_existing_atom(provider) end
  end

  defp write_history!(providers) do
    write_json!(%{
      "version" => 1,
      "sources" => [%{"snapshot_id" => String.duplicate("a", 64), "provider_ids" => providers}]
    })
  end

  defp write_json!(document) do
    path =
      Path.join(
        System.tmp_dir!(),
        "llmdb-registry-source-#{System.unique_integer([:positive])}.json"
      )

    File.write!(path, Jason.encode!(document))
    path
  end
end
