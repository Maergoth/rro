import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import test from "node:test";
import { signup } from "../dist/server/auth.js";
import { loadContent } from "../dist/server/content.js";
import { createDatabase } from "../dist/server/database.js";
import { orderTotals } from "../dist/server/guest-experience.js";
import { foundRestaurant } from "../dist/server/layout-service.js";
import { LiveService } from "../dist/server/live-service.js";
import { setMenu } from "../dist/server/menu.js";

const registry = loadContent();
const fullMenu = { mains: ["house", "special", "tasting"], bulk: true };

function table(t, menu = fullMenu) {
  t.mock.timers.enable({ apis: ["Date"], now: Date.UTC(2027, 3, 16, 16) });
  const db = createDatabase(":memory:", registry);
  const live = new LiveService(db, registry, 10, 5);
  t.after(() => { live.stop(); db.close(); });
  const player = username => signup(db, registry, {
    username, displayName: username, email: username + "@example.invalid", password: "Meals4All!",
  }).account;
  const server = player("Owner");
  const cook = player("LineCook");
  const guest = player("Diner");
  const regionId = "us-mid-atlantic";
  const { id } = foundRestaurant(db, registry, server, { name: "Second Helping", regionId, site: 69, finance: true });
  const other = db.prepare("SELECT id FROM restaurants WHERE region_id = ? AND is_npc = 1 LIMIT 1").get(regionId);
  for (const [actor, house, duty] of [[cook, id, "cook"], [guest, other.id, "server"]]) {
    db.prepare(`INSERT INTO employments (id, character_id, restaurant_id, region_id, role_id, hired_at)
      VALUES (?, ?, ?, ?, ?, ?)`).run(randomUUID(), actor.characterId, house, regionId, duty, Date.now());
  }
  const edit = draft => setMenu(db, id, server.characterId, draft);
  edit(menu);
  const shiftId = live.openShift(id, server).id;
  live.join(server, shiftId, { kind: "employee", roleId: "server" });
  live.join(cook, shiftId, { kind: "employee", roleId: "cook" });
  const { partyId } = live.join(guest, shiftId, { kind: "guest", partySize: 2 });
  const order = () => live.snapshot(shiftId).parties.find(p => p.id === partyId).order;
  const senseRoll = (taskId, roll) => db.prepare(`UPDATE service_tasks
    SET context_json = json_set(json_remove(context_json, '$.senseSalt'), '$.senseRoll', ?) WHERE id = ?`).run(roll, taskId);
  const tasks = stage => live.snapshot(shiftId).tasks.filter(task =>
    task.partyId === partyId && task.context.reorderStage === stage);
  const cash = () => db.prepare("SELECT cash_cents FROM characters WHERE id = ?").get(guest.characterId).cash_cents;
  const debits = () => db.prepare(`SELECT amount_cents FROM ledger_entries
    WHERE category = 'guest-reorder' AND character_id = ? ORDER BY rowid`).all(guest.characterId).map(row => row.amount_cents);
  const send = (who, type, payload, id = randomUUID()) => live.handleCommand(who, { id, type, shiftId, payload });
  const call = (main, quantity = 1, id) => send(guest, "guest.reorder", { main, quantity }, id);
  const claim = (who, taskId) => send(who, "task.claim", { taskId, visual: true });
  function finish(task, who = server) {
    if (task.state === "open") claim(who, task.id);
    for (let phase = task.phaseIndex; phase < task.phaseCount; phase++) {
      const { challenge } = live.snapshot(shiftId).tasks.find(row => row.id === task.id);
      const { target, sequence } = challenge;
      if (["sear", "pour"].includes(challenge.kind)) t.mock.timers.tick(target);
      const step = send(who, "task.action", { taskId: task.id, phase, inputs: sequence.length ? sequence : [target] });
      assert.equal(step.success, true);
      assert.equal(step.completed, phase === task.phaseCount - 1);
    }
  }
  function mainStep(activity) {
    const regular = tasks();
    assert.deepEqual(regular.map(task => task.activityId), [activity]);
    finish(regular[0], regular[0].ownerRoleId === "cook" ? cook : server);
  }
  function greet() {
    mainStep("host-busser-arrival-dialogue");
    mainStep("server-contextual-greeting");
    assert.equal(order().canReorder, true);
  }
  function serve(quantity) {
    const regular = tasks().map(task => task.id);
    assert.equal(order().reorder.stage, "cook");
    const plates = tasks("cook");
    assert.deepEqual(plates.map(task => task.activityId), Array(quantity).fill("cook-heat-control"));
    for (const plate of plates.reverse()) {
      assert.equal(tasks("inspect").length, 0);
      finish(plate, cook);
    }
    for (const [stage, activity] of [["inspect", "chef-plate-inspection"], ["deliver", "server-delivery-seat-match"]]) {
      assert.deepEqual(tasks().map(task => task.id), regular);
      assert.equal(order().reorder.stage, stage);
      const pending = tasks(stage);
      assert.deepEqual(pending.map(task => task.activityId), [activity]);
      finish(pending[0]);
    }
    assert.equal(order().reorder, null);
  }
  return { db, live, shiftId, partyId, server, cook, guest, edit, order, senseRoll, tasks, cash, debits, send, call, claim, finish, mainStep, greet, serve };
}

