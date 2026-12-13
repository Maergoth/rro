import assert from "node:assert/strict";
import test from "node:test";
import { loadContent } from "../dist/server/content.js";
import { createDatabase } from "../dist/server/database.js";
import { checkSpots, walkPath } from "../dist/server/floor-visits.js";
import { LiveService } from "../dist/server/live-service.js";

const registry = loadContent();
const fixtures = registry.furnitureById;

function floor(width, height, count) {
  const cells = Array.from({ length: width * height }, (_, i) => ({
    x: i % width, y: Math.floor(i / width), walkable: 1, roomTag: i % width < width * .65 ? "dining" : "kitchen",
  }));
  return {
    layout: { width, height, cells, objects: [], walls: [{ x: 0, y: 1, edge: "west", openingType: "door" }] },
    parties: Array.from({ length: count }, (_, i) => ({ id: "party-" + i, tableLabel: "T" + (i + 1) })),
    tasks: [],
  };
}

function checkRoute(from, to, route, canTraverse) {
  assert.ok(route);
  let prior = from;
  for (const point of route) {
    const dx = Math.abs(Math.floor(point.x) - Math.floor(prior.x));
    const dy = Math.abs(Math.floor(point.y) - Math.floor(prior.y));
    assert.ok(dx + dy <= 1, "no skipped cells or diagonal corner crossings");
    assert.ok(canTraverse(prior.x, prior.y, point.x, point.y));
    prior = point;
  }
  assert.equal(prior.x, to.x);
  assert.equal(prior.y, to.y);
}

test("routes from a manual stop use the actual doorway, avoid furniture and reach an exact destination", () => {
  const from = { x: .72, y: 1.27 }, to = { x: 4.2, y: 1.8 };
  const canTraverse = (ax, ay, bx, by) => {
    if (Math.floor(bx) === 3 && Math.floor(by) === 2) return false;
    return (ax < 2) === (bx < 2) || Math.floor(ay) === 3;
  };
  const route = walkPath(from, to, 5, 4, canTraverse);
  checkRoute(from, to, route, canTraverse);
  assert.ok(route.some(p => p.x === 2.5 && p.y === 3.5));
  assert.deepEqual(walkPath(from, to, 5, 4, canTraverse), route);
  assert.equal(walkPath(from, to, 5, 3, canTraverse), null);
});

test("pathfinding distinguishes already there, blocked endpoints, blocked corners and invalid coordinates", () => {
  const a = { x: .5, y: .5 }, b = { x: 1.5, y: 1.5 };
  assert.deepEqual(walkPath(a, a, 2, 2, () => true), []);
  assert.deepEqual(walkPath({ x: .1, y: .3 }, a, 2, 2, () => true), [a]);
  assert.equal(walkPath(a, b, 2, 2, (_x, _y, x, y) => x === y), null);
  assert.equal(walkPath(a, b, 2, 2, (_x, _y, x, y) => x !== a.x || y !== a.y), null);
  assert.equal(walkPath(a, b, 2, 2, (_x, _y, x, y) => x !== b.x || y !== b.y), null);
  for (const x of [-.01, 2, NaN, Infinity]) {
    assert.equal(walkPath({ x, y: 0 }, b, 2, 2, () => true), null);
    assert.equal(walkPath(a, { x, y: 0 }, 2, 2, () => true), null);
  }
});

test("a rotated table can be approached only at its free edge and an accessible range outranks prep", () => {
  const state = floor(14, 9, 1);
  state.layout.objects.push(
    { definitionId: "commercial-chair", x: 4, y: 3, rotation: 0 },
    { definitionId: "table-four", x: 2, y: 2, rotation: 90 },
    { definitionId: "prep", x: 8, y: 6, rotation: 0 },
    { definitionId: "range", x: 9, y: 1, rotation: 270 },
  );
  for (const cell of state.layout.cells) {
    if (([1, 5].includes(cell.y) && [2, 3].includes(cell.x)) || (cell.x === 4 && [2, 4].includes(cell.y))) cell.walkable = 0;
  }
  state.layout.walls.push({ x: 2, y: 3, edge: "west", openingType: "solid" },
    { x: 1, y: 2, edge: "east", openingType: "window" });
  const spots = checkSpots(state, fixtures);
  const table = spots.find(spot => spot.kind === "table");
  assert.deepEqual(table, { kind: "table", id: "party-0", label: "T1", markerX: 3, markerY: 3.5, x: 1.5, y: 4.5 });
  const kitchen = spots.find(spot => spot.kind === "kitchen");
  assert.equal(kitchen.id, "kitchen");
  assert.deepEqual([kitchen.markerX, kitchen.markerY], [10, 2.5]);
});

