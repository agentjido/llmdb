---
modules:
  - LLMDB
---

# Offline catalog obligations

The [support policy](../../guides/api-and-support-policy.md) defines which
results callers can rely on. Keep these IDs stable. Run the
[contract tests](llmdb_test.exs) with `mix test test/contracts`.

### llmdb.lookup.I1

- **must:** Resolve an alias in a regular lookup and reject it in an exact lookup. Preserve slashes and colons in the canonical ID.

### llmdb.revision.I1

- **must:** Return the revision of the bundled row with an exact base lookup. Return `{:error, :not_found}` for a missing row.

### llmdb.selection.I1

- **must:** Select the first eligible candidate. Return `{:error, :no_match}` when the provider has no model with the required capability.
