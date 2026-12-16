---
modules:
  - LLMDB
---

# Preserve canonical model identity

## Purpose

Keep alias resolution separate from exact lookup.

## Obligations

### llmdb.lookup.I1 — Preserve canonical model identity

- **scope:** `LLMDB.model/3`
- **must:** Resolve an alias in a regular lookup and reject it in an exact lookup. Preserve slashes and colons in the canonical ID.
- **kind:** functional
- **status:** active
- **test:** [Contract test](../proofs/lookup_contract_test.exs)
