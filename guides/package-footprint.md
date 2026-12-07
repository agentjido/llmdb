# Package Footprint

Hex ships a standalone CDB with finalized model and provider records.
The checked-in JSON remains the source for the CDB builder, NPM export, and
public catalog. The serialized integration workflow owns that source file.
See [Snapshot Ownership and Integration](snapshot-ownership.md).

Use the `offline` map in `maintainer/offline-catalog.json` to control which
offers and aliases ship in Hex. Set the exact provider and model ID to `true` to
include the offer or `false` to exclude it. With no entry, Hex includes offers
with `catalog_only: false`. An explicit entry affects only the Hex bundle.

The full snapshot, NPM export, and LLMCatalog keep these offers. Use
`mix llm_db.model.install albert:gpt-oss-120b` to add an excluded offer to your
app. The installed model keeps its `catalog_only` flag, which identifies
metadata without a supported execution contract.

## Opt-in sparse v2 comparison

The same 168-provider, 5,988-model catalog was encoded with the schema-v2 sparse
rules using `LLMDB.Snapshot.to_sparse/1`. The packaged and published default is
still v1; this comparison records the evidence for the opt-in format.

| Artifact | Compact v1 | Sparse v2 | Change from v1 |
| --- | ---: | ---: | ---: |
| Raw `snapshot.json` | 6,325,229 bytes | 5,264,366 bytes | -16.8% |
| Gzip (`gzip -n`) | 455,025 bytes | 430,800 bytes | -5.3% |

Sparse v2 omits only schema-enumerated provider/model nulls and defaults. See
[Snapshot Formats and Sparse v2 Rollout](snapshot-formats.md) for the exact
rules, integrity behavior, and packaged-default rollout gate.

## Standalone CDB

The CDB stores shared terms in a dictionary and compresses model records
individually with DEFLATE. A normal lookup reads one model record. Use
`wc -c priv/llm_db/catalog.cdb` after `mix compile` to measure the installed
catalog and `mix hex.build` to measure the full archive.

## Hex package manifest

The package deliberately includes:

- `lib` and `mix.exs` for runtime code, consumer Mix tasks, and the
  entry points for checkout-only commands;
- `priv/llm_db/catalog.cdb` for offline catalog use;
- `config` for package defaults;
- `guides`, `README.md`, and `CHANGELOG.md` for HexDocs and release history;
- `LICENSE` for licensing.

The source checkout includes maintainer configuration, provider adapters, and
catalog, history, SQLite, and npm build commands in `maintainer/`. Hex retains
the task names and directs callers to the source checkout. Hex also excludes the contributor instructions
(`AGENTS.md`, `usage-rules.md`) and the repository formatter configuration
(`.formatter.exs`).
