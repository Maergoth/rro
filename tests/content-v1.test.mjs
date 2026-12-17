import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { loadContent } from "../dist/server/content.js";
import { ranked } from "../dist/server/equipment-ranks.js";

test("V1 content compiles to the production baseline", () => {
  const registry = loadContent();
  const baseRoles = registry.content.roles.filter((role) => role.kind === "base");
  assert.equal(registry.manifest.protocol, "rro.v1");
  assert.equal(baseRoles.length, 7);
  assert.equal(baseRoles.reduce((sum, role) => sum + role.skills.length, 0), 196);
  assert.equal(registry.content.activities.length, 88);
  assert.equal(registry.content.furniture.length, 253);
  for(const game of ["pool-table","dart-board","pinball"])assert.ok(registry.furnitureById.has(game));
  for(const shape of ["round","square"])for(let seats=2;seats<=8;seats++){
    const set=registry.furnitureById.get(`table-${shape}-${seats}`);
    assert.equal(set.stats.seats,seats);
    assert.equal(set.width,seats<4?3:seats<6?4:5);
    assert.equal(set.height,set.width);
    assert.equal(ranked(set,10).width,set.height);
    assert.ok(ranked(set,10).stats.comfort>set.stats.comfort);
    assert.equal(ranked(set,10).stats.seats,seats);
  }
  assert.equal(registry.furnitureById.get("bar-well")?.category,"Service");
  assert.equal(registry.furnitureById.get("bain-marie")?.category,"Kitchen");
  for(const id of ["mop-bucket","broom","vacuum"])assert.equal(registry.furnitureById.get(id)?.category,"Utility");
  assert.equal(registry.content.roleEquipment.items.filter(item=>!item.edition).length, 45);
  assert.equal(registry.content.roleEquipment.items.filter(item=>item.lootOnly).length, 32);
  assert.equal(registry.content.roleEquipment.items.filter(item=>item.edition && item.restaurantOnly).length, 8);
  assert.equal(registry.manifest.counts.roleEquipment, 85);
  assert.ok(registry.content.construction.surfaces.length >= 12);
  assert.ok(registry.content.events.length >= 1);
  for (const role of baseRoles) {
    assert.equal(role.skills.length, 28, `${role.id} progression depth`);
    assert.ok(role.activityIds.length >= 10, `${role.id} continuous activity breadth`);
  }
  for (const activity of registry.content.activities) {
    assert.equal(activity.phases.length, 3);
    assert.equal(activity.successActions.length, 3);
    assert.equal(activity.riskActions.length, 3);
    assert.ok(activity.phases.every((phase) => phase.actions.length === 2));
  }
});

test("the persistent world starts at exactly twenty percent NPC occupancy", () => {
  const world = JSON.parse(readFileSync(new URL("../packages/game-data/core/world.json", import.meta.url), "utf8"));
  let capacity = 0;
  let seededRestaurants = 0;
  let regions = 0;
  for (const country of world) {
    for (const region of country.regions) {
      regions += 1;
      capacity += region.capacity;
      seededRestaurants += region.restaurants.length;
    }
  }
  assert.equal(world.length, 6);
  assert.equal(regions, 13);
  assert.equal(seededRestaurants / capacity, 0.2);
});
