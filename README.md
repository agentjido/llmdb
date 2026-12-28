# LLM DB - A LLM Model Metadata Database

[![Hex.pm](https://img.shields.io/hexpm/v/llm_db.svg)](https://hex.pm/packages/llm_db)
[![npm](https://img.shields.io/npm/v/@agentjido/llmdb.svg)](https://www.npmjs.com/package/@agentjido/llmdb)
[![Hex Docs](https://img.shields.io/badge/hex-docs-lightgreen.svg)](https://hexdocs.pm/llm_db/)
[![CI](https://github.com/agentjido/llmdb/actions/workflows/ci.yml/badge.svg)](https://github.com/agentjido/llmdb/actions/workflows/ci.yml)
[![License](https://img.shields.io/hexpm/l/llm_db.svg)](https://github.com/agentjido/llmdb/blob/main/LICENSE)
[![Website](https://img.shields.io/badge/website-jido.run-0f172a.svg)](https://jido.run)
[![Ecosystem](https://img.shields.io/badge/ecosystem-jido.run-0ea5e9.svg)](https://jido.run/ecosystem)
[![Discord](https://img.shields.io/badge/discord-join-5865F2.svg?logo=discord&logoColor=white)](https://jido.run/discord)

LLM model metadata catalog with fast, capability-aware lookups. Use simple `"provider:model"` or `"model@provider"` specs, get validated Provider/Model structs, and select models by capabilities. Ships with an offline model catalog.

The Hex package contains one checked catalog at `priv/llm_db/catalog.cdb`. It
stores provider and model metadata as individually compressed MessagePack records.
Lookups include the full catalog and any offers installed in your application.
See the [upgrade notes](guides/api-and-support-policy.md#upgrade-from-2026121)
if you use embedded snapshots, custom filters or maintenance tools.

- **Primary interface**: `model_spec` — a string like `"openai:gpt-4o-mini"` or `"gpt-4o-mini@openai"` (filename-safe)
- **Indexed offline reads** for models, providers, and model lists
- **Minimal dependencies** 

## Why?

LLM model metadata changes constantly. Providers launch new models, rename aliases,
retire previews, change pricing, add modalities, and expose new runtime
capabilities without waiting for downstream libraries to catch up.

LLM DB gives that moving catalog a refreshable snapshot pattern: pull upstream
metadata, validate and normalize it, package it into releases, and let consumers
query a stable local database at runtime. The site at [llmcatalog.dev](https://llmcatalog.dev)
showcases the live catalog and makes those ongoing changes easier to inspect.

## Runtime Metadata Contract

`LLMDB` now distinguishes between descriptive catalog metadata and typed execution
metadata.

- `LLMDB.Provider.runtime` declares provider-wide execution defaults such as
  `base_url`, auth strategy, default headers/query params, config schema, and
  runtime docs
- `LLMDB.Model.execution` declares operation-specific support and the canonical
  API family used to execute that operation
- Evaluation-only models use `capabilities.evaluate: true` and
  `execution.evaluate`. They do not need text or object generation support.
- Rerank models use `capabilities.rerank: true` and `execution.rerank`.
  The `cohere_rerank_compatible` family uses the `cohere_rerank` wire protocol,
  while each provider or model can declare its own base URL and path.
- `catalog_only: true` marks packaged entries that are intentionally
  non-executable

Legacy fields like `base_url`, `doc`, and `extra` remain available during
migration, but `runtime` and `execution` are the intended source of truth for
downstream runtime consumers.

The packaged snapshot is enriched at build time:

- providers with a stable runtime contract gain typed `runtime` metadata
- models with a safe canonical execution lane gain typed `execution` metadata
- remaining packaged entries are marked `catalog_only: true` rather than
  forcing downstream consumers to guess

## Installation

Model metadata is refreshed regularly, so versions follow [CalVer](https://calver.org/) (`YYYY.M.Patch` with no leading zeros):

```elixir
def deps do
  [
    {:llm_db, "~> 2026.12.1"}
  ]
end
```

### Node.js and TypeScript

LLM DB is also available on npm as
[`@agentjido/llmdb`](https://www.npmjs.com/package/@agentjido/llmdb).
It provides offline-first, typed access to the same model metadata catalog.

```bash
npm install @agentjido/llmdb
```

The package requires Node.js 22.14 or newer. See the
[Node.js and TypeScript guide](packages/llmdb/README.md) for API examples and
available entry points.

## model_spec (the main interface)

A `model_spec` is a string in one of two formats:
- `"provider:model"` (e.g., `"openai:gpt-4o-mini"`) — traditional colon format
- `"model@provider"` (e.g., `"gpt-4o-mini@openai"`) — filename-safe format

Both formats are automatically recognized and work interchangeably. Use the `@` format when model specs appear in filenames, CI artifact names, or other filesystem contexts where colons are problematic.

Model lookup and parsing also accept tuples such as `{:provider_atom, "id"}` and `{"provider-id", "id"}`, but prefer the string spec. String provider IDs are normalized to the canonical provider atom.

```elixir
{:ok, model} = LLMDB.model("openai:gpt-4o-mini")
#=> %LLMDB.Model{id: "gpt-4o-mini", provider: :openai, ...}

{:ok, model} = LLMDB.model("gpt-4o-mini@openai")
#=> %LLMDB.Model{id: "gpt-4o-mini", provider: :openai, ...}
```

## Quick Start

```elixir
# Get a model and read metadata
{:ok, model} = LLMDB.model("openai:gpt-4o-mini")
model.capabilities.tools.enabled  #=> true
model.cost.input                  #=> 0.15  (per 1M tokens)
model.limits.context              #=> 128_000

# Model aliases auto-resolve to canonical IDs
{:ok, model} = LLMDB.model("anthropic:claude-haiku-4.5")
model.id  #=> "claude-haiku-4-5-20251001" (canonical ID)

# Select a model by capabilities (returns {provider, id})
{:ok, {provider, id}} = LLMDB.select(
  require: [chat: true, tools: true, json_native: true],
  prefer:  [:openai, :anthropic]
)
{:ok, model} = LLMDB.model({provider, id})

# Sort by optional extra.llmfit size metadata; models without values are last
smallest_models = LLMDB.candidates(
  sort_by: :total_parameters,
  sort_order: :asc
)

# Filter by model architecture
moe_models = LLMDB.candidates(architecture: :moe)
dense_models = LLMDB.candidates(architecture: :dense)
unclassified_models = LLMDB.candidates(architecture: :unknown)

# List providers
LLMDB.providers()
#=> [%LLMDB.Provider{id: :anthropic, ...}, %LLMDB.Provider{id: :openai, ...}]

# Check offline availability
LLMDB.allowed?("openai:gpt-4o-mini") #=> true
```

Architecture classification uses optional llmfit metadata. Models without
usable architecture metadata have the `:unknown` classification.

## API Cheatsheet

- **`model/1`** — `"provider:model"`, `"model@provider"`, `{:provider, id}`, or `{"provider", id}` → `{:ok, %Model{}}` | `{:error, _}`
- **`model/2`** — `provider` atom + `id`, or a spec + options such as `request: true` → `{:ok, %Model{}}` | `{:error, _}`
- **`model/3`** — `provider` atom + `id` + `request: true`, or + `match: :exact` with optional `catalog: :base` and `with_revision: true` → `{:ok, %Model{}}` | `{:ok, %Model{}, revision}` | `{:error, _}`
- **`models/0`** — list all models → `[%Model{}]`
- **`models/1`** — list provider's models → `[%Model{}]`
- **`providers/0`** — list all providers → `[%Provider{}]`
- **`provider/1`** — get provider by atom or name string → `{:ok, %Provider{}}` | `{:error, :not_found}`
- **`select/1`** — pick first match by capabilities → `{:ok, {provider, id}}` | `{:error, :no_match}`
- **`candidates/1`** — get all matches by capabilities → `[{provider, id}]`
- **`capabilities/1`** — get capabilities map → `map()` | `nil`
- **`allowed?/1`** — check availability → `boolean()`
- **`parse/1,2`** — parse spec string (both formats) → `{:ok, {provider, id}}` | `{:error, _}`
- **`parse!/1,2`** — parse spec string, raising on error → `{provider, id}`
- **`format/1,2`** — format `{provider, id}` as string → `"provider:model"` or `"model@provider"`
- **`build/1,2`** — build spec string from input, converting between formats → `String.t()`

See the full function docs in [hexdocs](https://hexdocs.pm/llm_db).

## Data Structures

### Provider

```elixir
%LLMDB.Provider{
  id: :openai,
  name: "OpenAI",
  base_url: "https://api.openai.com",
  env: ["OPENAI_API_KEY"],
  doc: "https://platform.openai.com/docs",
  runtime: %{
    base_url: "https://api.openai.com/v1",
    auth: %{type: "bearer", env: ["OPENAI_API_KEY"]},
    default_headers: %{},
    default_query: %{},
    config_schema: [],
    doc_url: "https://platform.openai.com/docs/api-reference"
  },
  catalog_only: false,
  extra: %{}
}
```

### Model

```elixir
%LLMDB.Model{
  id: "gpt-4o-mini",
  provider: :openai,
  name: "GPT-4o mini",
  family: "gpt-4o",
  doc_url: "https://platform.openai.com/docs/models/gpt-4o-mini",
  limits: %{context: 128_000, output: 16_384},
  cost: %{input: 0.15, output: 0.60},
  capabilities: %{
    chat: true,
    tools: %{enabled: true, streaming: true},
    json: %{native: true, schema: true},
    streaming: %{text: true, tool_calls: true}
  },
  execution: %{
    text: %{supported: true, family: "openai_chat_compatible"},
    object: %{supported: true, family: "openai_chat_compatible"},
    rerank: nil,
    embed: nil,
    image: nil,
    transcription: nil,
    speech: nil,
    realtime: nil
  },
  catalog_only: false,
  tags: [],
  deprecated?: false,
  aliases: [],
  extra: %{}
}
```

## Add models

To install an offer published after your last dependency update, configure the application once.

```elixir
config :llm_db, installed_models: :my_app
```

```sh
mix llm_db.model.install PROVIDER:MODEL_ID
```

Commit the model JSON under `priv/llm_db/models/` and rebuild the application.
The next lookup reads it offline. If a later release bundles the same offer,
remove the installed file and rebuild.

For a single request, build the model inline and pass it to ReqLLM:

```elixir
{:ok, model} = LLMDB.Model.new_inline(%{provider: :openai, id: "my-finetune"})
```
For full catalog and history access, use the data files from GitHub Releases.
See the [consumer integration guide](guides/consumer-integration.md).

## Updating Model Data

The library ships the compiled CDB. To rebuild it from refreshed source data:

```bash
# Fetch upstream data (optional)
mix llm_db.pull

# Build the MessagePack CDB and the JSON exports
mix llm_db.build

# Verify semantic reproducibility without changing the tracked snapshot
mix catalog.verify

```

Catalog pull requests commit mergeable inputs and tests, not
`priv/llm_db/snapshot.json`. The serialized `main` integration workflow owns
that compact distribution artifact. See
[Snapshot Ownership and Integration](guides/snapshot-ownership.md).

Snapshot schema v1 remains the default for JSON exports. To evaluate the
versioned sparse v2 representation side by side without installing it:

```bash
mix llm_db.build --schema-version 2
```

See [Snapshot Formats and Sparse v2 Rollout](guides/snapshot-formats.md) for the
encoding rules, compatibility contract, measured sizes, and rollout gate.

### Maintained history workflow

Migrate legacy Git-tracked metadata history into the snapshot store once:

```bash
mix llm_db.history.migrate_git --publish
```

This writes snapshot-based history artifacts under `priv/llm_db/history/` and
materializes immutable historical snapshots under
`_build/llm_db/snapshot_store/snapshots/`. With `--publish`, it also seeds the
immutable snapshot releases, the compact catalog index, and the latest history
checkpoint.

After that one-time migration, publish each current snapshot and rebuild history
from the published snapshot observation chain:

```bash
mix llm_db.snapshot.publish
mix llm_db.history.rebuild --publish
mix llm_db.history.sync
mix llm_db.history.check
mix llm_db.history.check --allow-outdated
```

The normal rebuild installs the latest published checkpoint and processes only
new snapshot observations. Use `mix llm_db.history.rebuild --full` for an audit
or repair. A full rebuild also creates the checkpoint state that is required by
later incremental runs. An incremental update writes a recovery journal before
it appends data. The next run rolls back an interrupted append before it starts.

The release storage has these growth rules:

- Immutable full snapshot releases grow linearly with changed catalog states.
- Each `catalog-index-<generation>` release contains one complete, versioned
  index asset pair.
- Each `history-latest-<generation>` release contains one complete, versioned
  checkpoint pair.
- GitHub CLI uploads a generation as a draft and publishes it only after both
  assets are present. Published generation assets are not changed.
- The publisher keeps the two latest complete catalog and checkpoint generation
  releases. It removes older releases only after a replacement is public.
- Readers use the newest complete generation. They ignore drafts and incomplete
  releases.
- Existing fixed `catalog-index` and `history-latest` releases remain readable
  as migration fallbacks.
- Legacy immutable `history-*` releases remain readable for migration, but new
  rebuilds do not create more of them.
- Local history event files grow linearly with recorded model changes.

No one-time data rewrite is required. The first publish with this release
creates the first generation releases. Current readers can use the old fixed
releases until those generations exist. Older readers cannot discover later
generation tags and stay on the last fixed generation, so consumers that fetch
live catalog updates must upgrade.

This design keeps content-addressed snapshots for audit use. It prevents the
previous faster-than-linear growth from one new full history release per
snapshot.

For exceptional spec migrations (renames/provider moves that inference cannot match),
add optional lineage overrides in `priv/llm_db/history/lineage_overrides.json`:

```json
{
  "schema_version": 1,
  "lineage": {
    "openai:gpt-4.1": "openai:gpt-4o"
  }
}
```

History artifacts remain optional local/published data.
Hex ships `priv/llm_db/catalog.cdb`. Source builds compile it directly from the
checked-out TOML and pinned caches. The JSON export supplies npm and the public
catalog. See the [record format](guides/snapshot-formats.md#packaged-catalog).

See the [Sources & Engine](guides/sources-and-engine.md) guide for details.

## Using with ReqLLM

Designed to power [ReqLLM](https://github.com/agentjido/req_llm), but fully standalone. Use `model_spec` + `model/1` to retrieve metadata for API calls.

Important: LLMDB custom provider IDs do not automatically create ReqLLM providers.
- For local OpenAI-compatible servers, use `:vllm`.
- For arbitrary provider IDs (for example `:local`), register a ReqLLM provider module:

```elixir
defmodule MyApp.ReqLLM.Providers.Local do
  use ReqLLM.Provider,
    id: :local,
    default_base_url: "http://localhost:8080/v1",
    default_env_key: "OPENAI_API_KEY"

  use ReqLLM.Provider.Defaults

  @provider_schema []
end

# config/config.exs
config :req_llm, custom_providers: [MyApp.ReqLLM.Providers.Local]
```

## Versions and support

Only the latest release of `llm_db` and `@agentjido/llmdb` receives security
fixes. To report a vulnerability privately, follow the
[security policy](https://github.com/agentjido/llmdb/blob/main/SECURITY.md).
For API stability and compatibility guarantees, see the
[API and support policy](guides/api-and-support-policy.md).

## Contributing

### Setup

```bash
mix setup  # Install dependencies and git hooks
```

### Public API checks

Use Elixir 1.20 and run `mix plumbline` before you submit a change.
Run `mix test test/plumbline test/contracts` to check the declarations and
behavior of the public API. The contracts cover every public module,
including `LLMDB`, `LLMDB.Model`, `LLMDB.Provider` and `LLMDB.Pricing`.
A change to these declarations needs maintainer review. See the [support policy](guides/api-and-support-policy.md).

### Git Hooks

This project uses [git_hooks](https://hex.pm/packages/git_hooks) to enforce code quality. Hooks install automatically on `mix compile` in dev:

| Hook | Action |
|------|--------|
| **commit-msg** | Validates [conventional commit](https://www.conventionalcommits.org/) format |
| **pre-commit** | Runs formatting and `mix catalog.verify` without modifying the tracked snapshot |
| **pre-push** | Runs `mix quality` (format, compile warnings, dialyzer, credo) |

### Conventional Commits

All commits must follow conventional commit format:

```
type(scope): description

# Examples:
feat: add new provider support
fix: resolve model lookup edge case
docs: update API documentation
chore: update dependencies
```

Types: `feat`, `fix`, `docs`, `style`, `refactor`, `perf`, `test`, `build`, `ci`, `chore`, `revert`

## Docs & Guides

- [API and Support Policy](guides/api-and-support-policy.md) — Stable APIs, extension points, internal modules, and compatibility guarantees
- [Using the Data](guides/using-the-data.md) — Runtime API and querying
- [Consumer Integration](guides/consumer-integration.md) — Best practices for libraries using llm_db
- [Runtime Filters](guides/runtime-filters.md) — Load-time and runtime filtering
- [Sources & Engine](guides/sources-and-engine.md) — ETL pipeline, data sources, precedence
- [Snapshot Ownership and Integration](guides/snapshot-ownership.md) — Generated-file ownership, bootstrap, packages, and migration
- [Schema System](guides/schema-system.md) — Zoi validation and data structures
- [Model Struct Evolution Proposal](guides/model-struct-evolution-proposal.md) — Proposed conditional pricing and richer capability metadata
- [Release Process](guides/release-process.md) — Snapshot-based releases

## License

Apache-2.0 - see LICENSE file for details.
