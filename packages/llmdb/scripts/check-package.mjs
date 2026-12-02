import { spawnSync } from "node:child_process";
import { readFile } from "node:fs/promises";
import { isDeepStrictEqual } from "node:util";
import { pathToFileURL } from "node:url";

import {
  canonicalSnapshotPath,
  distributionDirectory,
  generatedManifestPath,
  packageDirectory,
} from "./paths.mjs";

const maximumPackedSize = 2_000_000;
const maximumUnpackedSize = 7_100_000;
const maximumProviderEntrypointSize = 700_000;

const result = spawnSync(
  "npm",
  ["pack", "--dry-run", "--json", "--ignore-scripts"],
  {
    cwd: packageDirectory,
    encoding: "utf8",
  },
);

if (result.status !== 0) {
  process.stderr.write(result.stderr);
  process.exit(result.status ?? 1);
}

const [pack] = JSON.parse(result.stdout);
const fileNames = new Set(pack.files.map((file) => file.path));
const manifest = JSON.parse(await readFile(generatedManifestPath, "utf8"));
const requiredFiles = [
  "LICENSE",
  "README.md",
  "dist/compact.d.ts",
  "dist/compact.js",
  "dist/catalog.cdb",
  "dist/full.d.ts",
  "dist/full.js",
  "dist/generated/manifest.d.ts",
  "dist/generated/manifest.js",
  "dist/generated/model-ids.d.ts",
  "dist/generated/provider-loaders.d.ts",
  "dist/generated/provider-loaders.js",
  "dist/index.d.ts",
  "dist/index.js",
  "dist/providers/openai.d.ts",
  "dist/providers/openai.js",
  "dist/snapshot.d.ts",
  "dist/snapshot.js",
  "dist/types.d.ts",
  "package.json",
];

for (const file of requiredFiles) {
  if (!fileNames.has(file)) {
    throw new Error(`Packed artifact is missing ${file}.`);
  }
}

for (const file of fileNames) {
  if (
    file.startsWith("src/") ||
    file.startsWith("scripts/") ||
    (file.endsWith(".json") && file !== "package.json")
  ) {
    throw new Error(`Packed artifact contains development file ${file}.`);
  }
}

const providerJavaScriptCount = [...fileNames].filter(
  (file) => file.startsWith("dist/providers/") && file.endsWith(".js"),
).length;
const providerDeclarationCount = [...fileNames].filter(
  (file) => file.startsWith("dist/providers/") && file.endsWith(".d.ts"),
).length;

if (
  providerJavaScriptCount !== manifest.provider_count ||
  providerDeclarationCount !== manifest.provider_count
) {
  throw new Error("Packed provider entrypoint count is inconsistent.");
}

const sourceSnapshot = JSON.parse(
  await readFile(canonicalSnapshotPath, "utf8"),
);
const snapshotModule = await import(
  `${pathToFileURL(distributionDirectory).href}/snapshot.js`
);

if (!isDeepStrictEqual(snapshotModule.snapshot, sourceSnapshot)) {
  throw new Error("Packed CDB does not reconstruct the canonical snapshot.");
}

if (
  pack.size > maximumPackedSize ||
  pack.unpackedSize > maximumUnpackedSize
) {
  throw new Error(
    `Package is too large (${pack.size} packed, ${pack.unpackedSize} unpacked; ` +
      `limits are ${maximumPackedSize} packed and ${maximumUnpackedSize} unpacked).`,
  );
}

console.log(
  `Package check passed: ${manifest.provider_count} provider entrypoints, ` +
    `${pack.size} bytes packed, ${pack.unpackedSize} bytes unpacked.`,
);

const providerFiles = pack.files
  .filter(
    (file) =>
      file.path.startsWith("dist/providers/") && file.path.endsWith(".js"),
  )
  .sort((left, right) => right.size - left.size);
const oversizedProvider = providerFiles.find(
  (file) => file.size > maximumProviderEntrypointSize,
);

if (oversizedProvider !== undefined) {
  throw new Error(
    `Provider entrypoint is too large (${oversizedProvider.path}, ` +
      `${oversizedProvider.size} bytes; limit is ` +
      `${maximumProviderEntrypointSize} bytes).`,
  );
}

const catalogBytes = pack.files
  .filter((file) => file.path === "dist/catalog.cdb" ||
    file.path.startsWith("dist/providers/") || file.path.startsWith("dist/generated/"))
  .reduce((total, file) => total + file.size, 0);
console.log("Installed catalog bytes (data, registry, entrypoints, types): " + catalogBytes);
if (catalogBytes > 2_000_000) console.warn("Installed catalog exceeds the 2 MB soft target.");

console.log("Largest provider entrypoints:");

for (const file of providerFiles.slice(0, 10)) {
  console.log(`  ${file.path}: ${file.size} bytes`);
}
