# Release Process

## Snapshot-Based Model Data

The Hex package includes `priv/llm_db/catalog.cdb`. The compiler builds the
CDB directly from the checked-out sources and records the checksum and
bounded provider registry in the application metadata. Hex consumers compile against the packaged CDB.

```elixir
{:ok, model} = LLMDB.model("openai:gpt-4o-mini")
```

Pass query options to `LLMDB.candidates/1` or `LLMDB.select/1` to filter results.
Read `catalog-full.json` and `catalog-manifest.json` from the matching GitHub
release for the complete catalog.

## Updating Model Data

### 1. Pull Remote Sources

```bash
$ mix llm_db.pull
Pulling from configured sources...
✓ ModelsDev: 450 models cached at priv/llm_db/cache/models_dev.json
```

### 2. Build Snapshot

```bash
$ mix llm_db.build
$ mix llm_db.build --install-source
```

**Outputs**:

1. `_build/llm_db/snapshot/catalog.cdb` - Indexed MessagePack records
2. `_build/llm_db/snapshot/snapshot.json` - Canonical JSON export
3. `_build/llm_db/snapshot/snapshot-meta.json` - Snapshot metadata
4. `priv/llm_db/snapshot.json` - Installed source snapshot when `--install-source` is used

### 3. Publish Snapshot Catalog Assets

```bash
$ mix llm_db.snapshot.publish
$ mix llm_db.history.rebuild --publish
```

This publishes immutable snapshot releases and complete immutable generations.
`catalog-index-<generation>` contains versioned forms of `latest.json` and
`snapshot-index.json`. `history-latest-<generation>` contains versioned forms
of `history.tar.gz` and `history-meta.json`. The publisher keeps the two latest
complete releases for each type.

When a published snapshot exists, the publication report compares the candidate
with that snapshot. If LLMDB cannot verify the published snapshot, publication
stops. Use `mix llm_db.snapshot.publish --report PATH` to select the report path.

## Versioning and Tagging

LLM DB uses calendar versions in the form `YYYY.M.PATCH`, with no leading
zeros. `YYYY.M` is the year and month of the release. `PATCH` counts the
releases in that month and starts at 0, so the fourth December 2026 release is
`2026.12.3`. The day of the month is not part of the version.

### Update Version

```bash
$ mix llm_db.version
Updated version: 2026.12.2 → 2026.12.3
```

Updates `@version` in `mix.exs`. In the month of the current version, it
increments `PATCH`. In a later month, it sets the new year and month and
resets `PATCH` to 0.

### Generate Changelog and Tag

```bash
$ mix git_ops.release
Analyzing commits since last release...
Updating CHANGELOG.md...
Creating git tag 2026.12.3...
```

1. Parses conventional commits since last tag
2. Updates `CHANGELOG.md`
3. Creates git tag `2026.12.3`

### Publish with CI

```bash
$ gh workflow run release.yml --ref main \
    -f dry_run=false \
    -f skip_tests=false
```

The preparation run validates the source, creates the release commit and tag,
and pushes both. It then dispatches a second run from the release commit. The
second run publishes Hex.pm first, publishes NPM with trusted publishing, and
creates the GitHub release. The Hex package includes the full JSON snapshot
and its lookup index. The release checks both files against the verified
source catalog. Applications use indexed lookup by default.

## Snapshot Format

### V2 Schema

```json
{
  "version": 2,
  "generated_at": "ISO8601 timestamp",
  "providers": {
    "provider_atom_as_string": {
      "id": "provider_atom_as_string",
      "name": "Provider Name",
      "base_url": "https://...",
      "env": {...},
      "doc": "https://...",
      "extra": {...},
      "models": {
        "model_id": {
          "id": "model_id",
          "provider": "provider_atom_as_string",
          "name": "Model Name",
          "capabilities": {...},
          "limits": {...},
          "cost": {...},
          "modalities": {...},
          "deprecated": false,
          "aliases": [...],
          "extra": {...}
        }
      }
    }
  }
}
```

The CDB compiler builds indexes for provider IDs, exact model IDs, aliases, and
models grouped by provider. The runtime reads these indexes from the CDB.

## Release Triggers

1. Upstream data changes (new models, pricing, capabilities)
2. Schema changes (new fields, modality types)
3. Provider additions
4. Taxonomy updates
5. Metadata corrections

## Release Checklist

- [ ] `mix llm_db.pull`
- [ ] `mix llm_db.build`
- [ ] `mix test`
- [ ] Verify `mix llm_db.build --check --install-source`
- [ ] Commit snapshot and generated files
- [ ] `mix llm_db.version`
- [ ] `mix git_ops.release`
- [ ] Review `CHANGELOG.md`
- [ ] `git push && git push --tags`

## Local Release Preparation

```bash
$ mix llm_db.pull && \
  mix llm_db.build && \
  mix test && \
  mix llm_db.version && \
  mix git_ops.release && \
  git push && \
  git push --tags
```

Or via mix alias:

```elixir
defp aliases do
  [
    release: [
      "llm_db.pull",
      "llm_db.build",
      "test",
      "llm_db.version",
      "git_ops.release"
    ]
  ]
end
```

```bash
$ mix release
$ git push && git push --tags
```

Use the CI workflow for normal registry releases. The local commands are for
maintainer diagnosis and emergency recovery.

## Snapshot Versions

- **v1**: Flat lists (deprecated)
- **v2**: Nested providers with models (current)

## Snapshot Size

Current: ~1.2 MB (400 models × 12 providers)

**Optimization options**:
1. Filter deprecated models at build time
2. gzip compression (transparent in BEAM)
3. Split by provider (on-demand load)
4. Remove `:extra` fields

## Schema Evolution Signals

- New capability types (e.g., "video generation")
- New cost models (e.g., "per-character")
- New modality types (e.g., "3d", "code")
- Provider-specific features becoming common

**Schema changes require updates to**:
1. Source adapters (ModelsDev transform)
2. Validation schemas (Zoi definitions)
3. Documentation (capability lists)

## Related Guides

- [Schema System](schema-system.md)
- [Sources and Engine](sources-and-engine.md)
- [Using the Data](using-the-data.md)
