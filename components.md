# LLMDB components

Use this map to find the public contract before you change a component.
Each component owns the behavior in its row. Its implementation can change
if the same inputs still give the documented results.

| Component | Responsibility |
| --- | --- |
| [`LLMDB`](guides/api-and-support-policy.md) | Look up an offer, select candidates and report the catalog revision. |
| [`LLMDB.Spec`](guides/model-spec-formats.md) | Parse and format provider and model identifiers. |
| [`LLMDB.Model`](guides/schema-system.md) | Validate a model and preserve its public fields. |
| [`LLMDB.Provider`](guides/schema-system.md) | Validate provider metadata and routing settings. |
| [`LLMDB.Pricing`](guides/pricing-and-billing.md) | Select the applicable rates for the supplied pricing context. |
| [`LLMDB.PackagedLookup`](guides/consumer-integration.md) | Resolve offline rows, aliases and installed offers from the verified index. |
| [`LLMDB.Snapshot`](guides/snapshot-formats.md) | Read, encode and verify the catalog snapshot in a source checkout. |
| [`LLMDB.Engine`](guides/sources-and-engine.md) | Combine and validate catalog inputs before the snapshot build. |

The API tests cover [LLMDB](test/plumbline/llmdb_test.exs),
[Model](test/plumbline/llmdb/model_test.exs),
[Provider](test/plumbline/llmdb/provider_test.exs) and
[Pricing](test/plumbline/llmdb/pricing_test.exs). Run `mix test test/plumbline`
on Elixir 1.20 before changing these modules. The [behavior tests](test/contracts/llmdb.obligations.md)
specify the results that callers depend on. Run `mix test test/contracts`
after you change lookup or selection. See the
[support policy](guides/api-and-support-policy.md) for the boundary between
the runtime package and the checkout tools.
