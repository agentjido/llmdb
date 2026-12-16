---
modules:
  - LLMDB
---

# Return the matching revision

## Purpose

Let callers identify the catalog that supplied a model.

## Obligations

### llmdb.revision.I1 — Return the matching revision

- **scope:** `LLMDB.model/3`
- **must:** Return the revision of the bundled row with an exact base lookup. Return `{:error, :not_found}` for a missing row.
- **kind:** functional
- **status:** active
- **test:** [Contract test](../proofs/revision_contract_test.exs)
