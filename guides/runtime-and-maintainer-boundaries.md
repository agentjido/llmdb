# Runtime and Maintainer Boundaries

## Hex consumer package

The package contains one compiled CDB. It checks the checksum and reads
typed records offline. These are its modules:

| Purpose | Modules |
| --- | --- |
| Public API and errors | `LLMDB`, `LLMDB.LoadError` |
| Indexed data and routing | `LLMDB.CDB`, `LLMDB.PackagedLookup`, `LLMDB.Spec`, `LLMDB.ModelResolver`, `LLMDB.Normalize`, `LLMDB.Query` |
| Typed data | `LLMDB.Model`, `LLMDB.Provider`, `LLMDB.ModelJSON`, `LLMDB.Pricing`, `LLMDB.Schema`, `LLMDB.Schema.Pricing` |
| Catalog loading and filters | `LLMDB.Catalog`, `LLMDB.Loader`, `LLMDB.Store`, `LLMDB.Enrich`, `LLMDB.ReqLLMCompat.Catalog`, `LLMDB.ReqLLMCompat.Loader` |
| Bounded provider and modality names | `LLMDB.Generated.ProviderRegistry`, `LLMDB.Generated.ProviderRegistry.Source`, `LLMDB.Generated.ValidModalities` |
| Single-offer fetch and installation | `LLMDB.Application`, `LLMDB.ModelMetadata`, `LLMDB.InstalledModels`, `Mix.Tasks.LlmDb.Model.Install` |

The direct runtime dependencies are `zoi`, `jason`, `msgpax`, `finch`, and `mint`.
The package requires Mint 1.12.1 or later in the 1.x series for the TLS fixes.
Git and path dependencies use `req` and `toml` at build time only. The isolated
compiler reads local data. It does not call providers. Hex skips the source build.
The development checkout also uses `dotenvy`, `plug`, `meck`, `ex_doc`,
`git_ops`, `git_hooks`, `plumbline`, `dialyxir`, `credo`, and `usage_rules`.

## Quality standard

Use Elixir 1.20 and the adjacent `../plumbline` checkout for the local
standard and lock commands. The fallback Git tag lacks these commands.
On older Elixir versions, `mix test` still runs the behavior cases.

- `.plumbline.exs` names the four public modules. Review their declarations
  in `test/plumbline/api/`.
- `test/plumbline/standard.exs` defines each requirement and its named cases.
  Each case has one test in `test/plumbline/behavior/` with matching
  `obligation` and `scenario` tags. Shared inputs go in `test/plumbline/fixtures/`.
- `test/plumbline/standard.lock` records the required quality step and the
  digests of the API and behavior files. Changes to these files need review.

Run `mix plumbline.ci` to check the lock and `mix plumbline.tune --agent` to
inspect the evidence. Use `mix plumbline.lock` to preview a stronger lock.
Only use `mix plumbline.lock --write` to prepare a change for maintainer review.
Set `PLUMBLINE_BASE_LOCK` to a trusted copy of the approved lock to detect
a change to both the contracts and the local lock.

## Full catalog and history

`maintainer/` contains the full snapshot codec, release-store readers, and
history readers. LLMCatalog reads the full catalog and history from GitHub
release files to serve all offers and model downloads.

## Source checkout

Build and publication tasks remain in `maintainer/`. Use `mix llm_db.pull`,
`mix llm_db.build`, and `mix llm_db.version` from the checkout. Use
`mix llm_db.snapshot.publish` and `mix llm_db.history.rebuild` to publish
the maintained artifacts. The history migration task replaces legacy backfill.
