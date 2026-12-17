import { visualAnswer } from "./visual-inputs.mjs";
import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import test from "node:test";
import { signup } from "../dist/server/auth.js";
import { loadContent } from "../dist/server/content.js";
import { createDatabase } from "../dist/server/database.js";
import { orderTotals } from "../dist/server/guest-experience.js";
import { foundRestaurant } from "../dist/server/layout-service.js";
import {ServiceAfterPrep,secondGrill} from "./serving.mjs";
import { setMenu } from "../dist/server/menu.js";

const registry = loadContent();
const fullMenu = { mains: ["house", "special", "tasting"], drinks:["soda"], bulk: true };

function table(t, menu = fullMenu, timedHour, partySize = 2) {
  t.mock.timers.enable({ apis: ["Date"], now: Date.UTC(2027, 3, 16, timedHour??16) });
  const db = createDatabase(":memory:", registry);
  const live = new ServiceAfterPrep(db, registry, 10, 5,false,timedHour!==undefined);
  t.after(() => { live.stop(); db.close(); });
  const player = username => signup(db, registry, {
    username, displayName: username, email: username + "@example.invalid", password: "Meals4All!",
  }).account;
  const server = player("Owner");
  const cook = player("LineCook");
  const guest = player("Diner");
  const regionId = "us-mid-atlantic";
  const { id } = foundRestaurant(db, registry, server, { name: "Second Helping", regionId, finance: true });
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
  const { partyId } = live.join(guest, shiftId, { kind: "guest", partySize });
  const order = () => live.snapshot(shiftId).parties.find(p => p.id === partyId).order;
  const senseRoll = (taskId, roll) => db.prepare(`UPDATE service_tasks
    SET context_json = json_set(json_remove(context_json, '$.senseSalt'), '$.senseRoll', ?) WHERE id = ?`).run(roll, taskId);
  const tasks = stage => live.snapshot(shiftId).tasks.filter(task =>
    task.partyId === partyId && task.context.reorderStage === stage);
  const cash = () => db.prepare("SELECT cash_cents FROM characters WHERE id = ?").get(guest.characterId).cash_cents;
  const debits = () => db.prepare(`SELECT amount_cents FROM ledger_entries
    WHERE category = 'guest-reorder' AND character_id = ? ORDER BY rowid`).all(guest.characterId).map(row => row.amount_cents);
  const send = (who, type, payload, id = randomUUID()) => live.handleCommand(who, { id, type, shiftId, payload });
  const call = (main, quantity, id) => send(guest, "guest.reorder", quantity===undefined?{main}:{ main, quantity }, id);
  const claim = (who, taskId) => send(who, "task.claim", { taskId, visual: true });
  // The clock can jump many minutes between two simulated server ticks.
  // Each connected actor would normally send heartbeat frames in that gap.
  const advance = ms => {
    t.mock.timers.tick(ms);
    for(const actor of [server,cook,guest])live.heartbeat(actor,shiftId);
    live.tick();
  };
  function finish(task, who = server) {
    if (task.state === "open") claim(who, task.id);
    for (let phase = task.phaseIndex; phase < task.phaseCount; phase++) {
      const { challenge } = live.snapshot(shiftId).tasks.find(row => row.id === task.id);
      const { target } = challenge;
      const payload = { taskId: task.id, phase };
      if (challenge.kind === "pour") t.mock.timers.tick(target);
      if (challenge.kind === "sear") {
        const pan = send(who, "kitchen.start", payload);
        t.mock.timers.tick(Math.ceil(target * pan.panScale));
      }
      const step = challenge.kind === "sear" ? send(who, "kitchen.turn", {...payload,rotation:visualAnswer(challenge)[1]})
        : send(who, "task.action", { ...payload, inputs: visualAnswer(challenge) });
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
    if(order().reorder.stage==="prep"){
      assert.deepEqual(tasks("prep").map(task=>task.activityId),["cook-knife-prep"]);
      finish(tasks("prep")[0],cook);
    }
    assert.equal(order().reorder.stage, "cook");
    const plates = tasks("cook");
    assert.deepEqual(plates.map(task => task.activityId), Array(quantity).fill("cook-heat-control"));
    if(quantity===2 && timedHour!==undefined) {
      // This fixture checks payment and turnover. Match the cuts and doneness
      // so a random rare / well-done pair cannot cool into a legitimate refire.
      // recook-flow.test.mjs exercises returns and replacements separately.
      const match=db.prepare("UPDATE service_tasks SET context_json=json_set(context_json,'$.standardCut',json('true')) WHERE id=?");
      const line=plates.map(({id},i)=>({id,who:i?server:cook,phase:0}));
      const fire=station=>{
        const {id:taskId,phase,who}=station;
        const {challenge}=tasks("cook").find(task=>task.id===taskId);
        const {panScale}=send(who,"kitchen.start",{taskId,phase});
        station.at=Date.now()+Math.ceil(challenge.target*panScale);
        station.rotation=visualAnswer(challenge)[1];
      };
      for(const station of line){
        match.run(station.id);
        claim(station.who,station.id);
        fire(station);
      }
      while(line.length){
        assert.equal(tasks("inspect").length,0);
        const station=line.sort((a,b)=>a.at-b.at).shift();
        t.mock.timers.tick(station.at-Date.now());
        const result=send(station.who,"kitchen.turn",{taskId:station.id,phase:station.phase,rotation:station.rotation});
        assert.ok(result.success);
        if(!result.completed){station.phase++;fire(station);line.push(station);}
      }
    }else for (const plate of plates.reverse()) {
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
  return { db, live, shiftId, partyId, server, cook, guest, edit, order, senseRoll, tasks, cash, debits, send, call, claim, finish, mainStep, greet, serve, advance };
}

test("an unanswered paid extra order returns its debit once at thirty minutes",t=>{
  const {live,shiftId,greet,call,cash,tasks}=table(t,fullMenu,16);
  greet();
  const before=cash();
  call("house");
  assert.ok(cash()<before);
  t.mock.timers.tick(30*60_000);
  live.expireVisits(Date.now(),shiftId);
  assert.equal(tasks("call").length,0);
  assert.equal(cash(),before);
  live.expireVisits(Date.now(),shiftId);
  assert.equal(cash(),before);
});

test("solo diners still receive one plate when a multi-person table would draw a pair", t => {
  t.mock.method(Math, "random", () => 0);
  const {order} = table(t,{mains:["tasting"],bulk:true},16,1);
  assert.equal(order().main,"tasting");
  assert.equal(order().quantity,1);
  assert.equal(order().bulk,false);
});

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
  assert.throws(() => call("special", 2), { status: 400 });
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
  let availableAt = Date.now();
  const before = cash();
  edit({ mains: ["house"], bulk: false });
  for (const [main, quantity, price] of [["tasting", 1, 2500], ["special", 1, 800], ["house", 1, 800]]) {
    const balance = cash();
    const receipt = call(main, quantity, main);
    assert.equal(order().reorder.calledAt, availableAt);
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
    availableAt = Date.now();
    assert.deepEqual(tasks().map(row => row.id), [original]);
    assert.equal(order().canReorder, true);
  }
  assert.equal(cash(), before - 4100);
  assert.deepEqual(debits(), [-2500, -800, -800]);
  assert.deepEqual(orderTotals(db, shiftId), { sales: 0, supplies: 3280 });
});

test("Read the Table reveals a call earlier without leaking it to another employee or bypassing claim checks", t => {
  const { db, live, shiftId, partyId, server, cook, guest, order, greet, call, claim, senseRoll } = table(t);
  db.prepare("INSERT INTO skill_unlocks(character_id,role_id,skill_id,unlocked_at) VALUES (?, 'server', 'server-recovery-1', ?)").run(server.characterId, Date.now());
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
  for (const activity of ["server-beverage-discovery","server-seat-order","cook-knife-prep",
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

test("a diner can add a dish during prep and both orders advance independently on a shared cook station", t => {
  const { greet, mainStep, call, tasks, senseRoll, finish, serve } = table(t);
  greet();
  for (const activity of ["server-beverage-discovery", "server-seat-order"]) mainStep(activity);
  const { taskId } = call("special");
  mainStep("cook-knife-prep");
  senseRoll(taskId, 0);
  finish(tasks("call")[0]);
  finish(tasks("prep")[0]);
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
  finish(tasks("prep")[0],cook);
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

for(const hour of [20,16,22]){
  test(`a timed ${hour} UTC visit leaves room for orders between bites and before clearing`,t=>{
    const firstBites=120_000,finishEating=18*60_000;
    const {db,advance,shiftId,partyId,server,order,call,tasks,claim,greet,mainStep}=table(t,fullMenu,hour);
    greet();
    for(const activity of ["server-beverage-discovery","server-seat-order","cook-knife-prep",
      "cook-heat-control","chef-plate-inspection","server-delivery-seat-match"])mainStep(activity);
    const waiting=()=>db.prepare("SELECT * FROM service_tasks WHERE party_id=? AND state='dining'").get(partyId);
    const served=Date.now();
    const check=waiting();
    assert.equal(check.activity_id,"server-two-bite-check");
    assert.equal(check.created_at,Date.now()+firstBites);
    assert.equal(order().canReorder,true);
    assert.equal(tasks().length,0);
    advance(firstBites-1);
    assert.throws(()=>claim(server,check.id),{status:404});
    // The first tick after a host pause must give the full response allowance.
    advance(1650);
    const [ready]=tasks();
    assert.equal(ready.id,check.id);
    assert.equal(ready.createdAt,Date.now());
    assert.equal(ready.dueAt-ready.createdAt,check.due_at-check.created_at);
    mainStep("server-two-bite-check");
    const clear=waiting();
    assert.equal(clear.activity_id,"server-dessert-check-read");
    assert.equal(clear.created_at,served+finishEating);
    assert.equal(tasks().length,0);
    call("house");
    assert.equal(order().reorder.stage,"call");
    assert.equal(db.prepare("SELECT patience FROM parties WHERE id=?").get(partyId).patience,100);
    if(hour===16){
      advance(clear.created_at-Date.now());
      assert.equal(tasks()[0].id,clear.id);
    }else{
      db.prepare("UPDATE service_shifts SET closes_at=? WHERE id=?").run(Date.now()+1000,shiftId);
      advance(clear.created_at-Date.now());
      assert.equal(db.prepare("SELECT state FROM service_tasks WHERE id=?").get(clear.id).state,"expired");
    }
  });
}

test("a dessert-time reorder blocks payment until the extra delivery and allows just one final review", t => {
  const { db, shiftId, partyId, tasks, order, cash, call, senseRoll, finish, mainStep, serve } = lastTable(t);
  assert.equal(order().canReorder, true);
  assert.throws(()=>call("special",2),{status:400});
  const { taskId } = call("special");
  senseRoll(taskId, 0);
  mainStep("server-dessert-check-read");
  assert.equal(tasks().length, 0);
  finish(tasks("call")[0]);
  assert.equal(tasks().length, 0);
  serve(1);
  assert.equal(order().canReorder, false);
  const paid = cash();
  assert.throws(() => call("house"), { status: 409 });
  assert.equal(cash(), paid);
  mainStep("server-split-payment");
  mainStep("host-busser-reset-sequence");
  assert.equal(db.prepare("SELECT COUNT(*) AS n FROM restaurant_reviews WHERE party_id = ?").get(partyId).n, 1);
  assert.deepEqual(orderTotals(db, shiftId), { sales: 800, supplies: 640 });
});

function lastTable(t,checkAfter=120_000) {
  const fixture=table(t,fullMenu,16);
  const {greet,mainStep,advance}=fixture;
  greet();
  for(const stage of ["server-beverage-discovery","server-seat-order","cook-knife-prep",
    "cook-heat-control","chef-plate-inspection","server-delivery-seat-match"])mainStep(stage);
  advance(checkAfter);
  mainStep("server-two-bite-check");
  if(checkAfter<18*60_000)advance(18*60_000-checkAfter);
  return fixture;
}

test("a check after the meal releases clearing immediately, without restarting the dining period",t=>{
  const {tasks}=lastTable(t,19*60_000);
  const [clear]=tasks();
  assert.equal(clear.activityId,"server-dessert-check-read");
  assert.equal(clear.createdAt,Date.now());
  assert.ok(clear.dueAt>clear.createdAt);
});

test("a legacy double reorder after clearing leaves precisely two plates for the Host and a single pit transfer",t=>{
  const {db,shiftId,partyId,server,call,senseRoll,mainStep,finish,tasks,serve,claim,send}=lastTable(t);
  secondGrill(db,shiftId);
  const dishes=()=>db.prepare("SELECT dishes FROM shift_cleanup WHERE shift_id=?").get(shiftId).dishes;
  const remaining=()=>db.prepare("SELECT unbussed_covers n FROM parties WHERE id=?").get(partyId).n;
  const extra=call("special");
  db.prepare("UPDATE service_tasks SET context_json=json_set(context_json,'$.quantity',2) WHERE id=?").run(extra.taskId);
  senseRoll(extra.taskId,0);
  mainStep("server-dessert-check-read");
  assert.equal(remaining(),0,"initial plates already bussed");
  finish(tasks("call")[0]);
  serve(2);
  mainStep("server-split-payment");
  const [{id:taskId}]=tasks();
  claim(server,taskId);
  const [reset]=tasks();
  assert.equal(reset.phaseCount,1);
  assert.equal(reset.challenge.turnover.covers,2);
  assert.equal(remaining(),2);
  const prior=dishes(),inputs=visualAnswer(reset.challenge);
  const play=values=>send(server,"task.action",{taskId,phase:0,inputs:values});
  assert.throws(()=>play(inputs.slice(1)),{status:400});
  assert.throws(()=>play(inputs.slice(0,2)),{status:400});
  assert.equal(remaining(),2);
  assert.equal(dishes(),prior);
  assert.ok(play(inputs).completed);
  assert.equal(remaining(),0);
  assert.throws(()=>play(inputs));
  assert.equal(dishes(),prior+4);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM restaurant_reviews WHERE party_id=?").get(partyId).n,1);
});

for(const paid of [true,false]){
  test(paid?"closing after payment keeps the tip and review despite pending turnover":
    "closing before payment records a walkout even when the Server already cleared the table",t=>{
    const {db,live,shiftId,partyId,tasks,claim,server,mainStep}=lastTable(t);
    mainStep("server-dessert-check-read");
    if(paid)mainStep("server-split-payment");
    const [task]=tasks();
    assert.equal(task.activityId,paid?"host-busser-reset-sequence":"server-split-payment");
    claim(server,task.id);
    if(paid)assert.equal(tasks()[0].challenge.turnover.covers,0);
    const close=Date.now()+1200;
    db.prepare("UPDATE service_shifts SET closes_at=? WHERE id=?").run(close,shiftId);
    for(const delta of [1300,1000]){
      t.mock.timers.tick(delta);
      live.tick();
      const party=db.prepare("SELECT state,departed_at FROM parties WHERE id=?").get(partyId);
      assert.equal(party.state,paid?"departed":"walked-out");
      if(paid)assert.ok(party.departed_at>=close && party.departed_at<=close+100);
      else assert.equal(party.departed_at,null);
      assert.equal(db.prepare("SELECT state FROM service_tasks WHERE id=?").get(task.id).state,"expired");
      assert.equal(db.prepare("SELECT COUNT(*) n FROM restaurant_reviews WHERE party_id=?").get(partyId).n,Number(paid));
      assert.equal(db.prepare("SELECT COUNT(*) n FROM server_tips WHERE party_id=? AND tip_cents>0").get(partyId).n,Number(paid));
    }
  });
}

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

test("a novice steps away mid-sear, works elsewhere and inspects in person without a passive cue",t=>{
  const f=table(t);
  const {live,shiftId,cook,server,claim,send,finish}=f;
  const taskId=live.createTask(shiftId,"cook-heat-control",null,null,{});
  const other=live.createTask(shiftId,"server-seat-order",null,null,{});
  const view=worker=>live.view(live.snapshot(shiftId),worker.characterId);
  const pan=()=>view(cook).tasks.find(k=>k.id===taskId);
  const {challenge}=claim(cook,taskId);
  const step={taskId,phase:0};
  assert.equal(challenge.senseRoll,undefined);
  assert.equal(pan().challenge.senseRoll,undefined);
  assert.equal(view(server).tasks.find(k=>k.id===taskId).challenge,undefined);
  const started=send(cook,"kitchen.start",step,"start");
  assert.ok(started.panActive);
  assert.equal(started.panScale,8);
  assert.equal(pan().context.panAttended,true);
  const duration=challenge.target*started.panScale;
  t.mock.timers.tick(500);
  assert.deepEqual(send(cook,"kitchen.start",step,"start"),started);
  assert.throws(()=>send(server,"kitchen.leave",step),{status:409});
  assert.throws(()=>send(server,"kitchen.turn",step),{status:409});
  assert.ok(claim(cook,other).claimed);
  assert.equal(pan().context.panAttended,false);
  send(cook,"floor.check",{spotId:"kitchen"});
  assert.equal(view(cook).tasks.find(k=>k.id===other).claimedByCharacterId,cook.characterId);
  assert.throws(()=>live.join(cook,shiftId,{kind:"guest"}),/Turn your pans/);
  assert.equal(pan().context.panAttended,false);
  assert.equal(pan().context.panCue,"");
  assert.equal(pan().context.panAt,undefined);
  assert.equal(pan().elapsedMs,undefined);
  assert.equal(pan().challenge,undefined);
  assert.equal(view(server).tasks.find(k=>k.id===taskId).context.panCue,undefined);
  assert.throws(()=>send(cook,"task.action",{...step,inputs:[challenge.target]}),{status:409});
  assert.throws(()=>send(cook,"task.release",{taskId}),{status:409});
  assert.throws(()=>send(cook,"kitchen.start",step),{status:409});
  assert.throws(()=>send(cook,"kitchen.turn",step),{status:409});
  finish(view(cook).tasks.find(k=>k.id===other),cook);
  assert.equal(pan().state,"claimed");
  const early=floorVisit(f,cook,"kitchen");
  assert.match(early.message,/Still pale/);
  t.mock.timers.tick(duration-500);
  assert.equal(pan().context.panCue,"");
  assert.equal(view(cook).checkResult,null);
  const checked=floorVisit(f,cook,"kitchen");
  assert.match(checked.message,/Ready to finish/);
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

test("trained cooks sense each stage away from the stove and cannot undo a hot pan by leaving",t=>{
  const f=table(t);
  const {db,live,shiftId,cook,claim,send}=f;
  db.prepare("INSERT INTO action_perks(character_id,perk,ranks) VALUES(?, 'cook-stations-1',3)").run(cook.characterId);
  const taskId=live.createTask(shiftId,"cook-heat-control",null,null,{});
  const {challenge}=claim(cook,taskId);
  const {panScale}=send(cook,"kitchen.start",{taskId,phase:0});
  send(cook,"kitchen.leave",{taskId,phase:0});
  const cue=()=>live.view(live.snapshot(shiftId),cook.characterId).tasks.find(t=>t.id===taskId).context.panCue;
  t.mock.timers.tick((challenge.target-challenge.tolerance-50)*panScale);
  assert.equal(cue(),"Almost ready");
  t.mock.timers.tick((challenge.tolerance+50)*panScale);
  assert.equal(cue(),"Ready to finish");
  t.mock.timers.tick((challenge.tolerance+1)*panScale);
  assert.equal(cue(),"Overdone");
  live.leave(cook,shiftId);
  const left=live.snapshot(shiftId).tasks.find(t=>t.id===taskId);
  assert.equal(left.state,"open");
  assert.equal(left.phaseIndex,1);
  assert.equal(left.scoreTotal,5);
  const history=JSON.parse(db.prepare("SELECT history_json FROM service_tasks WHERE id=?").get(taskId).history_json);
  assert.equal(history[0].visual.outcome,"Abandoned");
  assert.equal(left.context.panAt,undefined);
  assert.equal(live.snapshot(shiftId).kitchen.occupied,0);
});

test("two cooks split one six-burner range while keeping their own sensing rolls and readings private", t => {
  const f=table(t);
  const {db,live,shiftId,partyId,cook,server,guest,claim,send}=f;
  live.join(server,shiftId,{kind:"employee",roleId:"cook"});
  db.prepare("INSERT INTO action_perks VALUES(?, 'cook-stations-1', 3)").run(cook.characterId);
  const view=(who=cook)=>live.view(live.snapshot(shiftId),who.characterId);
  assert.equal(view().kitchen.capacity,6);
  const panTask=()=>live.createTask(shiftId,"cook-heat-control",partyId,null,{menuId:"special"});
  const pans=[];
  for (let i=1;i<=4;i++) {
    const taskId=panTask(), payload={taskId,phase:0};
    const {challenge}=claim(cook,taskId);
    const {panLabel,panScale}=send(cook,"kitchen.start",payload);
    assert.ok(panLabel.startsWith("Pan "+i+" · "));
    pans.push({payload,label:panLabel,at:Date.now()+challenge.target*panScale});
    send(cook,"kitchen.leave",payload);
    t.mock.timers.tick(350);
  }
  assert.equal(new Set(pans.map(p=>p.label)).size,4);
  live.simulateNpc(shiftId);
  const partner=[panTask(),panTask()];
  for (const [index,taskId] of partner.entries()) {
    claim(server,taskId);
    assert.ok(send(server,"kitchen.start",{taskId,phase:0}).panLabel.startsWith("Pan "+(index+5)+" · "));
    send(server,"kitchen.leave",{taskId,phase:0});
  }
  const full=view().kitchen;
  assert.equal(full.occupied,6);
  assert.equal(full.available,0);
  assert.deepEqual(full,view(server).kitchen);
  assert.deepEqual(full.burners.map(b=>b.slot),[1,2,3,4,5,6]);
  assert.deepEqual(full.burners.map(b=>b.workerId),[cook,cook,cook,cook,server,server].map(p=>p.characterId));
  assert.equal(new Set(full.burners.map(b=>b.applianceId)).size,1);
  assert.equal(new Set(full.burners.map(b=>b.position)).size,6);
  for (const worker of [cook,server]) assert.throws(()=>claim(worker,panTask()),/All 6 burners/);
  const checking=floorVisit(f,cook,"kitchen");
  assert.deepEqual(checking.pans.map(p=>p.label),pans.map(p=>p.label));
  assert.ok(checking.pans.every(p=>p.message==="Still pale"));
  const other=floorVisit(f,server,"kitchen");
  assert.deepEqual(other.pans.map(p=>p.taskId),partner);
  const ticket=live.createTask(shiftId,"server-seat-order",null,null,{});
  claim(cook,ticket);
  const order=pans.toSorted((a,b)=>a.at-b.at);
  for (const [i,{payload,label,at}] of order.entries()) {
    t.mock.timers.tick(at-Date.now());
    const pan=who=>view(who).tasks.find(t=>t.id===payload.taskId);
    assert.equal(pan(cook).context.panCue,"Ready to finish");
    for (const observer of [server,guest]) {
      const hidden=pan(observer);
      for (const key of ["panCue","panLabel","panAt","burner","burnerObjectId","burnerPosition","panAttended"])
        assert.equal(hidden.context[key],undefined);
      const shared=view(observer).kitchen.burners.find(b=>b.taskId===payload.taskId);
      assert.deepEqual(Object.keys(shared).sort(),["applianceId","attended","label","position","slot","taskId","workerId","workerName"]);
      assert.equal(shared.attended,false);
      for (const key of ["challenge","elapsedMs","dueAt","createdAt"]) assert.equal(hidden[key],undefined);
    }
    const check=floorVisit(f,cook,"kitchen");
    assert.equal(check.pans.length,4-i);
    assert.deepEqual(check.pans.find(p=>p.taskId===payload.taskId),{...payload,label,message:"Ready to finish"});
    const result=send(cook,"kitchen.turn",payload);
    assert.ok(result.success);
    if(!i)assert.ok(!view().tasks.find(t=>t.id===ticket)?.claimedByCharacterId);
    assert.ok(view().kitchen.available>=i+1);
    assert.equal(pan(cook).state,"open");
    assert.equal(pan(cook).phaseIndex,1);
    const remaining=view().checkResult;
    if (remaining) {
      assert.equal(remaining.at,check.at);
      assert.equal(remaining.pans.length,3-i);
      assert.ok(!remaining.pans.some(p=>p.taskId===payload.taskId));
    } else assert.equal(i,3);
  }
  assert.equal(view().panNotice,undefined);
  const taskId=panTask();
  claim(cook,taskId);
  assert.ok(send(cook,"kitchen.start",{taskId,phase:0}).panLabel.startsWith("Pan 1 · "));
});

test("a forgotten paid plate loses the sale and hurts sentiment once even after two good turns",t=>{
  const f=table(t);
  const {db,live,shiftId,cook,greet,call,senseRoll,finish,tasks,claim,send}=f;
  greet();
  const receipt=call("tasting");
  senseRoll(receipt.taskId,0);
  finish(tasks("call")[0]);
  finish(tasks("prep")[0],cook);
  const taskId=tasks("cook")[0].id;
  claim(cook,taskId);
  for (const phase of [0,1]) {
    const {challenge}=tasks("cook")[0];
    const {panScale}=send(cook,"kitchen.start",{taskId,phase});
    t.mock.timers.tick(Math.ceil(challenge.target*panScale));
    assert.ok(send(cook,"kitchen.turn",{taskId,phase,rotation:visualAnswer(challenge)[1]}).success);
  }
  const assets=()=>db.prepare("SELECT xp,cash_cents FROM characters WHERE id=?").get(cook.characterId);
  const before=assets();
  const {challenge}=tasks("cook")[0];
  const last={taskId,phase:2};
  send(cook,"kitchen.start",last);
  send(cook,"kitchen.leave",last);
  f.advance(challenge.timeLimitMs+1);
  live.tick();
  const row=db.prepare("SELECT * FROM service_tasks WHERE id=?").get(taskId);
  assert.equal(row.state,"completed");
  assert.equal(row.action_count,3);
  assert.equal(JSON.parse(row.history_json)[2].visual.success,false);
  assert.equal(JSON.parse(row.context_json).servedOrder,0);
  assert.equal(tasks("inspect").length,1);
  const evidence=db.prepare("SELECT delta FROM review_evidence WHERE source_task_id=?").all(taskId);
  assert.equal(evidence.length,1);
  assert.ok(evidence[0].delta<0);
  assert.deepEqual(assets(),before);
  assert.throws(()=>send(cook,"kitchen.turn",last),{status:404});
});

test("last call clears unfinished pans and does not score them after service",t=>{
  const {db,live,shiftId,cook,claim,send}=table(t);
  const taskId=live.createTask(shiftId,"cook-heat-control",null,null,{});
  claim(cook,taskId);
  send(cook,"kitchen.start",{taskId,phase:0});
  send(cook,"kitchen.leave",{taskId,phase:0});
  db.prepare("UPDATE service_shifts SET closes_at=? WHERE id=?").run(Date.now()+1,shiftId);
  // A delayed frame can cross both closing time and the theoretical burn.
  t.mock.timers.tick(30000);
  live.tick();
  const row=db.prepare("SELECT * FROM service_tasks WHERE id=?").get(taskId);
  assert.equal(row.state,"expired");
  assert.equal(row.action_count,0);
  const ctx=JSON.parse(row.context_json);
  for (const key of ["panAt","panAttended","burner","burnerObjectId","burnerPosition","panLabel"]) assert.equal(ctx[key],undefined);
  assert.equal(live.snapshot(shiftId).kitchen.occupied,0);
});