test("only a greeted diner may reorder from the menu offered on arrival and must afford the full order", t => {
  const { db, guest, server, edit, order, tasks, cash, debits, send, call, mainStep } =
    table(t, { mains: ["house", "special"], bulk: false });
  const before = cash();
  assert.equal(order().canReorder, false);
  assert.throws(() => call("house"), { status: 409 });
  mainStep("host-busser-arrival-dialogue");
  assert.equal(order().canReorder, false);
  assert.throws(() => call("special"), { status: 409 });
  mainStep("server-contextual-greeting");
  edit(fullMenu);
  assert.equal(order().canReorder, true);
  assert.throws(() => send(server, "guest.reorder", { main: "house", quantity: 1 }), { status: 403 });
  assert.throws(() => call("tasting"), { status: 409 });
  assert.throws(() => call("special", 2), { status: 409 });
  assert.throws(() => call("soup"), { status: 400 });
  for (const count of [0, 1.5, 3, "2"]) assert.throws(() => call("house", count), { status: 400 });
  assert.equal(cash(), before);
  db.prepare("UPDATE characters SET cash_cents = 799 WHERE id = ?").run(guest.characterId);
  assert.throws(() => call("house"), { status: 409 });
  assert.equal(cash(), 799);
  assert.equal(order().reorder, null);
  assert.deepEqual(tasks("call"), []);
  assert.deepEqual(debits(), []);
});

test("repeat orders use one call at a time, original prices and no rivalry caps or cooldown", t => {
  const { db, shiftId, edit, order, senseRoll, tasks, cash, debits, call, finish, greet, serve } = table(t);
  greet();
  const original = tasks()[0].id;
  const start = Date.now();
  const before = cash();
  edit({ mains: ["house"], bulk: false });
  for (const [main, quantity, price] of [["tasting", 2, 5000], ["special", 1, 800], ["house", 1, 800]]) {
    const balance = cash();
    const receipt = call(main, quantity, main);
    assert.deepEqual(call(main, quantity, main), receipt);
    assert.equal(receipt.main, main);
    assert.equal(receipt.quantity, quantity);
    assert.equal(receipt.costCents, price);
    assert.equal(order().canReorder, false);
    assert.throws(() => call("house"), { status: 409 });
    assert.equal(cash(), balance - price);
    const calls = tasks("call");
    assert.deepEqual(calls.map(row => row.id), [receipt.taskId]);
    assert.equal(calls[0].activityId, "server-seat-order");
    assert.equal(calls[0].rivalry, null);
    assert.equal(calls[0].dueAt, Date.now() + 120_000);
    assert.deepEqual(order().reorder, {
      main, quantity, calledAt: Date.now(), respondBy: Date.now() + 120_000, answeredAt: 0, stage: "call",
    });
    senseRoll(receipt.taskId, 0);
    finish(calls[0]);
    assert.throws(() => call("special"), { status: 409 });
    serve(quantity);
    assert.deepEqual(tasks().map(row => row.id), [original]);
    assert.equal(order().canReorder, true);
  }
  assert.ok(Date.now() - start < 45_000);
  assert.equal(cash(), before - 6600);
  assert.deepEqual(debits(), [-5000, -800, -800]);
  assert.deepEqual(orderTotals(db, shiftId), { sales: 0, supplies: 5280 });
});

