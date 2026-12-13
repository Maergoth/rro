import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import test from "node:test";
import { signup } from "../dist/server/auth.js";
import { loadContent } from "../dist/server/content.js";
import { createDatabase } from "../dist/server/database.js";
import { LiveService } from "../dist/server/live-service.js";
import { challengeKind, judgeStep, visualChallenge } from "../dist/server/visual-tasks.js";
import { panReading } from "../dist/server/pans.js";
import { practice } from "../dist/server/practice.js";

const registry = loadContent();
const answer = c => c.sequence.length ? c.sequence : [c.target];
const reject = (status, fn) => assert.throws(fn, error => error.status === status);
const rival = (intensity = "expert", dimension = "precision") => ({
  schemaVersion: 1, status: "active", challengeId: "special-request", dimension, intensity,
  intensityRank: ["light", "focused", "expert"].indexOf(intensity) + 1, costCents: 800, appliedAt: 1,
  source: {}, target: {}, telegraph: {}, counterplay: {}, rewards: {},
});

test("all activities have a consistent visual game and three distinct server-generated steps", () => {
  const kinds = new Set();
  for (const activity of registry.content.activities) {
    const task = { id: activity.id, activity_id: activity.id, owner_role_id: activity.roleId };
    const expected = challengeKind(task);
    kinds.add(expected);
    const targets = new Set();
    assert.equal(activity.phases.length, 3);
    for (const phase_index of [0, 1, 2]) {
      const ticket = { ...task, phase_index };
      const c = visualChallenge(ticket, {});
      assert.equal(c.timeLimitMs, 0);
      assert.equal(c.kind, expected);
      assert.deepEqual(c, visualChallenge(ticket, {}));
      assert.ok(Number.isInteger(c.seed) && c.seed >= 0 && c.seed < 1000000);
      assert.ok([0,1,2].includes(c.variant));
      assert.ok(c.assist.length);
      targets.add(c.target);
      if (["pour","sear"].includes(expected)) {
        assert.ok(c.target >= 950 && c.target <= 2100);
        assert.equal(c.tolerance, 230);
        assert.equal(judgeStep(c, [c.target+c.tolerance], 3000, 0).success, true);
        assert.equal(judgeStep(c, [c.target+c.tolerance+1], 3000, 0).success, false);
        reject(400, () => judgeStep(c, [5001], 8000, 0));
      } else if (["tray","prep","dispatch","scrub","spill","reset"].includes(expected)) {
        assert.equal(c.tolerance, ["scrub","spill"].includes(expected) ? 5600 : 0);
        assert.ok((["scrub","spill","reset"].includes(expected) ? [4,5] : [3]).includes(c.sequence.length));
        assert.equal(new Set(c.sequence).size, c.sequence.length);
        assert.ok(c.sequence.every(index => Number.isInteger(index) && index >= 0 && index <= 4));
        assert.equal(judgeStep(c, c.sequence.map(() => 0), 3000, 0).success, false);
        reject(400, () => judgeStep(c, c.sequence.map(() => 5), 3000, 0));
      } else {
        assert.equal(c.tolerance, 0);
        assert.equal(c.sequence.length, 0);
        assert.ok([0,1,2].includes(c.target));
        assert.equal(judgeStep(c, [(c.target + 1) % 3], 3000, 0).modifier, -40);
        reject(400, () => judgeStep(c, [3], 3000, 0));
      }
      assert.equal(judgeStep(c, answer(c), 3000, 0).modifier, 8);
      for (const bad of [undefined, null, "1", [], [...answer(c), 1], ...[-1,0.5,"1",null,true].map(value => answer(c).map(() => value))]) {
        reject(400, () => judgeStep(c, bad, 3000, 0));
      }
    }
    assert.equal(targets.size, 3);
  }
  assert.deepEqual(kinds, new Set(["pour","sear","tray","prep","dispatch","scrub","spill","trash","maintenance","reset","inspect","rack","seat","staff","invoice","budget","order"]));
});

