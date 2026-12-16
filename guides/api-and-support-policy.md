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
| `LLMDB.Pricing.resolve/2`, `meter_key/1` | Effective rates for requested meters, given confirmed pricing context. |
| `LLMDB.fetch_model/1,2` | Explicit HTTP query for display and pricing metadata. |
| `mix llm_db.model.install` | Install one exact offer for offline lookup. |

A canonical offer key contains a provider ID and the model row ID. An alias
or upstream wire ID can change independently. Exact lookup preserves IDs
that contain slashes or colons.

Full catalog and history data are available as GitHub release files. The source
checkout provides the snapshot codec and the build, pull, version, and
publication tasks. The CDB format and internal helper modules can change in a
release that preserves the supported behavior.

The npm package supports provider imports, synchronous `/full`, raw and
snapshot imports for bulk use, and explicit `/online` requests. A miss
returns `undefined` from `find` and a typed error from `get`.

## Upgrade from 2026.12.1

The offline index contains every provider, model and alias in the verified
snapshot. Existing ReqLLM applications can keep their model names. An entry
with `catalog_only: true` describes a model and does not guarantee that a
provider adapter supports requests.

- Check model selection if you filter by capability or retirement status.
  The catalog identifies embedding models from models.dev and applies the
  retirement dates in the source data. An exact lookup can still return
  a retired model.
- Keep `priv/llm_db/catalog.cdb` in a standard release. For a standalone
  escript, set `config :llm_db, compile_embed: true` in the root application
  before you compile dependencies. See [Packaging](consumer-integration.md#packaging).
  The published 2026.12.2 package ignored this option. Check the built
  executable before you distribute it.
- Use `LLMDB.model/1` for an individual lookup. Call `LLMDB.load/1` to
  preload the catalog or set `allow`, `deny`, `prefer` or `custom`. A preload
  needs memory for the complete catalog. Check an existing filter with
  `LLMDB.allowed?/1` before you accept traffic.
- Use `LLMDB.loaded_catalog_revision/0` for the bundled revision. If your
  application reads `priv/llm_db/snapshot.json` or passes `snapshot_source`
  to `load/1`, switch to the verified [full catalog files](consumer-integration.md#load-a-complete-catalog).
  The snapshot codec, history readers and maintenance tasks now require
  the LLMDB source checkout.
- For billing, use `LLMDB.Pricing.components_for/2` to inspect conditional
  components or `LLMDB.Pricing.resolve/2` for effective rates. Strict
  component validation and selection are in the source checkout at
  `maintainer/llm_db/pricing.ex`. The index includes legacy cost conversions and
  provider defaults.
- Declare any direct use of Req, Toml or Dotenvy in your own dependencies.
  The package uses Finch for HTTP. Normal offline lookups need no network.
- If you installed an individual definition that the new index also contains,
  remove that duplicate file before you rebuild. Check the packaged
  application with the models it needs. To roll back, restore the previous
  dependency lockfile and model files, then rebuild the application.

Removing supported APIs, accepted artifact formats, or model fields from
the new contract requires a breaking release. Deprecation notes identify
the replacement and applicable removal window.
