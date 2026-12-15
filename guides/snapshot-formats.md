# Snapshot Formats and Sparse v2 Rollout

LLM DB reads snapshot schema v1 and the opt-in sparse schema v2. Both decode
through the same integrity, structural validation, bounded atom-decoding, and
catalog construction boundaries. They produce the same `LLMDB.Provider` and
`LLMDB.Model` values.

The checked-in `priv/llm_db/snapshot.json`, normal `mix llm_db.build` output, and
published GitHub Release snapshots remain schema v1 in this minor release.
`LLMDB.Snapshot.schema_version/0` therefore continues to return `1`.
`LLMDB.Snapshot.sparse_schema_version/0` returns `2`.

## Identity and historical providers

New snapshots use the canonical model row ID as the key in the provider's
`models` map. A model row with no `provider` field inherits the containing
provider's ID. Publication checks both parts of the offer key.

Readers preserve support for older snapshots. If a model row ID differs from
its map key, Elixir uses the row ID. npm accepts the row ID when the existing
lookup paths miss. Raw JSON and npm's raw model keys preserve the input.

The compiler puts current and historical provider names in the CDB. Mix
checks the combined list and embeds the bounded registry in `llm_db.app`. The historical entries refer to
verified release snapshots. When a provider disappears from the packaged
snapshot, record its ID and the published snapshot ID that contains it in
`maintainer/historical_providers.json`. Arbitrary runtime files
cannot create provider atoms.

## Packaged catalog

A Git or path dependency builds `priv/llm_db/catalog.cdb` during `mix compile`.
The compiler reads pinned source data and local TOML, validates the in-memory
catalog and writes the index directly. Hex contains the finished CDB.
`mix llm_db.build` also writes a CDB and JSON exports to the requested output
directory. The JSON export preserves source pricing. Indexed offers contain
effective pricing. Both outputs identify the same snapshot.

### CDB format 8

The first two records contain the format number (little-endian uint32) and
the 64-byte snapshot ID. Each value starts with a little-endian CRC32 over
the key and the remaining value. The following table describes the payload
after the CRC. Join key parts with a zero byte.

| Key | Payload |
| --- | --- |
| `providers` | MessagePack array of current IDs, historical IDs and generation time |
| `routing` | MessagePack array of provider lookup lists and prefix rules |
| `deflate-dict` | Up to 32 KiB of raw dictionary bytes sampled from the encoded models |
| `p / provider` | Provider fields |
| `m / provider / model` | Effective offer fields |
| `a / provider / alias` | Canonical model ID |
| `l / provider` | List of canonical model IDs |

The last four record types start with one flag byte. Zero selects plain
MessagePack. One selects a zlib stream with the catalog dictionary. Each
record contains a single value. Map keys are strings. The writer omits
fields equal to their Elixir struct defaults. Unknown metadata keys in
`extra` remain strings.

The first lookup checks the file against the SHA-256 digest in the compiled
application. Each lookup checks the record CRC. A format 7 file requires a
rebuild from source or the matching older package. Roll back the package
and its CDB together. Public snapshot schemas and history IDs are unchanged.

Install a new offer with `mix llm_db.model.install provider:model`. LLMDB
loads the application's installed files with the catalog. An installed
definition with the same provider and canonical model ID as a bundled record
raises a load error and shows the file to remove.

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
`--schema-version 2 --install-source`, and `mix llm_db.snapshot.publish` continues to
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
