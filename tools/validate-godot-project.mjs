import assert from "node:assert/strict";
import { existsSync, readdirSync, readFileSync, statSync } from "node:fs";
import { resolve, relative, extname } from "node:path";
import { fileURLToPath } from "node:url";
import { pathToFileURL } from "node:url";
import { AnalysisHandle } from "@gdscript-analyzer/core";

const ROOT = fileURLToPath(new URL("../", import.meta.url));
const CLIENT = resolve(ROOT, "apps/client-godot");
const walk = (directory) => readdirSync(directory).flatMap((name) => {
  const path = resolve(directory, name);
  return statSync(path).isDirectory() ? walk(path) : [path];
});

assert.ok(existsSync(resolve(CLIENT, "project.godot")), "Godot project.godot is missing.");
assert.ok(existsSync(resolve(CLIENT, "main.tscn")), "Godot main scene is missing.");
const project = readFileSync(resolve(CLIENT, "project.godot"), "utf8");
assert.match(project, /run\/main_scene="res:\/\/main\.tscn"/);
assert.match(project, /config\/features=PackedStringArray\("4\.4"/);
assert.doesNotMatch(project, /WebView|JavaScript|browser/i);

const scripts = walk(resolve(CLIENT, "scripts")).filter((path) => extname(path) === ".gd");
const required = ["main.gd", "api_client.gd", "realtime_client.gd", "world_globe.gd", "restaurant_floor.gd", "task_panel.gd", "minigame_stage.gd", "builder_palette.gd", "inventory_panel.gd"];
for (const name of required) assert.ok(scripts.some((p) => p.endsWith(`/${name}`) || p.endsWith(`\\${name}`)), `Missing ${name}.`);

function validateBalanced(source, label) {
  const pairs = { ")": "(", "]": "[", "}": "{" };
  const opening = new Set(Object.values(pairs));
  const stack = [];
  let quote = "";
  let escaped = false;
  let comment = false;
  for (let index = 0; index < source.length; index += 1) {
    const character = source[index];
    if (comment) { if (character === "\n") comment = false; continue; }
    if (quote) {
      if (escaped) { escaped = false; continue; }
      if (character === "\\") { escaped = true; continue; }
      if (source.startsWith(quote, index)) {
        index += quote.length - 1;
        quote = "";
      }
      continue;
    }
    if (character === "#") { comment = true; continue; }
    if (character === '"' || character === "'") {
      quote = source.startsWith(character.repeat(3), index) ? character.repeat(3) : character;
      index += quote.length - 1;
      continue;
    }
    if (opening.has(character)) stack.push({ character, index });
    else if (pairs[character]) {
      const found = stack.pop();
      assert.equal(found?.character, pairs[character], `${label} has an unbalanced ${character} near byte ${index}.`);
    }
  }
  assert.equal(quote, "", `${label} has an unterminated string.`);
  assert.equal(stack.length, 0, `${label} has unclosed delimiters.`);
}

const classNames = [];
const analyzer = new AnalysisHandle();
analyzer.setProjectConfig(project);
for (const path of scripts) {
  const label = relative(ROOT, path);
  const source = readFileSync(path, "utf8");
  validateBalanced(source, label);
  assert.doesNotMatch(source, /\b(eval|OS\.execute|JavaScriptBridge)\b/, `${label} uses a disallowed dynamic/browser escape hatch.`);
  assert.doesNotMatch(source, /\t +\S/, `${label} mixes tabs and spaces at indentation boundaries.`);
  for (const match of source.matchAll(/^class_name\s+([A-Za-z_][A-Za-z0-9_]*)/gm)) classNames.push(match[1]);
  analyzer.openDocument(pathToFileURL(path).href, source, `res://${relative(CLIENT, path).replaceAll("\\", "/")}`);
}
assert.equal(new Set(classNames).size, classNames.length, "Godot global class names must be unique.");
const diagnostics = scripts.flatMap((path) => analyzer.diagnostics(pathToFileURL(path).href).map((diagnostic) => ({ file: relative(CLIENT, path), ...diagnostic })));
const errors = diagnostics.filter((diagnostic) => diagnostic.severity === "error");
const warnings = diagnostics.filter((diagnostic) => diagnostic.severity === "warning");
assert.deepEqual(errors, [], `GDScript analyzer errors:\n${errors.map((error) => `${error.file}: ${error.code} — ${error.message}`).join("\n")}`);
assert.deepEqual(warnings, [], `GDScript analyzer warnings:\n${warnings.map((warning) => `${warning.file}: ${warning.code} — ${warning.message}`).join("\n")}`);

const main = readFileSync(resolve(CLIENT, "scripts/main.gd"), "utf8");
for (const capability of ["show_login", "show_home", "show_find_work", "show_shift", "show_my_restaurant", "show_character", "show_skills", "show_inventory", "guest_orders.gd", "show_guest_care", "open_menu", "repair_selected_builder_object"]) assert.ok(main.includes(capability), `Native client is missing ${capability}.`);
const guest=readFileSync(resolve(CLIENT,"scripts/guest_orders.gd"),"utf8");
for(const capability of ["targetTaskId","intensity","guest.challenge","purchase.pressed.connect","Spend $"])
  assert.ok(guest.includes(capability),`Guest request panel is missing ${capability}.`);
const floor = readFileSync(resolve(CLIENT, "scripts/restaurant_floor.gd"), "utf8");
for (const interaction of ["MOUSE_BUTTON_RIGHT", "MOUSE_BUTTON_MIDDLE", "build_action_requested", "movement_input", "draw_incident", "draw_avatar"]) assert.ok(floor.includes(interaction), `Floor implementation is missing ${interaction}.`);
const builder = readFileSync(resolve(CLIENT, "scripts/builder_palette.gd"), "utf8");
for (const interaction of ["select_catalog", "arm.bind", "search"]) assert.ok(builder.includes(interaction), `Builder is missing ${interaction}.`);
const site = readFileSync(resolve(CLIENT, "scripts/site_editor.gd"), "utf8");
for (const interaction of ["repair","wear","state","start_expansion","update_stroke"]) assert.ok(site.includes(interaction), `Site editor is missing ${interaction}.`);
const minigames = readFileSync(resolve(CLIENT, "scripts/minigame_stage.gd"), "utf8");
for (const grammar of ["dialogue", "orchestration", "allocation", "scheduling", "evidence", "diagnosis", "memory", "precision", "packing", "route", "process", "construction"]) assert.ok(minigames.includes(`draw_${grammar}`), `Minigame grammar ${grammar} is missing.`);

const svgs = walk(resolve(CLIENT, "assets")).filter((path) => extname(path) === ".svg");
assert.ok(svgs.length >= 10, "At least ten individual native SVG assets are required.");
const rasterAssets = walk(resolve(CLIENT, "assets")).filter((path) => /\.(png|jpe?g|webp)$/i.test(path));
const approvedRasterRoots = [
  resolve(CLIENT, "assets/objects/generated"),
  resolve(CLIENT, "assets/items"),
  resolve(CLIENT, "assets/ui"),
];
const unscopedRasters = rasterAssets.filter((path) => !approvedRasterRoots.some((root) => path.startsWith(`${root}/`) || path.startsWith(`${root}\\`)));
assert.deepEqual(unscopedRasters, [], "Raster art must remain modular object, item, or UI art; baked restaurant/world backgrounds are forbidden.");
const coreFurniture = JSON.parse(readFileSync(resolve(ROOT, "packages/game-data/core/furniture.json"), "utf8"));
const atlasScript = readFileSync(resolve(CLIENT, "scripts/world_globe.gd"), "utf8");
const geography = JSON.parse(readFileSync(resolve(ROOT,"packages/game-data/core/world.json"),"utf8"));
const hubs = JSON.parse(atlasScript.match(/const HUBS = (\{[\s\S]*?\n\})/)[1]);
assert.deepEqual(Object.keys(hubs).sort(),geography.flatMap(c=>c.regions.map(r=>r.id)).sort());
for (const [lon,lat,x,y] of Object.values(hubs)) {
  assert.ok(Math.abs(lon)<=180 && Math.abs(lat)<=90 && Math.abs(x)===1 && Math.abs(y)===1);
}
for (const layer of ["boundaries","relief"]) {
  const name="assets/ui/atlas/"+layer+".png";
  assert.ok(atlasScript.includes("res://"+name));
  const texture=readFileSync(resolve(CLIENT,name));
  assert.deepEqual([texture.readUInt32BE(16),texture.readUInt32BE(20),texture[24],texture[25]],[4096,2048,8,2]);
  const settings=readFileSync(resolve(CLIENT,name+".import"),"utf8");
  for (const key of ["compress/mode=0","mipmaps/generate=true","detect_3d/compress_to=0"]) assert.ok(settings.includes(key),name+" requires "+key);
}
for (const item of coreFurniture) {
  assert.ok(existsSync(resolve(CLIENT, "assets/objects/generated", `${item.id}.png`)), `Core furniture ${item.id} is missing its individual production sprite.`);
}

const dataRoot = resolve(ROOT, "packages/game-data");
const contentManifest = JSON.parse(readFileSync(resolve(dataRoot, "manifest.json"), "utf8"));
const furnitureById = new Map();
for (const pack of contentManifest.packs.filter((entry) => entry.enabled)) {
  const directory = resolve(dataRoot, pack.directory);
  for (const fileName of ["furniture.json", "furniture-production.json"]) {
    const path = resolve(directory, fileName);
    if (!existsSync(path)) continue;
    for (const item of JSON.parse(readFileSync(path, "utf8"))) furnitureById.set(item.id, item);
  }
}
const generatedFurnitureRoot = resolve(CLIENT, "assets/objects/generated");
const furnitureWithArtwork = [...furnitureById.values()].filter((item) => {
  const candidates = [...new Set([item.assetId, item.id].filter(Boolean))];
  return candidates.some((candidate) => existsSync(resolve(generatedFurnitureRoot, `${candidate}.png`)));
});
const furnitureArtwork = {
  complete: furnitureWithArtwork.length,
  total: furnitureById.size,
  remaining: furnitureById.size - furnitureWithArtwork.length,
  coveragePercent: Math.round((furnitureWithArtwork.length / furnitureById.size) * 1_000) / 10,
};

const roleEquipment = JSON.parse(readFileSync(resolve(dataRoot, "core/role-equipment.json"), "utf8"));
const roleEquipmentWithArtwork = roleEquipment.items.filter((item) => {
  const fileName = String(item.iconId).replaceAll(".", "-").replaceAll("/", "-");
  return existsSync(resolve(CLIENT, "assets/items", `${fileName}.png`));
});
const roleEquipmentArtwork = {
  complete: roleEquipmentWithArtwork.length,
  total: roleEquipment.items.length,
  remaining: roleEquipment.items.length - roleEquipmentWithArtwork.length,
  proceduralFallbacks: roleEquipment.items.length - roleEquipmentWithArtwork.length,
};

const artProduction = JSON.parse(readFileSync(resolve(ROOT, "planning/art-production.json"), "utf8"));
assert.equal(artProduction.schemaVersion, 1, "Art-production queue has an unsupported schema.");
assert.equal(artProduction.furniture.length, furnitureById.size, "Art-production queue must cover every furniture ID.");
assert.equal(artProduction.roleItems.length, roleEquipment.items.length, "Art-production queue must cover every role-item icon ID.");
assert.equal(artProduction.counts.furniture.generated, furnitureArtwork.complete, "Art-production furniture status is stale; run npm run generate:art.");
assert.equal(artProduction.counts.furniture.remaining, furnitureArtwork.remaining, "Art-production furniture queue is stale; run npm run generate:art.");
assert.equal(artProduction.counts.roleItems.generated, roleEquipmentArtwork.complete, "Art-production role-item status is stale; run npm run generate:art.");
assert.equal(artProduction.counts.roleItems.remaining, roleEquipmentArtwork.remaining, "Art-production role-item queue is stale; run npm run generate:art.");

console.log(JSON.stringify({ ok: true, engine: "Godot 4.4+", scripts: scripts.length, globalClasses: classNames.length, analyzerErrors: errors.length, analyzerWarnings: warnings.length, modularSvgAssets: svgs.length, modularRasterAssets: rasterAssets.length, coreFurnitureSprites: coreFurniture.length, furnitureArtwork, roleEquipmentArtwork, artProductionQueue: artProduction.furniture.length + artProduction.roleItems.length, minigameGrammars: 12, bakedBackgrounds: 0 }, null, 2));
