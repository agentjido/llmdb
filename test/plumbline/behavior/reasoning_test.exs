defmodule Plumbline.Behavior.ReasoningTest do
  use ExUnit.Case, async: true

  alias LLMDB.Maintenance.Enrich
  @moduletag obligation: "llmdb.hosted_reasoning.I1"

  @host %{
    id: "us.claude-review-3",
    provider: :amazon_bedrock,
    capabilities: %{reasoning: %{enabled: true}},
    extra: %{canonical_model_id: "anthropic/claude-review-3"}
  }

  @tag scenario: "map"
  test "a Bedrock map inherits native reasoning data" do
    assert_inheritance(@host)
  end

  @tag scenario: "validated_model"
  test "a validated Bedrock model inherits native reasoning data and stays a struct" do
    assert %LLMDB.Model{} = assert_inheritance(LLMDB.Model.new!(@host))
  end

  defp assert_inheritance(host) do
    thinking = %{types: ["adaptive"]}
    effort = %{values: ["medium", "high"]}
    constraints = %{"adaptive" => %{"effort_values" => ["high"]}}

    native = %{
      id: "claude-review-3",
      provider: :anthropic,
      capabilities: %{reasoning: %{enabled: true, thinking: thinking, effort: effort}},
      extra: %{thinking_constraints: constraints}
    }

    assert [result, _] = Enrich.enrich_models([host, native])
    assert result.id == host.id
    assert result.capabilities.reasoning[:thinking] == thinking
    assert result.capabilities.reasoning[:effort] == effort
    assert result.extra[:thinking_constraints] == constraints
    result
  end
end
