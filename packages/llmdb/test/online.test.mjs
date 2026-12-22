import assert from "node:assert/strict";
import { test } from "node:test";

import { fetchModel } from "@agentjido/llmdb/online";
import { createCatalogFromSnapshot } from "@agentjido/llmdb";
import snapshot from "@agentjido/llmdb/snapshot";
import definition from "../../../test/fixtures/model-definition.json" with { type: "json" };

const id = "openai/gpt-5.4";
const provider = "openrouter";
const spec = { modelId: id, providerId: provider };

function response(model) {
  return Response.json({ schema_version: 1, snapshot_id: snapshot.snapshot_id, model });
}

test("fetches only exact display metadata", async () => {
  const model = await fetchModel(spec, {
    fetch(url, options) {
      assert.equal(url, `https://llmcatalog.dev/api/v1/models/${provider}/${id}`);
      assert.equal(options.redirect, "error");
      return response({ id, provider, retired: true, base_url: "https://example.invalid" });
    },
  });
  assert.deepEqual(model, { id, provider, retired: true });
});

test("imports a model definition locally while the online client returns display metadata", async () => {
  const { model } = definition;
  assert.equal(model.provider_model_id, "example/new-model-2026-12");
  assert.equal(model.limits.context, 128_000);
  assert.equal(model.pricing.components[0].rate, 0);

  const metadata = await fetchModel(
    { providerId: model.provider, modelId: model.id },
    { fetch: async () => Response.json(definition) },
  );
  assert.deepEqual(metadata.limits, model.limits);
  assert.deepEqual(metadata.lifecycle, model.lifecycle);
  assert.equal(metadata.provider_model_id, undefined);
  assert.equal(metadata.execution, undefined);
});

test("rejects mismatched IDs and large responses", async () => {
  await assert.rejects(fetchModel(spec, {
    fetch: async () => response({ id: "different", provider }),
  }), /Invalid model metadata/);

  await assert.rejects(fetchModel(spec, {
    fetch: async () => new Response("x".repeat(65_537)),
  }), /byte limit/);
});

test("preserves structured model IDs for providers outside the installed catalog", async () => {
  const model = await fetchModel({ providerId: "future_provider", modelId: "example:version" }, {
    fetch(url) {
      assert.equal(url, "https://llmcatalog.dev/api/v1/models/future_provider/example%3Aversion");
      return response({ id: "example:version", provider: "future_provider" });
    },
  });
  assert.equal(model.id, "example:version");
});

test("accepts an offer with input modalities and no output modalities", async () => {
  const id = "bge-reranker-v2-m3";
  const provider = "albert";
  const modalities = { input: ["text"] };
  const model = await fetchModel({ modelId: id, providerId: provider }, {
    fetch: async () => response({ id, provider, modalities }),
  });
  assert.deepEqual(model.modalities, modalities);
});

test("rejects malformed known metadata fields", async () => {
  for (const fields of [
    { retired: "false" },
    { pricing: "not-pricing" },
    { cost: { input: "free" } },
    { modalities: { input: "text" } },
  ]) {
    await assert.rejects(fetchModel(spec, {
      fetch: async () => response({ id, provider, ...fields }),
    }), /Invalid model metadata field/);
  }
});

test("loads every OpenRouter slash ID from the supplied full snapshot", () => {
  const catalog = createCatalogFromSnapshot(snapshot);
  assert.equal(catalog.manifest.snapshot_id, snapshot.snapshot_id);

  const models = snapshot.providers[provider].models;
  const expected = new Map(Object.entries(models));
  // An alias takes precedence over a deprecated model with the same ID.
  for (const model of Object.values(models)) {
    for (const alias of model.aliases ?? []) expected.set(alias, model);
  }

  const slashIds = [...expected.keys()].filter((modelId) => modelId.includes("/"));
  assert.ok(slashIds.length > 0, "expected OpenRouter models with slash IDs");

  for (const modelId of slashIds) {
    const key = `${provider}:${modelId}`;
    assert.deepEqual(catalog.get({ providerId: provider, modelId }), expected.get(modelId), key);
    assert.deepEqual(catalog.get(key), expected.get(modelId), key);
  }
});