test("Listen First reveals a call earlier without leaking it to another employee or bypassing claim checks", t => {
  const { db, live, shiftId, partyId, server, cook, guest, order, greet, call, claim, senseRoll } = table(t);
  db.prepare("INSERT INTO skill_unlocks VALUES (?, 'server', 'server-recovery-1', ?)").run(server.characterId, Date.now());
  greet();
  const { taskId } = call("house");
  senseRoll(taskId, 10);
  const visible = (snapshot, employee, expected) => {
    const view = live.view(snapshot, employee.characterId);
    const party = view.parties.find(p => p.id === partyId);
    const task = view.tasks.find(task => task.id === taskId);
    assert.equal(Boolean(task), expected);
    if (task) {
      assert.equal(task.context.sense, "Glancing around");
      assert.equal(task.context.senseRoll, undefined);
      assert.equal(task.context.senseSalt, undefined);
      assert.equal(task.context.calledAt, undefined);
      assert.equal(task.context.respondBy, undefined);
      assert.equal(task.dueAt, undefined);
      assert.equal(task.createdAt, undefined);
    }
    assert.equal(party.order.reorder, undefined);
    assert.equal(party.order.canReorder, undefined);
  };
  const snapshot = live.snapshot(shiftId);
  visible(snapshot, cook, false);
  visible(snapshot, server, true);
  const diner = live.view(snapshot, guest.characterId).parties.find(p => p.id === partyId);
  assert.equal(diner.order.reorder.stage, "call");
  assert.equal(diner.order.canReorder, false);
  t.mock.timers.tick(9999);
  visible(live.snapshot(shiftId), cook, false);
  assert.throws(() => claim(cook, taskId), { status: 404 });
  assert.equal(order().reorder.answeredAt, 0);
  t.mock.timers.tick(1);
  visible(live.snapshot(shiftId), cook, true);
  claim(cook, taskId);
  assert.equal(order().reorder.answeredAt, Date.now());
});

test("a high-touch NPC calls after delivery and an NPC partner leaves time to notice", t => {
  const { db, live, shiftId, partyId, greet, mainStep, tasks, cash, senseRoll } = table(t);
  const before = cash();
  db.prepare(`UPDATE parties SET party_kind='npc',guest_character_id=NULL,traits_json='["high-touch"]' WHERE id=?`).run(partyId);
  greet();
  for (const activity of ["server-beverage-discovery","server-menu-interview","server-seat-order",
    "cook-heat-control","chef-plate-inspection","server-delivery-seat-match"]) mainStep(activity);
  const [call] = tasks("call");
  assert.equal(call.context.menuId, "house");
  senseRoll(call.id,100);
  const cue = () => live.view(live.snapshot(shiftId),"untrained").tasks.find(t => t.id===call.id)?.context.sense;
  assert.equal(cue(),undefined);
  t.mock.timers.tick(100000);
  live.simulateNpc(shiftId);
  assert.equal(cue(),"Waving");
  t.mock.timers.tick(5000);
  live.simulateNpc(shiftId);
  assert.equal(tasks("call").length,0);
  assert.equal(cash(),before);
});

test("a main and a reorder sharing a Cook station advance independently", t => {
  const { greet, mainStep, call, tasks, senseRoll, finish, serve } = table(t);
  greet();
  for (const activity of ["server-beverage-discovery", "server-menu-interview", "server-seat-order"]) mainStep(activity);
  const { taskId } = call("special");
  senseRoll(taskId, 0);
  finish(tasks("call")[0]);
  assert.equal(tasks("cook").length, 1);
  mainStep("cook-heat-control");
  const [inspection] = tasks();
  assert.equal(inspection.activityId, "chef-plate-inspection");
  serve(1);
  assert.deepEqual(tasks().map(task => task.id), [inspection.id]);
});

