#!/usr/bin/env node
// Copies the shared map style, docs/design/map-style.json, into the portal so the floor editor and
// the campus map draw each space category in the colour Android and iOS use (#198). The output is
// gitignored like the OpenAPI JSON: docs/design is the one source, and a checked-in copy would
// drift the moment somebody changed a colour there.
//
// Run by `pnpm start`, `pnpm build` and `pnpm test` (see package.json). Fails when a category the
// portal draws has no light fill, so a missing colour stops the build instead of drawing nothing.
import { readFile, writeFile, mkdir } from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const webAdminRoot = path.resolve(here, '..');
const source = path.resolve(webAdminRoot, '../../../docs/design/map-style.json');
const outDir = path.resolve(webAdminRoot, 'src/app/core/design/generated');

/** The categories of SpaceCategory in space.model.ts, which the map contract lists. */
const CATEGORIES = ['TEACHING', 'PUBLIC_SERVICE', 'OFFICE', 'SOCIAL', 'FACILITIES', 'CIRCULATION', 'OTHER'];

async function main() {
  const style = JSON.parse(await readFile(source, 'utf-8'));
  const missing = CATEGORIES.filter((c) => !/^#[0-9a-fA-F]{6}$/.test(style.categories?.[c]?.light ?? ''));
  if (missing.length > 0) {
    throw new Error(`docs/design/map-style.json has no light fill for ${missing.join(', ')}`);
  }
  await mkdir(outDir, { recursive: true });
  await writeFile(path.join(outDir, 'map-style.json'), JSON.stringify(style), 'utf-8');
  console.log('generated src/app/core/design/generated/map-style.json from docs/design/map-style.json');
}

main().catch((err) => {
  console.error('[generate-map-style] failed:', err.message);
  process.exit(1);
});
