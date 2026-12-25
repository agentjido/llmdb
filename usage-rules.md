# LLMDB usage rules

Use the `LLMDB` module from the `llm_db` package for offline model metadata.
Keep `priv/llm_db/catalog.cdb` in the application release. A normal lookup
reads the packaged index on first use. It needs no network, API key or
startup task.

## Find a model

Use a qualified ID for an ordinary lookup. Use a tuple when a model ID
contains a slash, colon or `@`. Pass provider names from external input
as strings. Never call `String.to_atom/1` on user input.

```elixir
iex> {:ok, model} = LLMDB.model({"openai", "gpt-6.2-sol"})
iex> {model.provider, model.id}
{:openai, "gpt-6.2-sol"}
iex> LLMDB.model(:openai, "missing-example-model")
{:error, :not_found}
```

Handle `{:error, reason}` in application code. Use `LLMDB.provider/1`
for one provider and `LLMDB.models/1` to enumerate its model structs.
Both accept a provider atom or an external provider name string, such as
`LLMDB.provider("openai")`. A string never creates an atom: an unknown name
returns `{:error, :not_found}` from `provider/1` and `[]` from `models/1`.
For a single row, call `LLMDB.model/1` directly.

## Keep a stable reference

An alias can change its target. Resolve a name with `model/2` in the loaded
catalog. Then use the canonical ID with `match: :exact` to get that row's
source revision. Store the provider, canonical ID, and revision together.
This also works for installed offers.

```elixir
iex> {:ok, model} = LLMDB.model(:anthropic, "claude-haiku-4.5")
iex> {:ok, row, revision} = LLMDB.model(model.provider, model.id, match: :exact, with_revision: true)
iex> {row.id, is_binary(revision.snapshot_id)}
{"claude-haiku-4-5-20251001", true}
```

Use `catalog: :base` to read only the bundled index. The default
`catalog: :loaded` includes installed offers and the active view.

```elixir
iex> options = [match: :exact, catalog: :base, with_revision: true]
iex> {:ok, row, revision} = LLMDB.model(:openai, "gpt-6.2-sol", options)
iex> {row.id, revision == LLMDB.loaded_catalog_revision()}
{"gpt-6.2-sol", true}
```

An installed offer can have a different revision from the bundled index.
For request routing, use `LLMDB.model(spec, request: true)`. Send the
returned row's `provider_model_id` when it is set and its `id` otherwise.
Keep the canonical ID from an ordinary lookup for storage.

## Select an eligible offer

Use `scope` to restrict a query to one provider. Use `prefer` to order
providers. Specify the required capabilities and handle an empty result.

```elixir
iex> opts = [scope: :openai, require: [chat: true]]
iex> [first | _] = LLMDB.candidates(opts)
iex> LLMDB.select(opts) == {:ok, first}
true
```

- Use `LLMDB.allowed?/1` to check visibility in the loaded catalog.
- Check `catalog_only`, lifecycle status, `provider.runtime` and
  `model.execution` before routing a request. A row can describe a retired
  model or an offer with no execution adapter.
- Use canonical IDs in allow and deny filters. An explicit
  `LLMDB.load/1` builds a shared view and returns `{:ok, snapshot}` or
  `{:error, reason}`. Avoid changing that view per request. Serialize tests
  that change the view and restore the previous settings.

## Resolve pricing

Supply the requested meters and confirmed request context to
`LLMDB.Pricing.resolve/2`. The caller applies the returned rates to usage.
If the context is incomplete or rates overlap, report the error. Never
substitute a zero price. This example uses a synthetic rate.

```elixir
iex> rate = %{id: "token.input", kind: "token", unit: "token", per: 1_000_000, rate: 2}
iex> example = %{pricing: %{currency: "USD", components: [rate]}}
iex> {:ok, price} = LLMDB.Pricing.resolve(example, meters: ["input_tokens"], context: %{})
iex> {price.currency, price.rates["input_tokens"].per}
{"USD", 1000000}
```

## Change the available data

- Update the dependency to use a newer bundled catalog.
- `LLMDB.fetch_model/2` makes an explicit HTTP request for metadata.
  It leaves the local index unchanged.
- To add an exact offer for offline use, set
  `config :llm_db, installed_models: :your_app` and run
  `mix llm_db.model.install provider:model` in that application. Review the
  new file in `priv/llm_db/models/` and include it in the next build.
  Remove duplicate definitions when the bundled catalog gains the offer.
- Pull, build, history and publication tasks require a source checkout.
  See the [support policy](guides/api-and-support-policy.md) and
  [pricing guide](guides/pricing-and-billing.md) for details.
