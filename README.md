# LLM DB

[![Hex.pm](https://img.shields.io/hexpm/v/llm_db.svg)](https://hex.pm/packages/llm_db)
[![HexDocs](https://img.shields.io/badge/hex-docs-green.svg)](https://hexdocs.pm/llm_db/)
[![CI](https://github.com/agentjido/llmdb/actions/workflows/ci.yml/badge.svg)](https://github.com/agentjido/llmdb/actions/workflows/ci.yml)
[![License](https://img.shields.io/hexpm/l/llm_db.svg)](https://github.com/agentjido/llmdb/blob/main/LICENSE)
[![Ecosystem](https://img.shields.io/badge/ecosystem-jido.run-0ea5e9.svg)](https://jido.run/ecosystem)
[![Discord](https://img.shields.io/badge/discord-join-5865F2.svg?logo=discord&logoColor=white)](https://jido.run/discord)

LLM DB is a model metadata catalog for Elixir applications that choose, check
or price large language models. Providers keep changing model names, prices and
capabilities, so hand-kept tables go stale. Each LLM DB release packages a
validated catalog, and your code reads any model's capabilities, limits and
prices offline, without an API key.

LLM DB provides model metadata, while ReqLLM sends the API requests. LLM DB
works without Jido or ReqLLM.

[Documentation](https://hexdocs.pm/llm_db/) · [Jido ecosystem](https://jido.run/ecosystem)

> **Status:** This README documents llm_db 2026.12.3, the latest Hex release.
> Changes on `main` appear here when they ship in a release.

## Why LLM DB?

Without a catalog, each application copies context limits and prices from
provider pages into its own config, or calls each provider's models endpoint,
which needs that provider's key and, for providers such as OpenAI, lists model
IDs without prices or limits. LLM DB merges
models.dev, OpenRouter, provider sources and reviewed overrides into one
validated schema, and each release packages the result:

- **Offline lookups** by `"provider:model"` spec or alias, as typed structs. See the [Quick start](#quick-start).
- **Selection by capability** instead of by name. See [Choose a model by capability](#choose-a-model-by-capability).
- **Prices, including tiered rates**. See [Price a request](#price-a-request).
- **How to call a model**: endpoint, auth and API family. See [Check how a model is called](#check-how-a-model-is-called).
- **An approved-model list** that every lookup respects. See [Restrict lookups to approved models](#restrict-lookups-to-approved-models).
- **Newer models** between releases. See [Install a model newer than your release](#install-a-model-newer-than-your-release).

## Installation

LLM DB requires Elixir 1.18 or later. Add it to `deps/0` in `mix.exs`:

```elixir
def deps do
  [
    {:llm_db, ">= 2026.12.3"}
  ]
end
```

Run `mix deps.get`. The package contains the built catalog, so lookups need no
configuration, network access or credentials. `mix.lock` keeps you on the
release you installed until you run `mix deps.update llm_db`. See
[Versions and support](#versions-and-support) for what a new release can change.

## Quick start

This script looks up a model, reads its limits, capabilities and price, and
resolves an alias. Save it as `quickstart.exs` in your project and run
`mix run quickstart.exs`, or paste it into `iex -S mix`.

```elixir
{:ok, model} = LLMDB.model("openai:gpt-4o-mini")

IO.inspect({model.name, model.limits.context, model.limits.output})
#=> {"GPT-4o mini", 128000, 16384}

IO.inspect({model.capabilities.tools.enabled, model.cost.input, model.cost.output})
#=> {true, 0.15, 0.6}

# An alias resolves to the canonical, dated model ID
{:ok, haiku} = LLMDB.model("anthropic:claude-haiku-4.5")
IO.inspect({haiku.id, haiku.aliases})
#=> {"claude-haiku-4-5-20251001", ["claude-haiku-4-5", "claude-haiku-4.5"]}

# "model@provider" is the filename-safe form of the same spec
IO.inspect(LLMDB.parse("gpt-4o-mini@openai"))
#=> {:ok, {:openai, "gpt-4o-mini"}}

IO.inspect(LLMDB.model("openai:no-such-model"))
#=> {:error, :not_found}
```

`cost.input` and `cost.output` are US dollars per million tokens. The values
come from the 2026.12.3 catalog; a later release can report different prices.
Use the `@` form where colons cause trouble, such as filenames and CI artifact
names. [Model Spec Formats](https://hexdocs.pm/llm_db/2026.12.3/model-spec-formats.html)
covers both formats, tuple specs and local aliases.

## How the catalog works

The catalog is built before release and read in your application:

```text
models.dev, OpenRouter, provider sources, reviewed TOML overrides
  -> build: validate, merge and enrich records       (maintainers)
  -> priv/llm_db/catalog.cdb, packaged in the release (Hex)
  -> LLMDB.model/1, select/1, candidates/1 ...        (your application)
       plus any offers installed under priv/llm_db/models/
```

- **Model spec**: `"provider:model"`, `"model@provider"` or `{:provider, "model"}`.
- **Canonical ID and aliases**: each model has one canonical ID, usually the
  dated release, and aliases that resolve to it. Filters match canonical IDs.
- **Provider and model records**: `LLMDB.Provider` and `LLMDB.Model` structs,
  validated against the [schema](https://hexdocs.pm/llm_db/2026.12.3/schema-system.html).
- **Catalog revision**: `LLMDB.loaded_catalog_revision/0` returns the snapshot
  ID and build time. `LLMDB.model/3` with `match: :exact, with_revision: true`
  returns a model with the revision it came from.

The first lookup verifies the catalog file's checksum and revision, then each
lookup reads only the records it needs. Lookups make no network request.
`LLMDB.fetch_model/2` is the only call that goes online, and only when you call
it. Your application owns which models it allows and which extra offers it
installs. LLM DB owns the data, its validation and the lookup rules.

### The runtime metadata contract

Each record carries descriptive metadata, such as names, limits, prices and
capabilities, and typed execution metadata for code that sends requests:

- `LLMDB.Provider.runtime` declares provider-wide execution defaults: `base_url`,
  auth strategy, default headers and query parameters, config schema and docs.
- `LLMDB.Model.execution` declares, per operation (`text`, `object`, `embed`,
  `image`, `rerank`, `evaluate` and others), whether it is supported and which
  canonical API family and path execute it.
- Evaluation-only models use `capabilities.evaluate: true` and
  `execution.evaluate`. They don't need text or object generation support.
- Rerank models use `capabilities.rerank: true` and `execution.rerank`. The
  `cohere_rerank_compatible` family uses the `cohere_rerank` wire protocol,
  while each provider or model can declare its own base URL and path.
- `catalog_only: true` marks an entry that describes a model but has no safe
  execution lane. A catalog entry is not a promise that any client can call it.

The build adds `runtime` to providers with a stable runtime contract and
`execution` to models with a safe canonical execution lane, and marks the rest
`catalog_only: true` rather than leaving clients to guess. In 2026.12.3,
9,443 of the 11,612 models that `LLMDB.models/0` returns are `catalog_only`.
Legacy fields such as `base_url`, `doc` and `extra` remain during migration,
but `runtime` and `execution` are the source of truth for runtime clients.

## Examples

Each example runs against 2026.12.3 with no API key. Save a script in your
project and run it with `mix run <file>`, or paste it into `iex -S mix`.

### Choose a model by capability

`select/1` returns the first model that meets the requirements, and
`candidates/1` returns all of them. `require` and `forbid` take capability
flags, `scope` limits the search to one provider, and `prefer` orders
providers without excluding others.

```elixir
IO.inspect(LLMDB.select(require: [chat: true, tools: true], prefer: [:anthropic, :openai]))
#=> {:ok, {:anthropic, "claude-sonnet-5-5"}}

openai = LLMDB.candidates(require: [chat: true, tools: true], forbid: [reasoning: true], scope: :openai)
IO.inspect(Enum.take(openai, 3))
#=> [openai: "gpt-4o-2024-08-06", openai: "gpt-4.1-mini", openai: "gpt-4.1"]

# No OpenAI or Anthropic model has native JSON mode, so another provider wins
IO.inspect(LLMDB.select(require: [chat: true, tools: true, json_native: true], prefer: [:openai, :anthropic]))
#=> {:ok, {:inference, "glm-5.2"}}

# Mixture-of-experts chat models, smallest GPU memory need first
local = LLMDB.candidates(require: [chat: true], architecture: :moe, sort_by: :minimum_vram_gb)
IO.inspect(Enum.take(local, 3))
#=> [openrouter: "inclusionai/ling-3.0-tiny", fastrouter: "openai/gpt-oss-20b", vercel: "openai/gpt-oss-20b"]
```

Results change as releases add models, so check a selection after you upgrade.
`architecture` and the size sorts (`:total_parameters`, `:active_parameters`,
`:minimum_ram_gb`, `:minimum_vram_gb`) use optional llmfit metadata. Models
without it sort last, and their architecture is `:unknown`.
[Select and Filter Models](https://hexdocs.pm/llm_db/2026.12.3/runtime-filters.html)
lists every capability flag.

### Price a request

`LLMDB.Pricing.resolve/2` returns the rate for each meter given what you know
about the request. Gemini 3.1 Pro Preview charges more per token once the
input exceeds 200,000 tokens. The `api` and `service_tier` values rule out
batch, flex and priority pricing.

```elixir
{:ok, model} = LLMDB.model("google:gemini-3.1-pro-preview")

cost = fn input_tokens, output_tokens ->
  context = %{input_tokens: input_tokens, api: "standard", service_tier: "standard"}
  meters = ["input_tokens", "output_tokens"]
  {:ok, %{currency: "USD", rates: rates}} = LLMDB.Pricing.resolve(model, meters: meters, context: context)

  usd = fn meter, tokens -> tokens * rates[meter].rate / rates[meter].per end
  Float.round(usd.("input_tokens", input_tokens) + usd.("output_tokens", output_tokens), 4)
end

IO.inspect({cost.(50_000, 2_000), cost.(300_000, 2_000)})
#=> {0.124, 1.236}

IO.inspect(LLMDB.Pricing.resolve(model, meters: ["input_tokens"]))
#=> {:error, {:missing_context, ["input_tokens"]}}
```

When the rate depends on a fact you didn't supply, `resolve/2` returns
`{:error, {:missing_context, keys}}` instead of guessing. You supply token
counts and calculate the total.
[Pricing and Billing](https://hexdocs.pm/llm_db/2026.12.3/pricing-and-billing.html)
covers cache, tool and modifier components.

### Check how a model is called

A request client reads the provider's `runtime` and the model's `execution`
metadata, described in [the runtime metadata contract](#the-runtime-metadata-contract).
This script reads the API key variable, auth style, endpoint and API family for
Claude Haiku 4.5, then a model that is only described in the catalog.

```elixir
{:ok, provider} = LLMDB.provider(:anthropic)
IO.inspect({provider.runtime.base_url, provider.runtime.auth.type, provider.runtime.auth.env})
#=> {"https://api.anthropic.com", "x_api_key", ["ANTHROPIC_API_KEY"]}

{:ok, model} = LLMDB.model("anthropic:claude-haiku-4.5")
text = model.execution.text
IO.inspect({model.catalog_only, text.supported, text.family, text.path})
#=> {false, true, "anthropic_messages", "/v1/messages"}

{:ok, listed} = LLMDB.model("stepping_stone:zai-org/GLM-5.3-Flash")
IO.inspect({listed.catalog_only, listed.execution})
#=> {true, nil}
```

A client should refuse a `catalog_only` model or an operation without
`supported: true`, rather than guess an endpoint.
[Schema System](https://hexdocs.pm/llm_db/2026.12.3/schema-system.html)
describes every provider and model field.

### Restrict lookups to approved models

`LLMDB.load/1` reloads the catalog with `allow` and `deny` filters. Every lookup
and selection then sees only the allowed models until the next load. Filters
match canonical IDs and accept `*` globs; an alias such as `claude-haiku-4.5`
in a filter matches nothing.

```elixir
{:ok, _} = LLMDB.load(allow: %{anthropic: ["claude-haiku-*"], openai: ["gpt-4o-mini"]}, deny: %{})

IO.inspect(LLMDB.allowed?("anthropic:claude-haiku-4.5"))
#=> true

IO.inspect(LLMDB.model("openai:gpt-4.1"))
#=> {:error, :not_found}

IO.inspect(LLMDB.candidates(require: [chat: true, tools: true]))
#=> [openai: "gpt-4o-mini", anthropic: "claude-haiku-5-5", anthropic: "claude-haiku-4-5-20251001"]

# Restore the full catalog
{:ok, _} = LLMDB.load()
```

The filter applies to the whole VM, and loading it keeps the filtered catalog
in memory. To set the same policy for your application, use the configuration
in [Configuration essentials](#configuration-essentials).
[Consumer Integration](https://hexdocs.pm/llm_db/2026.12.3/consumer-integration.html#configuration-allow-deny-filters)
explains canonical IDs in filters.

### Install a model newer than your release

When LLMCatalog lists an offer that your installed release lacks,
`mix llm_db.model.install` downloads its definition into your application. Set
`config :llm_db, installed_models: :my_app` in `config/config.exs`, using your
application's name, then run the task with the exact provider and model ID:

```bash
mix llm_db.model.install PROVIDER:MODEL_ID
```

The task makes one HTTPS request to `llmcatalog.dev` and writes
`priv/llm_db/models/PROVIDER-<sha256 of MODEL_ID>.json`. Commit that file and
recompile. `LLMDB.model("PROVIDER:MODEL_ID")` then finds the offer offline.
An offer the release already contains is refused:

```text
** (Mix) openai:gpt-4o-mini is already in the base catalog. Use it directly.
```

When a later release bundles the same offer, delete the installed file and
recompile. The task can only install offers that LLMCatalog serves and your
release lacks.
[Consumer Integration](https://hexdocs.pm/llm_db/2026.12.3/consumer-integration.html#install-one-offer)
covers packaging and the full catalog files.

### Use a custom provider with ReqLLM

LLM DB provider IDs don't create ReqLLM providers. For a local
OpenAI-compatible server, use ReqLLM's `:vllm` provider. For any other provider
ID, such as `:local`, add `{:req_llm, "~> 1.33"}` to your dependencies and
register a ReqLLM provider module:

```elixir
# lib/my_app/req_llm/providers/local.ex
defmodule MyApp.ReqLLM.Providers.Local do
  use ReqLLM.Provider,
    id: :local,
    default_base_url: "http://localhost:8080/v1",
    default_env_key: "LOCAL_LLM_API_KEY"

  use ReqLLM.Provider.Defaults

  @provider_schema []
end
```

```elixir
# config/config.exs
import Config

config :req_llm, custom_providers: [MyApp.ReqLLM.Providers.Local]
```

Then check the registration and build a model the catalog doesn't contain:

```elixir
IO.inspect(ReqLLM.Providers.get(:local))
#=> {:ok, MyApp.ReqLLM.Providers.Local}

IO.inspect(LLMDB.model("local:my-model"))
#=> {:error, :unknown_provider}

{:ok, model} = LLMDB.Model.new_inline(%{provider: :local, id: "my-model"})
IO.inspect({model.provider, model.id})
#=> {:local, "my-model"}
```

Pass that model to ReqLLM, for example `ReqLLM.generate_text(model, "Hello")`,
to send a request to `http://localhost:8080/v1`; that call needs a server
running there. The [ReqLLM documentation](https://hexdocs.pm/req_llm/1.33.0/ReqLLM.html)
covers providers and requests.

## Configuration essentials

The catalog needs no configuration. Set these keys in `config/config.exs` when
your application needs an approved-model list or installed offers:

```elixir
import Config

config :llm_db,
  filter: %{
    allow: %{anthropic: ["claude-haiku-*"], openai: ["gpt-4o-mini"]},
    deny: %{}
  },
  installed_models: :my_app
```

`filter` applies to the first lookup and every lookup after it, with the same
rules as `LLMDB.load/1`. `installed_models` names the application that holds
`priv/llm_db/models/`. A standard release reads `catalog.cdb` from the
`llm_db` priv directory. A standalone escript can't, so set
`config :llm_db, compile_embed: true` in the root project before compiling
dependencies; see
[Packaging](https://hexdocs.pm/llm_db/2026.12.3/consumer-integration.html#packaging).

## Rebuilding the catalog and its history (maintainers)

This section is for LLM DB maintainers working in a source checkout of this
repository. Applications never run these tasks: the Hex package already
contains the built catalog and doesn't include them.

### Rebuild the packaged catalog

```bash
mix llm_db.pull       # refresh upstream source caches (network)
mix llm_db.build      # build the MessagePack CDB and the JSON exports
mix catalog.verify    # check the build reproduces, without changing tracked files
```

Catalog pull requests commit mergeable inputs and tests, not
`priv/llm_db/snapshot.json`. The serialized `main` integration workflow owns
that file; see
[Snapshot Ownership and Integration](https://hexdocs.pm/llm_db/2026.12.3/snapshot-ownership.html).
Snapshot schema v1 remains the default for JSON exports. To evaluate the sparse
v2 representation side by side, run `mix llm_db.build --schema-version 2`; see
[Snapshot Formats](https://hexdocs.pm/llm_db/2026.12.3/snapshot-formats.html).
[Sources and Engine](https://hexdocs.pm/llm_db/2026.12.3/sources-and-engine.html)
describes the pipeline and source precedence.

### Maintain the published history

These commands read GitHub releases in `agentjido/llmdb`, and the `--publish`
and `snapshot.publish` steps create them. Set `GH_TOKEN` or `GITHUB_TOKEN` to
avoid GitHub's anonymous rate limit. Publishing also needs the GitHub CLI
signed in with write access. Migrate legacy Git-tracked history into the
snapshot store once:

```bash
mix llm_db.history.migrate_git --publish
```

This writes history artifacts under `priv/llm_db/history/` and immutable
snapshots under `_build/llm_db/snapshot_store/snapshots/`. With `--publish` it
also seeds the snapshot releases, the catalog index and the first history
checkpoint. After that, publish each new snapshot and rebuild history from the
published snapshot chain:

```bash
mix llm_db.snapshot.publish
mix llm_db.history.rebuild --publish
mix llm_db.history.sync
mix llm_db.history.check
```

`mix llm_db.history.check --allow-outdated` accepts an older local bundle. A
normal rebuild installs the latest published checkpoint and processes only new
snapshots. `mix llm_db.history.rebuild --full` rebuilds everything for an audit
or repair, and creates the checkpoint state later incremental runs need. If an
incremental update is interrupted, the next run rolls it back before it starts.

Release storage follows these rules:

- Full snapshot releases are immutable and grow linearly with changed catalog
  states. Local history event files grow linearly with recorded model changes.
- Each `catalog-index-<generation>` and `history-latest-<generation>` release
  holds one complete, versioned asset pair. The GitHub CLI uploads a generation
  as a draft and publishes it once both assets are present.
- The publisher keeps the two latest complete generations of each and removes
  older ones only after a replacement is public. Readers use the newest
  complete generation and ignore drafts and incomplete releases.
- The fixed `catalog-index` and `history-latest` releases and the legacy
  `history-*` releases stay readable as migration fallbacks; rebuilds don't
  create more of them. Readers older than generation releases stay on the last
  fixed generation, so consumers of live catalog updates must upgrade.

When inference can't match a rename or provider move, add a lineage override in
`priv/llm_db/history/lineage_overrides.json`:

```json
{
  "schema_version": 1,
  "lineage": {
    "openai:gpt-4.1": "openai:gpt-4o"
  }
}
```

[Release Process](https://hexdocs.pm/llm_db/2026.12.3/release-process.html)
covers versioning, tagging and the publication report.

## When to use something else

- To send requests to a model, use [ReqLLM](https://hexdocs.pm/req_llm). It
  reads its model metadata from LLM DB.
- For Node.js 22.14 or later, use the npm package
  [`@agentjido/llmdb`](https://www.npmjs.com/package/@agentjido/llmdb). It has
  the same catalog and version numbers.
- To browse models and their price and limit history in a web page, use
  [llmcatalog.dev](https://llmcatalog.dev), which is built on LLM DB.
- When you need the models your own account can call right now, query the
  provider's models endpoint. LLM DB describes what providers offer, not what
  one account can use.

## Documentation

- [Using the Data](https://hexdocs.pm/llm_db/2026.12.3/using-the-data.html): first lookups, provider lists and capability queries.
- [`LLMDB` reference](https://hexdocs.pm/llm_db/2026.12.3/LLMDB.html): every lookup, selection and spec function.
- [Select and Filter Models](https://hexdocs.pm/llm_db/2026.12.3/runtime-filters.html): `require`, `forbid`, `prefer`, scopes and sorting.
- [Consumer Integration](https://hexdocs.pm/llm_db/2026.12.3/consumer-integration.html): aliases, filters, packaging, installed offers and the full catalog files.
- [Pricing and Billing](https://hexdocs.pm/llm_db/2026.12.3/pricing-and-billing.html): price components, conditions and `LLMDB.Pricing`.
- [API and Support Policy](https://hexdocs.pm/llm_db/2026.12.3/api-and-support-policy.html): supported interfaces and upgrade notes from 2026.12.1.

## Versions and support

- Current release: 2026.12.3, installed with `{:llm_db, ">= 2026.12.3"}`.
- Versioning: calendar versions, `YYYY.M.PATCH`. The year and month say when a
  release was cut, and `PATCH` counts releases within that month. A new version
  of any kind promises newer catalog data, not unchanged results: any release
  can change prices, add or retire models, and change what `select/1` returns.
  The interfaces in the [API and Support Policy](https://hexdocs.pm/llm_db/2026.12.3/api-and-support-policy.html)
  stay supported across releases. Removing one, or an accepted artifact format
  or model field, needs a breaking release whose deprecation notes name the
  replacement and removal window. Read the changelog before `mix deps.update llm_db`.
- Supported: Elixir 1.18 or later (`~> 1.18`). CI tests Elixir 1.18 and 1.19 on
  OTP 27 and 28, and runs the public API check on Elixir 1.20 with OTP 29.
- Maintenance: only the latest release gets fixes, catalog updates and security
  fixes. Older releases, including earlier patches from the same month, are not
  patched. The Hex and npm packages share each version.
- Report security issues privately as described in the
  [security policy](https://github.com/agentjido/llmdb/blob/main/SECURITY.md).
  Release notes are in the [changelog](https://hexdocs.pm/llm_db/2026.12.3/changelog.html).

## Community and contributing

- Ask questions in the [Jido Discord](https://jido.run/discord).
- Report bugs and data errors in [GitHub issues](https://github.com/agentjido/llmdb/issues).
- Read [CONTRIBUTING.md](https://github.com/agentjido/llmdb/blob/main/CONTRIBUTING.md)
  for setup, Git hooks, Conventional Commits and the public API checks.

## License

[Apache-2.0](https://github.com/agentjido/llmdb/blob/main/LICENSE)
