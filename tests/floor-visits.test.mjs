import assert from "node:assert/strict";
import test from "node:test";
import { loadContent } from "../dist/server/content.js";
import { createDatabase } from "../dist/server/database.js";
import { checkSpots, diningTables, walkPath } from "../dist/server/floor-visits.js";
import {ServiceAfterPrep} from "./serving.mjs";
import { signup } from "../dist/server/auth.js";
import { foundRestaurant, getLayout, sellObject, moveObject } from "../dist/server/layout-service.js";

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

test("one real table gets one marker, never a second one on bare floor", () => {
  const state = floor(20, 12, 3);
  state.layout.objects.push({ definitionId: "table-two", x: 2, y: 3, rotation: 0 });
  const first = checkSpots(state, fixtures);
  assert.equal(first.length, 2);
  assert.equal(new Set(first.map(s => s.x + "," + s.y)).size, 2);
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
  assert.equal(later.length,2);
  assert.equal(later.find(s => s.id === "party-2").markerX, 3);
});

test("an empty shell has no tables and a completely blocked floor has no destinations", () => {
  const state = floor(6, 6, 3);
  state.layout.walls = ["east", "south"].map(edge => ({ x: 0, y: 0, edge, openingType: "solid" }));
  const spots = checkSpots(state, fixtures);
  assert.deepEqual(spots.map(s=>s.id),["kitchen"]);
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
  const live = new ServiceAfterPrep(db, registry, 10, 5);
  t.after(() => { live.stop(); db.close(); });
  live.ensureNpcShifts();
  const shift = live.listShifts()[0];
  const state = live.snapshot(shift.id);
  assert.deepEqual({...state.layout.entrance},{x:2.5,y:.5,edge:"north"});
  const divider=state.layout.walls.filter(w=>w.x===13 && w.edge==="east");
  assert.equal(divider.length,16);
  assert.deepEqual(divider.filter(w=>w.openingType==="service-door").map(w=>w.y),[7,8]);
  assert.deepEqual(divider.filter(w=>w.openingType==="door").map(w=>w.y),[1,2]);
  assert.deepEqual(state.layout.janitorDock,{x:15,y:5});
  assert.deepEqual(state.layout.area,{totalSqFt:1033,diningSqFt:603,kitchenSqFt:377,kitchenPercent:36,restroomSqFt:43});
  for(const {y,openingType} of divider){
    assert.equal(!!(state.layout.collision.cells[y*24+13]&2),openingType==="solid");
    assert.equal(live.canTraverse(shift.restaurantId,13.5,y+.5,14.5,y+.5),openingType!=="solid");
  }
  assert.ok(state.layout.objects.some(obj => obj.definitionId === "range"));
  state.parties = floor(1, 1, 8).parties;
  const start = live.findSafeSpawn(shift.restaurantId, "employee");
  const canTraverse = live.canTraverse.bind(live, shift.restaurantId);
  for(const target of [{x:15.5,y:1.5},{x:15.5,y:2.5},{x:16.5,y:5.5}]){
    const route=walkPath(start,target,state.layout.width,state.layout.height,canTraverse);
    checkRoute(start,target,route,canTraverse);
  }
  for(const [x,y] of [[16,1],[17,3],[14,5],[15,4]]){
    assert.equal(canTraverse(x+.5,y+.5,x+.5,y+.5),false);
    assert.ok(state.layout.collision.cells[24*y+x]&16);
  }
  assert.equal(canTraverse(15.5,3.5,15.5,4.5),false);
  assert.equal(canTraverse(17.5,2.5,18.5,2.5),false);
  const spots = checkSpots(state, fixtures);
  assert.equal(spots.length, 9);
  for (const spot of spots) {
    const path = walkPath(start, spot, state.layout.width, state.layout.height, canTraverse);
    checkRoute(start, spot, path, canTraverse);
  }
});

