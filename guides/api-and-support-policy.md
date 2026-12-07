# API and Support Policy

The Hex package exposes offline model and provider lookup, selection by capability,
validated model metadata, and installation of individual offers. The default
lookups use its verified CDB and any explicitly installed definitions.

| Interface | Contract |
| --- | --- |
| `LLMDB.model/1,2` | Qualified specs, aliases, and provider routing. Pass `request: true` for request routing. |
| `LLMDB.model/3` | Exact provider and row ID. Optional source revision from the same record. |
| `LLMDB.providers/0`, `provider/1`, `models/0,1` | Typed provider and model records. |
| `LLMDB.select/1`, `candidates/1`, `allowed?/1`, `capabilities/1` | Selection, availability, and capability queries. |
| `LLMDB.Model` and `LLMDB.Provider` | Documented constructors, structs, and model JSON fields. |
| `LLMDB.Pricing.components_for/2` | Applicable price components. The caller calculates usage and billing. |
| `LLMDB.fetch_model/1,2` | Explicit HTTP query for display and pricing metadata. |
| `mix llm_db.model.install` | Install one exact offer for offline lookup. |

A canonical offer key contains a provider ID and the model row ID. An alias
or upstream wire ID can change independently. Exact lookup preserves IDs
that contain slashes or colons.

The archive package provides `LLMDB.Archive`, the versioned `LLMDB.Snapshot`
reader, and current history readers. The source checkout provides the build,
pull, version, and publication tasks. The CDB format and internal helper
modules can change in a release that preserves the supported behavior.

The npm package supports provider imports, synchronous `/full`, raw and
snapshot imports for bulk use, and explicit `/online` requests. A miss
returns `undefined` from `find` and a typed error from `get`.

## Migrating to 2027

- Use `LLMDB.loaded_catalog_revision/0` for the bundled catalog revision.
- Use `LLMDB.Archive.decode/1` to read a verified full release. Keep archive
  state in the caller.
- Use query options for selection, installed model definitions for new
  offers, and `LLMDB.Model.new_inline/1` for per-request overrides.
- Use `mix llm_db.history.migrate_git` and `mix llm_db.history.rebuild` for
  history generation.

Removing supported APIs, accepted artifact formats, or model fields from
the new contract requires a breaking release. Deprecation notes identify
the replacement and applicable removal window.
