import assert from "node:assert/strict";
import test from "node:test";
import { signup } from "../dist/server/auth.js";
import { loadContent } from "../dist/server/content.js";
import { createDatabase } from "../dist/server/database.js";
import { editObjectFitting, expandRestaurant, foundRestaurant, getFurnitureEffects, getLayout, moveObject, paintFloor, placeObject, repairObject, sellObject, upsertWall } from "../dist/server/layout-service.js";

test("an owner can found, tile, wall, furnish, rotate, sell, and expand a modular restaurant", () => {
  const registry = loadContent();
  const db = createDatabase(":memory:", registry);
  const auth = signup(db, registry, { username: `owner_${Date.now()}`, email: `owner_${Date.now()}@test.invalid`, displayName: "Owner Tester", password: "Production!234" });
  try {
    const founded = foundRestaurant(db, registry, auth.account, { regionId: "us-mid-atlantic", name: "Test Service House", concept: registry.content.concepts[0], style: registry.content.styles[0], finance:true });
    let layout = getLayout(db, registry, founded.id);
    assert.equal(layout.width, 24);
    assert.equal(layout.height, 16);
    assert.equal(layout.cells.length, 384);
    assert.ok(layout.iceMachine);
    assert.deepEqual(getLayout(db,registry,founded.id,false).iceMachine,layout.iceMachine);
    assert.ok(layout.furnitureEffects.inventory.placedCount > 0);
    const paint = paintFloor(db, registry, auth.account, founded.id, { surfaceId: "quarry-tile", cells: [{ x: 0, y: 0 }, { x: 1, y: 0 }] });
    assert.equal(paint.changed, 2);
    const wall = upsertWall(db, registry, auth.account, founded.id, { x: 5, y: 5, edge: "north", wallStyleId: "subway-tile", openingType: "door", rotation: 0 });
    assert.ok(wall.costCents > 0);
    const placed = placeObject(db, registry, auth.account, founded.id, { definitionId: "table-two", x: 12, y: 3, rotation: 0 });
    assert.ok(placed.id.startsWith("object_"));
    assert.equal(placed.layout.furnitureEffects.inventory.placedCount, layout.furnitureEffects.inventory.placedCount + 1);
    assert.throws(()=>moveObject(db, registry, auth.account, founded.id, placed.id, { x: 13, y: 10, rotation: 90 }),/cross a wall/);
    assert.throws(()=>moveObject(db,registry,auth.account,founded.id,placed.id,{x:16,y:1}),/restroom/);
    assert.throws(()=>upsertWall(db,registry,auth.account,founded.id,{x:13,y:2,edge:"east",wallStyleId:"subway-tile",openingType:"solid"}),/restroom/);
    for(const x of [12,14])assert.throws(()=>moveObject(db,registry,auth.account,founded.id,placed.id,{x,y:7}),/door clear/);
    const moved = moveObject(db, registry, auth.account, founded.id, placed.id, { x: 11, y: 3, rotation: 90 });
    assert.equal(moved.id, placed.id);
    const sold = sellObject(db, registry, auth.account, founded.id, placed.id);
    assert.ok(sold.refundCents > 0);
    assert.equal(sold.layout.furnitureEffects.inventory.placedCount, layout.furnitureEffects.inventory.placedCount);
    const expanded = expandRestaurant(db, registry, auth.account, founded.id, { addWidth: 1, addHeight: 0 });
    assert.equal(expanded.width, 25);
    assert.equal(expanded.height, 16);
    layout = getLayout(db, registry, founded.id);
    assert.equal(layout.cells.length, 400);
  } finally {
    db.close();
  }
});

test("varied furniture placement and sale immediately change restaurant effects", () => {
  const registry = loadContent();
  const db = createDatabase(":memory:", registry);
  const stamp = Date.now().toString(36).slice(-8);
  const auth = signup(db, registry, { username: `effects_${stamp}`, email: `effects_${stamp}@test.invalid`, displayName: "Effects Owner", password: "Production!234" });
  try {
    const founded = foundRestaurant(db, registry, auth.account, { regionId: "us-mid-atlantic", name: "Effects Test House", concept: registry.content.concepts[0], style: registry.content.styles[0], finance:true });
    db.prepare("DELETE FROM object_instances WHERE restaurant_id = ?").run(founded.id);
    const empty = getFurnitureEffects(db, registry, founded.id);
    assert.equal(empty.inventory.placedCount, 0);
    assert.equal(empty.customerHappiness, 50);
    assert.equal(empty.cleaningWorkload, 0);

    const booth = placeObject(db, registry, auth.account, founded.id, { definitionId: "hospitality-dining-booth", x: 1, y: 1, rotation: 0 });
    const furnished = booth.layout.furnitureEffects;
    assert.equal(furnished.inventory.placedCount, 1);
    assert.ok(furnished.customerHappiness > empty.customerHappiness);
    assert.ok(furnished.restaurantRating > empty.restaurantRating);
    assert.ok(furnished.cleaningWorkload > empty.cleaningWorkload);
    assert.ok(furnished.serviceModifiers.seats > 0);

    const basin = placeObject(db, registry, auth.account, founded.id, { definitionId: "essential-mop-basin", x: 8, y: 1, rotation: 0 });
    const varied = basin.layout.furnitureEffects;
    assert.equal(varied.inventory.placedCount, 2);
    assert.ok(varied.serviceModifiers.sanitation > furnished.serviceModifiers.sanitation);
    assert.notEqual(varied.cleaningWorkload, furnished.cleaningWorkload);

    const sold = sellObject(db, registry, auth.account, founded.id, booth.id);
    assert.equal(sold.layout.furnitureEffects.inventory.placedCount, 1);
    assert.ok(sold.layout.furnitureEffects.customerHappiness < varied.customerHappiness);
  } finally {
    db.close();
  }
});

