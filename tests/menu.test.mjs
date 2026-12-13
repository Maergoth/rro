import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { once } from "node:events";
import test from "node:test";
import { signup } from "../dist/server/auth.js";
import { loadContent } from "../dist/server/content.js";
import { createDatabase } from "../dist/server/database.js";
import { createHttpServer } from "../dist/server/http-server.js";
import { foundRestaurant } from "../dist/server/layout-service.js";
import { LiveService } from "../dist/server/live-service.js";
import { drawOrder, restaurantMenu, setMenu } from "../dist/server/menu.js";
import { visualChallenge, judgeStep } from "../dist/server/visual-tasks.js";
import { practice } from "../dist/server/practice.js";

const registry = loadContent();
function fixture(t) {
  const db = createDatabase(":memory:", registry);
  t.after(() => db.close());
  const player = username => signup(db, registry, {
    username, displayName: username, email: username + "@example.invalid", password: "Meals4All!",
  }).account.characterId;
  const owner = player("Owner");
  const [id, other] = db.prepare("SELECT id FROM restaurants WHERE status = 'active' LIMIT 2").all().map(row => row.id);
  db.prepare("UPDATE restaurants SET owner_character_id = ?, is_npc = 0 WHERE id = ?").run(owner, id);
  return { db, id, other, owner, player };
}

test("owners choose a nonempty menu, and malformed edits cannot overwrite a saved selection", t => {
  const { db, id, other, owner } = fixture(t);
  const initial = restaurantMenu(db, id);
  assert.deepEqual(initial.mains, ["house", "special", "tasting"]);
  assert.equal(initial.bulk, false);
  assert.deepEqual(initial.choices.map(dish => [dish.id, dish.cents, dish.kind]), [
    ["house", 0, "main"], ["special", 800, "main"], ["tasting", 2500, "main"],
  ]);
  const valid = { mains: ["tasting", "special"], bulk: true };
  const saved = setMenu(db, id, owner, valid);
  assert.deepEqual(saved.mains, ["special", "tasting"]);
  assert.equal(saved.bulk, true);
  for (const mains of [undefined, "house", [], ["special", "special"], ["house", "soup"], [1], [{ id: "special" }]]) {
    assert.throws(() => setMenu(db, id, owner, { mains, bulk: false }), { status: 400 });
  }
  for (const bulk of [undefined, 1, "false", null]) {
    assert.throws(() => setMenu(db, id, owner, { mains: ["house"], bulk }), { status: 400 });
  }
  assert.throws(() => setMenu(db, other, owner, valid), { status: 403 });
  assert.throws(() => setMenu(db, "missing", owner, valid), { status: 404 });
  assert.deepEqual(restaurantMenu(db, id), saved);
  assert.deepEqual(restaurantMenu(db, other), initial);
});

test("drinks must be available, unique and nonempty, and old clients preserve the bar menu",t=>{
  const {db,id,owner}=fixture(t);
  assert.deepEqual(restaurantMenu(db,id).drinks,["orange","berry","lime"]);
  const body={mains:["tasting"],bulk:false};
  setMenu(db,id,owner,{...body,drinks:["lime"]});
  for(const drinks of [null,[],false,"lime",["water"],["lime","lime"],[1]]) {
    assert.throws(()=>setMenu(db,id,owner,{...body,drinks}),{status:400});
  }
  assert.deepEqual(setMenu(db,id,owner,body).drinks,["lime"]);
  assert.deepEqual(restaurantMenu(db,id).drinkChoices.map(d=>d.ml),[320,240,390]);
});

