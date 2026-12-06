import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";

import {
  createLLMDB,
  createCatalogFromSnapshot,
  createProviderCatalog,
  formatModelSpec,
  InvalidModelSpecError,
  llmdb,
  manifest,
  ModelNotFoundError,
  parseModelSpec,
  ProviderNotFoundError,
} from "@agentjido/llmdb";
import bedrock from "@agentjido/llmdb/providers/amazon_bedrock";
import openai from "@agentjido/llmdb/providers/openai";

test("loads one provider through the default lazy API", async () => {
  const model = await llmdb.get("openai:gpt-5.4");

  assert.equal(model.id, "gpt-5.4");
  assert.equal(model.limits?.context, 1_050_000);
  assert.equal(llmdb.providerIds().length, manifest.provider_count);
});

test("caches loaded providers", async () => {
  const first = await llmdb.provider("openai");
  const second = await llmdb.provider("openai");

  assert.equal(first, second);
});

test("coalesces concurrent provider loads", async () => {
  let callCount = 0;
  const client = createLLMDB({
    loaders: {
      openai: async () => {
        callCount += 1;
        return openai;
      },
    },
  });

  const [first, second] = await Promise.all([
    client.provider("openai"),
    client.provider("openai"),
  ]);

  assert.equal(first, openai);
  assert.equal(second, openai);
  assert.equal(callCount, 1);
});

test("supports strict and optional lookups", async () => {
  assert.equal(await llmdb.find("missing:model"), undefined);
  assert.equal(await llmdb.find("openai:missing"), undefined);

  await assert.rejects(
    () => llmdb.get("missing:model"),
    ProviderNotFoundError,
  );
  await assert.rejects(
    () => llmdb.get("openai:missing"),
    ModelNotFoundError,
  );
});

test("resolves model aliases", async () => {
  assert.equal(
    (await llmdb.get("anthropic:claude-haiku-4.5")).id,
    "claude-haiku-4-5-20251001",
  );
});

test("preloads providers for synchronous provider access", async () => {
  await llmdb.preload(["openai", "anthropic"]);
  const anthropic = await llmdb.provider("anthropic");

  assert.equal(
    anthropic.get("claude-haiku-4.5").id,
    "claude-haiku-4-5-20251001",
  );
  assert.ok(anthropic.models().length > 10);
});

test("provides direct synchronous provider entrypoints", () => {
  assert.equal(openai.id, "openai");
  assert.equal(openai.get("gpt-5.4").name, "GPT-5.4");
  assert.equal(openai.find("missing"), undefined);
  assert.throws(() => openai.get("missing"), ModelNotFoundError);
});

test("does not read model or provider IDs from object prototypes", async () => {
  const client = createLLMDB({ loaders: {} });

  for (const reservedId of ["constructor", "toString", "__proto__"]) {
    assert.equal(openai.find(reservedId), undefined);
    assert.equal(openai.has(reservedId), false);
    assert.throws(() => openai.get(reservedId), ModelNotFoundError);
    assert.equal(await client.findProvider(reservedId), undefined);
    await assert.rejects(
      () => client.provider(reservedId),
      ProviderNotFoundError,
    );
  }
});

test("gives model aliases precedence over deprecated canonical stubs", () => {
  const provider = createProviderCatalog({
    id: "test_provider",
    models: {
      "legacy-model": {
        aliases: [],
        deprecated: true,
        id: "legacy-model",
        provider: "test_provider",
      },
      "current-model": {
        aliases: ["legacy-model"],
        deprecated: false,
        id: "current-model",
        provider: "test_provider",
      },
    },
  });

  assert.equal(provider.get("legacy-model").id, "current-model");
});

test("resolves canonical row IDs and existing keys in a legacy snapshot", () => {
  const fixture = new URL(
    "../../../test/fixtures/snapshots/catalog-identity.json",
    import.meta.url,
  );
  const snapshot = JSON.parse(readFileSync(fixture, "utf8"));
  const catalog = createCatalogFromSnapshot(snapshot);
  const expected = snapshot.providers.openai.models["legacy-wire-key"];

  assert.equal(catalog.get("openai:gateway/model:beta"), expected);
  assert.equal(catalog.get("gateway/model:beta@openai"), expected);
  assert.equal(catalog.get("openai:gateway/latest:beta"), expected);
  assert.equal(catalog.get("openai:legacy-wire-key"), expected);
  assert.equal(catalog.find("openai:upstream-model:v1"), undefined);
  assert.equal(catalog.get("openai:gpt-4-deprecated").id, "gpt-4-demo");
  assert.deepEqual(catalog.provider("mistral").modelIds, []);
  assert.equal(catalog.manifest.snapshot_id, snapshot.snapshot_id);
});