test("every paid game times all steps without changing the reward for the same correct action", () => {
  for (const activity of registry.content.activities) {
    for (const phase_index of [0, 1, 2]) {
      const task = { id: activity.id, activity_id: activity.id, owner_role_id: activity.roleId, phase_index };
      const ordinary = visualChallenge(task, {});
      for (const [level, limit] of [["light", 9000], ["focused", 7000], ["expert", 5000]]) {
        const challenge = visualChallenge(task, { rivalry: rival(level) });
        assert.equal(challenge.timeLimitMs, limit);
        assert.match(challenge.assist, /per step/);
        const inputs = answer(ordinary);
        assert.deepEqual(judgeStep(challenge, inputs, 3000, 0), judgeStep(ordinary, inputs, 3000, 0));
        assert.deepEqual(judgeStep(challenge, inputs, limit, 0), judgeStep(ordinary, inputs, limit, 0));
        const late = judgeStep(challenge, inputs, limit + 1, 0);
        assert.equal(late.success, false);
        assert.ok(late.modifier < 0);
        assert.match(late.outcome, /Time expired/);
        reject(400, () => judgeStep(challenge, [], limit + 1, 0));
      }
    }
  }
});

test("order prices tighten NPC and rival timers and narrow only hold accuracy", () => {
  for (const activity of registry.content.activities) {
    const task = { id: activity.id, activity_id: activity.id, owner_role_id: activity.roleId, phase_index: 0 };
    const ordinary = visualChallenge(task, {});
    const hold = ["pour", "sear"].includes(ordinary.kind);
    for (const [orderCents, tier] of [[0,0], [500,0], [799,0], [800,1], [1200,1], [1799,1], [1800,2], [2500,2]]) {
      const npc = visualChallenge(task, { orderCents });
      assert.equal(npc.timeLimitMs, tier ? 11000 - 750 * tier : 0);
      assert.equal(npc.tolerance, ordinary.tolerance - (hold ? tier * 15 : 0));
      const paid = visualChallenge(task, { orderCents, rivalry: rival() });
      assert.equal(paid.timeLimitMs, 5000 - 750 * tier);
      assert.equal(paid.tolerance, npc.tolerance - (hold ? 60 : 0));
      const timed = visualChallenge(task, { orderCents, rivalry: rival("focused", "timing-window") });
      assert.equal(timed.timeLimitMs, 7000 - 750 * tier);
      assert.equal(timed.tolerance, npc.tolerance);
    }
  }
});

function crew(t, timed = true) {
  t.mock.timers.enable({ apis: ["Date"], now: Date.UTC(2027,0,3,18) });
  const db = createDatabase(":memory:", registry);
  const live = new LiveService(db, registry, 10, 5, false, timed);
  t.after(() => { live.stop(); db.close(); });
  live.ensureNpcShifts();
  const shift = live.listShifts()[0];
  const hire = (username, roleId) => {
    const { account } = signup(db, registry, { username, email: username+"@test.invalid", displayName: username, password: randomUUID() });
    db.prepare(`INSERT INTO employments (id,character_id,restaurant_id,region_id,role_id,hired_at)
      SELECT ?,?,id,region_id,?,? FROM restaurants WHERE id=?`).run(randomUUID(), account.characterId, roleId, Date.now(), shift.restaurantId);
    live.join(account, shift.id, { kind: "employee", roleId });
    return account;
  };
  const worker = hire("Avery", "server");
  const send = (type, payload, who=worker, id=randomUUID()) => live.handleCommand(who, { id, type, shiftId: shift.id, payload });
  const ticket = activity => live.createTask(shift.id, activity, null, null, {}, 1000);
  const read = id => live.snapshot(shift.id).tasks.find(task => task.id === id);
  const claim = (taskId, who) => send("task.claim", { taskId, visual: true }, who);
  return { db, live, shift, hire, worker, send, ticket, read, claim };
}

function learn(db, worker, role, skill, ranks = 1) {
  db.prepare("INSERT INTO skill_unlocks(character_id,role_id,skill_id,unlocked_at,ranks) VALUES(?,?,?,?,?)")
    .run(worker.characterId, role, role+"-"+skill, Date.now(), ranks);
}