test("kitchen cues follow each observer's training and a sear uses its current worker's rank", t => {
  const { db, live, shiftId, server, cook, tasks, greet, call, senseRoll, claim, send, finish } = table(t);
  const train = db.prepare("INSERT INTO action_perks (character_id, perk, ranks) VALUES (?, ?, 3)");
  train.run(cook.characterId, "cook-stations-1");
  train.run(server.characterId, "chef-expo-1");
  greet();
  const { taskId } = call("special");
  senseRoll(taskId, 0);
  finish(tasks("call")[0]);
  function compareCues(task, skilled, novice) {
    t.mock.timers.tick(task.dueAt - Date.now() - 3000);
    const snapshot = live.snapshot(shiftId);
    const seen = worker => live.view(snapshot, worker.characterId).tasks.find(row => row.id === task.id);
    const trained = seen(skilled);
    const untrained = seen(novice);
    assert.equal(trained.context.kitchenSense, "Due now");
    assert.equal(untrained.context.kitchenSense, "");
    for (const projected of [trained, untrained]) {
      assert.equal(projected.dueAt, undefined);
      assert.equal(projected.createdAt, undefined);
      assert.equal(projected.context.calledAt, undefined);
      assert.equal(projected.context.respondBy, undefined);
    }
    assert.equal(snapshot.tasks.find(row => row.id === task.id).dueAt, Date.now() + 3000);
  }
  const [plate] = tasks("cook");
  compareCues(plate, cook, server);
  const first = claim(server, plate.id);
  assert.equal(first.challenge.kind, "sear");
  assert.equal(first.challenge.senseRank, 0);
  send(server, "task.release", { taskId: plate.id });
  const second = claim(cook, plate.id);
  assert.equal(second.challenge.senseRank, 3);
  assert.equal(tasks("cook")[0].challenge.senseRank, 3);
  finish(tasks("cook")[0], cook);
  compareCues(tasks("inspect")[0], server, cook);
});

test("a visual cover claim stops the wait clock exactly once, even across handoffs and long preparation", t => {
  const { db, cook, server, order, tasks, send, call, claim, finish, greet, serve } = table(t);
  greet();
  const evidence = db.prepare("SELECT delta FROM review_evidence WHERE source_task_id = ?");
  for (const [wait, loss] of [[120_999, 0], [122_999, 4], [140_000, 18]]) {
    const { taskId } = call("tasting");
    t.mock.timers.tick(wait);
    assert.equal(order().reorder.answeredAt, 0);
    claim(cook, taskId);
    const firstAnswer = Date.now();
    assert.equal(order().reorder.answeredAt, firstAnswer);
    send(cook, "task.release", { taskId });
    t.mock.timers.tick(15_000);
    claim(server, taskId);
    assert.equal(order().reorder.answeredAt, firstAnswer);
    assert.equal(evidence.get(taskId), undefined);
    finish(tasks("call")[0]);
    const [result] = evidence.all(taskId);
    if (loss) assert.equal(result.delta, -loss);
    else assert.ok(result.delta >= 0);
    serve(1);
    assert.equal(evidence.all(taskId).length, 1);
  }
});

test("a dessert-time reorder blocks payment until the extra delivery and allows just one final review", t => {
  const { db, shiftId, partyId, tasks, order, cash, call, senseRoll, finish, mainStep, greet, serve } = table(t);
  greet();
  for (const activity of ["server-beverage-discovery", "server-menu-interview", "server-seat-order",
    "cook-heat-control", "chef-plate-inspection", "server-delivery-seat-match", "server-two-bite-check"]) mainStep(activity);
  assert.equal(order().canReorder, true);
  const { taskId } = call("special", 2);
  senseRoll(taskId, 0);
  mainStep("server-dessert-check-read");
  assert.equal(tasks().length, 0);
  finish(tasks("call")[0]);
  assert.equal(tasks().length, 0);
  serve(2);
  assert.equal(order().canReorder, false);
  const paid = cash();
  assert.throws(() => call("house"), { status: 409 });
  assert.equal(cash(), paid);
  mainStep("server-split-payment");
  mainStep("host-busser-reset-sequence");
  assert.equal(db.prepare("SELECT COUNT(*) AS n FROM restaurant_reviews WHERE party_id = ?").get(partyId).n, 1);
  assert.deepEqual(orderTotals(db, shiftId), { sales: 1600, supplies: 1280 });
});