test("all six menu drills and live work share the same pictured recipe and judge",t=>{
  const {db,id,owner}=fixture(t);
  db.prepare("UPDATE characters SET xp=5 WHERE id=?").run(owner);
  const game={order:["server","seat-order"],prep:["cook","prep"],sear:["cook","heat-control"],
    inspect:["chef","plate-inspection"],pour:["server","pour-setup"],tray:["server","delivery-seat-match"]};
  const menu=restaurantMenu(db,id);
  for(const dish of menu.choices)for(const drink of menu.drinkChoices){
    const selection={restaurantId:id,menuId:dish.id,drinkId:drink.id};
    for(const [kind,[roleId,activity]] of Object.entries(game)){
      const input={roleId,kind,...selection};
      const {example,challenge,started}=practice(db,registry,owner,input);
      const recipe=challenge.recipe;
      assert.equal(recipe.name,dish.label);
      assert.equal(recipe.drink,drink.label);
      assert.deepEqual(recipe.garnish,dish.garnish);
      assert.equal(challenge.kind,kind);
      const answer=challenge.sequence.length?challenge.sequence:[challenge.target];
      assert.equal(practice(db,registry,owner,{...input,example,started:started-3000,inputs:answer}).success,true);
      for(let phase_index=0;phase_index<3;phase_index++){
        const step=visualChallenge({id:example,owner_role_id:roleId,activity_id:roleId+"-"+activity,phase_index},selection);
        assert.deepEqual(step.recipe,{...recipe,phase:phase_index});
        if(!phase_index)assert.equal(step.target,challenge.target);
        if(kind==="prep")assert.deepEqual(step.sequence,dish.garnish);
        if(kind==="order"){
          const missed=judgeStep(step,[(step.target+1)%3],3000,0);
          assert.equal(missed.outcome,"Guest wanted "+[dish.label,dish.side,drink.label][phase_index]);
        }
        if(kind==="tray")assert.deepEqual(step.sequence.map(i=>(i+1_000_005-step.seed-phase_index)%5),[recipe.mainIndex,3,4]);
        if(kind==="pour")assert.equal(step.target/5,drink.ml+[0,-30,30][phase_index]);
        if(kind==="sear")assert.equal(step.target<1300?"Light sear":step.target<1700?"Golden crust":"Deep sear",dish.crust);
        assert.equal(judgeStep(step,step.sequence.length?step.sequence:[step.target],3000,0).success,true);
      }
    }
  }
  setMenu(db,id,owner,{mains:["tasting"],drinks:["lime"],bulk:false});
  assert.throws(()=>practice(db,registry,owner,{restaurantId:id,menuId:"house",drinkId:"lime",roleId:"server",kind:"pour"}),{status:409});
  assert.equal(db.prepare("SELECT xp FROM characters WHERE id=?").get(owner).xp,5);
});

test("only an on-duty chef can change another player's menu", t => {
  const { db, id, other, player } = fixture(t);
  const chef = player("Mira");
  const change = (restaurant = id) => setMenu(db, restaurant, chef, { mains: ["tasting"], bulk: false });
  db.prepare(`INSERT INTO service_shifts (id, restaurant_id, state, opened_at, closes_at)
    VALUES ('lunch', ?, 'open', ?, ?)`).run(id, Date.now(), Date.now() + 3600000);
  db.prepare(`INSERT INTO shift_presences (service_shift_id, character_id, kind, role_id, joined_at, last_seen_at)
    VALUES ('lunch', ?, 'employee', 'cook', ?, ?)`).run(chef, Date.now(), Date.now());
  assert.throws(change, { status: 403 });
  db.exec("UPDATE shift_presences SET role_id = 'chef' WHERE service_shift_id = 'lunch'");
  assert.deepEqual(change().mains, ["tasting"]);
  assert.throws(() => change(other), { status: 403 });
  db.exec("UPDATE shift_presences SET left_at = 1 WHERE service_shift_id = 'lunch'");
  assert.throws(change, { status: 403 });
  db.exec("UPDATE shift_presences SET left_at = NULL, kind = 'guest' WHERE service_shift_id = 'lunch'");
  assert.throws(change, { status: 403 });
  db.exec("UPDATE shift_presences SET kind = 'employee' WHERE service_shift_id = 'lunch'");
  db.exec("UPDATE service_shifts SET state = 'closed' WHERE id = 'lunch'");
  assert.throws(change, { status: 403 });
});

