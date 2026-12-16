# Snapshot Ownership and Integration

## Decision

LLMDB keeps `priv/llm_db/snapshot.json` as the publication baseline for
npm, public downloads and history. The compiler reads the checked-out input
layers directly. A source build works without this JSON export.

Catalog pull requests change the mergeable inputs, tests and build code.
The serialized `main` workflow owns the generated JSON export.

## Source of truth and ownership

The versioned inputs are the source of truth for the next catalog:

- local provider and model TOML under `priv/llm_db/local/`;
- pinned upstream and remote cache files under `priv/llm_db/upstream/` and
  `priv/llm_db/remote/`;
- the exact checked-out build code, configuration, and `mix.lock`.

`priv/llm_db/snapshot.json` is a generated, reviewed distribution baseline.
Only the `Integrate Catalog Snapshot` workflow and the scheduled metadata
publisher use `mix llm_db.build --install-source` and commit the result to
`main`. Contributor pull requests must not edit it.

The integration workflow is serialized with scheduled metadata publication.
It checks out the latest `main`, builds from that exact tree, strictly verifies
the installed document, runs catalog tests and quality checks, and commits only
the compact snapshot. A rejected push is rebased onto the newer `main`, rebuilt,
and revalidated, so a concurrent input merge is included rather than silently
discarded. The resulting immutable snapshot and history checkpoint are then
published through the existing content-addressed store.

This leaves one intentional limitation: a just-merged input commit can be
followed briefly by the prior tracked baseline while the serialized integration
workflow runs. Pull-request CI tests the effective generated catalog before the
merge, and releases require the committed snapshot to match the tagged inputs.
A failed integration workflow is therefore visible and blocks release; it does
not fall back to an unrelated `latest` artifact.

## Bootstrap and consumer boundary

A source checkout builds the CDB from the local and pinned source layers in
an isolated VM. The compiler checks the in-memory catalog identity before it
writes the file. Hex ships that CDB. Both installation paths compile the
bounded provider registry and checksum from the finished CDB. The first
lookup verifies the checksum without a network request.

Hex and NPM carry the same source `snapshot_id`. Hex uses a CDB for offline
lookup. The NPM exporter builds deterministic shards from the same verified
source snapshot. Runtime files cannot add provider atoms.

## Reproducibility and time

`snapshot_id` is computed from normalized catalog content and excludes capture
and publication timestamps. The same checked-out inputs and locked
dependencies therefore produce the same semantic identity even if builds run
at different times. `generated_at`, `captured_at`, and `published_at` describe
observations and publication events; byte-for-byte equality across different
wall-clock times is not promised. JSON encoding remains deterministic and
compact once the document is fixed.

Publication records the Git commit containing the integrated inputs and
snapshot as `source_commit`. Existing history is not rewritten. Immutable
snapshot releases, parent identities, and incremental history checkpoints
continue through the existing publication tasks. Publication fails if catalog
source paths differ from `HEAD`, preventing a dirty worktree from being
attributed to the wrong commit.

## Contributor migration

For a catalog change:

1. Update only the appropriate TOML or pinned cache input and its focused test.
2. Run `mix catalog.verify` to build the effective catalog twice and verify the
   semantic output without modifying the tracked snapshot.
3. Run `mix test` and `mix quality`.
4. Confirm `git diff -- priv/llm_db/snapshot.json` is empty before opening the
   pull request.
5. After merge, watch `Integrate Catalog Snapshot`; it commits and publishes the
   integrated compact snapshot.

Maintainers can still run `mix llm_db.build` for local inspection. The result
stays under `_build`.
Scheduled refreshes still commit changed upstream/remote inputs together with
the snapshot because that serialized workflow owns both.

## Independent-change integration evidence

`LLMDB.SnapshotIntegrationTest` supplies two independent provider/model input
layers, builds only from their combined source state, and asserts that both
survive in one strict snapshot. Reversing the two disjoint input layers yields
the same semantic identity. CI also rejects a pull request that changes the
generated snapshot, so the two contributing branches have no shared generated
line to resolve manually.

This decision does not solve conflicts inside an input cache. Two changes to
the same upstream or remote JSON file may still require a source-aware merge or
a fresh pull. Input-cache conflict work remains separate from snapshot
ownership.
