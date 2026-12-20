// Run after npm run build. Only --write updates the reviewed manifest.
import assert from "node:assert/strict";
import { inspectPNG } from "./art/inspect.mjs";
import { furnitureOrder } from "./art/furniture-order.mjs";
import { barModules } from "../dist/server/dining-tables.js";
import { games } from "../dist/server/home-layout.js";
import { existsSync, readFileSync, readdirSync, writeFileSync } from "node:fs";
import { resolve } from "node:path";
import { fileURLToPath } from "node:url";

const root = fileURLToPath(new URL("../", import.meta.url));
const manifestPath = resolve(root, "planning/sprite-manifest.json");
const json = (path) => JSON.parse(readFileSync(resolve(root, path), "utf8"));
const folders = {
  furniture: "apps/client-godot/assets/objects/generated",
  roleItems: "apps/client-godot/assets/items",
};

// Derive the bindings independently of the art queue. An incorrect output path
// in the queue must not become a valid binding just because a PNG exists there.
function catalog() {
  const furniture = [];
  for (const pack of json("packages/game-data/manifest.json").packs.filter((p) => p.enabled)) {
    for (const fileName of ["furniture.json", "furniture-production.json"]) {
      const path = resolve(root, "packages/game-data", pack.directory, fileName);
      if (!existsSync(path)) continue;
      for (const { id, name, assetId = id, width, height } of json(path)) {
        assert.match(assetId, /^[a-z0-9-]+$/);
        assert.ok([width, height].every((n) => Number.isInteger(n) && n > 0), `${id}: invalid footprint`);
        furniture.push({ id, name, assetId, sourcePack: pack.id, footprint: { width, height },
          output: `${folders.furniture}/${assetId}.png` });
      }
    }
  }
  const roleItems = json("packages/game-data/core/role-equipment.json").items.map(({ id, name, iconId }) => {
    assert.match(iconId, /^[a-z0-9./-]+$/);
    return { id, name, iconId, output: `${folders.roleItems}/${iconId.replaceAll(/[./]/g, "-")}.png` };
  });
  return { furniture: furniture.sort(furnitureOrder), roleItems };
}

function buildManifest() {
  const queue = json("planning/art-production.json");
  assert.equal(queue.schemaVersion, 1);
  const seen = new Map();
  const sprites = [];
  function inspect(path) {
    try {
      const { pixelHash, ...info } = inspectPNG(readFileSync(resolve(root, path)));
      assert.ok(!seen.has(pixelHash), `duplicate artwork of ${seen.get(pixelHash)}`);
      seen.set(pixelHash, path);
      return info;
    } catch (error) {
      throw new Error(`${path}: ${error.message}`, { cause: error });
    }
  }
  const counts = {};
  const assets = catalog();
  // The runtime adds these builder previews outside the numbered pack queue.
  // Check them separately so the existing F-codes and their pivots stay stable.
  const previews = [...barModules, ...games];
  const core = assets.furniture.filter((item) => item.sourcePack === "core-hospitality" && !item.assetId.startsWith("furniture-")).length;
  assert.deepEqual(queue.counts.coreFurniture, { total: core, generated: core }, "stale core furniture count");
  for (const [group, items] of Object.entries(assets)) {
    const total = items.length;
    assert.ok(total > 0 && new Set(items.map((item) => item.id)).size === total, `empty or duplicate ${group} IDs`);
    assert.equal(new Set(items.map((item) => item.output)).size, total, `duplicate ${group} binding`);
    assert.equal(queue[group].length, total, `stale ${group} queue`);
    assert.deepEqual(queue.counts[group], { total, generated: total, remaining: 0 }, `incomplete ${group} queue`);
    const folder = folders[group];
    const files = readdirSync(resolve(root, folder), { recursive: true }).filter((name) => /\.png$/i.test(name));
    const expectedFiles = items.map((item) => item.output.slice(folder.length + 1));
    if (group === "furniture") expectedFiles.push(...previews.map(({ id }) => id + ".png"));
    // StyleArt shares this folder. Its two wearable atlases are not individual role-item sprites.
    if (group === "roleItems") expectedFiles.push("personal-0.png", "personal-1.png");
    assert.deepEqual(files.sort(), expectedFiles.sort(),
      `${folder}: PNG set differs from catalog`);
    counts[group] = total;
    for (const [index, item] of items.entries()) {
      const expected = { ...item, sequence: index + 1, status: "generated" };
      const entry = queue[group][index];
      for (const field of Object.keys(expected)) {
        assert.deepEqual(entry[field], expected[field], `${item.id}: stale queue field ${field}`);
      }
      const { output: path, ...binding } = item;
      sprites.push({ group, ...binding, path, pivot: { x: 0.5, y: 0.5 }, ...inspect(path) });
    }
  }
  for (const { id, name, width, height } of previews) {
    const path = `${folders.furniture}/${id}.png`;
    sprites.push({ group: "builderPreviews", id, name, footprint: { width, height }, path, ...inspect(path) });
  }
  counts.builderPreviews = previews.length;
  return { schemaVersion: 1, counts, sprites };
}

const args = process.argv.slice(2);
assert.ok(!args.length || (args.length === 1 && args[0] === "--write"), "Usage: node tools/check-sprite-art.mjs [--write]");
const manifest = buildManifest();
if (args.length) {
  writeFileSync(manifestPath, JSON.stringify(manifest, null, 2) + "\n");
} else {
  const { sprites, ...header } = json(manifestPath);
  assert.deepEqual(header, { schemaVersion: manifest.schemaVersion, counts: manifest.counts }, "stale manifest header");
  assert.equal(sprites.length, manifest.sprites.length, "stale manifest length");
  for (const [index, sprite] of manifest.sprites.entries()) {
    assert.deepEqual(sprites[index], sprite, `${sprite.path}: manifest mismatch. Review the change before using --write.`);
  }
}
console.log(JSON.stringify({ ok: true, ...manifest.counts, total: manifest.sprites.length, wrote: Boolean(args.length) }));
