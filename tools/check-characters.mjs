// Validate all character poses and their equipment overlays without importing
// the renderer. A depth-tested overlay may be shared by several characters.
import assert from "node:assert/strict";
import { readFileSync, readdirSync } from "node:fs";
import { resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { inspectPNG } from "./art/inspect.mjs";

const root = fileURLToPath(new URL("../", import.meta.url));
const json = path => JSON.parse(readFileSync(resolve(root, path), "utf8"));
const folder = "artwork/characters";
const catalog = json("packages/game-data/core/appearance.json");
const equipment = json("packages/game-data/core/role-equipment.json").items
  .filter(item => item.kind === "equipment").map(item => item.id);
const palettes = catalog.palettes.map(item => item.id);
const people = [0, 1, 2, 3];
const poses = [0, 90, 180, 270, "front"];
const manifest = json("planning/character-manifest.json");
assert.equal(manifest.schemaVersion, 1);
assert.deepEqual(manifest.poses, poses);

function exactIds(actual, ids, label) {
  assert.ok(ids.length && new Set(ids).size === ids.length, `${label}: missing or duplicate catalog IDs`);
  assert.deepEqual([...actual].sort(), [...ids].sort(), `${label}: missing, duplicate or unexpected entries`);
}

function checkPoses(views, label) {
  assert.deepEqual(views.map(v => v.rotation), poses, `${label}: expected four world views and one front portrait`);
}

const files = new Map(), bases = new Map();
function checkFile(view, path) {
  assert.equal(view.path, path, `noncanonical path: ${path}`);
  if (!files.has(path)) {
    try {
      files.set(path, inspectPNG(readFileSync(resolve(root, path))));
    } catch (error) {
      throw new Error(`${path}: ${error.message}`, { cause: error });
    }
  }
  const image = files.get(path);
  for (const field of ["width", "height", "sha256"]) {
    assert.equal(view[field], image[field], `${path}: stale ${field}`);
  }
  const { x, y } = view.anchorPx;
  assert.ok(Number.isSafeInteger(x) && Number.isSafeInteger(y) && y > 0, `${path}: invalid foot anchor`);
  return image;
}

function checkUniform(key, { palette, views }, neutral) {
  checkPoses(views, `${key}/${palette}`);
  for (const [i, view] of views.entries()) {
    const path = `${folder}/${key}/${palette}-${view.rotation}.png`;
    const { pixelHash, width, height } = checkFile(view, path);
    assert.ok(!view.occluded, `${path}: a uniform pose cannot be occluded`);
    assert.ok(!bases.has(pixelHash), `${path}: duplicate uniform artwork of ${bases.get(pixelHash)}`);
    bases.set(pixelHash, path);
    // Uniform colors never affect geometry. One overlay must register with
    // every palette, so check the complete crop and the projected foot point.
    for (const field of ["width", "height", "anchorPx"]) {
      assert.deepEqual(view[field], neutral[i][field], `${path}: palette changes ${field}`);
    }
    const { x, y } = view.anchorPx;
    assert.ok(x > 0 && x < width && y < height, `${path}: anchor outside base image`);
    if (view.rotation === "front") {
      assert.ok(height - y <= 6, `${path}: portrait anchor above feet`);
    } else {
      const opposite = views[(i + 2) % 4];
      assert.ok(Math.abs(x + opposite.anchorPx.x - width) <= 1, `${path}: pivot differs across half turn`);
      assert.ok(height - y <= 36, `${path}: ground anchor above feet`);
    }
  }
}

let visible = 0, hidden = 0;
function checkGear(key, { id, views }, neutral) {
  const label = `${key}/${id}`;
  checkPoses(views, label);
  assert.ok(views.some(v => v.rotation !== "front" && !v.occluded), `${label}: absent from all world views`);
  for (const [i, view] of views.entries()) {
    const angle = view.rotation;
    if (view.occluded) {
      assert.notEqual(angle, "front", `${label}: missing equipment front portrait`);
      assert.deepEqual(view, { rotation: angle, occluded: true }, `${label}: stale hidden layer data`);
      hidden++;
      continue;
    }
    const path = `${folder}/gear/${id}-${angle}-${view.sha256.slice(0, 12)}.png`;
    const { alphaBounds } = checkFile(view, path);
    const base = neutral[i];
    // A left- or right-hand tool often has a signed anchor outside its own
    // crop. Check it in the body coordinate system, where the two must meet.
    const left = base.anchorPx.x - view.anchorPx.x + alphaBounds.x;
    const top = base.anchorPx.y - view.anchorPx.y + alphaBounds.y;
    assert.ok(left < base.width && top < base.height && left + alphaBounds.width > 0 && top + alphaBounds.height > 0,
      `${label} at ${angle}: equipment falls outside the character`);
    visible++;
  }
}

const keys = catalog.outfitSilhouettes.flatMap(outfit => people.map(person => `${outfit}-${person}`));
exactIds(manifest.characters.map(c => `${c.outfit}-${c.person}`), keys, "character bases");
for (const c of manifest.characters) {
  const key = `${c.outfit}-${c.person}`;
  assert.ok(people.includes(c.person), `${key}: invalid person`);
  exactIds(c.uniforms.map(u => u.palette), palettes, `${key}/uniforms`);
  exactIds(c.gear.map(g => g.id), equipment, `${key}/equipment`);
  const neutral = c.uniforms.find(u => u.palette === palettes[0]).views;
  for (const uniform of c.uniforms) checkUniform(key, uniform, neutral);
  for (const item of c.gear) checkGear(key, item, neutral);
}
assert.equal(bases.size, keys.length * palettes.length * poses.length, "unexpected base image count");
assert.equal(visible + hidden, keys.length * equipment.length * poses.length, "unexpected overlay count");
const paths = readdirSync(resolve(root, folder), { recursive: true }).filter(name => /\.png$/i.test(name))
  .map(name => folder + "/" + name.replaceAll("\\", "/"));
const orphans = paths.filter(path => !files.has(path));
assert.equal(orphans.length, 0, `${orphans.length} orphaned or incorrectly cased PNGs: ${orphans.slice(0, 12).join(", ")}`);
assert.equal(paths.length, files.size, "unexpected number of character PNGs");
console.log(JSON.stringify({ ok: true, characters: keys.length, palettes: palettes.length, bases: bases.size,
  equipment: equipment.length, visible, hidden, uniqueOverlays: files.size - bases.size, files: files.size }));
