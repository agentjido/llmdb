# Runtime and Maintainer Boundaries

LLM DB is a read-mostly runtime catalog. Building, refreshing, publishing, and
reconstructing that catalog are repository-maintainer workflows. This guide is
the inventory and compatibility plan for keeping those two concerns separate.

## Supported runtime surface

These modules are covered by the runtime compatibility policy:

| Modules | Ownership |
| --- | --- |
| `LLMDB`, `LLMDB.Model`, `LLMDB.Provider`, `LLMDB.Spec` | Typed catalog queries and model-spec handling |
| `LLMDB.History` | Read-only access to installed history artifacts |
| `LLMDB.Pricing.components_for/2` | Applicable catalog rates and modifiers for the supplied context |
| `LLMDB.LoadError` | First-use catalog initialization failure |
| `LLMDB.Snapshot` | Versioned snapshot artifact reading and writing |

Runtime implementation modules are internal even though they remain shipped:

| Modules | Ownership |
| --- | --- |
| LLMDB.Catalog, LLMDB.Digest, LLMDB.Loader, LLMDB.Packaged, LLMDB.Query, LLMDB.Runtime | Lazy loading, snapshot and configuration digests, indexing, storage, and query execution |
| LLMDB.CDB, LLMDB.PackagedLookup | Indexed package lookup format and reader |
| LLMDB.ModelMetadata | Explicit online metadata lookup and validation |
| LLMDB.InstalledModels | Validation and loading of application-owned offer definitions |
| LLMDB.ModelResolver, LLMDB.ModelResolver.Defaults | General model ID prefix resolution and compatibility rule data |
| LLMDB.Config, LLMDB.Merge, LLMDB.Normalize, LLMDB.Pricing, LLMDB.Schema.Overlay, LLMDB.Schema.Pricing | Runtime normalization, overlay validation, filtering, and pricing |
| LLMDB.Generated.ProviderRegistry, LLMDB.Generated.ProviderRegistry.Source, LLMDB.Generated.ValidModalities | Generated bounded decode registries and fail-closed trusted snapshot compiler input |
| LLMDB.Snapshot.ReleaseStore, LLMDB.Snapshot.Sparse, LLMDB.History.Reader | Remote snapshot and history reads, the sparse wire codec, and validation of installed history |

The internal module layout and raw map/index shapes are not compatibility
contracts. Consumers should enter through `LLMDB`, `LLMDB.History`, or the
versioned `LLMDB.Snapshot` format.

### API paths in the Hex package

| Consumer operation | Code path |
| --- | --- |
| `LLMDB.load/1` and prepared resolvers | `Packaged` or `Snapshot` and `ReleaseStore` → `Loader` → `Runtime`, `Config`, and `InstalledModels` → `Catalog` |
| `LLMDB.model/1,2,3`, provider and model lists | `PackagedLookup` and `CDB` for the bundled catalog. `Catalog` for loaded snapshots and overrides. |
| Selection, capability, and policy queries | `Query` uses the packaged model reader or the loaded `Catalog`. |
| Inline models and pricing | `Model` and `Provider` schemas, `Enrich.enrich_model/1`, and `Pricing` |
| `LLMDB.fetch_model/2` and `mix llm_db.model.install` | `ModelMetadata` for HTTP, plus `InstalledModels` for definition validation and offline loads |
| Snapshot formats, history reads and archive installation | `Snapshot`, `Snapshot.Sparse`, `History`, `History.Reader`, and `History.Bundle` |

### Consumer migration

| Consumer | Earlier direct access | Supported interface |
| --- | --- | --- |
| ReqLLM availability | `LLMDB.Query.candidates/1` | `LLMDB.candidates/1` |
| ReqLLM explicit model attributes | `LLMDB.Enrich.enrich_model/1` followed by `LLMDB.Model.new/1` | `LLMDB.Model.new_inline/1` |
| ReqLLM request routing | `LLMDB.Spec.resolve/1` followed by provider-prefix handling | `LLMDB.model/2` with `request: true` |
| ReqLLM evaluation diagnostics | `LLMDB.Catalog.ensure_loaded!/0` and the stored `base_models` list | `LLMDB.model/3` with `match: :exact, catalog: :base` |
| ReqLLM model support task | `LLMDB.Loader.load/1`, `models_by_key`, and `aliases_by_key` | `LLMDB.prepare_model_resolver/1` |
| ReqLLM billing | `LLMDB.Pricing.components_for/2` | The existing function remains supported. ReqLLM applies the rates to usage. |
| LLMCatalog model metadata endpoint | `LLMDB.snapshot/0`, `models_by_key`, and snapshot metadata | `LLMDB.model/3` with `match: :exact, with_revision: true` |
| LLMCatalog sitemap timestamps | `LLMDB.Store.snapshot/0` and source generation time | `LLMDB.loaded_catalog_revision/0` |
| LLMCatalog artifact loading and history | `LLMDB.Snapshot.decode/1`, `LLMDB.load/1`, `LLMDB.History` reads, `LLMDB.History.Bundle` and `LLMDB.Snapshot.ReleaseStore` | The site uses the existing artifact readers, archive installer, and release download functions. |

