# Snapshot Formats and Sparse v2 Rollout

LLM DB reads snapshot schema v1 and the opt-in sparse schema v2. Both decode
through the same integrity, structural validation, bounded atom-decoding, and
catalog construction boundaries. They produce the same `LLMDB.Provider` and
`LLMDB.Model` values.

The source snapshot, the normal mix build output, and the published JSON
release snapshots use schema v1.
`LLMDB.Snapshot.schema_version/0` therefore continues to return `1`.
`LLMDB.Snapshot.sparse_schema_version/0` returns `2`.

## Sparse encoding rules

Schema v2 only omits values at enumerated provider and model fields. It does not
walk arbitrary maps or remove values from `extra` data.

| Scope | Omitted value | Fields |
| --- | --- | --- |
| Provider | `null` | `alias_of`, `base_url`, `config_schema`, `doc`, `env`, `extra`, `name`, `pricing_defaults`, `runtime` |
| Provider | `false` | `catalog_only` |
| Provider | `[]` | `exclude_models` |
| Model | `null` | `base_url`, `capabilities`, `cost`, `doc_url`, `execution`, `extra`, `family`, `knowledge`, `last_updated`, `lifecycle`, `limits`, `modalities`, `model`, `name`, `pricing`, `provider_model_id`, `release_date`, `tags` |
| Model | `false` | `catalog_only`, `deprecated`, `retired` |
| Model | `[]` | `aliases` |

An omitted v2 field expands to the value in this table before structural
validation and catalog construction. Required identity fields are never
omitted. An explicit provider `exclude_models: null` is preserved because
absence defaults to `[]`; those two values are observably different. Unknown
keys, unknown false/null values, nested `extra` data, and array order pass
through unchanged.

Snapshot IDs address the encoded representation. A v1 document and its
semantically equivalent sparse v2 document therefore have different IDs.
Integrity is checked against the sparse wire shape before expansion. Encoding
an expanded v2 document applies the sparse rules again, so verified v2
documents remain deterministic and byte-stable across read/write round trips.

## Opt-in evaluation

Build a side-by-side sparse artifact with:

```bash
mix llm_db.build --schema-version 2
```

The default output is `_build/llm_db/snapshot-v2/snapshot.json`. Use
`--output-dir` to select another local directory. The task rejects
`--schema-version 2 --install`, and `mix llm_db.snapshot.publish` continues to
publish v1. This prevents an older consumer from receiving a representation it
cannot decode.

For programmatic evaluation, pass `schema_version: 2` to
`LLMDB.Snapshot.from_engine_snapshot/2` or convert a canonical v1 document with
`LLMDB.Snapshot.to_sparse/1`. Existing `encode`, `decode`, `read`, `write!`,
`prepare`, and `verify` calls accept both versions.

## Rollout gate

A future minor release may dual-publish v2 under a distinct asset name while
keeping `snapshot.json` on v1. Switching the packaged or primary published
artifact requires all of the following evidence:

1. the minimum supported llm_db reader can load v2 or consumers negotiate the
   alternate asset explicitly;
2. snapshot fetch, cache, history rebuild, compile-embed, and integrity paths
   pass the shared v1/v2 compatibility suite;
3. release metadata declares the wire schema/minimum reader requirement;
4. one release has carried dual artifacts and migration notes; and
5. package-size and load-time results justify the representation switch.

The v1 reader remains supported when that switch occurs. Removing it would
require a separate breaking-release decision.

## Packaged CDB

Hex and npm carry the same read-only catalog.cdb. It contains the complete
canonical catalog in independent gzip JSON blocks of at most 64 KiB expanded.
The lookup path reads provider metadata and the block for the requested ID or
alias. Provider lists and full catalog access can read additional blocks on
demand. The installed catalog data has a 2 MB soft size target.

The file uses standard CDB with LLMDB value format version 1. Integers in the
format are little endian. Each value starts with the 32-bit CRC of the key
followed by the data. The format record contains a 32-bit version. The meta
record contains the canonical snapshot metadata, provider IDs, and block
count. A key combines these fields with zero-byte separators:

| Key fields | Value after the CRC |
| --- | --- |
| p, provider ID | Provider JSON fields |
| m or a, provider ID, model ID or alias | 32-bit block and row numbers. A shared alias adds a 32-bit zero. |
| q, provider ID | Array of 32-bit block numbers for the provider |
| r, provider ID | JSON list of provider aliases that refer to this provider |

A model block key is the ASCII byte b followed by its 32-bit block number.
The value holds the gzip-compressed JSON array of models.

For a shared alias, Node uses the referenced model. Elixir loads the full
catalog to preserve its existing alias selection order.

Direct reads verify the records they use. Explicit Elixir full loads also
rebuild and verify the canonical snapshot ID. Existing snapshot readers
continue to accept the same JSON inputs. Releases continue to publish the
checksummed JSON snapshot for older clients and complete offline imports.
History continues to use its existing JSON and NDJSON formats. An older
snapshot with retired provider IDs requires those IDs in a trusted Elixir
registry. A runtime input cannot create provider atoms.

Building the Hex archive from source uses Node.js 22.14 or newer to run the
shared CDB writer. Installing and using the Hex archive requires only the
existing Elixir dependencies.