test("the server judges expensive orders by its clock and starts a fresh timer on the next step", t => {
  const { db, ticket, claim, send, read } = crew(t);
  const taskId = ticket("server-menu-interview");
  db.prepare("UPDATE service_tasks SET context_json = ? WHERE id = ?").run(JSON.stringify({ orderCents: 2500, rivalry: rival() }), taskId);
  const { challenge } = claim(taskId);
  assert.equal(challenge.timeLimitMs, 3500);
  t.mock.timers.tick(3501);
  assert.equal(read(taskId).elapsedMs, 3501);
  assert.deepEqual(claim(taskId).challenge, challenge);
  const late = send("task.action", { taskId, phase: 0, inputs: answer(challenge), elapsed: 1, elapsedMs: 1, success: true });
  assert.equal(late.success, false);
  assert.equal(late.challengeModifier, -40);
  assert.match(late.outcome, /Time expired/);
  const next = read(taskId);
  assert.equal(next.elapsedMs, 0);
  t.mock.timers.tick(3500);
  const good = send("task.action", { taskId, phase: 1, inputs: answer(next.challenge) });
  assert.equal(good.success, true);
  assert.equal(good.challengeModifier, 8);
});

test("a pour needs an explicit start, validates elapsed time and accepts each phase once", t => {
  const { worker, send, ticket, read, claim } = crew(t, false);
  const taskId = ticket("server-pour-setup");
  const open = read(taskId);
  assert.equal(open.challengeKind, "pour");
  assert.equal(open.challenge, undefined);
  reject(409, () => send("task.action", { taskId, phase: 0, inputs: [1000], action: open.phase.actions[0] }));
  reject(400, () => send("task.claim", { taskId, visual: "true" }));
  const { challenge } = claim(taskId);
  assert.deepEqual(read(taskId).challenge, challenge);
  const payload = { taskId, phase: 0, inputs: [challenge.target] };
  reject(409, () => send("task.claim", { taskId }));
  reject(409, () => send("task.action", { ...payload, visual: false }));
  reject(409, () => send("task.action", { ...payload, phase: 2 }));
  reject(400, () => send("task.action", { taskId, phase: 0, action: open.phase.actions[0] }));
  reject(400, () => send("task.action", payload));
  assert.equal(read(taskId).actionCount, 0);
  t.mock.timers.tick(challenge.target);
  assert.deepEqual(claim(taskId).challenge, challenge);
  const first = send("task.action", payload, worker, "one");
  assert.equal(first.success, true);
  assert.equal(first.score, send("task.action", payload, worker, "one").score);
  assert.equal(read(taskId).actionCount, 1);
  reject(409, () => send("task.action", payload));
  const second = read(taskId);
  assert.notEqual(second.challenge.target, challenge.target);
  assert.equal(second.timing, undefined);
  const miss = send("task.action", { taskId, phase: 1, inputs: [0], success: true, score: 100 });
  assert.equal(miss.success, false);
  assert.ok(miss.score < first.score);
  const third = read(taskId);
  t.mock.timers.tick(third.challenge.target);
  const last = send("task.action", { taskId, phase: 2, inputs: answer(third.challenge) });
  assert.equal(last.completed, true);
  assert.equal(last.growth.node, "server/timing");
  assert.equal(read(taskId), undefined);
});

