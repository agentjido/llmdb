# Package Footprint

Hex ships a standalone CDB with finalized model and provider records.
The compiler reads the checked-out source layers. The integration workflow
maintains the JSON export for npm and the public catalog.
See [Snapshot Ownership and Integration](snapshot-ownership.md).

The Hex index includes all providers, offers and aliases from the same
snapshot as npm and LLMCatalog. Retired and catalog-only entries remain
available for lookup. Check the lifecycle and execution metadata before
you send a request.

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

The CDB stores MessagePack records. The compiler uses one DEFLATE dictionary
per catalog and compresses each record separately when this saves space. A normal lookup reads one model record. Use
`wc -c priv/llm_db/catalog.cdb` after `mix compile` to measure the installed
catalog and `mix hex.build` to measure the full archive.

## Hex package manifest

The package includes these files.

- `lib` and `mix.exs` for runtime code and `mix llm_db.model.install`
- `priv/llm_db/catalog.cdb` for offline catalog use
- `config` for package defaults
- `guides`, `README.md`, and `CHANGELOG.md` for HexDocs and release history
- `usage-rules.md` for agents that use the library
- `LICENSE` for licensing

Run catalog, history, SQLite, npm, and release tasks from the source checkout.
Their code is in `maintainer/`, with the maintainer configuration and provider
adapters. Hex excludes that directory, the contributor instructions
(`AGENTS.md`), and the repository formatter configuration
(`.formatter.exs`).