test("resolves Bedrock canonical IDs and aliases across catalog entry points", async () => {
  const { catalog } = await import("@agentjido/llmdb/full");
  const { snapshot } = await import("@agentjido/llmdb/snapshot");
  const models = Object.entries(snapshot.providers.amazon_bedrock.models);
  const ids = new Map(models);
  const aliases = new Map(
    models.flatMap(([, model]) =>
      (model.aliases ?? []).map((alias) => [alias, model]),
    ),
  );
  const prefix = /^(?:us|eu|ap|apac|ca|au|jp|us-gov|global)\./;

  for (const id of new Set([...ids.keys(), ...aliases.keys()])) {
    const baseId = id.replace(prefix, "");
    const expected =
      aliases.get(baseId) ?? ids.get(baseId) ?? aliases.get(id) ?? ids.get(id);
    const spec = `amazon_bedrock:${id}`;

    assert.deepEqual(bedrock.get(id), expected, spec);
    assert.deepEqual(await llmdb.get(spec), expected, spec);
    assert.deepEqual(catalog.get(spec), expected, spec);
  }

  for (const region of ["us", "global"]) {
    const id = `${region}.amazon.ergo-1.0`;
    assert.equal(bedrock.get(id).id, id);
  }
});

test("keeps a Bedrock base alias ahead of regional IDs and aliases", () => {
  const current = { id: "current", aliases: ["legacy"] };
  const regional = { id: "us.legacy", aliases: ["eu.legacy", "us.exact"] };
  const provider = createProviderCatalog({
    id: "amazon_bedrock",
    models: {
      current,
      legacy: { id: "legacy" },
      "us.legacy": regional,
      "us.exact": { id: "us.exact" },
    },
  });

  assert.equal(provider.get("us.legacy"), current);
  assert.equal(provider.get("eu.legacy"), current);
  assert.equal(provider.get("us.exact"), regional);
});

test("provides an explicit synchronous full catalog", async () => {
  const { catalog } = await import("@agentjido/llmdb/full");

  assert.equal(catalog.get("openai:gpt-5.4").id, "gpt-5.4");
  assert.equal(catalog.find("missing:model"), undefined);
  assert.ok(catalog.models().length > 1_000);
});

test("reconstructs the canonical snapshot on explicit import", async () => {
  const { snapshot } = await import("@agentjido/llmdb/snapshot");

  assert.equal(snapshot.snapshot_id, manifest.snapshot_id);
  assert.equal(
    Object.keys(snapshot.providers).length,
    manifest.provider_count,
  );
  assert.equal(snapshot.providers.openai?.models["gpt-5.4"]?.id, "gpt-5.4");
});

test("parses and formats both model spec forms", () => {
  assert.deepEqual(parseModelSpec("openai:gpt-5.4"), {
    providerId: "openai",
    modelId: "gpt-5.4",
  });
  assert.deepEqual(parseModelSpec("gpt-5.4@openai"), {
    providerId: "openai",
    modelId: "gpt-5.4",
  });
  assert.equal(
    formatModelSpec({ providerId: "openai", modelId: "gpt-5.4" }, "at"),
    "gpt-5.4@openai",
  );
  assert.throws(() => parseModelSpec("gpt-5.4"), InvalidModelSpecError);
  assert.throws(() => parseModelSpec("model@open:ai"), InvalidModelSpecError);
});

test("uses known providers to resolve specs with both separators", () => {
  assert.deepEqual(
    parseModelSpec("google_vertex:claude-haiku-4-5@20251001"),
    {
      providerId: "google_vertex",
      modelId: "claude-haiku-4-5@20251001",
    },
  );
  assert.deepEqual(parseModelSpec("model:version@google_vertex"), {
    providerId: "google_vertex",
    modelId: "model:version",
  });
});

test("round-trips every canonical provider:model spec", async () => {
  const { snapshot } = await import("@agentjido/llmdb/snapshot");
  let modelCount = 0;

  for (const [providerId, provider] of Object.entries(snapshot.providers)) {
    for (const modelId of Object.keys(provider.models)) {
      const parsed = { providerId, modelId };

      assert.deepEqual(parseModelSpec(formatModelSpec(parsed)), parsed);
      modelCount += 1;
    }
  }

  assert.equal(modelCount, manifest.model_count);
});

test("keeps colons inside model IDs", () => {
  assert.deepEqual(
    parseModelSpec(
      "amazon_bedrock:anthropic.claude-3-haiku-20240307-v1:0",
    ),
    {
      providerId: "amazon_bedrock",
      modelId: "anthropic.claude-3-haiku-20240307-v1:0",
    },
  );
});