test("release preserves prior work, prevents takeover and cannot downgrade a visual ticket", t => {
  const { send, hire, ticket, read, claim, worker, live, shift } = crew(t);
  const other = hire("Rowan", "server");
  const taskId = ticket("server-tray-route");
  const another = ticket("server-seat-order");
  const first = claim(taskId);
  reject(409, () => claim(another));
  reject(409, () => claim(taskId, other));
  reject(409, () => send("task.release", { taskId }, other));
  reject(409, () => send("task.action", { taskId, phase: 0, inputs: answer(first.challenge) }, other));
  const step = send("task.action", { taskId, phase: 0, inputs: answer(first.challenge) });
  const next = read(taskId).challenge;
  assert.equal(send("task.release", { taskId }).released, true);
  const open = read(taskId);
  assert.equal(open.state, "open");
  assert.equal(open.claimedByCharacterId, null);
  assert.equal(open.phaseIndex, 1);
  assert.equal(open.scoreTotal, step.score);
  assert.equal(open.challenge, undefined);
  reject(409, () => send("task.action", { taskId, phase: 1, inputs: answer(next) }));
  reject(409, () => send("task.claim", { taskId, visual: false }, other));
  assert.deepEqual(claim(taskId, other).challenge, next);
  assert.equal(send("task.action", { taskId, phase: 1, inputs: [1,1,1] }, other).success, false);
  live.leave(other, shift.id);
  assert.equal(read(taskId).state, "open");
  assert.equal(claim(taskId, worker).phaseIndex, 2);
  const final = read(taskId);
  reject(400, () => send("task.action", { taskId, phase: 2, action: final.phase.actions[1] }));
  const end = send("task.action", { taskId, phase: 2, action: final.phase.actions[1], inputs: answer(final.challenge) });
  assert.equal(end.completed, true);
  assert.ok(end.score < step.score);
});

test("scrub timing uses the server clock and NPC handoff only completes outstanding phases", t => {
  const { db, live, shift, send, ticket, claim } = crew(t);
  const taskId = ticket("dishwasher-soil-treatment");
  const { challenge } = claim(taskId);
  t.mock.timers.tick(challenge.tolerance + 1);
  const first = send("task.action", { taskId, phase: 0, inputs: answer(challenge), elapsed: 1 });
  assert.equal(first.success, true);
  assert.equal(first.challengeModifier, -10);
  send("task.release", { taskId });
  live.simulateNpc(shift.id);
  const task = db.prepare("SELECT * FROM service_tasks WHERE id=?").get(taskId);
  assert.equal(task.state, "completed");
  const history = JSON.parse(task.history_json);
  assert.equal(history.length, 3);
  assert.equal(history[0].score, first.score);
  assert.ok(history[1].npc && history[2].npc);
  assert.equal(task.score_total, history.reduce((sum, step) => sum + step.score, 0));
});

test("using a perk before Start reserves the ticket and the same worker can start it visually", t => {
  const { worker, db, ticket, send, read, claim } = crew(t);
  const taskId = ticket("cook-heat-control");
  db.prepare("INSERT INTO action_perks VALUES(?,?,1)").run(worker.characterId, "steady-heat");
  send("task.perk", { taskId, perk: "steady-heat" });
  const reserved = read(taskId);
  assert.equal(reserved.claimedByCharacterId, worker.characterId);
  assert.equal(reserved.challenge, undefined);
  assert.equal(reserved.actionCount, 0);
  assert.equal(claim(taskId).challenge.kind, "sear");
  assert.equal(read(taskId).context.ability, "steady-heat");
  reject(409, () => send("task.action", { taskId, phase: 0, inputs: [0] }));
  send("kitchen.start", { taskId, phase: 0 });
  const miss = send("kitchen.turn", { taskId, phase: 0 });
  assert.equal(miss.success, false);
  assert.equal(miss.proficiency, 22);
});

test("levels and unrelated skills leave challenge windows and miss chances unchanged", t => {
  const { worker, db, ticket, claim, send } = crew(t);
  const ids = ["cook-heat-control","server-pour-setup","server-menu-interview","dishwasher-soil-treatment"].map(ticket);
  for (const id of ids) {
    db.prepare("UPDATE service_tasks SET context_json=? WHERE id=?").run(JSON.stringify({ orderCents: 1200 }), id);
  }
  const challenges = () => ids.map(taskId => {
    const { challenge } = claim(taskId);
    send("task.release", { taskId });
    return challenge;
  });
  const baseline = challenges();
  db.prepare("UPDATE role_progress SET level=50 WHERE character_id=?").run(worker.characterId);
  assert.deepEqual(challenges(), baseline);
  learn(db, worker, "cook", "fundamental-1");
  learn(db, worker, "server", "sales-1");
  learn(db, worker, "dishwasher", "flow-1");
  assert.deepEqual(challenges(), baseline);
});