function floorVisit(fixture,worker,spotId) {
  const {live,shiftId,send}=fixture;
  send(worker,"floor.check",{spotId});
  const view=()=>live.view(live.snapshot(shiftId),worker.characterId);
  for(let i=0;i<120 && view().walkingTo;i++)live.applyMovement(.25);
  const reading=view().checkResult;
  assert.equal(reading?.spotId,spotId);
  return reading;
}

test("a failed passive roll still permits a physical check, with no auto-claim or retroactive response",t=>{
  const f=table(t);
  const {server,cook,guest,partyId,live,shiftId,greet,call,senseRoll,send,tasks,order}=f;
  greet();
  const view=worker=>live.view(live.snapshot(shiftId),worker.characterId);
  assert.throws(()=>send(guest,"floor.check",{spotId:partyId}),{status:403});
  const points=view(cook).checkSpots;
  const empty=floorVisit(f,server,partyId);
  assert.match(empty.message,/All set/);
  const {taskId}=call("house");
  senseRoll(taskId,100);
  assert.deepEqual(view(cook).checkSpots,points);
  assert.ok(!view(cook).tasks.some(k=>k.id===taskId));
  assert.ok(!view(server).tasks.some(k=>k.id===taskId));
  t.mock.timers.tick(6000);
  const check=floorVisit(f,cook,partyId);
  assert.equal(check.taskId,taskId);
  assert.equal(order().reorder.answeredAt,Date.now());
  assert.equal(tasks("call")[0].state,"open");
  assert.equal(tasks("call")[0].claimedByCharacterId,null);
  assert.notEqual(view(server).checkResult?.id,check.id);
  const due=tasks("call")[0].dueAt;
  t.mock.timers.tick(1000);
  const second=floorVisit(f,server,partyId);
  assert.match(second.message,/Already answered/);
  assert.equal(tasks("call")[0].dueAt,due);
  f.claim(server,taskId);
  assert.equal(tasks("call")[0].dueAt,due);
});

test("movement can cancel a walk and departing parties cannot be checked by stale id",t=>{
  const f=table(t);
  const {db,cook,live,shiftId,send}=f;
  const view=()=>live.view(live.snapshot(shiftId),cook.characterId);
  const position=view().presences.find(p=>p.characterId===cook.characterId);
  const spot=view().checkSpots.find(p=>p.kind==="table"&&Math.hypot(position.x-p.x,position.y-p.y)>1.25);
  assert.ok(spot);
  send(cook,"floor.check",{spotId:spot.id});
  assert.equal(view().walkingTo,spot.id);
  send(cook,"move",{x:1,y:0});
  assert.equal(view().walkingTo,"");
  assert.equal(view().checkResult,null);
  send(cook,"floor.check",{spotId:spot.id});
  db.prepare("UPDATE parties SET departed_at=? WHERE id=?").run(Date.now(),spot.id);
  view();
  live.applyMovement(.1);
  assert.equal(view().walkingTo,"");
  assert.equal(view().checkResult.taskId,undefined);
  assert.throws(()=>send(cook,"floor.check",{spotId:spot.id}),{status:409});
});