test("draws rescale the enabled weights and 20% of bulk rolls double the count at the same unit price", t => {
  const { db, id, owner } = fixture(t);
  let roll = 0;
  t.mock.method(Math, "random", () => roll);
  function counts(total) {
    const result = {};
    for (let i = 0; i < total; ++i) {
      roll = (i + 0.5) / total;
      const order = drawOrder(db, id);
      assert.equal(order.quantity, 1);
      result[order.menuId] = (result[order.menuId] || 0) + 1;
    }
    return result;
  }
  assert.deepEqual(counts(100), { house: 70, special: 22, tasting: 8 });
  setMenu(db, id, owner, { mains: ["special", "tasting"], bulk: false });
  assert.deepEqual(counts(30), { special: 22, tasting: 8 });
  setMenu(db, id, owner, { mains: ["tasting"], bulk: true });
  for (let i = 0; i < 100; ++i) {
    roll = i / 100;
    assert.deepEqual(drawOrder(db, id), { menuId: "tasting", orderCents: 2500, quantity: i < 20 ? 2 : 1 });
  }
});

function kitchen(t) {
  const db = createDatabase(":memory:", registry);
  const live = new LiveService(db, registry, 10, 5, false, true);
  t.after(() => { live.stop(); db.close(); });
  const register = username => signup(db, registry, {
    username, displayName: username, email: username + "@example.invalid", password: "Meals4All!",
  });
  const { account: owner, sessionToken } = register("Owner");
  const second = register("River");
  const regionId = "us-mid-atlantic";
  const { id } = foundRestaurant(db, registry, owner, { name: "Twin Plates", regionId, site: 69, finance: true });
  return { db, live, id, owner, sessionToken, second, regionId };
}

test("the authenticated restaurant menu endpoint saves edits and rejects an unauthorised writer", async t => {
  const { db, live, id, sessionToken, second } = kitchen(t);
  const server = createHttpServer(db, registry, live);
  server.listen(0, "127.0.0.1");
  await once(server, "listening");
  try {
    const url = "http://127.0.0.1:" + server.address().port + "/v1/restaurants/" + id + "/menu";
    const request = (token, body) => fetch(url, {
      method: body ? "POST" : "GET",
      headers: { authorization: "Bearer " + token, "content-type": "application/json" },
      body: JSON.stringify(body),
    });
    const first = await request(sessionToken);
    assert.equal(first.status, 200);
    assert.deepEqual(await first.json(), restaurantMenu(db, id));
    const save = await request(sessionToken, { mains: ["special"], bulk: true });
    assert.equal(save.status, 200);
    const updated = await save.json();
    assert.deepEqual(updated.mains, ["special"]);
    assert.equal(updated.bulk, true);
    assert.equal((await request(second.sessionToken, { mains: ["tasting"], bulk: false })).status, 403);
    assert.equal((await request(sessionToken, { mains: [], bulk: true })).status, 400);
    assert.deepEqual(await (await request(sessionToken)).json(), updated);
  } finally {
    server.close();
  }
});