test("pour and scrub ranks follow the worker from preview to practice to a live handoff", t => {
  const { db, worker, live, shift, hire, ticket, claim, read, send } = crew(t);
  const other = hire("Rowan", "server");
  learn(db, worker, "server", "timing-1", 2);
  learn(db, worker, "dishwasher", "chemistry-1", 3);
  const preview = (id, person) => live.view(live.snapshot(shift.id), person.characterId).tasks.find(t => t.id === id);
  for (const [kind,roleId,activity,base,extra] of [
    ["pour","server","pour-setup",230,80],
    ["scrub","dishwasher","soil-treatment",5600,1200],
    ["spill","dishwasher","breakage-containment",5600,1200],
  ]) {
    const pour = kind === "pour";
    const drill = { kind, roleId };
    const { example, started, challenge } = practice(db, registry, worker.characterId, drill);
    const inputsAt = (c, offset) => pour ? [c.target+c.tolerance+offset] : c.sequence;
    assert.equal(challenge.tolerance, base+extra);
    t.mock.timers.tick(pour ? 3000 : challenge.tolerance);
    const check = offset => practice(db, registry, worker.characterId, {
      ...drill, example, started:started-offset, inputs:inputsAt(challenge,offset),
    });
    assert.equal(check(0).modifier, 8);
    assert.ok(check(1).modifier < 0);

    const taskId = ticket(roleId+"-"+activity);
    if (pour) db.prepare("UPDATE service_tasks SET context_json=? WHERE id=?")
      .run(JSON.stringify({ orderCents: 1800, rivalry:rival() }),taskId);
    const normal = pour ? base-60-30 : base;
    const ready = preview(taskId,worker);
    assert.ok(ready.steps.every(s => s.challenge.tolerance===normal+extra));
    assert.equal(preview(taskId,other).steps[0].challenge.tolerance,normal);
    const start = claim(taskId).challenge;
    assert.deepEqual(start,ready.steps[0].challenge);
    assert.equal(start.timeLimitMs, pour ? 3500 : 0);
    assert.deepEqual(read(taskId).challenge,start);
    t.mock.timers.tick(pour ? 3000 : start.tolerance);
    assert.equal(send("task.action",{taskId,phase:0,inputs:inputsAt(start,0)}).challengeModifier,8);
    send("task.release",{taskId});
    const next = claim(taskId,other).challenge;
    assert.equal(next.tolerance,normal);
    assert.equal(next.target,ready.steps[1].challenge.target);
    t.mock.timers.tick(pour ? 3000 : normal+1);
    assert.ok(send("task.action",{taskId,phase:1,inputs:inputsAt(next,1)},other).challengeModifier<0);
    send("task.release",{taskId},other);
    assert.deepEqual(claim(taskId).challenge,ready.steps[2].challenge);
    send("task.release",{taskId});
  }
});

test("an older claimed ticket replaces global protection with actual perks without resetting the clock", t => {
  const { db, worker, ticket, claim, read, send } = crew(t);
  learn(db,worker,"server","timing-1");
  const taskId = ticket("server-pour-setup");
  const original = claim(taskId).challenge;
  db.prepare("UPDATE service_tasks SET context_json=? WHERE id=?")
    .run(JSON.stringify({visual:true,visualStartedAt:Date.now(),visualMastery:16,visualResist:100}),taskId);
  t.mock.timers.tick(3000);
  const current = read(taskId);
  assert.deepEqual(current.challenge,original);
  assert.equal(current.elapsedMs,3000);
  assert.equal(current.challenge.tolerance,270);
  assert.doesNotMatch(current.challenge.assist,/halve a miss/);
  assert.equal(send("task.action",{taskId,phase:0,inputs:[0]}).softened,false);
});