test("only an owner can repair worn and broken furniture with audited treasury spending", () => {
  const registry = loadContent();
  const db = createDatabase(":memory:", registry);
  const stamp = Date.now().toString(36).slice(-8);
  const owner = signup(db, registry, { username: `repair_${stamp}`, email: `repair_${stamp}@test.invalid`, displayName: "Repair Owner", password: "Production!234" });
  const outsider = signup(db, registry, { username: `guest_${stamp}`, email: `guest_${stamp}@test.invalid`, displayName: "Other Owner", password: "Production!234" });
  try {
    const founded = foundRestaurant(db, registry, owner.account, { regionId: "us-mid-atlantic", name: "Repair Test House", concept: registry.content.concepts[0], style: registry.content.styles[0], finance:true });
    db.prepare("DELETE FROM object_instances WHERE restaurant_id = ?").run(founded.id);
    const brokenPlacement = placeObject(db, registry, owner.account, founded.id, { definitionId: "essential-dining-chair", x: 1, y: 1, rotation: 0 });
    const wornPlacement = placeObject(db, registry, owner.account, founded.id, { definitionId: "craftsman-cafe-two-top", x: 4, y: 1, rotation: 0 });
    db.prepare("UPDATE object_instances SET state = 'broken', wear = 100 WHERE id = ?").run(brokenPlacement.id);
    db.prepare("UPDATE object_instances SET state = 'worn', wear = 55 WHERE id = ?").run(wornPlacement.id);

    const damaged = getFurnitureEffects(db, registry, founded.id);
    assert.deepEqual(getLayout(db,registry,founded.id,false).furnitureEffects,damaged);
    assert.equal(damaged.inventory.brokenCount, 1);
    assert.equal(damaged.inventory.wornCount, 2);
    assert.throws(() => repairObject(db, registry, outsider.account, founded.id, brokenPlacement.id), (error) => error.status === 403);

    const brokenDefinition = registry.furnitureById.get("essential-dining-chair");
    const wornDefinition = registry.furnitureById.get("craftsman-cafe-two-top");
    assert.ok(brokenDefinition?.repairCostCents && wornDefinition?.repairCostCents);
    const expectedBrokenCost = brokenDefinition.repairCostCents;
    const expectedWornCost = Math.round(wornDefinition.repairCostCents * 0.55);
    const treasuryBefore = db.prepare("SELECT treasury_cents AS treasuryCents FROM restaurants WHERE id = ?").get(founded.id).treasuryCents;

    const wornRepair = repairObject(db, registry, owner.account, founded.id, wornPlacement.id);
    assert.equal(wornRepair.costCents, expectedWornCost);
    const brokenRepair = repairObject(db, registry, owner.account, founded.id, brokenPlacement.id);
    assert.equal(brokenRepair.costCents, expectedBrokenCost);
    const treasuryAfter = db.prepare("SELECT treasury_cents AS treasuryCents FROM restaurants WHERE id = ?").get(founded.id).treasuryCents;
    assert.equal(treasuryAfter, treasuryBefore - expectedWornCost - expectedBrokenCost);

    const repairedObjects = db.prepare("SELECT id, state, wear FROM object_instances WHERE id IN (?, ?) ORDER BY id").all(brokenPlacement.id, wornPlacement.id);
    assert.ok(repairedObjects.every((object) => object.state === "operational" && object.wear === 0));
    const ledgers = db.prepare("SELECT amount_cents AS amountCents, character_id AS characterId, reference_id AS referenceId FROM ledger_entries WHERE category = 'furniture-repair' ORDER BY created_at").all();
    assert.equal(ledgers.length, 2);
    assert.equal(ledgers.reduce((sum, entry) => sum + entry.amountCents, 0), -expectedWornCost - expectedBrokenCost);
    assert.ok(ledgers.every((entry) => entry.characterId === owner.account.characterId));

    const healthy = brokenRepair.layout.furnitureEffects;
    assert.equal(healthy.inventory.brokenCount, 0);
    assert.equal(healthy.inventory.wornCount, 0);
    assert.ok(healthy.reliabilityRisk < damaged.reliabilityRisk);
    assert.ok(healthy.customerHappiness > damaged.customerHappiness);
    assert.throws(() => repairObject(db, registry, owner.account, founded.id, brokenPlacement.id), (error) => error.status === 409);
  } finally {
    db.close();
  }
});


