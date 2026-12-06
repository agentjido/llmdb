import { mkdir, readFile, rename, writeFile } from "node:fs/promises";
import { dirname } from "node:path";
import { crc32 } from "node:zlib";

const [input, output] = process.argv.slice(2);
if (!input || !output) throw new Error("Usage: build-lookup-index.mjs SNAPSHOT.json INDEX.cdb");

const source = await readFile(input);
const snapshot = JSON.parse(source.toString(), (_key, value, context) =>
  typeof value === "number" ? JSON.rawJSON(context.source) : value,
);

if (snapshot.schema_version?.rawJSON !== "1" || snapshot.version?.rawJSON !== "2" ||
    !/^[0-9a-f]{64}$/.test(snapshot.snapshot_id)) {
  throw new Error("Expected a canonical nested schema v1 snapshot");
}

const records = new Map([["format", words(3)], ["revision", Buffer.from(snapshot.snapshot_id)]]);
const providers = Object.entries(snapshot.providers);
const providersWithChildren = new Set(providers.map(([, { alias_of }]) => alias_of));
const encode = (value) => Buffer.from(JSON.stringify(value));
const key = (...segments) => segments.join("\0");

let offers = 0;
const providersStart = member(0, "providers");
const providerOffsets = new Map([...members(providersStart)].map(([id, start]) => [id, start]));

// Place provider records first. Every lookup reads its provider record.
for (const [provider, { models: _models, ...details }] of providers) {
  if (details.id !== provider || provider.includes("\0")) {
    throw new Error(`Invalid provider identity: ${provider}`);
  }
  const inherited = providersWithChildren.has(provider) ? 1 : 0;
  records.set(key("p", provider), Buffer.concat([Buffer.from([inherited]), encode(details)]));
}

for (const [provider, { models }] of providers) {
  const modelOffsets = member(providerOffsets.get(provider), "models");
  const exact = new Map();
  const aliases = new Map();
  for (const [id, start, end] of members(modelOffsets)) {
    const model = models[id];
    if (model.id !== id || (Object.hasOwn(model, "provider") && model.provider !== provider)) {
      throw new Error(`Invalid offer: ${provider}:${id}`);
    }
    const length = end - start;
    const span = words(start, length, crc32(source.subarray(start, end)));
    exact.set(id, span);
    offers += 1;

    for (const alias of new Set(model.aliases ?? [])) {
      aliases.set(alias, aliases.has(alias) ? null : span);
    }
  }

  for (const id of new Set([...exact.keys(), ...aliases.keys()])) {
    records.set(key("m", provider, id), offerEntry(exact.get(id), aliases.get(id)));
  }
}

const artifact = cdb(records);
await mkdir(dirname(output), { recursive: true });
const temporary = `${output}.${process.pid}.tmp`;
await writeFile(temporary, artifact);
await rename(temporary, output);
console.log(`Lookup index: ${offers} offers, ${artifact.length} bytes, revision ${snapshot.snapshot_id}`);

// Keep the exact and alias spans in one record. A null alias has multiple owners.
function offerEntry(exact, alias) {
  const tag = (exact ? 1 : 0) | (alias ? 2 : 0) | (alias === null ? 4 : 0);
  return Buffer.concat([Buffer.from([tag]), ...(exact ? [exact] : []), ...(alias ? [alias] : [])]);
}

// Find row spans in the validated JSON bytes without re-encoding numbers or
// strings. The runtime can read an offer from the existing packaged snapshot.
function member(offset, name) {
  for (const [key, start] of members(offset)) if (key === name) return start;
  throw new Error(`Missing snapshot object key: ${name}`);
}

function* members(offset) {
  offset = skipSpace(offset);
  if (source[offset] !== 123) throw new Error("Expected a snapshot object");
  let next = skipSpace(offset + 1);
  while (source[next] !== 125) {
    const keyEnd = endOfString(next);
    const start = skipSpace(skipSpace(keyEnd) + 1);
    const end = endOfValue(start);
    yield [JSON.parse(source.toString("utf8", next, keyEnd)), start, end];
    next = skipSpace(end);
    if (source[next] === 125) break;
    next = skipSpace(next + 1);
  }
}

function skipSpace(offset) {
  while ([9, 10, 13, 32].includes(source[offset])) offset += 1;
  return offset;
}

function endOfString(offset) {
  for (let n = offset + 1; n < source.length; n += 1) {
    if (source[n] === 34) return n + 1;
    if (source[n] === 92) n += 1;
  }
  throw new Error("Incomplete snapshot string");
}

function endOfValue(offset) {
  if (source[offset] === 34) return endOfString(offset);
  let nesting = 0;

  for (let n = offset; n < source.length; n += 1) {
    const byte = source[n];
    if (byte === 34) n = endOfString(n) - 1;
    if (byte === 123 || byte === 91) nesting += 1;
    if (nesting === 0 && (byte === 125 || byte === 93 || byte === 44)) return n;
    if (byte === 125 || byte === 93) {
      nesting -= 1;
      if (nesting === 0) return n + 1;
    }
  }
  throw new Error("Incomplete snapshot value");
}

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

  for (const [rawKey, value] of records) {
    const key = Buffer.from(rawKey);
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
