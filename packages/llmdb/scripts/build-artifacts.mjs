import { fileURLToPath } from "node:url";
import { execFileSync } from "node:child_process";
import { mkdir, readFile, writeFile } from "node:fs/promises";

import { modelTypes } from "./model-types.mjs";
import {
  canonicalSnapshotPath,
  distributionDirectory,
  distributionProvidersDirectory,
  generatedManifestPath,
} from "./paths.mjs";

const manifest = JSON.parse(await readFile(generatedManifestPath, "utf8"));
const providerIds = Object.keys(manifest.providers).sort();
const providers = new Map(
  await Promise.all(
    providerIds.map(async (providerId) => [
      providerId,
      JSON.parse(
        await readFile(
          new URL(`../generated/providers/${providerId}.json`, import.meta.url),
          "utf8",
        ),
      ),
    ]),
  ),
);
execFileSync(
  process.execPath,
  [fileURLToPath(new URL("../../../scripts/build-cdb.mjs", import.meta.url)),
    canonicalSnapshotPath,
    fileURLToPath(new URL("../dist/catalog.cdb", import.meta.url))],
  { stdio: "inherit" },
);

await mkdir(distributionProvidersDirectory, { recursive: true });

await Promise.all(
  providerIds.flatMap((providerId, index) => {
    const provider = providers.get(providerId);

    if (provider === undefined) {
      throw new Error(`Generated provider ${providerId} is missing.`);
    }

    return [
      buildProviderJavaScript(providerId),
      buildProviderDeclaration(providerId, index),
    ];
  }),
);

await Promise.all([
  writeFile(
    new URL("../dist/generated/model-ids.d.ts", import.meta.url),
    providerTypes(providers),
  ),
  writeFile(
    new URL("../dist/full.js", import.meta.url),
    fullModule(),
  ),
  writeFile(
    new URL("../dist/full.d.ts", import.meta.url),
    `import type { FullCatalog } from "./types.js";
export declare const catalog: FullCatalog;
export default catalog;
`,
  ),
  writeFile(
    new URL("../dist/snapshot.js", import.meta.url),
    snapshotModule(),
  ),
  writeFile(
    new URL("../dist/snapshot.d.ts", import.meta.url),
    `import type { Snapshot } from "./types.js";
export declare const snapshot: Snapshot;
export default snapshot;
`,
  ),
]);

console.log(
  `Built ${providerIds.length} provider entrypoints in ` +
    `${distributionDirectory}.`,
);

async function buildProviderJavaScript(providerId) {
  const output = [
    'import { readPackagedProvider } from "../cdb.js";',
    'import { createProviderCatalog } from "../provider.js";',
    'export const data = readPackagedProvider(' + JSON.stringify(providerId) + ');',
    'export default createProviderCatalog(data);',
    '',
  ].join("\n");
  await writeFile(
    new URL("../dist/providers/" + providerId + ".js", import.meta.url),
    output,
  );
}

async function buildProviderDeclaration(providerId, index) {
  await writeFile(
    new URL(`../dist/providers/${providerId}.d.ts`, import.meta.url),
    `export { data, P${index} as default } from "../generated/model-ids.js";\n`,
  );
}

function providerTypes(providers) {
  const declarations = [...providers.keys()].map((id, index) =>
    `export declare const P${index}: ProviderEntry<${JSON.stringify(id)}>;`
  );
  return `import type { Provider, ProviderCatalog } from "../types.js";
export declare const data: Provider;
type ProviderEntry<Id extends keyof CatalogModelIds> =
  ProviderCatalog<Id, CatalogModelIds[Id]>;
${modelTypes(providers)}${declarations.join("\n")}
`;
}

function fullModule() {
  return [
    'import { createCatalog } from "./catalog.js";',
    'import { createProviderCatalog } from "./provider.js";',
    'import { manifest } from "./generated/manifest.js";',
    'import snapshot from "./snapshot.js";',
    'export const catalog = createCatalog(Object.values(snapshot.providers).map(createProviderCatalog), manifest);',
    'export default catalog;',
    '',
  ].join("\n");
}

function snapshotModule() {
  return [
    'import { readPackagedSnapshot } from "./cdb.js";',
    'export const snapshot = readPackagedSnapshot();',
    'export default snapshot;',
    '',
  ].join("\n");
}
