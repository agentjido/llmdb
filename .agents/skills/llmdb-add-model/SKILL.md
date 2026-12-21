---
name: llmdb-add-model
description: >-
  Add one provider's model offer to the llm_db catalog, or explain why no addition is
  needed, with its identity, prices and execution eligibility. Use when asked to add,
  catalog or "support" a specific provider/model ID. Not for auditing a whole provider
  (use verify-llm-metadata).
---

# Add an LLMDB model

One provider, one exact model ID. Adding a catalog entry is separate from making
it callable: a model can belong in the catalog even when no execution route is known.

Do not use this skill for "check whether our Anthropic prices are still right";
that is a provider audit for [verify-llm-metadata](../verify-llm-metadata/SKILL.md).

## Decide

1. **Start from evidence.** Require the provider ID, exact model ID, the operation the
   requester needs and a dated first-party source. Stop and report if the ID is not
   published by the provider; never guess one from a marketing name.
2. **Look for an existing offer.** Search `priv/llm_db/local/<provider>/`, the pinned
   caches and aliases, then confirm the bundled record and its revision:

   ```bash
   mix run -e 'IO.inspect(LLMDB.model(:google_vertex, "gemini-helium", match: :exact, catalog: :base, with_revision: true))'
   ```

   `match: :exact` matches only canonical IDs. A catalog alias (`aliases` in TOML) or
   an application alias in a consumer is not a new offer. The same ID under another
   provider is a separate offer with its own regions, access and billing; never merge
   them. If the exact pair already exists, the answer is "no addition", plus any
   field fixes handed to verify-llm-metadata.
3. **Pick the smallest source layer** ([source layers](../../../guides/sources-and-engine.md)).
   If a pinned upstream or remote record already carries the fact, trace its importer
   in `lib/llm_db/sources/` before adding an override. Otherwise add sparse TOML under
   `priv/llm_db/local/<provider>/`. If no existing field can express the fact, stop
   and describe the contract decision instead of inventing a field.
4. **Check the facts with units.** Limits, modalities, lifecycle, reasoning controls
   and prices ([pricing and billing](../../../guides/pricing-and-billing.md)), including
   both sides of any tier boundary. Record unknowns as unknown.
5. **Decide eligibility separately.** Set `catalog_only = true` and
   `[execution.<op>] supported = false` unless a first-party API reference documents the
   route for that exact ID. A model listing, price table or name is not a route.

## Verify

Edit only inputs and a focused test. Then:

```bash
.agents/preflight && .agents/verify --quick
.agents/summarize "$(ls -d tmp/agents/runs/*-verify-quick | tail -1)"
mix test test/llm_db/<focused>_test.exs
git diff --exit-code -- priv/llm_db/snapshot.json priv/llm_db/history
```

The tracked snapshot, history, releases and consumer repositories belong to the
serialized `main` workflow ([snapshot ownership](../../../guides/snapshot-ownership.md)).
Source edits and any PR need separate authorization.

## Return

Source paths, resolved `provider:model`, expected exact lookup, tests run with the
`summarize` verdict, unknown fields, and downstream work (for example ReqLLM routing)
listed separately.

## Worked example

Prompt: "Add Gemini Helium on Vertex; we already have it for Google."

Decision: `LLMDB.model(:google, "gemini-helium", match: :exact, catalog: :base,
with_revision: true)` and the same call for `:google_vertex` both return a record
with the bundled revision, from `priv/llm_db/local/google/gemini-helium.toml` and
`priv/llm_db/local/google_vertex/gemini-helium.toml`. Google has `generateContent`
routes and a free tier; Vertex is `catalog_only` with verified-enterprise access in
`global` and `us`. They share an ID and a context window, not an identity. Asked
again, the skill finds both and adds nothing.

Result:

```text
No addition: google_vertex:gemini-helium exists (catalog-only, no inferred route).
Lookup: {:ok, %LLMDB.Model{provider: :google_vertex, id: "gemini-helium", catalog_only: true}, %{snapshot_id: <id>}}
Regression: test/llm_db/gemini_helium_test.exs (both providers, Vertex has no execution)
Snapshot: git diff -- priv/llm_db/snapshot.json is empty
```

The same check on `openai:gpt-6.2-sol-healthcare` (#467) returns a catalog-only entry
with `execution.text.supported = false`; the result adds no route. A request for
`openai:gpt-6.2-sol-healthcare-preview`, which OpenAI does not publish, stops at step 1.
See the [Helium tests](../../../test/llm_db/gemini_helium_test.exs).