test("sealed rooms get no approach points until a service door connects them", () => {
  const state = floor(16, 10, 3);
  state.layout.objects.push({ definitionId: "prep", x: 3, y: 5, rotation: 0 },
    { definitionId: "range", x: 11, y: 2, rotation: 0 });
  for (let y = 0; y < 10; y++) state.layout.walls.push({ x: 8, y, edge: "west", openingType: "solid" });
  const sealed = checkSpots(state, fixtures);
  assert.ok(sealed.every(spot => spot.x < 8 && spot.markerX < 8));
  assert.equal(sealed.find(spot => spot.id === "kitchen").markerX, 4.5);
  state.layout.walls.find(w => w.x === 8 && w.y === 4).openingType = "service-door";
  const opened = checkSpots(state, fixtures, sealed);
  assert.equal(opened.find(spot => spot.id === "kitchen").markerX, 12.5);
});

test("one table and three parties get distinct neutral markers that survive calls, arrivals and departures", () => {
  const state = floor(20, 12, 3);
  state.layout.objects.push({ definitionId: "table-two", x: 2, y: 3, rotation: 0 });
  const first = checkSpots(state, fixtures);
  assert.equal(first.length, 4);
  assert.equal(new Set(first.map(s => s.x + "," + s.y)).size, 4);
  assert.equal(first.filter(s => s.markerX === 3 && s.markerY === 4).length, 1);
  for (const a of first) for (const b of first) {
    if (a.id !== b.id) assert.ok(Math.hypot(a.markerX - b.markerX, a.markerY - b.markerY) >= 3);
  }
  state.tasks.push({ partyId: "party-2", context: { reorderStage: "call", senseRoll: 99 } });
  assert.deepEqual(checkSpots(state, fixtures), first);
  state.parties.shift();
  state.parties.reverse();
  state.parties.push({ id: "new", tableLabel: "T4" });
  const later = checkSpots(state, fixtures, first);
  for (const spot of first.filter(s => s.id !== "party-0")) assert.deepEqual(later.find(s => s.id === spot.id), spot);
  assert.equal(later.some(s => s.id === "party-0"), false);
  assert.equal(later.find(s => s.id === "new").markerX, 3);
});

test("an empty shell provides reachable fallback spots but a completely blocked floor has none", () => {
  const state = floor(6, 6, 3);
  state.layout.walls = ["east", "south"].map(edge => ({ x: 0, y: 0, edge, openingType: "solid" }));
  const spots = checkSpots(state, fixtures);
  assert.equal(new Set(spots.map(s => s.x + "," + s.y)).size, 4);
  assert.ok(spots.every(s => s.x === s.markerX && s.y === s.markerY));
  assert.ok(spots.every(s => s.x !== .5 || s.y !== .5));
  for (const cell of state.layout.cells) cell.walkable = 0;
  assert.deepEqual(checkSpots(state, fixtures, spots), []);
});

test("a kitchen fallback leaves the only available aisle beside a real table free", () => {
  const state = floor(7, 4, 1);
  state.layout.objects.push({ definitionId: "table-two", x: 3, y: 1, rotation: 0 });
  for (const cell of state.layout.cells) {
    if (([0, 3].includes(cell.y) && [3, 4].includes(cell.x)) ||
        (cell.x === 2 && [1, 2].includes(cell.y)) || (cell.x === 5 && cell.y === 2)) cell.walkable = 0;
  }
  state.layout.walls = [{ x: 6, y: 1, edge: "east", openingType: "door" }];
  const table = checkSpots(state, fixtures).find(spot => spot.kind === "table");
  assert.deepEqual([table.x, table.y, table.markerX, table.markerY], [5.5, 1.5, 4, 2]);
});

test("the live movement validator accepts every approach on the furnished starter floor", t => {
  const db = createDatabase(":memory:", registry);
  const live = new LiveService(db, registry, 10, 5);
  t.after(() => { live.stop(); db.close(); });
  live.ensureNpcShifts();
  const shift = live.listShifts()[0];
  const state = live.snapshot(shift.id);
  assert.ok(state.layout.objects.some(obj => obj.definitionId === "range"));
  state.parties = floor(1, 1, 8).parties;
  const start = live.findSafeSpawn(shift.restaurantId, "employee");
  const canTraverse = live.canTraverse.bind(live, shift.restaurantId);
  const spots = checkSpots(state, fixtures);
  assert.equal(spots.length, 9);
  for (const spot of spots) {
    const path = walkPath(start, spot, state.layout.width, state.layout.height, canTraverse);
    checkRoute(start, spot, path, canTraverse);
  }
});
