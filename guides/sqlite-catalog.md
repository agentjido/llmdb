# SQLite catalog artifact

Use the SQLite catalog for SQL access to one full LLMDB snapshot and its
history. The build keeps all offers in the input snapshot, including retired
offers. It also keeps events and lineage for offers that were removed. JSON,
NDJSON, and the package readers continue to work with their existing formats.

## Build and open the file

The catalog publication workflows build a `catalog-sqlite` artifact after
they verify the published history checkpoint. Download the artifact from a
successful catalog publication run. It contains `catalog.sqlite` and
`catalog.sqlite.manifest.json`.

From the LLMDB checkout, use a `sqlite3` command-line program with JSON
functions. The build reads a verified nested snapshot and the installed history
directory for that exact snapshot. The history directory must include the
checkpoint (`state.json`), latest revision, index, and NDJSON files.

```sh
mkdir -p _build/llm_db
mix compile
mix llm_db.snapshot.sqlite --snapshot path/to/snapshot.json \
  --history-dir path/to/history --output _build/llm_db/catalog.sqlite \
  > _build/llm_db/catalog.sqlite.manifest.json

sqlite3 -readonly _build/llm_db/catalog.sqlite
```

The task prints the artifact path, schema version, snapshot ID, history ID,
SHA-256 file digest, byte count, and row counts as JSON. Compare the file digest
before you install an artifact you received from a trusted source. Check that
both revision IDs in `catalog` agree with the manifest. The history ID covers
the checkpoint and ordered history content. The two IDs and the file digest
detect damage and mismatched generations.

## Query schema version 1

Check that `PRAGMA application_id` is `1280068932` (`0x4C4C4D44`) and
`PRAGMA user_version` is `1` before you read the tables.

```sql
SELECT snapshot_id, history_id FROM catalog;
SELECT body FROM offers WHERE provider = 'openai' AND id = 'gpt-4o-mini';
SELECT id FROM aliases WHERE provider = 'openai' AND name = 'gpt-4' AND resolved = 1;
SELECT id FROM offer_capabilities WHERE capability = 'rerank' AND provider = 'cohere';
SELECT body FROM events ORDER BY captured_at DESC, id DESC LIMIT 20;
```

`providers` includes providers with no offers. `offers` is keyed by exact
provider and canonical offer ID, including slashes and punctuation in IDs.
`body` contains the loaded model or provider, with effective pricing and
provider defaults. `raw_body` preserves the source metadata. `source_id`
records the offer's original key in the input snapshot. The `aliases` table
records all claims and identifies the winner used by the Elixir reader. An
exact query on `offers` ignores aliases.

`revisions.sequence` preserves observation order, including separate
observations of the same snapshot. Each event belongs to a revision.
`lineage` records the key used by history readers and the current checkpoint
key, when present. To read a model timeline, look up its history key and get
events ordered by `captured_at` and `id`.

```sql
SELECT body FROM events
WHERE lineage_key = (
  SELECT lineage_key FROM lineage WHERE provider = 'openai' AND id = 'gpt-4o-mini'
)
ORDER BY captured_at, id;
```

Use `offers` to read current or retained model metadata. A removed offer can
still have a timeline. The history records describe observed changes.

## Reference measurement

The 2026.12.0 snapshot and its published history built a 242,241,536-byte
file in 8.8 seconds on macOS with Elixir 1.18.2, OTP 27, and SQLite 3.54.0.
The build used 2.74 GiB of peak resident memory. It exported 337 providers,
11,607 offers, 222 revisions, and 92,082 events. Two builds gave the same file
SHA-256 digest.

These local SQL times include row retrieval. Fresh connections used the
operating system's existing file cache. Each measurement used 100 fresh
connections and 2,000 warm queries.

| Query | First p95 | Warm p95 |
| --- | ---: | ---: |
| One exact offer | 54.5 µs | 5.8 µs |
| One alias | 40.0 µs | 4.6 µs |
| 20 recent events | 51.1 µs | 11.3 µs |
| Nine timeline events | 55.9 µs | 9.8 µs |
