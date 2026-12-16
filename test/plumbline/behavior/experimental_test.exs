defmodule Plumbline.Behavior.ExperimentalTest do
  use ExUnit.Case, async: true

  alias LLMDB.Build.Normalize
  alias LLMDB.Enrich.Flex

  @tag obligation: "llmdb.experimental.I1", scenario: "nested_list"
  test "normalization converts keys only inside :experimental" do
    extra = %{experimental: %{tiers: [%{quota: %{daily: 12}}]}, billing: %{currency: "USD"}}
    model = %{id: "swift", provider: :azure, extra: extra}

    assert [result] = Normalize.normalize_models([model])

    assert result.extra == %{
             experimental: %{"tiers" => [%{"quota" => %{"daily" => 12}}]},
             billing: %{currency: "USD"}
           }
  end

  @tag obligation: "llmdb.flex.I1", scenario: "versioned_policy"
  test "Flex reads string keys under :experimental without a normalization pass" do
    policy = %{
      "supported" => true,
      "models" => %{"swift" => "2026-09"},
      "constraints" => %{"region" => "west"}
    }

    provider = %{id: :azure, extra: %{experimental: %{"modes" => %{"flex" => policy}}}}
    model = %{id: "swift", provider: :azure, extra: %{}}

    assert [result] = Flex.enrich_models([provider], [model])

    assert get_in(result.extra, [:experimental, "modes", "flex"]) == %{
             "supported" => true,
             "constraints" => %{"region" => "west", "model_version" => "2026-09"}
           }
  end
end
