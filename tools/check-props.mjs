// Read-only checks for UI and service art and the disabled shift proposal.
import assert from "node:assert/strict";
import { existsSync, readFileSync, readdirSync } from "node:fs";
import { resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { inspectPNG } from "./art/inspect.mjs";

const root = fileURLToPath(new URL("../", import.meta.url));
const read = path => readFileSync(resolve(root, path), "utf8");
const json = path => JSON.parse(read(path));
const data = "packages/game-data";
const core = file => json(`${data}/core/${file}.json`);
const packs = json(`${data}/manifest.json`).packs.filter(p => p.enabled);
function fromPacks(file, key) {
  return packs.flatMap(pack => {
    const path = resolve(root, data, pack.directory, file + ".json");
    if (!existsSync(path)) return [];
    const content = json(path);
    return key ? content[key] : content;
  });
}

const manifest = json("planning/prop-manifest.json");
assert.equal(manifest.schemaVersion, 1);
const activities = fromPacks("activities", "activities");
const roles = fromPacks("role-progression", "roles");
const skills = {};
function badge(nodes, name) {
  for (const { id } of nodes) {
    assert.ok(!Object.hasOwn(skills, id), `duplicate skill ${id}`);
    skills[id] = "skill-" + name;
  }
}
for (const { roleId, fundamentals, branches } of roles) {
  badge(fundamentals, roleId);
  for (const [key, nodes] of Object.entries(branches)) {
    // Management flow and dish flow have different badges.
    badge(nodes, roleId === "dishwasher" && key === "flow" ? "dish-flow" : key);
  }
}
const tasks = Object.fromEntries(activities.map(a => [a.id, "task-" + a.grammar]));
assert.equal(Object.keys(tasks).length, activities.length, "duplicate activity");
assert.deepEqual(manifest.activities, tasks, "activity IDs or grammar bindings differ from packs");
assert.deepEqual(manifest.skills, skills, "skill IDs or badge bindings differ from packs");

const styles = core("concepts-styles").styles;
const resources = new Set(core("world").flatMap(c => c.regions.flatMap(r => Object.keys(r.resources))));
const groups = {
  market: [...styles.map(style => "map-" + style.toLowerCase()), ...fromPacks("events").map(e => e.id),
    "map-license", "map-occupied", "map-found", "occasion-birthday", "occasion-date", "inspection"],
  courses: ["course-drinks", "course-appetizers", "course-mains", "course-dessert", "course-after-meal",
    "service-ticket", "service-dirty-dishes", "service-clean-dishes", "service-rack", "service-container",
    "service-work-pin", "incident-spill"],
  serviceprops: [...Array.from(resources, id => "resource-" + id), "map-supply-vehicle",
    "map-sanitation-infrastructure", "service-bell", "service-check", "incident-cleanup", "shift-clock", "shift-tips"],
  tasks: [...new Set(Object.values(tasks))],
  badges: [...new Set(Object.values(skills))],
};
assert.deepEqual([manifest.props.length, groups.tasks.length, groups.badges.length], [76, 12, 28]);
for (const [group, ids] of Object.entries(groups)) {
  const actual = manifest.props.filter(p => group === "badges" ? /^badges[12]$/.test(p.group) : p.group === group);
  assert.deepEqual(actual.map(p => p.id).sort(), ids.sort(), `${group}: incorrect prop IDs`);
}
const folder = "artwork/props";
const files = readdirSync(resolve(root, folder), { recursive: true }).filter(path => /\.png$/i.test(path));
assert.deepEqual(files.sort(), manifest.props.map(p => p.id + ".png").sort(), "missing or orphaned prop files");
const seen = new Map();
for (const prop of manifest.props) {
  assert.match(prop.id, /^[a-z0-9-]+$/);
  assert.equal(prop.path, `${folder}/${prop.id}.png`);
  try {
    const image = inspectPNG(readFileSync(resolve(root, prop.path)));
    assert.deepEqual([image.width, image.height], [256, 256], "expected a 256px square");
    for (const key of ["width", "height", "sha256"]) assert.equal(image[key], prop[key], `stale ${key}`);
    assert.ok(!seen.has(image.pixelHash), `duplicate of ${seen.get(image.pixelHash)}`);
    seen.set(image.pixelHash, prop.id);
  } catch (error) {
    throw new Error(`${prop.path}: ${error.message}`, { cause: error });
  }
}

// Prices and floor ratings are live catalog data. Wall offsets and all new
// effects stay in planning, with matching values in the material cards.
const proposal = json("planning/shift-tradeoffs.json");
assert.equal(proposal.schemaVersion, 1);
assert.equal(proposal.enabled, false, "shift effects must stay disabled");
assert.equal(proposal.status, "proposal-only");
assert.equal(proposal.reference, "packages/game-data/core/construction.json");
assert.equal(proposal.source, "docs/SHIFT_TRADEOFFS.md");
const construction = json(proposal.reference);
const doc = read(proposal.source);
assert.match(doc, /design proposal, disabled/i);
const rows = doc.split(/\r?\n/).filter(line => line.startsWith("| "))
  .map(line => line.split("|").slice(1, -1).map(cell => cell.trim().replaceAll("`", "")));
function docRow(id) {
  const matches = rows.filter(row => row[0] === id);
  assert.equal(matches.length, 1, `expected one design table row for ${id}`);
  return matches[0];
}
for (const [key, source] of [["floors", construction.surfaces], ["walls", construction.wallStyles]]) {
  const entries = proposal[key];
  assert.deepEqual(entries.map(v => v.id).sort(), source.map(v => v.id).sort(), `incorrect ${key} IDs`);
  for (const item of entries) {
    const ref = source.find(v => v.id === item.id);
    assert.equal(item.costCents, ref.costCents, `${item.id}: incorrect price`);
    const fields = ["walkPct", "walkEffortPct", "standEffortPct", "noise", "guestFlowPct"];
    if (key === "floors") {
      assert.equal(item.sanitation, ref.stats.sanitation, item.id);
      assert.equal(item.ambience, ref.stats.ambience, item.id);
      assert.ok(item.wetDragPct >= 0, item.id);
      fields.push("wetDragPct", "wearPerHour", "sanitation", "ambience");
    } else fields.push("wearPerHour", "sanitationDelta", "ambienceDelta");
    const [, price, ...cells] = docRow(item.id);
    assert.equal(Math.round(Number(price.slice(1)) * 100), item.costCents, item.id);
    assert.ok(item.wearPerHour > 0 && fields.every(f => Number.isFinite(item[f])), item.id);
    assert.equal(cells.pop(), item.choice, `${item.id}: choice differs from design`);
    assert.deepEqual(cells.map(Number), fields.map(f => item[f]), `${item.id}: tuning differs from design`);
  }
}

const { items, roleSlots } = core("role-equipment");
function tool(itemId, activityId) {
  const item = items.find(i => i.id === itemId);
  const activity = activities.find(a => a.id === activityId);
  assert.ok(activity && item?.kind === "equipment" && item.allowedRoleIds.includes(activity.roleId),
    `invalid equipment and task pair: ${itemId}, ${activityId}`);
  return item;
}
assert.equal(proposal.mutuallyExclusiveExamples.length, 9);
assert.equal(new Set(proposal.mutuallyExclusiveExamples.map(v => v.slot)).size, 9, "repeated slot conflict");
for (const { slot, options } of proposal.mutuallyExclusiveExamples) {
  assert.ok(options.length === 2 && options[0].itemId !== options[1].itemId, slot);
  for (const [i, { itemId, activityId, modifier }] of options.entries()) {
    const item = tool(itemId, activityId);
    const role = activities.find(a => a.id === activityId).roleId;
    assert.ok(roleSlots[role].includes(slot) && item.equipSlots.includes(slot), `${itemId}: invalid slot ${slot}`);
    assert.ok(item.modifiers[modifier] > 0, `${itemId}: invalid strength ${modifier}`);
    assert.equal(docRow(slot)[i + 1], `${item.name} ($${item.priceCents / 100}) · ${activityId} · ${modifier} +${item.modifiers[modifier]}`);
  }
}
const signed = value => value > 0 ? "+" + value : String(value);
const stanceRoles = new Set();
for (const { itemId, activityId, penaltyActivityId, modifierDeltas } of proposal.optionalStances) {
  const item = tool(itemId, activityId);
  tool(itemId, penaltyActivityId);
  stanceRoles.add(activities.find(a => a.id === activityId).roleId);
  const [, task, adjustments, downside] = docRow(item.name);
  assert.ok(task === activityId && downside.endsWith(penaltyActivityId), itemId);
  assert.deepEqual(Object.values(modifierDeltas).sort((a, b) => a - b), [-2, 3], itemId);
  for (const [field, delta] of Object.entries(modifierDeltas)) {
    const value = item.modifiers[field];
    assert.ok(value * delta > 0 && adjustments.includes(`${field} ${signed(value)} → ${signed(value + delta)}`), itemId);
  }
}
assert.equal(stanceRoles.size, 7);
assert.equal(proposal.optionalStances.length, stanceRoles.size);
assert.deepEqual(proposal.consumablePilot.map(v => v.effect).sort(), ["nearbyCrewFatigue", "waitingPartyPatience"]);
for (const { itemId, effect } of proposal.consumablePilot) {
  const item = items.find(i => i.id === itemId);
  assert.equal(item?.kind, "consumable", itemId);
  assert.deepEqual([item.priceCents, item.useEffects[effect]], effect === "nearbyCrewFatigue" ? [650, -2] : [775, 12]);
}

// Reproduce the proposal's three named scenarios from their catalog inputs.
const { fatigue, local, wall } = proposal.constants;
assert.deepEqual(wall.openingWeight, { solid: 1, window: .8, door: .5, "service-door": .5, arch: .25 });
assert.deepEqual([local.sanitationPivot, local.ambiencePivot], [8, 7]);
assert.deepEqual(proposal.examples.map(e => e.id).sort(), ["booth", "prep-strip", "wet-route"]);
const scenario = id => proposal.examples.find(example => example.id === id);
const strip = scenario("prep-strip"), booth = scenario("booth"), route = scenario("wet-route");
const floor = id => proposal.floors.find(item => item.id === id);
const prices = (test, materials) => test.alternatives.map(id => materials.find(m => m.id === id).costCents * test.quantity);
assert.deepEqual(prices(strip, proposal.floors), [14400, 26400, 43200]);
assert.equal(strip.stamina, fatigue.staminaPivot);
assert.deepEqual(strip.alternatives.map(id => Number((strip.minutesStanding * fatigue.standPerMinute
  * (1 + floor(id).standEffortPct / 100)).toFixed(2))), [54.29, 51.95, 37.44]);
assert.deepEqual(prices(booth, proposal.walls), [14000, 46000, 58000]);
const walnut = floor(booth.floor);
assert.deepEqual(booth.alternatives.slice(1).map(id => {
  const panel = proposal.walls.find(item => item.id === id);
  return [walnut.noise + panel.noise, walnut.guestFlowPct + panel.guestFlowPct,
    walnut.sanitation - local.sanitationPivot + panel.sanitationDelta];
}), [[-11, 1, -5], [-3, 7, -5]]);
assert.deepEqual(prices(route, proposal.floors), [144000, 36000, 44000]);
const terrazzo = floor(route.alternatives[0]);
assert.deepEqual(route.shoes.map(id => {
  const { movementSpeed, slipResistance = 0 } = items.find(item => item.id === id).modifiers;
  const dry = terrazzo.walkPct + movementSpeed;
  return [dry, dry - Math.max(0, terrazzo.wetDragPct - slipResistance)];
}), [[5, 2], [7, -2]]);

console.log(JSON.stringify({ ok: true, props: files.length, activities: activities.length, grammars: groups.tasks.length,
  skills: Object.keys(skills).length, badges: groups.badges.length, floors: proposal.floors.length,
  walls: proposal.walls.length, shiftEffectsEnabled: proposal.enabled }));
