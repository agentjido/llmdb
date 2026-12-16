# Sources and Engine

Build the catalog from an LLMDB source checkout in the default `dev` Mix
environment. The checkout provides `LLMDB.Engine`, `LLMDB.Source`, and
`LLMDB.Snapshot.Builder`.

`LLMDB.Engine` loads the selected sources. By default, it uses
the sources in the `:llm_db` application configuration. It validates and merges the source layers,
then enriches the provider and model records. The compiler applies pricing
defaults and writes MessagePack records directly to the CDB. The JSON export
keeps the original prices. Consumers query the CDB through `LLMDB`.

## Source Behaviour

Sources implement `LLMDB.Source`:

```elixir
@callback load(opts :: map()) :: {:ok, data :: map()} | {:error, term()}
@callback pull(opts :: map()) ::
            :noop | {:ok, cache_path :: String.t()} | {:error, term()}
```

`pull/1` is optional. Remote sources use it to refresh a local cache; `load/1`
reads that cache and performs no network request.

### Canonical Format

Each outer key is a provider ID string. Its value is a provider map with atom
keys and a `:models` list. Model maps also use atom keys:

```elixir
%{
  "openai" => %{
    id: :openai,
    name: "OpenAI",
    base_url: "https://api.openai.com/v1",
    models: [
      %{
        id: "gpt-4o",
        provider: :openai,
        name: "GPT-4o",
        capabilities: %{chat: true}
      }
    ]
  }
}
```

Use `LLMDB.Source.assert_canonical!/1` for the fast shape assertion. Full Zoi
validation happens in the Engine.

## Built-in Sources

### Remote cached sources

Use these built-in adapters from an LLMDB source checkout.

Models.dev, OpenRouter, OpenAI, Anthropic, Google, Meta, xAI, ZenMux, LLM API,
Inference.net, and Llmfit have source adapters. Run `mix llm_db.pull` to refresh
their repository-local cache. The Engine then reads that cache through each
source's `load/1`.

### Meta Model API discovery

Set `META_API_KEY` in your environment, then run:

```sh
mix llm_db.pull --source meta
mix catalog.verify
```

The source requests `GET https://api.meta.ai/v1/models` with bearer authentication.
It stores a cache and provenance manifest under `priv/llm_db/remote`. Configure
`:meta_cache_dir` to change this directory. `Meta.load/1` reads the cache without
a network request or credentials. Tests can pass `:api_key`, `:cache_dir`, `:url`,
and `:req_opts`; no live key is required for tests.

Add the repository Actions secret **`META_API_KEY`** to enable Meta discovery in
the scheduled `build-metadata.yml` workflow. The workflow already passes this
secret to `mix llm_db.pull`. An absent or empty key skips the source. HTTP and
transport failures preserve the last good cache and make the pull task report
a failure. Returned errors do not contain credentials or response bodies.

The registry list is specific to a team. A new response does not remove models
from the previous cache or the reviewed catalog. Discovery records preserve
`id`, `created`, and `owned_by`. `created` stays registry metadata; it is not a
public release date. The source does not require optional client metadata and
does not infer prices, limits, or capabilities from a sparse response.

The local Meta overlay has higher precedence. It supplies the reviewed Muse
Wonder prices and capabilities even without a cache. Unreviewed registry entries
stay catalog-only. Muse Code and subscription-only Muse Wonder Full are excluded
from direct API discovery. The reviewed sources do not publish a maximum output
limit for Muse Wonder, so that field remains unset.

The overlay sets `extra.unpublished_limits = ["output"]`. This build-time
directive removes an unverified output limit inherited from another source.
It can name `context`, `input`, or `output`. Other limits and reviewed prices
remain available.