test("section seams preserve an open passage, reserve both approaches and roll back blocked extensions",t=>{
  const registry=loadContent(), db=createDatabase(":memory:",registry);
  t.after(()=>db.close());
  const {account}=signup(db,registry,{username:"expert_builder",displayName:"Builder",password:"Production!234",email:"builder@example.invalid"});
  const {id}=foundRestaurant(db,registry,account,{name:"The Annex",regionId:"us-mid-atlantic",finance:true});
  const view=()=>getLayout(db,registry,id);
  db.prepare("UPDATE restaurants SET treasury_cents=50000000 WHERE id=?").run(id);
  const extend=body=>expandRestaurant(db,registry,account,id,body).layout;
  db.prepare("UPDATE floor_cells SET walkable=0 WHERE restaurant_id=? AND grid_y=15").run(id);
  const before=view();
  assert.throws(()=>extend({addHeight:2}),/Clear one cell/);
  assert.deepEqual(view(),before);
  db.prepare("UPDATE floor_cells SET walkable=1 WHERE restaurant_id=?").run(id);
  const layout=extend({addWidth:2,addHeight:3});
  assert.equal(layout.connections.length,2);
  assert.equal(layout.connections.find(c=>c.edge==="east").y,2);
  for(const c of layout.connections){
    const seam=layout.walls.find(w=>w.x===c.x&&w.y===c.y&&w.edge===c.edge);
    assert.ok(["door","service-door"].includes(seam.openingType));
    const block=(x,y,edge)=>upsertWall(db,registry,account,id,{x,y,edge,openingType:"window",wallStyleId:"painted-plaster"});
    assert.throws(()=>block(c.x,c.y,c.edge),/open/);
    assert.throws(()=>block(c.nx,c.ny,c.edge==="east"?"west":"north"),/original side/);
    for(const [x,y] of [[c.x,c.y],[c.nx,c.ny]]) {
      assert.throws(()=>placeObject(db,registry,account,id,{definitionId:"essential-dining-chair",x,y,rotation:90}),/door clear/);
      assert.throws(()=>moveObject(db,registry,account,id,layout.objects[0].id,{x,y,rotation:0}),/door clear/);
    }
  }
  for(const [edge,length] of [["south",26],["east",19],["north",26],["west",19]]) {
    const outside=layout.walls.filter(w=>w.edge===edge && (edge==="south"?w.y===18:edge==="east"?w.x===25:true));
    assert.equal(outside.length,length);
  }
  assert.equal(extend({addWidth:6}).parking.length,4);
});


test("a tabletop fitting follows its parent and applies its ratings and upkeep only while mounted",t=>{
  const reg=loadContent(),db=createDatabase(":memory:",reg);
  t.after(()=>db.close());
  const {account}=signup(db,reg,{username:"place_setting",displayName:"Setting",password:"Production!234",email:"setting@example.invalid"});
  const {id}=foundRestaurant(db,reg,account,{name:"Place Setting",regionId:"us-mid-atlantic",finance:true});
  const view=()=>getLayout(db,reg,id);
  const original=view();
  assert.equal(original.tableOptions.length,24);
  const table=original.objects.find(o=>o.definitionId==="table-four");
  const fit=(sku,remove=false,host=table.id)=>editObjectFitting(db,reg,account,id,host,{slot:"tabletop",sku,remove}).layout;
  const sku="bud-vase-10";
  assert.throws(()=>fit("wheel-stop-00"),/compatible/);
  assert.throws(()=>fit(sku,false,original.objects.find(o=>o.definitionId==="range").id),/clear tabletop/);
  const next=fit(sku);
  const effect=next.furnitureEffects,base=original.furnitureEffects;
  assert.deepEqual(effect,getFurnitureEffects(db,reg,id));
  assert.deepEqual(getLayout(db,reg,id,false).furnitureEffects,effect);
  const v=next.tableOptions.find(opt=>opt.sku===sku);
  assert.equal(next.treasuryCents,original.treasuryCents-v.priceCents);
  assert.equal(effect.inventory.upkeepCentsPerShift,base.inventory.upkeepCentsPerShift+v.upkeepCents);
  assert(effect.dimensions.appearance>base.dimensions.appearance);
  assert(effect.serviceModifiers.frontOfHouse>base.serviceModifiers.frontOfHouse);
  assert.throws(()=>fit("table-candle-00"),/existing centerpiece/);
  for(const rotation of [90,180,270,0]){
    const result=moveObject(db,reg,account,id,table.id,{x:6,y:4,rotation});
    const obj=result.layout.objects.find(o=>o.id===table.id);
    assert.equal(obj.rotation,rotation);
    assert.deepEqual(obj.tabletop,{height:.749,sku});
  }
  assert.deepEqual(fit("",true).furnitureEffects,base);
  fit("salt-and-pepper-set-00");
  sellObject(db,reg,account,id,table.id);
  assert.equal(db.prepare("SELECT COUNT(*) AS n FROM object_fittings").get().n,0);
});
