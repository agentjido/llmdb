---
name: verify-llm-metadata
description: >-
  Audit one LLM provider's llm_db metadata (model IDs, limits, prices, modalities,
  capabilities, lifecycle, aliases, endpoints) against public first-party evidence and
  report mismatches by source layer. Use when asked to audit, check, verify, validate or
  fix one provider's metadata. Not for adding one new model (use llmdb-add-model).
---

# Verify LLM Metadata

Do not use this skill for "add GPT-6.3 Luna to the catalog"; a single new offer goes
to [llmdb-add-model](../llmdb-add-model/SKILL.md).

## Mode

Exactly one provider per run; ask for one provider ID otherwise. Pick the mode from
the request and default to **audit**:

| Mode | Allowed |
|------|---------|
| audit (default) | Read files and public pages, write a report. No edits, branches, worktrees, pulls or PRs. |
| local fix (explicit request) | Edit source inputs and focused tests on the current branch. |
| PR (explicit request) | Local fix plus one commit and PR on a provider branch. |

In every mode: never commit `priv/llm_db/snapshot.json`, `priv/llm_db/providers/*.json`
or history, and never run `mix llm_db.pull` or refresh remote inputs unless the user
asked for a refresh ([snapshot ownership](../../../guides/snapshot-ownership.md)).
Use public first-party sources only; no secrets, paid accounts or private dashboards.

## Audit

1. Extract the provider stack:

   ```bash
   python3 .agents/skills/verify-llm-metadata/scripts/extract_provider_metadata.py <provider_id> --repo-root . --out tmp/<provider_id>-metadata.json
   ```

2. Read [the checklist](references/audit-checklist.md). For each disputed field
   record: effective value, source URL, observation date, provider scope (region,
   tier, API), normalized value and units, and a verdict: `verified`, `mismatch`,
   `conflicting` or `unavailable`. A missing or inaccessible model card is
   `unavailable`, never grounds for deletion.
3. Trace each mismatch to its layer: pinned cache (`priv/llm_db/upstream`,
   `priv/llm_db/remote`), importer in `lib/llm_db/sources/`, enrichment rule, or local
   TOML override ([source layers](../../../guides/sources-and-engine.md)). For prices,
   separate a fixed tier or discount from a changing rate ceiling, check both sides of
   each boundary (for example `input_tokens` ≤ 272000 and > 272000) against
   [the pricing contract](../../../test/contracts/features/pricing.feature), and leave
   ambiguous rates unchanged.
4. Report: `Provider: <id> | Result: verified / mismatches found / incomplete evidence`,
   counts per verdict, proposed edits grouped by layer with links, open decisions, and
   new offers handed to llmdb-add-model.

## Fix (only when authorized)

Change the layer named in the report plus one focused test per confirmed mismatch.
Leave `conflicting` and `unavailable` fields alone. Then report code verification
separately from audit evidence:

```bash
.agents/verify && .agents/summarize "$(ls -d tmp/agents/runs/*-verify-full | tail -1)"
git diff --exit-code -- priv/llm_db/snapshot.json priv/llm_db/history
```

## Batch

The helper runs one isolated worker per provider. Without `--execute` it only prints
the commands; it starts nothing, changes no Git state and contacts no provider.
`--execute` defaults to `--mode audit-only`: workers run read-only in this checkout and
no branch or worktree is created. Only `--mode pr --execute` creates provider worktrees.

```bash
python3 .agents/skills/verify-llm-metadata/scripts/provider_verification_loop.py --provider-set popular_core
```

## Worked example

Prompt: "Audit OpenAI pricing for the Healthcare models. Don't change anything."

Decision: audit mode, no edits. The result below uses synthetic evidence to show one
case of each kind; local values are the current TOML.

```text
Provider: openai | Result: incomplete evidence
Checked 3 models / 9 price fields: 7 verified, 1 mismatch, 1 unavailable
- [P1] gpt-6.2-sol-healthcare output: local 10.0 (≤ 272K input) and 15.0 (> 272K),
  pricing page <date> lists both. verified on both sides of the boundary.
- [P1] <model> cache_read: pinned remote record has it, built record drops it. mismatch.
  Layer: source-transform (lib/llm_db/sources/openai.ex). Repair: map the field;
  focused test asserts the rate from a fixture record.
- [P3] gpt-6-astra-healthcare model card returns 403 anonymously. unavailable;
  entry kept, nothing deleted.
Edits proposed: 1 (source-transform). Open decisions: none. Files changed: none.
```
