# Runtime and Maintainer Boundaries

## Hex consumer package

The package contains one compiled CDB. It checks the checksum and reads
typed records offline. These are its modules:

| Purpose | Modules |
| --- | --- |
| Public API and errors | `LLMDB`, `LLMDB.LoadError` |
| Indexed data and routing | `LLMDB.CDB`, `LLMDB.PackagedLookup`, `LLMDB.Spec`, `LLMDB.ModelResolver`, `LLMDB.Normalize`, `LLMDB.Query` |
| Typed data | `LLMDB.Model`, `LLMDB.Provider`, `LLMDB.ModelJSON`, `LLMDB.Pricing`, `LLMDB.Schema.Pricing` |
| Bounded provider and modality names | `LLMDB.Generated.ProviderRegistry`, `LLMDB.Generated.ProviderRegistry.Source`, `LLMDB.Generated.ValidModalities` |
| Single-offer installation | `LLMDB.ModelMetadata`, `LLMDB.InstalledModels`, `Mix.Tasks.LlmDb.Model.Install` |

The direct runtime dependencies are `zoi`, `jason`, and `req`.
The checkout uses `toml`, `dotenvy`, `plug`, `meck`, `ex_doc`,
`git_ops`, `git_hooks`, `dialyxir`, `credo`, and `usage_rules`.

## Full catalog and history

The separate `llm_db_archive` package contains the full snapshot codec,
release-store readers, and history readers. LLMCatalog uses this package
with a version-matched release file to serve all offers and model downloads.

## Source checkout

Build and publication tasks remain in `maintainer/`. Use `mix llm_db.pull`,
`mix llm_db.build`, and `mix llm_db.version` from the checkout. Use
`mix llm_db.snapshot.publish` and `mix llm_db.history.rebuild` to publish
the maintained artifacts. The history migration task replaces legacy backfill.
