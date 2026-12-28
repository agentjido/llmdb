Code.require_file("maintainer/checks/catalog.exs", __DIR__)

# Each reviewed obligation case names one test by its obligation and scenario
# tags. A deleted or renamed test leaves its case visibly unmet. The pricing
# cases are the scenarios in test/contracts/features/pricing.feature, which
# :jido checks on its own.
cases = [
  # Exact lookup returns the row whose provider and canonical ID match the input.
  {"llmdb.lookup.I2", "test/plumbline/behavior/catalog_test.exs",
   ["alias_only", "regional_collision"]},
  # Return the source revision of the matching bundled row when requested.
  {"llmdb.revision.I2", "test/plumbline/behavior/catalog_test.exs",
   ["base_after_filter", "missing_row"]},
  # Select the first visible candidate that meets the query, or return {:error, :no_match}.
  {"llmdb.selection.I2", "test/plumbline/behavior/catalog_test.exs",
   ["preferred_chat", "denied_chat"]},
  # Keep the :experimental key and convert only the keys inside it to strings.
  {"llmdb.experimental.I1", "test/plumbline/behavior/experimental_test.exs", ["nested_list"]},
  # Apply the provider's versioned Flex policy to the selected model.
  {"llmdb.flex.I1", "test/plumbline/behavior/experimental_test.exs", ["versioned_policy"]},
  # Bedrock models with reasoning enabled inherit missing reasoning data from native Claude.
  {"llmdb.hosted_reasoning.I1", "test/plumbline/behavior/reasoning_test.exs",
   ["map", "validated_model"]}
]

obligations =
  for id <- ["llmdb.lookup.I1", "llmdb.revision.I1", "llmdb.selection.I1", "llmdb.tariff.I1"] do
    {String.to_atom(id), [tags: [obligation: id]]}
  end

scenarios =
  for {id, file, names} <- cases, name <- names do
    {String.to_atom("#{id}.#{name}"), [file: file, tags: [obligation: id, scenario: name]]}
  end

performance = [
  load: [file: "test/perf/catalog_test.exs", tag: :load],
  bench: [file: "test/perf/catalog_test.exs", tag: :bench]
]

# :jido keeps the component map and performance suites as goals. This project
# requires the performance suites and has no component map.
defmodule LLMDB.Standard do
  @moduledoc false
  alias Plumbline.Check

  def checks(opts) do
    for entry <- Plumbline.Standards.Jido.checks(opts),
        not match?(%Check{id: "goals.inventory.components"}, entry) do
      case entry do
        %Check{id: "goals.inventory." <> name} = check ->
          provider = {Plumbline.Plugins.Inventory, []}
          %{check | id: "inventory." <> name, required: true, metadata: %{provider: provider}}

        entry ->
          entry
      end
    end
  end
end

[
  LLMDB.Standard,
  LLMDB.Checks.Catalog,
  {:test_suite, obligations ++ scenarios ++ performance}
]
