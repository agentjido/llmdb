import { closeSync, fstatSync, openSync, readSync } from "node:fs";
import { crc32, gunzipSync } from "node:zlib";

import type { Model, Provider, Snapshot } from "./types.js";

const catalogPath = new URL("./catalog.cdb", import.meta.url);

interface Metadata {
  readonly format: number;
  readonly provider_ids: readonly string[];
  readonly block_count: number;
  readonly snapshot: Omit<Snapshot, "providers">;
}

function key(...parts: string[]): Buffer {
  return Buffer.from(parts.join("\0"));
}

function blockKey(block: number): Buffer {
  const result = Buffer.from([98, 0, 0, 0, 0]);
  result.writeUInt32LE(block, 1);
  return result;
}

function invalid(detail: string): never {
  throw new Error("Invalid packaged CDB: " + detail);
}

function orderedModels(rows: readonly Model[]): Record<string, Model> {
  return Object.fromEntries(
    rows.map((model) => [model.id, model] as const).sort(([a], [b]) => a < b ? -1 : a > b ? 1 : 0),
  );
}

class CDB {
  readonly #header: Buffer;
  readonly #dataEnd: number;

  constructor(private readonly file: number) {
    const size = fstatSync(file).size;
    this.#header = this.read(0, 2048);
    this.#dataEnd = this.#header.readUInt32LE(0);
    let end = this.#dataEnd;
    if (end < 2048) invalid("directory");
    for (let offset = 0; offset < 2048; offset += 8) {
      if (this.#header.readUInt32LE(offset) !== end) invalid("directory");
      end += this.#header.readUInt32LE(offset + 4) * 8;
    }
    if (end !== size) invalid("directory");
    const version = this.get(key("format"));
    if (version?.length !== 4 || version.readUInt32LE(0) !== 1) invalid("format");
  }

  private read(position: number, length: number): Buffer {
    const data = Buffer.allocUnsafe(length);
    let read = 0;
    while (read < length) {
      const result = readSync(this.file, data, read, length - read, position + read);
      if (result === 0) invalid("short read");
      read += result;
    }
    return data;
  }

  get(key: Buffer): Buffer | undefined {
    let hash = 5381;
    for (const byte of key) hash = ((hash * 33) ^ byte) >>> 0;
    const index = (hash & 255) * 8;
    const table = this.#header.readUInt32LE(index);
    const count = this.#header.readUInt32LE(index + 4);
    let slot = (hash >>> 8) % count;
    for (let probe = 0; probe < count; probe += 1) {
      const entry = this.read(table + slot * 8, 8);
      const position = entry.readUInt32LE(4);
      if (position === 0) return undefined;
      if (entry.readUInt32LE(0) === hash) {
        const value = this.record(key, position);
        if (value !== undefined) return value;
      }
      slot = (slot + 1) % count;
    }
    return undefined;
  }

  private record(key: Buffer, position: number): Buffer | undefined {
    if (position < 2048 || position + 8 > this.#dataEnd) invalid("record position");
    const sizes = this.read(position, 8);
    const keySize = sizes.readUInt32LE(0);
    const valueSize = sizes.readUInt32LE(4);
    if (valueSize < 4 || position + 8 + keySize + valueSize > this.#dataEnd) {
      invalid("record size");
    }
    const record = this.read(position + 8, keySize + valueSize);
    const storedKey = record.subarray(0, keySize);
    const value = record.subarray(keySize + 4);
    if (record.readUInt32LE(keySize) !== crc32(value, crc32(storedKey))) {
      invalid("record checksum");
    }
    return storedKey.equals(key) ? value : undefined;
  }

  required(key: Buffer): Buffer {
    return this.get(key) ?? invalid("missing record");
  }

  json<T>(key: Buffer): T {
    return JSON.parse(this.required(key).toString("utf8")) as T;
  }

  page(number: number): Model[] {
    const data = gunzipSync(this.required(blockKey(number)), { maxOutputLength: 65536 });
    const rows: unknown = JSON.parse(data.toString("utf8"));
    if (!Array.isArray(rows)) invalid("model block");
    return rows as Model[];
  }

  metadata(): Metadata {
    const meta = this.json<Metadata>(key("meta"));
    if (meta.format !== 1) invalid("format");
    return meta;
  }

  provider(providerId: string): Provider {
    const details = this.json<Provider>(key("p", providerId));
    const blocks = this.required(key("q", providerId));
    if (blocks.length % 4 !== 0) invalid("provider blocks");
    const rows: Model[] = [];
    for (let offset = 0; offset < blocks.length; offset += 4) {
      for (const row of this.page(blocks.readUInt32LE(offset))) {
        if (row.provider === providerId) rows.push(row);
      }
    }
    return { ...details, models: orderedModels(rows) };
  }

  snapshot(): Snapshot {
    const meta = this.metadata();
    const rows = new Map(meta.provider_ids.map((provider) => [provider, [] as Model[]]));
    for (let block = 0; block < meta.block_count; block += 1) {
      for (const row of this.page(block)) {
        const provider = rows.get(row.provider);
        if (provider === undefined) invalid("model provider");
        provider.push(row);
      }
    }
    const providers = Object.fromEntries(meta.provider_ids.map((id) => [
      id,
      { ...this.json<Provider>(key("p", id)), models: orderedModels(rows.get(id) ?? []) },
    ]));
    return { ...meta.snapshot, providers };
  }

  model(providerId: string, id: string): Model | undefined {
    const alias = this.get(key("a", providerId, id));
    const ref = alias ?? this.get(key("m", providerId, id));
    if (!ref) return undefined;
    const shared = alias && alias.length === 12 && alias.readUInt32LE(8) === 0;
    if (ref.length !== 8 && !shared) invalid("model reference");
    const row = this.page(ref.readUInt32LE(0))[ref.readUInt32LE(4)];
    if (!row || row.provider !== providerId || (row.id !== id && !row.aliases?.includes(id))) {
      invalid("model identity");
    }
    return row;
  }
}

function readCatalog<T>(callback: (cdb: CDB) => T): T {
  const file = openSync(catalogPath, "r");
  try {
    return callback(new CDB(file));
  } finally {
    closeSync(file);
  }
}

/** @internal */
export function readPackagedProvider(id: string): Provider {
  return readCatalog((cdb) => cdb.provider(id));
}

/** @internal */
export function readPackagedSnapshot(): Snapshot {
  return readCatalog((cdb) => cdb.snapshot());
}

/** @internal */
export function findPackagedModel(provider: string, id: string): Model | undefined {
  return readCatalog((cdb) => cdb.model(provider, id));
}
