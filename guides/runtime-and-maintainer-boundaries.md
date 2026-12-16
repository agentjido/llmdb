# Runtime and Maintainer Boundaries

## Hex consumer package

The package verifies the bundled CDB checksum and reads typed records
offline. Use the [support policy](api-and-support-policy.md) to choose
an interface for application code. The table also lists the internal
modules so maintainers can locate their implementations.

| Purpose | Documented interfaces | Internal modules |
| --- | --- | --- |
| Public API and errors | `LLMDB`, `LLMDB.LoadError` | LLMDB.Application |
| Indexed data and routing | `LLMDB.Spec`, `LLMDB.Normalize`, `LLMDB.Query` | LLMDB.CDB, LLMDB.PackagedLookup, LLMDB.ModelResolver |
| Typed data | `LLMDB.Model`, `LLMDB.Provider`, `LLMDB.Pricing` | LLMDB.ModelJSON, LLMDB.Schema, LLMDB.Schema.Pricing |
| Catalog loading and filters | `LLMDB.load/1` | LLMDB.Catalog, LLMDB.Loader, LLMDB.Store, LLMDB.Enrich, LLMDB.ReqLLMCompat.Catalog, LLMDB.ReqLLMCompat.Loader |
| Provider and modality names | `LLMDB.Generated.ValidModalities` | LLMDB.Generated.ProviderRegistry, LLMDB.Generated.ProviderRegistry.Source |
| Single-offer fetch and installation | `LLMDB.fetch_model/2`, `Mix.Tasks.LlmDb.Model.Install` | LLMDB.ModelMetadata, LLMDB.InstalledModels |

The direct runtime dependencies are `zoi`, `jason`, `msgpax`, `finch`, and `mint`.
The package requires Mint 1.12.1 or later in the 1.x series for the TLS fixes.
Git and path dependencies use `req` and `toml` at build time only. The isolated
compiler reads local data. It does not call providers. Hex skips the source build.
The development checkout also uses `dotenvy`, `plug`, `meck`, `ex_doc`,
`git_ops`, `git_hooks`, `dialyxir`, `credo`, and `usage_rules`.
Development and test use `ex_slop` for additional Credo checks, `ex_dna`
for duplicate blocks in `lib/`, and `reach` for architecture checks.
Run `mix covenant.check` to verify the obligations in `test/contracts/llmdb`
with `covenant` and the tests in `test/contracts/proofs`.
The rules in `.reach.exs` keep the API, lookup and data layers independent
of catalog builds, history, maintenance, snapshots and source adapters.
On Elixir 1.20 or later, `plumbline` is available in development and test.
Run `mix plumbline` to assess the checkout.

## Full catalog and history

`maintainer/` contains the full snapshot codec, release-store readers, and
history readers. LLMCatalog reads the full catalog and history from GitHub
release files to serve all offers and model downloads.

## Source checkout

Build and publication tasks remain in `maintainer/`. Use `mix llm_db.pull`,
`mix llm_db.build`, and `mix llm_db.version` from the checkout. Use
`mix llm_db.snapshot.publish` and `mix llm_db.history.rebuild` to publish
the maintained artifacts. The history migration task replaces legacy backfill.