test("an untrained Cook checks a pan on site while low heat continues through another activity",t=>{
  const f=table(t);
  const {live,shiftId,cook,server,claim,send,finish}=f;
  const taskId=live.createTask(shiftId,"cook-heat-control",null,null,{});
  const other=live.createTask(shiftId,"server-seat-order",null,null,{});
  const view=worker=>live.view(live.snapshot(shiftId),worker.characterId);
  const pan=()=>view(cook).tasks.find(k=>k.id===taskId);
  const {challenge}=claim(cook,taskId);
  const step={taskId,phase:0};
  const duration=challenge.target*16;
  assert.ok(send(cook,"kitchen.slow",step).panActive);
  assert.equal(pan().context.panCue,"");
  assert.equal(pan().context.panAt,undefined);
  assert.equal(pan().challenge,undefined);
  assert.equal(view(server).tasks.find(k=>k.id===taskId).context.panCue,undefined);
  assert.throws(()=>send(cook,"task.action",{...step,inputs:[challenge.target]}),{status:409});
  assert.throws(()=>send(cook,"task.release",{taskId}),{status:409});
  assert.throws(()=>send(cook,"kitchen.slow",step),{status:409});
  assert.throws(()=>send(cook,"kitchen.turn",step),{status:409});
  finish(view(cook).tasks.find(k=>k.id===other),cook);
  assert.equal(pan().state,"claimed");
  const early=floorVisit(f,cook,"kitchen");
  assert.match(early.message,/Still pale/);
  t.mock.timers.tick(duration);
  assert.equal(pan().context.panCue,"");
  assert.equal(view(cook).checkResult,null);
  const checked=floorVisit(f,cook,"kitchen");
  assert.match(checked.message,/Ready to turn/);
  assert.equal(checked.taskId,taskId);
  const turn=send(cook,"kitchen.turn",{...step,inputs:[0]},"turn");
  assert.ok(turn.success);
  assert.deepEqual(send(cook,"kitchen.turn",step,"turn"),turn);
  assert.equal(pan().phaseIndex,1);
  assert.equal(pan().context.panActive,undefined);
  assert.throws(()=>send(cook,"kitchen.turn",step),{status:409});
});

test("a kitchen check samples every ticket privately, then expires without becoming a live clock",t=>{
  const f=table(t);
  const {live,shiftId,cook,server}=f;
  const id=live.createTask(shiftId,"cook-heat-control",null,null,{});
  const seen=person=>live.view(live.snapshot(shiftId),person.characterId).tasks.find(k=>k.id===id);
  assert.equal(seen(cook).context.checkedTime,undefined);
  floorVisit(f,cook,"kitchen");
  const original=seen(cook).context.checkedTime;
  assert.equal(original,"75s left");
  assert.equal(seen(server).context.checkedTime,undefined);
  t.mock.timers.tick(4000);
  assert.equal(seen(cook).context.checkedTime,original);
  t.mock.timers.tick(3000);
  assert.equal(seen(cook).context.checkedTime,undefined);
  floorVisit(f,cook,"kitchen");
  assert.equal(seen(cook).context.checkedTime,"68s left");
});

test("trained cooks sense doneness away from the stove and cannot substitute low heat for a timed step",t=>{
  const f=table(t);
  const {db,live,shiftId,cook,claim,send}=f;
  db.prepare("INSERT INTO action_perks(character_id,perk,ranks) VALUES(?, 'cook-stations-1',3)").run(cook.characterId);
  const paid=live.createTask(shiftId,"cook-heat-control",null,null,{orderCents:2500});
  claim(cook,paid);
  assert.throws(()=>send(cook,"kitchen.slow",{taskId:paid,phase:0}),{status:409});
  send(cook,"task.release",{taskId:paid});
  const taskId=live.createTask(shiftId,"cook-heat-control",null,null,{});
  const {challenge}=claim(cook,taskId);
  send(cook,"kitchen.slow",{taskId,phase:0});
  const cue=()=>live.view(live.snapshot(shiftId),cook.characterId).tasks.find(t=>t.id===taskId).context.panCue;
  t.mock.timers.tick((challenge.target-challenge.tolerance-50)*16);
  assert.equal(cue(),"Almost ready");
  t.mock.timers.tick((challenge.tolerance+50)*16);
  assert.equal(cue(),"Ready to turn");
  t.mock.timers.tick((challenge.tolerance+1)*16);
  assert.equal(cue(),"Overdone");
  live.leave(cook,shiftId);
  const left=live.snapshot(shiftId).tasks.find(t=>t.id===taskId);
  assert.equal(left.state,"open");
  assert.equal(left.context.panAt,undefined);
});
