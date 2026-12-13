# @agentjido/llmdb

Offline-first, typed access to the LLM DB model metadata catalog.

The default API loads one generated provider shard at a time. It performs no
network requests. Provider modules are cached after their first use.

This package is an NPM spike. The Elixir pipeline in
[agentjido/llmdb](https://github.com/agentjido/llmdb) owns all metadata,
validation, and snapshot integrity.

## Install

```bash
npm install @agentjido/llmdb
```

The package is ESM-only and requires Node.js 22.14 or newer.

## Lazy API

Use the default API for most applications:

```ts
import { llmdb } from "@agentjido/llmdb";

const model = await llmdb.get("openai:gpt-5.4");

model.limits?.context;
model.cost?.input;
```

`get` returns a model or throws a typed error. `find` returns `undefined`:

```ts
const model = await llmdb.find("openai:gpt-5.4");
```

Load one provider and use it synchronously:

```ts
const openai = await llmdb.provider("openai");

openai.get("gpt-5.4");
openai.find("gpt-5.4");
openai.models();
```

Preload providers before a request path:

```ts
await llmdb.preload(["openai", "anthropic"]);
```

## Direct provider import

Direct provider imports give bundlers an explicit boundary and provide model-ID
autocomplete:

```ts
import openai from "@agentjido/llmdb/providers/openai";

const model = openai.get("gpt-5.4");
```

## Full catalog

Import the complete synchronous catalog only when you need it:

```ts
import { catalog } from "@agentjido/llmdb/full";

const model = catalog.get("openai:gpt-5.4");
```

The canonical wire snapshot is also available through an explicit entrypoint:

```ts
import snapshot from "@agentjido/llmdb/snapshot";
```

`@agentjido/llmdb/raw` is an alias for the same snapshot entrypoint.

## Errors

The package exports:

- `InvalidModelSpecError`
- `ProviderNotFoundError`
- `ModelNotFoundError`

## Data ownership

The data flow is one way:

```text
Elixir sources and ETL
        |
        v
priv/llm_db/snapshot.json
        |
        v
mix llm_db.npm.export
        |
        v
generated provider shards
        |
        v
NPM entrypoints
```

Generated shards, TypeScript loader tables, and `dist` files are not committed.
The export task reconstructs the canonical snapshot from its shards and runs
the existing Elixir integrity check.

The built provider entrypoints use shared dictionaries for object keys, strings,
and repeated objects and arrays. The structure dictionary has at most 64
entries. Each reference expands to a separate object or array. Direct provider,
lazy, full-catalog, and raw snapshot imports keep the same API and all catalog
data. The package check verifies that the provider modules reconstruct the
source snapshot exactly.

The size limits are 2,000,000 bytes packed, 7,100,000 bytes unpacked, and
700,000 bytes for each provider JavaScript entrypoint. Run `npm run npm:check`
at the repository root to check the package and report the largest provider
entrypoints. Both metadata publication workflows run this check before they
commit generated data or publish a snapshot.

Run `npm run size:report --workspace @agentjido/llmdb` to measure every
provider, model field, repeated object key, null literal, and large metadata
group. For the snapshot in release 2026.8.3, the source provider JSON is
7,691,333 bytes. Object keys use 4,395,004 bytes, with 4,329,856 bytes from
repeated keys. The 58,774 null literals use 235,096 bytes. Model `extra` fields
use about 2.40 MB, including about 445 KB of `llmfit` data and 140 KB of
benchmark data.

Provider entrypoints use JavaScript modules. Direct synchronous provider
imports and common bundlers need no file-system access or decompression.

The NPM version is downstream from the `@version` value in `mix.exs`. Run
`npm run npm:sync` at the repository root after the Elixir version changes.


## Explicit metadata lookup and full downloads

Use the existing lookup APIs for local data. Use the online entry point to
query LLMCatalog for display, pricing, and lifecycle metadata for one exact offer.

```ts
import { fetchModel } from "@agentjido/llmdb/online";

const model = await fetchModel("openrouter:openai/gpt-3.5-turbo-0613", {
  timeoutMs: 5_000,
});
```

### Use a downloaded model definition

Save a portable `model.json` definition in your application and import it as
JSON (website download and official schema publication are tracked in
LLMCatalog #144; this format is separate from the display-only `/online` /
HTTP v1 metadata response, which omits `provider_model_id` and `execution`).

```js
import definition from "./models/model.json" with { type: "json" };

const { model } = definition;
const providerModelId = model.provider_model_id ?? model.id;
```

Pass `providerModelId` to your configured provider client. Test and commit the
file with your application. Review the Git diff when you download an update.

### Load a complete catalog

For the complete offline catalog, get `catalog-full.json` and
`catalog-manifest.json` from the GitHub release that matches your package
version. Verify the release version, snapshot ID, byte count, and SHA-256 before
loading the trusted file. This example loads the verified file in Node.

```ts
import { readFile } from "node:fs/promises";
import { createCatalogFromSnapshot, type Snapshot } from "@agentjido/llmdb";

const snapshot: Snapshot = JSON.parse(await readFile("catalog-full.json", "utf8"));
const catalog = createCatalogFromSnapshot(snapshot);
const model = catalog.get("openrouter:openai/gpt-3.5-turbo-0613");
```