ReqLLM uses the supported calls when the installed LLMDB version provides them.
It retains the earlier calls for compatibility with its published dependency range.

## Supported tooling entry points

The supported command surface consists of the Mix task names and options.

| Task | Ownership | Options |
| --- | --- | --- |
| `mix llm_db.models` | Read-only catalog inspection | Optional positional model spec |
| `mix llm_db.snapshot.fetch` | Fetch or install a published snapshot | `--ref`, `--install`, `--output-dir`, release-store options |
| `mix llm_db.model.install` | Install one exact LLMCatalog offer in the current application's `priv/` | `provider:model` |
| `mix llm_db.pull` | Maintainer-only upstream synchronization and dotenv loading | `--source`, `--report` |
| `mix llm_db.build`, `mix llm_db.snapshot.build` | Maintainer-only canonical snapshot build | `--check`, `--install`, `--install-source`, `--verify`, `--report`, `--output-dir`, `--schema-version` |
| `mix llm_db.snapshot.publish` | Maintainer-only snapshot publication | `--output-dir`, `--report`, release-store options |
| `mix llm_db.snapshot.sqlite` | Build a [read-only SQL artifact](sqlite-catalog.md) | `--snapshot`, `--history-dir`, `--output` |
| `mix llm_db.history.backfill` | Deprecated legacy Git-history backfill | `--force`, `--from`, `--to`, `--output-dir` |
| `mix llm_db.history.migrate_git` | One-time migration to snapshot-store history | `--from`, `--to`, `--output-dir`, `--snapshots-dir`, `--snapshot-index-path`, `--latest-path`, `--bundle-output-dir`, `--publish`, release-store options |
| `mix llm_db.history.rebuild` | Rebuild history from published snapshots | `--history-dir`, `--output-dir`, `--publish`, `--full`, release-store options |
| `mix llm_db.history.sync` | Install published history | `--output-dir`, release-store options |
| `mix llm_db.history.check` | Check installed history against publication | `--output-dir`, `--allow-missing`, `--allow-outdated`, release-store options |
| `mix llm_db.version` | Maintainer-only CalVer bump | No options |

The release-store options are `--repo`, `--index-tag`, and `--cache-dir`.

The catalog build, source pull, snapshot publish, SQLite build, npm export,
version bump, and history check, sync, rebuild, and migration commands require
an LLMDB source checkout. Their implementations live in `maintainer/commands`.
Hex includes their Mix task entry points and help. `LLMDB.MixTask` checks the
project and parses shared command options.

The corresponding task modules are `Mix.Tasks.LlmDb.Build`,
`Mix.Tasks.LlmDb.History.Backfill`, `Mix.Tasks.LlmDb.History.Check`,
`Mix.Tasks.LlmDb.History.MigrateGit`, `Mix.Tasks.LlmDb.History.Rebuild`,
`Mix.Tasks.LlmDb.History.Sync`, `Mix.Tasks.LlmDb.Install`,
`Mix.Tasks.LlmDb.Model.Install`, `Mix.Tasks.LlmDb.Models`, `Mix.Tasks.LlmDb.Pull`,
`Mix.Tasks.LlmDb.Snapshot.Build`, `Mix.Tasks.LlmDb.Snapshot.Fetch`,
`Mix.Tasks.LlmDb.Snapshot.Publish`, `Mix.Tasks.LlmDb.Snapshot.Sqlite`, and
`Mix.Tasks.LlmDb.Version`.

`mix llm_db.npm.export --output DIR` invokes `Mix.Tasks.LlmDb.Npm.Export` to
generate provider shards for `@agentjido/llmdb`.

## Maintainer implementation

| Modules | Ownership |
| --- | --- |
| `LLMDB.Engine`, `LLMDB.Source`, `LLMDB.Snapshot.Builder`, `LLMDB.ExecutionContract` | Checkout-only catalog generation and custom source extensions |
| `LLMDB.Maintenance.Pricing` | Catalog pricing validation and strict selection checks for maintainers |
| `LLMDB.Maintenance.SourcePull`, `LLMDB.Maintenance.LocalSource` | Checkout-only upstream pull orchestration and local source ingestion |
| `LLMDB.History.Migrator`, `LLMDB.History.Rebuilder`, `LLMDB.Maintenance.History.BundleWriter` | Checkout-only history migration, reconstruction, and archive creation |
| `LLMDB.Maintenance.NPMExport` | Checkout-only npm provider shard generation and verification |
| `LLMDB.Snapshot.SQLite`, `LLMDB.Snapshot.SQLite.History` | Checkout-only SQLite artifact generation and verification |
| `LLMDB.Maintenance.Dotenv`, `LLMDB.Maintenance.ReleasePublisher`, `LLMDB.Snapshot.BuildReport` | Environment loading, release writes, and build checks retained for compatibility |