test("parties reserve matching real tables, pause at capacity and release the same seats at departure",t=>{
  const db=createDatabase(":memory:",registry),live=new ServiceAfterPrep(db,registry,10,5);
  t.after(()=>{live.stop();db.close()});
  const owner=signup(db,registry,{username:"diningroom",displayName:"Host",email:"host@example.invalid",password:"Restaurant123!"}).account;
  const id=foundRestaurant(db,registry,owner,{name:"Eight Tables",regionId:"us-mid-atlantic",finance:true}).id;
  const shift=live.openShift(id,owner).id;
  const snapshot=()=>live.snapshot(shift);
  const seat=(size,kind="npc")=>live.createParty(shift,kind,null,size);
  assert.equal(snapshot().parties.length,2);
  live.advanceFurnitureWear(id,Date.now());
  assert.equal(snapshot().kitchen.capacity,6);
  const tables=diningTables(snapshot().layout,fixtures);
  assert.deepEqual(tables.map(t=>t.seats),[2,4,2,4,4,4,6,6]);
  for(const size of [6,5,4,3,3,2])assert.ok(seat(size));
  const full=snapshot();
  assert.equal(new Set(full.parties.map(p=>p.tableObjectId)).size,8);
  assert.equal(new Set(full.parties.map(p=>p.tableLabel)).size,8);
  const markers=checkSpots(full,fixtures);
  for(const p of full.parties){
    const obj=full.layout.objects.find(o=>o.id===p.tableObjectId);
    const def=fixtures.get(obj.definitionId);
    assert(def.stats.seats>=p.size);
    const marker=markers.find(s=>s.id===p.id);
    assert.equal(marker.tableObjectId,obj.id);
    assert.deepEqual([marker.markerX,marker.markerY],[obj.x+def.width/2,obj.y+def.height/2]);
  }
  const six=full.parties.find(p=>p.size===6);
  assert.throws(()=>sellObject(db,registry,owner,id,six.tableObjectId),/guests/);
  assert.throws(()=>moveObject(db,registry,owner,id,six.tableObjectId,{x:5,y:3}),/guests/);
  assert.equal(seat(1),null);
  assert.throws(()=>seat(1,"player"),e=>e.status===409 && /available table/.test(e.message));
  assert.equal(snapshot().parties.length,8);
  db.prepare("UPDATE parties SET departed_at=? WHERE id=?").run(Date.now(),six.id);
  const next=seat(5);
  assert.equal(snapshot().parties.find(p=>p.id===next).tableObjectId,six.tableObjectId);
  db.prepare("DELETE FROM party_tables WHERE party_id=?").run(next);
  assert.equal(snapshot().parties.find(p=>p.id===next).tableObjectId,six.tableObjectId);
});

test("a legacy starter floor keeps saved object IDs and wear, leaving edited floors alone",t=>{
  const db=createDatabase(":memory:",registry),live=new ServiceAfterPrep(db,registry,10,5);
  t.after(()=>{live.stop();db.close()});
  live.ensureNpcShifts();
  const legacy=[
    ["host-stand",2,2,0],["table-two",3,6,0],["table-four",8,5,0],["table-two",4,11,0],
    ["service-station",11,10,0],["range",16,3,0],["prep",16,8,0],["pass",15,12,0],
    ["dish-machine",20,11,90],["plants",1,13,0]
  ];
  for(const [i,{restaurantId:id}] of live.listShifts().slice(0,2).entries()){
    const stamp=db.prepare("SELECT updated_at FROM floor_cells WHERE restaurant_id=? LIMIT 1").get(id).updated_at;
    db.prepare("DELETE FROM application_meta WHERE key=?").run("dining-room-v2/"+id);
    db.prepare("DELETE FROM application_meta WHERE key=?").run("facilities-1/"+id);
    db.prepare("DELETE FROM wall_edges WHERE restaurant_id=? AND ((grid_x=17 AND edge='east' AND grid_y<4) OR (grid_x BETWEEN 14 AND 17 AND edge='south' AND grid_y=3))").run(id);
    db.prepare("UPDATE floor_cells SET room_tag='kitchen',surface_id='rubber-kitchen',walkable=1 WHERE restaurant_id=? AND room_tag IN ('restroom','janitor')").run(id);
    db.prepare("DELETE FROM wall_edges WHERE restaurant_id=? AND grid_x=13 AND edge='east'").run(id);
    db.prepare("DELETE FROM object_instances WHERE restaurant_id=?").run(id);
    const insert=db.prepare("INSERT INTO object_instances(id,restaurant_id,definition_id,grid_x,grid_y,rotation,wear,placed_at,updated_at) VALUES(?,?,?,?,?,?,20,?,?)");
    for(const [n,entry] of legacy.entries())insert.run(id+n,id,...entry,stamp,stamp+1);
    if(i===1)db.prepare("UPDATE object_instances SET grid_x=3 WHERE id=?").run(id+"0");
    const layout=getLayout(db,registry,id);
    assert.equal(diningTables(layout,fixtures).length,i===0?8:3);
    assert.equal(!!layout.restroom,i===0);
    assert.ok(layout.janitorDock);
    assert.equal(layout.objects.find(o=>o.id===id+"0").x,i===0?0:3);
    assert.equal(layout.objects.find(o=>o.id===id+"5").wear,20);
    assert.equal(getLayout(db,registry,id).objects.length,layout.objects.length);
  }
});