test("opener, finish and correct apply per rank to the matching role and step", t => {
  const { db, worker, ticket, read, send, claim } = crew(t);
  learn(db,worker,"cook","fundamental-1",2);
  learn(db,worker,"owner","capital-1",3);
  learn(db,worker,"manager","flow-1",2);
  for (const [activity,expected] of [
    ["cook-product-rotation",[4,0,0]],
    ["owner-cash-runway",[0,0,6]],
    ["manager-close-control",[2,0,2]],
    ["server-menu-interview",[0,0,0]],
  ]) {
    const taskId = ticket(activity);
    claim(taskId);
    for (const phase of [0,1,2]) {
      const inputs = answer(read(taskId).challenge).slice();
      if (phase===1) inputs[0]=(inputs[0]+1)%3;
      const result = send("task.action",{taskId,phase,inputs});
      assert.equal(result.success,phase!==1);
      assert.equal(result.proficiency,expected[phase],activity+" step "+phase);
    }
  }
});

test("only safety ranks for the ticket's role can halve a miss, even when covering another duty", t => {
  const { worker, db, ticket, claim, send } = crew(t); // On duty as Server
  const safety = registry.roleById.get("cook").skills.find(skill => skill.id === "cook-mise-5");
  assert.equal(safety.effect.type, "safety");
  const cook = ticket("cook-heat-control");
  const pour = ticket("server-pour-setup");
  const inspect = taskId => {
    const { challenge } = claim(taskId);
    send("task.release", { taskId });
    return challenge;
  };
  const raw = inspect(cook);
  const ordinaryPour = inspect(pour);
  for (const rank of [1,2,3]) {
    db.prepare("INSERT INTO action_perks VALUES(?,?,?) ON CONFLICT(character_id,perk) DO UPDATE SET ranks=excluded.ranks")
      .run(worker.characterId, safety.id, rank);
    assert.deepEqual(inspect(cook), { ...raw, assist: raw.assist + ` · ${rank}% chance to halve a miss` });
    assert.deepEqual(inspect(pour), ordinaryPour);
  }
  // Exercise both outcomes deterministically without rolling actual 1–3% odds.
  const miss = judgeStep(raw, [0], 2500, 0);
  const softened = judgeStep(raw, [0], 2500, 100);
  assert.equal(softened.softened, true);
  assert.equal(softened.modifier, Math.floor(miss.modifier / 2));
});

test("sensing checks are per pan, stable on polling, and do not gate hands-on readings",()=>{
  const base={kind:"sear",target:1500,tolerance:230,timeLimitMs:0};
  for (const [senseRank,threshold] of [[0,0],[1,45],[2,75],[3,100]]) {
    for (const senseRoll of [0,44,45,74,75,99]) {
      const challenge={...base,senseRank,senseRoll};
      for (let tick=0;tick<3;tick++) {
        assert.equal(panReading(challenge,0,12000+tick,false),senseRoll<threshold?"Ready to turn":"");
        assert.equal(panReading(challenge,0,12000+tick,true),"Ready to turn");
      }
    }
  }
});

test("an attended sear uses the server clock, validates the phase and records the chosen action",t=>{
  const {ticket,claim,read,send,db}=crew(t);
  const taskId=ticket("cook-heat-control");
  const payload={taskId,phase:0};
  reject(409,()=>send("kitchen.start",payload));
  const {challenge}=claim(taskId);
  const forged={...payload,inputs:[challenge.target],panAt:0,panScale:1,elapsedMs:9999};
  reject(409,()=>send("task.action",forged));
  reject(409,()=>send("kitchen.start",{...payload,phase:1}));
  const {panScale}=send("kitchen.start",forged);
  assert.equal(panScale,8);
  t.mock.timers.tick(challenge.target);
  reject(409,()=>send("kitchen.leave",{...payload,phase:1}));
  reject(409,()=>send("kitchen.turn",{...payload,phase:1}));
  reject(400,()=>send("kitchen.turn",{...payload,action:"invented"}));
  const miss=send("kitchen.turn",forged);
  assert.equal(miss.success,false);
  assert.match(miss.outcome,/Too pale/);
  const next=read(taskId);
  assert.equal(next.phaseIndex,1);
  assert.equal(next.state,"claimed");
  const second={taskId,phase:1};
  send("kitchen.start",second);
  t.mock.timers.tick(next.challenge.target*panScale);
  const hit=send("kitchen.turn",{...second,action:next.phase.actions[1]});
  assert.equal(hit.success,true);
  const history=JSON.parse(db.prepare("SELECT history_json FROM service_tasks WHERE id=?").get(taskId).history_json);
  assert.equal(history[1].controlled,false);
  assert.equal(history[1].action,next.phase.actions[1]);
});

