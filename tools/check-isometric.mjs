// Read-only validation of the directional frames. Runs with Node alone, even
// when the offline renderer and its native image libraries are not installed.
import assert from "node:assert/strict";
import { existsSync, readFileSync, readdirSync } from "node:fs";
import { resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { inspectPNG } from "./art/inspect.mjs";
import { suppliedModels } from "./art/furniture-order.mjs";

const root = fileURLToPath(new URL("../", import.meta.url));
const json = path => JSON.parse(readFileSync(resolve(root, path), "utf8"));
const furnitureDir = "artwork/isometric";
const constructionDir = "artwork/construction";
const construction = json("packages/game-data/core/construction.json");
const angles = [0, 90, 180, 270];
const openings = ["solid", "door", "service-door", "window", "arch"];
const tile = { width: 128, height: 64 };
const expected = new Set(), styleHashes = new Map(), duplicates = [];

function catalog() {
  const items = [];
  for (const pack of json("packages/game-data/manifest.json").packs.filter(p => p.enabled)) {
    for (const name of ["furniture.json", "furniture-production.json"]) {
      const path = resolve(root, "packages/game-data", pack.directory, name);
      if (existsSync(path)) items.push(...json(path));
    }
  }
  return items;
}

function indexById(rows, ids, label) {
  assert.ok(ids.length && new Set(ids).size === ids.length, `${label}: empty or duplicate catalog IDs`);
  assert.deepEqual(rows.map(row => row.id).sort(), [...ids].sort(), `${label}: IDs differ from catalog`);
  return new Map(rows.map(row => [row.id, row]));
}

function frame(view, path, floor = false) {
  assert.equal(view.path, path, `noncanonical path for ${path}`);
  assert.ok(!expected.has(path), `duplicate binding: ${path}`);
  expected.add(path);
  try {
    const png = inspectPNG(readFileSync(resolve(root, path)), { floor });
    for (const key of ["width", "height", "sha256"]) {
      assert.equal(view[key], png[key], `stale ${key}`);
    }
    if (floor) {
      assert.equal(png.width, tile.width, "floor width");
      assert.equal(png.height, tile.height, "floor height");
      assert.deepEqual(view.anchorPx, { x: tile.width / 2, y: tile.height / 2 }, "floor center");
    } else {
      // The ground origin of a hanging light can be below the trimmed image.
      const { x, y } = view.anchorPx;
      assert.ok(Number.isSafeInteger(x) && x > 0 && x < png.width, "invalid horizontal anchor");
      assert.ok(Number.isSafeInteger(y) && y > 0 && y <= png.height + 4.25 * Math.sqrt(6144),
        "anchor exceeds wall-height allowance");
    }
    return png.pixelHash;
  } catch (error) {
    throw new Error(`${path}: ${error.message}`, { cause: error });
  }
}

function remember(label, hashes) {
  // An object may be rotationally symmetric. Compare the entire set of
  // visible pixels instead of rejecting a repeated angle within one item.
  const key = hashes.sort().join("/");
  if (styleHashes.has(key)) duplicates.push([styleHashes.get(key), label]);
  else styleHashes.set(key, label);
}

function directions(row, directory, assetId, alt = false) {
  assert.match(assetId, /^[a-z0-9-]+$/);
  const label = row.id + (alt ? " (alternate)" : "");
  const views = alt ? row.alternate : row.views;
  // Project the occupied ground rectangle about its center, including
  // the four pixels of clear padding used by the directional renderer.
  const { width, height } = row.footprint ?? { width: 1, height: assetId.startsWith("wall-") ? .18 : 1 };
  const halfWidth = Math.ceil((width + height) * tile.width / 4) + 4;
  const halfHeight = Math.ceil((width + height) * tile.height / 4) + 4;
  assert.ok(Array.isArray(views), `${label}: missing view set`);
  assert.deepEqual(views.map(view => view.rotation).sort((a, b) => a - b), angles,
    `${label}: expected exactly four quarter turns`);
  const hashes = views.map(view => {
    const path = `${directory}/${assetId}/${alt ? "alt-" : ""}${view.rotation}.png`;
    const hash = frame(view, path);
    const { x, y } = view.anchorPx;
    assert.ok(Math.max(x, view.width - x) <= halfWidth && view.height - y <= halfHeight,
      `${path}: frame exceeds its projected footprint`);
    // A half turn negates the horizontal screen coordinate about the pivot.
    // The two crop origins must mirror one another to within one raster pixel.
    const opposite = views.find(other => other.rotation === (view.rotation + 180) % 360);
    assert.ok(Math.abs(view.anchorPx.x + opposite.anchorPx.x - view.width) <= 1,
      `${path}: horizontal pivot disagrees with opposite view`);
    return hash;
  });
  remember(label, hashes);
}

const iso = json("planning/isometric-manifest.json");
assert.equal(iso.schemaVersion, 1);
assert.deepEqual(iso.tilePx, tile);
// Supply equipment uses the operations mesh and one builder PNG. Its model
// and sprite are validated separately from the eight-view isometric sets.
const items = catalog().filter(item => !suppliedModels.has(item.id));
const sprites = indexById(iso.sprites, items.map(item => item.id), "furniture");
for (const { id, assetId = id, width, height } of items) {
  const row = sprites.get(id);
  assert.equal(row.assetId, assetId, `${id}: incorrect asset ID`);
  assert.deepEqual(row.footprint, { width, height }, `${id}: footprint differs from catalog`);
  directions(row, furnitureDir, assetId);
  directions(row, furnitureDir, assetId, true);
}

const built = json("planning/construction-manifest.json");
assert.equal(built.schemaVersion, 1);
const wallIds = construction.wallStyles.flatMap(({ id }) => openings.map(kind => `wall-${id}-${kind}`));
const utilityIds = construction.utilityTypes.map(id => `utility-${id}`);
const models = indexById(built.models, [...wallIds, ...utilityIds], "construction");
for (const model of models.values()) directions(model, constructionDir, model.id);
const floors = indexById(built.floors, construction.surfaces.map(item => item.assetId), "floors");
for (const floor of floors.values()) {
  assert.match(floor.id, /^[a-z0-9-]+$/);
  remember(floor.id, [frame(floor, `${constructionDir}/floors/${floor.id}.png`, true)]);
}

const paths = [furnitureDir, constructionDir].flatMap(dir =>
  readdirSync(resolve(root, dir), { recursive: true }).filter(name => /\.png$/i.test(name))
    .map(name => dir + "/" + name.replaceAll("\\", "/")));
assert.deepEqual(paths.filter(path => !expected.has(path)), [], "orphaned PNGs or incorrect path case");
assert.equal(paths.length, expected.size, "unexpected number of PNGs");
for (const [first, second] of duplicates) console.warn(`Duplicate visual set: ${first} and ${second}`);
console.log(JSON.stringify({ ok: true, furniture: sprites.size, finishes: 2, viewsPerSet: angles.length,
  walls: wallIds.length, utilities: utilityIds.length, floors: floors.size, files: paths.length, duplicates }));
