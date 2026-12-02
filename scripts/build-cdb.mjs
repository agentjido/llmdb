import { mkdir, readFile, rename, writeFile } from "node:fs/promises";
import { dirname } from "node:path";
import { crc32, gzipSync } from "node:zlib";

const [input, output] = process.argv.slice(2);
if (!input || !output) throw new Error("Usage: build-cdb.mjs SNAPSHOT.json CATALOG.cdb");

const pageLimit = 64 * 1024;
const source = await readFile(input, "utf8");
const { providers, ...metadata } = JSON.parse(source, (_key, value, context) =>
  typeof value === "number" ? JSON.rawJSON(context.source) : value
);
if (metadata.schema_version.rawJSON !== "1" || metadata.version.rawJSON !== "2") {
  throw new Error("Expected a canonical nested schema v1 snapshot");
}

const rows = [];
const records = new Map([[Buffer.from("format"), words(1)]]);
const pagesByProvider = new Map();
const children = new Map();
const qualified = (kind, provider, id) => Buffer.from(
  id === undefined ? [kind, provider].join("\0") : [kind, provider, id].join("\0"),
);
const bytes = (value) => Buffer.from(JSON.stringify(value));

for (const [provider, { models, ...details }] of Object.entries(providers)) {
  records.set(qualified("p", provider), bytes(details));
  if (details.alias_of) {
    const group = children.get(details.alias_of) ?? [];
    group.push(provider);
    children.set(details.alias_of, group);
  }
  pagesByProvider.set(provider, new Set());
  for (const [id, model] of Object.entries(models)) {
    if (id !== model.id || provider !== model.provider) {
      throw new Error("Invalid model identity in " + provider + ":" + id);
    }
    rows.push({ provider, id, model, order: rows.length, group: model.extra?.canonical_model_id ?? provider + "/" + id });
  }
}

rows.sort((a, b) => a.group < b.group ? -1 : a.group > b.group ? 1 : 0);
let page = [];
let size = 2;
let block = 0;
function flush() {
  records.set(Buffer.concat([Buffer.from("b"), words(block)]), gzipSync(Buffer.from("[" + page.join(",") + "]"), { level: 9 }));
  block += 1;
  page = [];
  size = 2;
}
const aliases = new Map();
for (const { provider, id, model, order } of rows) {
  const json = JSON.stringify(model);
  const length = Buffer.byteLength(json);
  if (length + 2 > pageLimit) throw new Error("Model exceeds the catalog block limit: " + id);
  if (size + length + Number(page.length > 0) > pageLimit) flush();

  const ref = words(block, page.length);
  records.set(qualified("m", provider, id), ref);
  for (const alias of model.aliases ?? []) {
    const key = qualified("a", provider, alias).toString();
    const previous = aliases.get(key);
    if (previous === undefined) {
      aliases.set(key, { ref, order, shared: false });
    } else if (previous.order !== order) {
      const winner = order > previous.order ? { ref, order } : previous;
      aliases.set(key, { ...winner, shared: true });
    }
  }
  pagesByProvider.get(provider).add(block);
  size += length + Number(page.length > 0);
  page.push(json);
}
if (page.length) flush();
for (const [key, { ref, shared }] of aliases) {
  records.set(Buffer.from(key), shared ? Buffer.concat([ref, words(0)]) : ref);
}
for (const [provider, blocks] of pagesByProvider) {
  records.set(qualified("q", provider), words(...blocks));
}
for (const [provider, childIds] of children) {
  records.set(qualified("r", provider), bytes(childIds));
}
records.set(Buffer.from("meta"), bytes({
  format: 1, block_count: block, provider_ids: Object.keys(providers), snapshot: metadata,
}));

const artifact = cdb(records);
await mkdir(dirname(output), { recursive: true });
const temporary = output + "." + process.pid + ".tmp";
await writeFile(temporary, artifact);
await rename(temporary, output);
console.log("CDB: " + rows.length + " offers, " + artifact.length + " bytes, " + block + " blocks");
if (artifact.length > 2_000_000) console.warn("CDB exceeds the 2 MB installed catalog soft target.");

function words(...values) {
  const result = Buffer.alloc(values.length * 4);
  values.forEach((value, index) => result.writeUInt32LE(value, index * 4));
  return result;
}

// Bernstein's CDB uses a 256-entry directory and half-full linear-probe tables.
function cdb(records) {
  const header = Buffer.alloc(2048);
  const buffers = [header];
  const buckets = Array.from({ length: 256 }, () => []);
  let offset = header.length;
  for (const [key, value] of records) {
    let hash = 5381;
    for (const byte of key) hash = ((hash * 33) ^ byte) >>> 0;
    buckets[hash & 255].push([hash, offset]);
    const checksum = words(crc32(value, crc32(key)));
    buffers.push(words(key.length, value.length + 4), key, checksum, value);
    offset += 12 + key.length + value.length;
  }
  for (const [index, bucket] of buckets.entries()) {
    const count = 2 * bucket.length;
    header.writeUInt32LE(offset, index * 8);
    header.writeUInt32LE(count, index * 8 + 4);
    const table = Buffer.alloc(count * 8);
    for (const [hash, position] of bucket) {
      let slot = (hash >>> 8) % count;
      while (table.readUInt32LE(slot * 8 + 4) !== 0) slot = (slot + 1) % count;
      table.writeUInt32LE(hash, slot * 8);
      table.writeUInt32LE(position, slot * 8 + 4);
    }
    buffers.push(table);
    offset += table.length;
  }
  return Buffer.concat(buffers, offset);
}