References: [Meta model registry](https://dev.meta.ai/docs/models),
[registry schema](https://dev.meta.ai/docs/api-reference/models/schemas), and
[Meta prices](https://dev.meta.ai/docs/pricing-rate-limits).

The LLM API source reads the public `https://api.llmapi.ai/v1/models` catalog.
Run `mix llm_db.pull --source llmapi` to refresh it without credentials, then
`mix catalog.verify` to verify the effective snapshot. Runtime loading
does not make network requests.

LLM API model contracts use the shared OpenAI Chat Completions adapter only
when every advertised fallback route supports Chat. Media models and models
with Responses-only routes remain catalog-only. Capabilities are intersected
across fallback routes, and unpublished output limits remain absent. Object
contracts require tools, tool choice, and the `max_tokens` parameter used by
the shared adapter's default object request.

Published one-hour cache-write prices have separate duration-scoped components.
When supported input modalities have different token rates, the source retains
the base `cost` summary and raw fees but excludes the flat `token.input`
component. Complete input pricing then requires a token split by modality;
`extra.pricing_input_split_required` identifies these models.

The Inference.net source reads the public
`https://api.inference.net/v1/models` catalog without credentials. Run
`mix llm_db.pull --source inference` to refresh it, then run
`mix catalog.verify`. The source records model limits, token prices,
modalities, reasoning effort values, endpoint support, and privileged-access
flags. It also adds the reviewed OpenAI Chat Completions execution contract.
Runtime requests use `INFERENCE_API_KEY` and
`https://api.inference.net/v1`.

The Superlinked source reads the account-visible Superlinked Inference Engine
catalog from `https://api.superlinked.com/v1/models`. Set `SIE_API_KEY` or
`SUPERLINKED_API_KEY`, run
`mix llm_db.pull --source superlinked`, and then run
`mix llm_db.build`. The source keeps earlier models when an
account-specific reply omits them. Token-output models get the OpenAI Chat
Completions contract. Dense-output models get the OpenAI Embeddings contract.
Score output records rerank capability. Native sparse, multivector, extraction,
and OCR operations remain catalog metadata only.

### Local TOML

```elixir
{LLMDB.Sources.Local, %{dir: "priv/llm_db/local"}}
```

The directory contains one subdirectory per provider. Each provider directory
contains `provider.toml` and model TOML files. The adapter injects the provider
ID from the directory name.

## Configuring Build-time Sources

```elixir
config :llm_db,
  sources: [
    {LLMDB.Sources.ModelsDev, %{}},
    {LLMDB.Sources.Local, %{dir: "priv/llm_db/local"}}
  ]
```

Later sources take precedence. The engine applies local TOML overrides last.
It starts with the configured sources. An empty source list produces an
empty preview and a warning. A complete build rejects missing or empty layers.

## Build pipeline

1. Load each source and check its structure.
2. Normalize provider IDs, dates, and modalities. Validate each source with Zoi.
3. Merge offers by provider and model ID. Apply exclusions and validate the
   merged records.
4. Apply lifecycle and execution rules. Group the models by provider.
5. Write the validated catalog to CDB. The writer applies the effective
   prices to the indexed offers.

`mix compile` needs only the pinned inputs and local TOML. The compiler
computes the same content ID as the publication workflow and writes
`priv/llm_db/catalog.cdb`. It does not read or write `snapshot.json`.

Consumers pass filters and preferences to `LLMDB.candidates/1` and
`LLMDB.select/1`. `mix llm_db.model.install` adds complete offers to an app.

## Supported Maintainer Tasks

- `mix llm_db.pull` — fetch and cache upstream source data.
- `mix llm_db.build` — write a CDB and the JSON publication files from the
  same validated catalog. The JSON export keeps the original prices.
- `mix catalog.verify` — build and recheck the effective semantic snapshot
  without modifying the tracked distribution baseline.
- `mix llm_db.snapshot.publish` — publish an immutable snapshot release.

Downstream applications use the CDB that ships in the Hex package.

Catalog pull requests commit source inputs and tests. The serialized `main`
integration workflow owns `priv/llm_db/snapshot.json`; see
[Snapshot Ownership and Integration](snapshot-ownership.md).

## Custom Source Example

```elixir
defmodule MyApp.InternalModels do
  @behaviour LLMDB.Source

  @impl true
  def load(_opts) do
    {:ok,
     %{
       "internal" => %{
         id: :internal,
         name: "Internal",
         models: [
           %{
             id: "custom-gpt",
             provider: :internal,
             capabilities: %{chat: true}
           }
         ]
       }
     }}
  end
end

config :llm_db, sources: [{MyApp.InternalModels, %{}}]
```

Custom sources are supported build-time extensions. Their output contract is
stable, while Engine implementation modules are internal and may change behind
that contract.


## Family lifecycle policy

The canonical build reads `priv/llm_db/local/deprecated-families.toml` after the
source merge. Each family table lists exact provider and model IDs. Review the
matched offers when you add a family. The policy sets the existing deprecation
fields and keeps explicit retirements and lifecycle dates. The full snapshot
retains the matched records.

Each LLMDB version release includes `catalog-full.json` and
`catalog-manifest.json`. The manifest links the version to the full snapshot
ID, asset name, byte count, and SHA-256 digest. The release workflow verifies
the downloaded asset against the canonical snapshot at the tag.
