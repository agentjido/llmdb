---
modules:
  - LLMDB
---

# Select the first eligible model

## Purpose

Keep model selection consistent with the candidate list.

## Obligations

### llmdb.selection.I1 — Select the first eligible model

- **scope:** `LLMDB.select/1`
- **must:** Select the first eligible candidate. Return `{:error, :no_match}` when the provider has no model with the required capability.
- **kind:** functional
- **status:** active
- **test:** [Contract test](../proofs/selection_contract_test.exs)