test("a seated party keeps its menu and two simultaneous cooks must both finish before one chef inspection", t => {
  t.mock.timers.enable({ apis: ["Date"], now: Date.UTC(2027, 3, 16, 16) });
  const { db, live, id, owner, second, regionId } = kitchen(t);
  setMenu(db, id, owner.characterId, { mains: ["tasting"],drinks:["berry"], bulk: true });
  const random = t.mock.method(Math, "random", () => 0.10);
  const shiftId = live.openShift(id, owner).id;
  random.mock.restore();
  const partyId = live.snapshot(shiftId).parties[0].id;
  const order = () => live.snapshot(shiftId).parties.find(party => party.id === partyId).order;
  const saved = () => db.prepare("SELECT * FROM party_orders WHERE party_id = ?").get(partyId);
  const atSeating = saved();
  assert.equal(atSeating.order_cents, 2500);
  assert.equal(atSeating.drink_id,"berry");
  assert.deepEqual(order(), { canReorder:false, reorder:null, mains: ["tasting"], main: "tasting", quantity: 2, bulk: true });
  setMenu(db, id, owner.characterId, { mains: ["house"],drinks:["lime"], bulk: false });
  assert.deepEqual(saved(), atSeating);
  assert.deepEqual(order(), { canReorder:false, reorder:null, mains: ["tasting"], main: "tasting", quantity: 2, bulk: true });

  db.prepare(`INSERT INTO employments (id, character_id, restaurant_id, region_id, role_id, hired_at)
    VALUES (?, ?, ?, ?, 'cook', ?)`).run(randomUUID(), second.account.characterId, id, regionId, Date.now());
  const cooks = [owner, second.account];
  for (const cook of cooks) live.join(cook, shiftId, { kind: "employee", roleId: "cook" });
  const tasks = () => live.snapshot(shiftId).tasks.filter(task => task.partyId === partyId);
  const send = (who, type, payload) => live.handleCommand(who, { id: randomUUID(), type, shiftId, payload });
  const start = (who, taskId) => send(who, "task.claim", { taskId, visual: true });
  const play = (who, task) => {
    const { sequence, target } = task.challenge;
    const result = send(who, "task.action", {
      taskId: task.id, phase: task.phaseIndex, inputs: sequence.length ? sequence : [target],
    });
    assert.equal(result.success, true);
    return result;
  };
  for (const activity of ["host-busser-arrival-dialogue", "server-contextual-greeting",
    "server-beverage-discovery", "server-menu-interview", "server-seat-order"]) {
    const [next] = tasks();
    assert.equal(next.activityId, activity);
    start(owner, next.id);
    for (let step = 0; step < 3; ++step) {
      const [current] = tasks();
      if(activity.startsWith("server-")) {
        assert.equal(current.challenge.recipe.id,"tasting");
        assert.equal(current.challenge.recipe.drink,"Berry cooler");
      }
      t.mock.timers.tick(current.challenge.target);
      play(owner, current);
    }
  }
  const plates = () => tasks().sort((a, b) => a.context.plate - b.context.plate);
  assert.deepEqual(plates().map(p => [p.activityId, p.context.menuId, p.context.orderCents, p.context.plate]), [
    ["cook-heat-control", "tasting", 2500, 1], ["cook-heat-control", "tasting", 2500, 2],
  ]);
  plates().forEach((plate, i) => start(cooks[i], plate.id));
  const inspections = () => db.prepare(`SELECT id FROM service_tasks WHERE party_id = ?
    AND activity_id = 'chef-plate-inspection'`).all(partyId);
  for (let step = 0; step < 3; ++step) {
    const [first, secondPlate] = plates();
    assert.equal(first.claimedByCharacterId, owner.characterId);
    assert.equal(secondPlate.claimedByCharacterId, second.account.characterId);
    // Independent normal-heat pans. The order that finishes first varies
    // with the two recipes. Neither can push out inspection on its own.
    const cooking = [first,secondPlate].map((plate,i)=>{
      const payload={taskId:plate.id,phase:step};
      const { panScale }=send(cooks[i],"kitchen.start",payload);
      return {payload,cook:cooks[i],readyAt:Date.now()+Math.ceil(panScale*plate.challenge.target)};
    }).sort((a,b)=>a.readyAt-b.readyAt);
    for (const [index,pan] of cooking.entries()) {
      t.mock.timers.tick(pan.readyAt-Date.now());
      const result=send(pan.cook,"kitchen.turn",pan.payload);
      assert.equal(result.success,true);
      assert.equal(result.completed,step===2);
      if (index===0) assert.equal(inspections().length,0);
    }
  }
  assert.equal(inspections().length, 1);
  assert.deepEqual(tasks().map(task => task.activityId), ["chef-plate-inspection"]);
  assert.deepEqual(saved(), atSeating);
});