test("a busy cook and an idle grill both burn food, without stealing the current activity or duplicating misses",t=>{
  const {db,live,worker,shift,hire,ticket,claim,send,read}=crew(t);
  const other=hire("Parker","cook");
  const view=who=>live.view(live.snapshot(shift.id),who.characterId);
  const hot=[];
  for (let i=0;i<2;i++) {
    const taskId=ticket("cook-heat-control");
    claim(taskId);
    send("kitchen.start",{taskId,phase:0});
    send("kitchen.leave",{taskId,phase:0});
    hot.push(taskId);
  }
  const working=ticket("dishwasher-soil-treatment");
  claim(working);
  const attended=ticket("cook-heat-control");
  claim(attended,other);
  send("kitchen.start",{taskId:attended,phase:0},other);
  t.mock.timers.tick(25000);
  live.tick();
  live.tick();
  assert.equal(read(working).claimedByCharacterId,worker.characterId);
  assert.deepEqual(view(worker).panNotices.map(n=>n.taskId).sort(),hot.toSorted());
  assert.equal(view(other).panNotices.length,1);
  assert.equal(view(other).panNotice.taskId,attended);
  assert.equal(view(other).panNotice.outcome,"Burnt");
  for (const taskId of [...hot,attended]) {
    const reopened=read(taskId);
    assert.equal(reopened.state,"open");
    assert.equal(reopened.phaseIndex,1);
    assert.equal(reopened.scoreTotal,5);
    assert.equal(reopened.context.panAt,undefined);
    const history=JSON.parse(db.prepare("SELECT history_json FROM service_tasks WHERE id=?").get(taskId).history_json);
    assert.equal(history.length,1);
    assert.equal(history[0].visual.outcome,"Burnt");
    assert.equal(history[0].visual.success,false);
    reject(409,()=>send("kitchen.turn",{taskId,phase:0}));
  }
  t.mock.timers.tick(7000);
  assert.equal(view(worker).panNotice,undefined);
  assert.equal(view(other).panNotices,undefined);
});

test("a rival's deadline runs from claim even when the cook delays the start and walks away",t=>{
  const {db,live,shift,worker,ticket,claim,read,send}=crew(t);
  const taskId=ticket("cook-heat-control");
  db.prepare("UPDATE service_tasks SET context_json=? WHERE id=?")
    .run(JSON.stringify({orderCents:2500,rivalry:rival()}),taskId);
  const {challenge}=claim(taskId);
  assert.equal(challenge.timeLimitMs,3500);
  t.mock.timers.tick(1000);
  const step={taskId,phase:0};
  const {panScale}=send("kitchen.start",step);
  assert.ok(challenge.target*panScale<challenge.timeLimitMs);
  send("kitchen.leave",step);
  t.mock.timers.tick(2500);
  live.tick();
  assert.equal(read(taskId).phaseIndex,0);
  t.mock.timers.tick(1);
  // The command is checked even in between simulation ticks.
  reject(409,()=>send("kitchen.turn",{...step,inputs:[challenge.target]}));
  const failure=live.view(live.snapshot(shift.id),worker.characterId).panNotice;
  assert.match(failure.message,/Time expired/);
  assert.equal(failure.outcome,"Time expired");
  assert.equal(read(taskId).scoreTotal,5);
  assert.equal(read(taskId).phaseIndex,1);
  const next=claim(taskId).challenge;
  const nextStep={taskId,phase:1};
  const fresh=send("kitchen.start",nextStep);
  t.mock.timers.tick(Math.ceil(next.target*fresh.panScale));
  assert.ok(send("kitchen.turn",nextStep).success);
});