## Compatibility facades and direct tooling internals

Existing task names and options work from a source checkout. The table gives
the replacement for callers of an internal module.

| Current direct call | Supported replacement | Status |
| --- | --- | --- |
| `LLMDB.Application` direct callback | Rely on lazy queries; use `LLMDB.load/1` for explicit loading | Compiler-deprecated for one minor release |
| `LLMDB.Dotenv.load!/1` | `mix llm_db.pull` | Compiler-deprecated; pull remains task-scoped |
| `LLMDB.Store` query calls | Equivalent `LLMDB` query/load calls | Compatibility facade; direct use is documentation-deprecated |
| `LLMDB.Engine.LifecyclePolicy` | `mix llm_db.build` | Build-only family deprecation input |
| `LLMDB.Engine.run/1`, `LLMDB.Snapshot.Builder` | `mix llm_db.build` | Source checkout in the `dev` and `test` Mix environments |
| `LLMDB.History.Backfill` | One-time `mix llm_db.history.migrate_git --publish`, then `mix llm_db.history.rebuild --publish` | Compiler- and runtime-deprecated; remains callable until no earlier than `v2027.0.0` |
| `LLMDB.History.Migrator`, `LLMDB.History.Rebuilder`, `LLMDB.Maintenance.History.BundleWriter` | Corresponding `mix llm_db.history.*` task | Checkout-only history writing. `LLMDB.History.Bundle` still reads and installs archives. `LLMDB.History.Diff` and `LLMDB.History.Lineage` support legacy backfill. |
| `LLMDB.Snapshot.ReleaseStore` mutation/publishing calls | `mix llm_db.snapshot.publish` or `mix llm_db.history.rebuild --publish` | Compatible callers enter the maintainer publisher through the existing functions |
| `LLMDB.Maintenance.Enrich`, `LLMDB.Validate`, `LLMDB.Enrich.AzureWireProtocol`, `LLMDB.Enrich.Flex`, `LLMDB.Enrich.RuntimeContract` | `mix llm_db.build` | Internal ETL stages |
| LLMDB.Sources.Anthropic, LLMDB.Sources.Google, LLMDB.Sources.InferenceNet, LLMDB.Sources.LLMAPI, LLMDB.Sources.Local, LLMDB.Sources.Meta, LLMDB.Sources.ModelsDev, LLMDB.Sources.OpenAI, LLMDB.Sources.OpenRouter, LLMDB.Sources.Superlinked, LLMDB.Sources.XAI, LLMDB.Sources.Zenmux | `LLMDB.Source` for extensions and `mix llm_db.pull` or `mix llm_db.build` for workflows | Checkout-only adapters |
| `LLMDB.Sources.Llmfit`, `LLMDB.Sources.Cache` | `mix llm_db.build` | Checkout-only cache reads for the catalog engine |

Documentation-only deprecation avoids warnings inside the still-supported task
wrappers during the extraction window. It does not grant these modules a new
public compatibility guarantee.

## Dependency ownership

The checkout and Hex archive use these dependencies:

| Dependency | Current owner and plan |
| --- | --- |
| `zoi` | Runtime schemas and validation; remains required |
| `jason` | Runtime snapshot decoding plus tooling serialization; remains required |
| `req` | Remote release snapshot/history reads and maintainer source transport; remains required until remote transport is extracted or replaced |
| `toml` | Checkout-only source and lifecycle policy parsing in `dev` and `test` |
| `dotenvy` | Deprecated `LLMDB.Dotenv` facade and `mix llm_db.pull`; remains required through the compatibility window |
| `plug`, `meck` | Test-only dependencies |
| `ex_doc`, `git_ops`, `git_hooks`, `usage_rules` | Development/release tooling with `runtime: false` where applicable |
| `dialyxir`, `credo` | Development/test quality tooling with `runtime: false` |

## Compatibility checks

The Hex build excludes `maintainer/`. Consumer checks compile the unpacked
archive, resolve the bundled catalog offline, and check the diagnostics for
checkout-only commands.

The legacy `mix llm_db.history.backfill` and `LLMDB.History.Backfill` remain
available with their deprecation warnings. New history starts with
`mix llm_db.history.migrate_git --publish` as a one-time seed, followed by
`mix llm_db.snapshot.publish` and `mix llm_db.history.rebuild --publish` for
new observations.

Upstream synchronization never runs during application startup, lazy catalog
initialization, explicit `LLMDB.load/1`, or queries. Provider credentials and
dotenv parsing remain exclusively inside the maintainer pull workflow.
