defmodule LLMDB.ProviderRegistrySourceTest do
  use ExUnit.Case, async: true

  alias LLMDB.Generated.ProviderRegistry.Source

  setup do
    history = write_history!([])
    on_exit(fn -> File.rm!(history) end)
    %{history: history}
  end

  test "loads bounded provider atoms from validated input names", %{history: history} do
    assert {[{"registry_test_provider", :registry_test_provider}], []} =
             Source.from_inputs!(["registry_test_provider"], history)
  end

  test "fails closed when the trusted CDB is absent or malformed" do
    missing = Path.join(System.tmp_dir!(), "missing-#{System.unique_integer([:positive])}.cdb")
    assert {:error, :enoent} = Source.from_catalog(missing)
    malformed = write_json!(%{"not_providers" => %{}})
    on_exit(fn -> File.rm!(malformed) end)
    assert {:error, {:invalid_cdb, _}} = Source.from_catalog(malformed)
  end

  test "rejects unsafe IDs before creating provider atoms", %{history: history} do
    unsafe_id = "unsafe provider #{System.unique_integer([:positive])}"

    assert_raise ArgumentError, ~r/invalid provider ID/, fn ->
      Source.from_inputs!([unsafe_id], history)
    end

    assert_raise ArgumentError, fn -> String.to_existing_atom(unsafe_id) end
  end

  test "caps the number of provider atoms compiled from the trusted artifact", %{history: history} do
    providers = Enum.map(0..2_048, &"provider_#{&1}")

    assert_raise ArgumentError, ~r/2048-provider limit/, fn ->
      Source.from_inputs!(providers, history)
    end
  end

  test "loads historical providers separately and counts their union with current providers" do
    history_path = write_history!(["current_provider", "previous_provider"])
    on_exit(fn -> File.rm!(history_path) end)

    assert {current, historical} = Source.from_inputs!(["current_provider"], history_path)
    assert current == [{"current_provider", :current_provider}]
    assert historical == [{"previous_provider", :previous_provider}]

    other_ids = Enum.map(1..2_048, &"previous_provider_#{&1}")
    too_large = write_history!(other_ids)
    on_exit(fn -> File.rm!(too_large) end)

    assert_raise ArgumentError, ~r/2048-provider limit/, fn ->
      Source.from_inputs!(["current_provider"], too_large)
    end
  end

  test "checks all historical ID syntax before creating provider atoms" do
    provider = "historical_test_#{System.unique_integer([:positive])}"
    history_path = write_history!([provider, "invalid\n"])
    on_exit(fn -> File.rm!(history_path) end)

    assert_raise ArgumentError, ~r/invalid provider ID/, fn ->
      Source.from_inputs!([], history_path)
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
