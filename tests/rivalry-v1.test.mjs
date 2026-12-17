import { visualAnswer } from "./visual-inputs.mjs";
import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import test from "node:test";
import { signup } from "../dist/server/auth.js";
import { loadContent } from "../dist/server/content.js";
import { createDatabase } from "../dist/server/database.js";
import { LiveService } from "../dist/server/live-service.js";
import { ticketReaction } from "../dist/server/guest-experience.js";
import {
  RIVALRY_CHALLENGES,
  RIVALRY_LIMITS,
  assessRivalryCaps,
  assessRivalryTarget,
  assessRivalryVisit,
  calculateRivalryActionEffect,
  resolveRivalryOutcome,
  selectRivalryChallenge,
} from "../dist/server/rivalry.js";

function signupAccount(db, registry, label) {
  const token = randomUUID().slice(0, 8);
  return signup(db, registry, {
    username: `${label.replace(/\W/g, "").slice(0, 8)}_${token}`,
    email: `${label.replace(/\W/g, "").toLowerCase()}_${token}@test.invalid`,
    displayName: label,
    password: "Production!234",
  }).account;
}

function rivalryFixture({ includeStaff = false, menu } = {}) {
  const registry = loadContent();
  const db = createDatabase(":memory:", registry);
  const live = new LiveService(db, registry, 10, 5);
  live.ensureNpcShifts();

  const candidate = live.listShifts().map((shift) => {
    const target = db.prepare("SELECT id, name, region_id FROM restaurants WHERE id = ?").get(shift.restaurantId);
    const origin = db.prepare("SELECT id, name FROM restaurants WHERE region_id = ? AND id <> ? AND status = 'active' ORDER BY id LIMIT 1").get(target.region_id, target.id);
    return origin ? { shift, target, origin } : null;
  }).find(Boolean);
  assert.ok(candidate, "The seed must include two local restaurants for rivalry tests.");

  const guest = signupAccount(db, registry, "Visiting Rival");
  db.prepare("INSERT INTO employments (id, character_id, restaurant_id, region_id, role_id, hired_at) VALUES (?, ?, ?, ?, ?, ?)")
    .run(randomUUID(), guest.characterId, candidate.origin.id, candidate.target.region_id, "server", Date.now());
  if (menu) {
    // This scenario needs a specific menu even when the NPC already has a regional board.
    db.prepare("INSERT OR REPLACE INTO restaurant_menus (restaurant_id, mains_json, bulk) VALUES (?, ?, ?)")
      .run(candidate.target.id, JSON.stringify(menu.mains), Number(menu.bulk));
  }
  const guestJoin = live.join(guest, candidate.shift.id, { kind: "guest", partySize: 2 });
  const targetTask = guestJoin.snapshot.tasks.find((task) => task.partyId === guestJoin.partyId);
  assert.ok(targetTask, "Joining as a guest must create a visible party task.");

  let staff = null;
  if (includeStaff) {
    staff = signupAccount(db, registry, "Home Crew");
    db.prepare("INSERT INTO employments (id, character_id, restaurant_id, region_id, role_id, hired_at) VALUES (?, ?, ?, ?, ?, ?)")
      .run(randomUUID(), staff.characterId, candidate.target.id, candidate.target.region_id, targetTask.ownerRoleId, Date.now());
    live.join(staff, candidate.shift.id, { kind: "employee", roleId: targetTask.ownerRoleId });
  }

  return {
    registry,
    db,
    live,
    shift: candidate.shift,
    targetRestaurant: candidate.target,
    originRestaurant: candidate.origin,
    guest,
    guestPartyId: guestJoin.partyId,
    targetTask,
    staff,
  };
}

function rivalryMetadata(selection) {
  return {
    schemaVersion: 1,
    status: "active",
    challengeId: selection.challenge.id,
    challengeLabel: selection.challenge.label,
    dimension: selection.dimension.id,
    dimensionLabel: selection.dimension.label,
    intensity: selection.intensity.id,
    intensityRank: selection.intensity.rank,
    costCents: selection.costCents,
    appliedAt: 1,
    source: {
      characterId: "guest",
      displayName: "Guest",
      partyId: "party",
      originRestaurantId: "origin",
      originRestaurantName: "Origin",
      targetRestaurantId: "target",
      targetRestaurantName: "Target",
    },
    target: { taskId: "task", activityId: "activity", activityLabel: "Activity", ownerRoleId: "server" },
    effect: selection.effect,
    telegraph: { visible: true, title: "Visible", message: "Visible challenge" },
    counterplay: { strategy: selection.dimension.counterplay, overcomeScore: selection.intensity.overcomeScore },
    rewards: {
      bonusCashCents: selection.intensity.bonusCashCents,
      bonusXp: selection.intensity.bonusXp,
      reviewBonus: selection.intensity.reviewBonus,
    },
  };
}

test("pure rivalry rules preserve all five challenges and bound dimensions, intensity, costs, visits, targets, and caps", () => {
  assert.deepEqual(Object.keys(RIVALRY_CHALLENGES).sort(), [
    "allergy-declaration",
    "impatient-pace",
    "special-request",
    "split-check",
    "tasting-menu",
  ]);
  const legacyCosts = {
    "special-request": 800,
    "allergy-declaration": 500,
    "split-check": 1200,
    "impatient-pace": 1800,
    "tasting-menu": 2500,
  };
  for (const [challenge, cost] of Object.entries(legacyCosts)) {
    const selection = selectRivalryChallenge(challenge, undefined, undefined);
    assert.equal(selection.ok, true);
    assert.equal(selection.costCents, cost);
    assert.equal(selection.intensity.id, "light");
    assert.equal(selection.dimension.id, RIVALRY_CHALLENGES[challenge].defaultDimension);
    assert.equal(selection.effect.scorePressure, 0);
    assert.equal(selection.effect.handoffPenalty, 0);
    assert.equal(selection.intensity.reviewBonus, 0);
    assert.ok(selection.effect.priorityBoost > 0);
  }
  for (const rank of [1, 2, 3]) {
    const timing = selectRivalryChallenge("impatient-pace", undefined, rank);
    assert.equal(timing.effect.dueWindowReductionMs, 8000 * rank);
    const handoff = selectRivalryChallenge("split-check", "coordination-handoff", rank);
    assert.equal(handoff.effect.handoffPenalty, 0);
    assert.equal(handoff.effect.dueWindowReductionMs, 0);
  }

  const focused = selectRivalryChallenge("allergy-declaration", "memory", 2);
  assert.equal(focused.ok, true);
  assert.equal(focused.dimension.id, "memory-order");
  assert.equal(focused.intensity.id, "focused");
  assert.equal(focused.costCents, 800);
  assert.ok(focused.effect.addedComplexity > 0);
  assert.equal(selectRivalryChallenge("bogus", "precision", 1).code, "unknown-challenge");
  assert.equal(selectRivalryChallenge("allergy-declaration", "luck", 1).code, "invalid-dimension");
  assert.equal(selectRivalryChallenge("allergy-declaration", "precision", 2.5).code, "invalid-intensity");
  assert.equal(selectRivalryChallenge("allergy-declaration", "precision", 4).code, "invalid-intensity");

  assert.equal(assessRivalryVisit({ presenceKind: "guest", originRestaurantId: "a", originRegionId: "local", targetRestaurantId: "b", targetRegionId: "local", ownsTarget: false, employedAtTarget: false }).ok, true);
  assert.equal(assessRivalryVisit({ presenceKind: "employee", originRestaurantId: "a", originRegionId: "local", targetRestaurantId: "b", targetRegionId: "local", ownsTarget: false, employedAtTarget: false }).code, "not-guest");
  assert.equal(assessRivalryVisit({ presenceKind: "guest", originRestaurantId: "a", originRegionId: "local", targetRestaurantId: "b", targetRegionId: "away", ownsTarget: false, employedAtTarget: false }).code, "not-local");
  assert.equal(assessRivalryVisit({ presenceKind: "guest", originRestaurantId: "a", originRegionId: "local", targetRestaurantId: "b", targetRegionId: "local", ownsTarget: false, employedAtTarget: true }).code, "not-a-rival");

  const validTarget = { requestedTaskId: "task", taskShiftId: "shift", activeShiftId: "shift", taskPartyId: "party", sourcePartyId: "party", taskState: "open", actionCount: 0, alreadyModified: false };
  assert.equal(assessRivalryTarget(validTarget).ok, true);
  assert.equal(assessRivalryTarget({ ...validTarget, taskState: "claimed" }).code, "challenge-in-progress");
  assert.equal(assessRivalryTarget({ ...validTarget, taskPartyId: "someone-else" }).code, "invalid-target");
  assert.equal(assessRivalryTarget({ ...validTarget, actionCount: 1 }).code, "challenge-in-progress");
  assert.equal(assessRivalryTarget({ ...validTarget, alreadyModified: true }).code, "challenge-stacked");

  const now = 100_000;
  assert.equal(assessRivalryCaps({ now, lastChallengeAt: now - 1, visitCount: 0, partyCount: 0, shiftCount: 0 }).code, "cooldown");
  assert.equal(assessRivalryCaps({ now, lastChallengeAt: null, visitCount: RIVALRY_LIMITS.perVisit, partyCount: 0, shiftCount: 0 }).code, "visit-cap");
  assert.equal(assessRivalryCaps({ now, lastChallengeAt: null, visitCount: 0, partyCount: RIVALRY_LIMITS.perParty, shiftCount: 0 }).code, "party-cap");
  assert.equal(assessRivalryCaps({ now, lastChallengeAt: null, visitCount: 0, partyCount: 0, shiftCount: RIVALRY_LIMITS.perShift }).code, "shift-cap");
  const pair = { now, lastChallengeAt: null, visitCount: 0, partyCount: 0, quantity: 2 };
  assert.equal(assessRivalryCaps({ ...pair, shiftCount: RIVALRY_LIMITS.perShift - 2 }).ok, true);
  assert.equal(assessRivalryCaps({ ...pair, shiftCount: RIVALRY_LIMITS.perShift - 1 }).code, "shift-cap");
});

test("rivals never modify scores or reviews directly and a win still grants bounded rewards", () => {
  const selection = selectRivalryChallenge("tasting-menu", "precision", "expert");
  assert.equal(selection.ok, true);
  const metadata = rivalryMetadata(selection);
  const controlled = calculateRivalryActionEffect(metadata, { controlled: true, offRole: false });
  const risky = calculateRivalryActionEffect(metadata, { controlled: false, offRole: true });
  assert.equal(controlled.scorePenalty, 0);
  assert.equal(risky.scorePenalty, 0);
  assert.equal(controlled.mitigated, false);
  const win = resolveRivalryOutcome(metadata, { scores: [88, 86, 84], controlledActions: 3, totalActions: 3 });
  assert.equal(win.overcome, true);
  assert.equal(win.bonusCashCents, 550);
  assert.equal(win.reviewBonus, 0);
  const mixed = resolveRivalryOutcome(metadata, { scores: [88, 86, 84], controlledActions: 2, totalActions: 3 });
  assert.equal(mixed.overcome,true);
  assert.equal(mixed.bonusCashCents,win.bonusCashCents);
  const loss = resolveRivalryOutcome(metadata, { scores: [88, 86, 5], controlledActions: 2, totalActions: 3 });
  assert.equal(loss.overcome, false);
  assert.equal(loss.bonusCashCents, 0);
  assert.equal(loss.reviewBonus, 0);
});

test("a rival cannot spend against a claimed ticket even before the first move", () => {
  const { db, live, shift, guest, targetTask, staff } = rivalryFixture({ includeStaff: true });
  try {
    const cash = () => db.prepare("SELECT cash_cents FROM characters WHERE id = ?").get(guest.characterId).cash_cents;
    const before = cash();
    const payload = { taskId: targetTask.id, visual: true };
    const { challenge } = live.handleCommand(staff, { id: "claim", type: "task.claim", shiftId: shift.id, payload });
    assert.throws(() => live.handleCommand(guest, {
      id: "too-late", type: "guest.challenge", shiftId: shift.id,
      payload: { challenge: "impatient-pace", targetTaskId: targetTask.id },
    }), /claimed/);
    assert.equal(cash(), before);
    assert.deepEqual(live.snapshot(shift.id).tasks.find(task => task.id === targetTask.id).challenge, challenge);
    live.handleCommand(staff, { id: "handoff", type: "task.release", shiftId: shift.id, payload });
    assert.throws(() => live.handleCommand(guest, {
      id: "after-handoff", type: "guest.challenge", shiftId: shift.id,
      payload: { challenge: "impatient-pace", targetTaskId: targetTask.id },
    }), /already started/);
    assert.equal(cash(), before);
  } finally {
    live.stop();
    db.close();
  }
});

test("a visitor pays only for the extra request while the full order stays at stake", () => {
  const { db, live, shift, guest, targetTask } = rivalryFixture();
  try {
    db.prepare("UPDATE service_tasks SET context_json=json_set(context_json,'$.orderCents',800) WHERE id=?").run(targetTask.id);
    const result = live.handleCommand(guest, {
      id: "extra", type: "guest.challenge", shiftId: shift.id,
      payload: { challenge: "split-check", intensity: "light", targetTaskId: targetTask.id },
    });
    assert.equal(result.costCents, 1200);
    const task = db.prepare("SELECT context_json FROM service_tasks WHERE id=?").get(targetTask.id);
    assert.equal(JSON.parse(task.context_json).orderCents, 2000);
  } finally {
    live.stop();
    db.close();
  }
});

function menuVisit(t, mains = ["house", "special", "tasting"], bulk = true) {
  t.mock.timers.enable({ apis: ["Date"], now: Date.UTC(2027, 3, 16, 16) });
  const { db, live, guest, shift, targetTask, targetRestaurant, guestPartyId } = rivalryFixture({ menu: { mains, bulk } });
  t.after(() => { live.stop(); db.close(); });
  const send = (payload, id = randomUUID()) => live.handleCommand(guest, {
    type: "guest.challenge", id, shiftId: shift.id, payload,
  });
  const state = () => ({
    cash: db.prepare("SELECT cash_cents FROM characters WHERE id = ?").get(guest.characterId).cash_cents,
    debits: db.prepare(`SELECT reference_id, amount_cents FROM ledger_entries
      WHERE character_id = ? AND category = 'rivalry-challenge-spend' ORDER BY reference_id`).all(guest.characterId),
    tasks: live.snapshot(shift.id).tasks.filter(task => task.partyId === guestPartyId),
    commands: db.prepare("SELECT COUNT(*) AS n FROM command_log WHERE character_id = ? AND command_type = 'guest.challenge'")
      .get(guest.characterId).n,
  });
  const edit = (choices, doubles) => db.prepare("UPDATE restaurant_menus SET mains_json = ?, bulk = ? WHERE restaurant_id = ?")
    .run(JSON.stringify(choices), Number(doubles), targetRestaurant.id);
  return { db, live, guest, shift, targetTask, send, state, edit };
}

for (const [challenge, intensity, unitPrice, game] of [
  ["special-request", "focused", 1300, "order"],
  ["tasting-menu", "expert", 6000, "inspect"],
]) {
  test(`separate ${challenge} requests use the menu at seating, each paid and issued exactly once`, t => {
    const { live, guest, shift, targetTask, send, state, edit } = menuVisit(t);
    edit(["house"], false);
    const before = state();
    const payload = { challenge, intensity };
    const first = send(payload, "first");
    assert.equal(first.quantity,1);
    assert.equal(first.costCents,unitPrice);
    assert.throws(()=>send(payload),/cooldown/);
    t.mock.timers.tick(RIVALRY_LIMITS.cooldownMs + 1);
    const receipt = send(payload, "second");
    assert.equal(receipt.quantity, 1);
    assert.equal(receipt.costCents, unitPrice);
    assert.equal(receipt.taskIds.length, 1);
    assert.notEqual(first.taskId,receipt.taskId);
    assert.equal(receipt.taskId, receipt.taskIds[0]);
    assert.equal(receipt.limits.visitRemaining, 0);
    assert.equal(receipt.limits.partyRemaining, RIVALRY_LIMITS.perParty - 2);
    assert.equal(receipt.limits.shiftRemaining, RIVALRY_LIMITS.perShift - 2);
    const after = state();
    assert.equal(after.cash, before.cash - 2 * unitPrice);
    assert.equal(after.commands, 2);
    assert.equal(after.debits.length, 2);
    assert.equal(after.tasks.length, before.tasks.length + 2);
    assert.deepEqual(after.tasks.find(task => task.id === targetTask.id), targetTask);
    for (const id of [first.taskId, receipt.taskId]) {
      const ticket = after.tasks.find(task => task.id === id);
      assert.equal(ticket.activityId, RIVALRY_CHALLENGES[challenge].activityId);
      assert.equal(ticket.challengeKind, game);
      assert.equal(ticket.context.guestChallenge, challenge);
      assert.equal(ticket.context.requestNumber, undefined);
      assert.equal(ticket.context.requestCount, undefined);
      assert.equal(ticket.context.orderCents, RIVALRY_CHALLENGES[challenge].baseCostCents);
      assert.equal(ticket.rivalry.target.taskId, id);
      assert.equal(ticket.rivalry.costCents, unitPrice);
      assert.equal(after.debits.find(row => row.reference_id === id).amount_cents, -unitPrice);
    }
    assert.deepEqual(send(payload, "first"), first);
    assert.deepEqual(send(payload, "second"), receipt);
    assert.deepEqual(state(), after);
    t.mock.timers.tick(RIVALRY_LIMITS.cooldownMs + 1);
    assert.throws(() => send({ challenge }), /per visit/);
    live.leave(guest, shift.id);
    live.join(guest, shift.id, { kind: "guest", partySize: 2 });
    send(payload);
    t.mock.timers.tick(RIVALRY_LIMITS.cooldownMs + 1);
    const capped=state();
    assert.throws(() => send(payload), /guest party/);
    assert.deepEqual(state(), capped);
  });
}

for (const [change, mains, bulk] of [
  ["doubles", ["house", "special"], false],
  ["the special", ["house", "tasting"], true],
]) {
  test(`enabling ${change} after seating does not let a visitor order two specials`, t => {
    const { edit, send, state } = menuVisit(t, mains, bulk);
    edit(["house", "special", "tasting"], true);
    const before = state();
    assert.throws(() => send({ challenge: "special-request", quantity: 2 }), { status: mains.includes("special")?400:409 });
    assert.deepEqual(state(), before);
  });
}

test("a guest cannot set the quantity and must be able to afford the request", t => {
  const { db, guest, targetTask, send, state } = menuVisit(t);
  const pair = { challenge: "special-request", quantity: 2 };
  const before = state();
  for (const invalid of [
    ...[0, 1.5, 2, 3, "2"].map(quantity => ({ ...pair, quantity })),
    ...["allergy-declaration", "split-check", "impatient-pace"].map(challenge => ({ ...pair, challenge })),
    { ...pair, targetTaskId: targetTask.id },
  ]) {
    assert.throws(() => send(invalid), { status: 400 });
    assert.deepEqual(state(), before);
  }
  const setCash = db.prepare("UPDATE characters SET cash_cents = ? WHERE id = ?");
  setCash.run(799, guest.characterId);
  const short = state();
  assert.throws(() => send({challenge:pair.challenge}), /afford/);
  assert.deepEqual(state(), short);
  setCash.run(before.cash, guest.characterId);
  send({ challenge: "special-request", quantity: 1 });
  t.mock.timers.tick(RIVALRY_LIMITS.cooldownMs + 1);
  const oneLeft = state();
  assert.throws(() => send(pair), {status:400});
  assert.deepEqual(state(), oneLeft);
});

test("a failure posting a later charge rolls back just that request", t => {
  const { db, send, state } = menuVisit(t);
  const payload = { challenge: "tasting-menu" };
  send(payload,"paid");
  t.mock.timers.tick(RIVALRY_LIMITS.cooldownMs + 1);
  db.exec(`CREATE TEMP TRIGGER fail_pair BEFORE INSERT ON ledger_entries
    WHEN NEW.category = 'rivalry-challenge-spend' AND EXISTS (
      SELECT 1 FROM ledger_entries WHERE category = NEW.category AND character_id = NEW.character_id
    ) BEGIN SELECT RAISE(ABORT, 'second charge failed'); END`);
  const before = state();
  assert.throws(() => send(payload, "retry"), /second charge failed/);
  assert.deepEqual(state(), before);
  db.exec("DROP TRIGGER fail_pair");
  assert.equal(send(payload, "retry").costCents, 2500);
  assert.equal(state().debits.length, 2);
});

test("a rival pays for a timed request, staff win a cash bonus and one ordinary review is recorded", () => {
  const { db, live, shift, guest, guestPartyId, targetTask, staff, originRestaurant, targetRestaurant } = rivalryFixture({ includeStaff: true });
  try {
    const guestBefore = db.prepare("SELECT cash_cents FROM characters WHERE id = ?").get(guest.characterId).cash_cents;
    const result = live.handleCommand(guest, {
      id: "targeted-rivalry",
      type: "guest.challenge",
      shiftId: shift.id,
      payload: { challenge: "allergy-declaration", targetTaskId: targetTask.id, intensity: "focused" },
    });
    const guestAfter = db.prepare("SELECT cash_cents FROM characters WHERE id = ?").get(guest.characterId).cash_cents;
    assert.equal(result.costCents, 800);
    assert.equal(guestBefore - guestAfter, 800);
    assert.equal(result.taskId, targetTask.id);
    assert.equal(result.targetMode, "selected-task");
    assert.equal(result.dimension, "precision");
    assert.equal(result.intensity, "focused");
    assert.equal(result.telegraph.visible, true);
    assert.match(result.telegraph.message, new RegExp(originRestaurant.name));

    const taskRow = db.prepare("SELECT context_json, due_at, priority FROM service_tasks WHERE id = ?").get(targetTask.id);
    const context = JSON.parse(taskRow.context_json);
    assert.equal(context.rivalry.source.characterId, guest.characterId);
    assert.equal(context.rivalry.source.partyId, guestPartyId);
    assert.equal(context.rivalry.source.targetRestaurantId, targetRestaurant.id);
    assert.equal(context.rivalry.target.taskId, targetTask.id);
    assert.equal(context.rivalry.counterplay.overcomeScore, 76);
    assert.ok(context.rivalry.rewards.bonusCashCents > 0);
    assert.ok(live.snapshot(shift.id).tasks.find((task) => task.id === targetTask.id).rivalry.telegraph.visible);

    const ledger = db.prepare("SELECT * FROM ledger_entries WHERE category = 'rivalry-challenge-spend' AND reference_id = ?").get(targetTask.id);
    assert.equal(ledger.character_id, guest.characterId);
    assert.equal(ledger.restaurant_id, targetRestaurant.id);
    assert.equal(ledger.amount_cents, -800);

    const staffBefore = db.prepare("SELECT cash_cents FROM characters WHERE id = ?").get(staff.characterId).cash_cents;
    assert.throws(() => live.handleCommand(staff, { id: "no-visual", type: "task.claim", shiftId: shift.id, payload: { taskId: targetTask.id } }), /visual/);
    live.handleCommand(staff, { id: "staff-claim", type: "task.claim", shiftId: shift.id, payload: { taskId: targetTask.id, visual: true } });
    let finalResult = null;
    for (let phase = 0; phase < targetTask.phaseCount; phase += 1) {
      const current = live.snapshot(shift.id).tasks.find((task) => task.id === targetTask.id);
      assert.ok(current);
      const { timeLimitMs } = current.challenge;
      assert.equal(timeLimitMs, 7000);
      const inputs = visualAnswer(current.challenge);
      finalResult = live.handleCommand(staff, { id: `staff-action-${phase}`, type: "task.action", shiftId: shift.id,
        payload: { taskId: targetTask.id, action: current.phase.actions[0], phase, inputs } });
      assert.equal(finalResult.rivalry.scorePenalty, 0);
      assert.equal(finalResult.challengeModifier, 8);
    }
    assert.equal(finalResult.completed, true);
    assert.equal(finalResult.rivalry.resolution.overcome, true);
    assert.equal(finalResult.rivalry.resolution.bonusCashCents, 325);
    const completed = db.prepare("SELECT context_json FROM service_tasks WHERE id = ?").get(targetTask.id);
    assert.equal(JSON.parse(completed.context_json).rivalry.status, "overcome");
    const staffAfter = db.prepare("SELECT cash_cents FROM characters WHERE id = ?").get(staff.characterId).cash_cents;
    assert.ok(staffAfter - staffBefore >= 325);
    const evidence = db.prepare("SELECT fact, delta FROM review_evidence WHERE source_task_id = ?").all(targetTask.id);
    assert.equal(evidence.length, 1);
    assert.equal(evidence[0].delta, ticketReaction(finalResult.rivalry.resolution.averageScore, [], 0, context.orderCents).delta);
  } finally {
    live.stop();
    db.close();
  }
});

test("server rejects invalid intensity, other-party targets, stacking, cooldown, visit caps, and party caps without extra spend", () => {
  const { db, live, shift, guest, guestPartyId, targetTask } = rivalryFixture();
  try {
    const startingCash = db.prepare("SELECT cash_cents FROM characters WHERE id = ?").get(guest.characterId).cash_cents;
    assert.throws(() => live.handleCommand(guest, {
      id: "invalid-intensity",
      type: "guest.challenge",
      shiftId: shift.id,
      payload: { challenge: "special-request", targetTaskId: targetTask.id, dimension: "precision", intensity: 99 },
    }), /Intensity must be/);
    assert.equal(db.prepare("SELECT cash_cents FROM characters WHERE id = ?").get(guest.characterId).cash_cents, startingCash);

    const otherPartyTask = live.snapshot(shift.id).tasks.find((task) => task.partyId && task.partyId !== guestPartyId);
    assert.ok(otherPartyTask);
    assert.throws(() => live.handleCommand(guest, {
      id: "invalid-target",
      type: "guest.challenge",
      shiftId: shift.id,
      payload: { challenge: "special-request", targetTaskId: otherPartyTask.id, dimension: "precision", intensity: 1 },
    }), /own visible party request/);

    live.handleCommand(guest, {
      id: "first-valid",
      type: "guest.challenge",
      shiftId: shift.id,
      payload: { challenge: "special-request", targetTaskId: targetTask.id, dimension: "precision", intensity: 1 },
    });
    const afterFirst = db.prepare("SELECT cash_cents FROM characters WHERE id = ?").get(guest.characterId).cash_cents;
    assert.throws(() => live.handleCommand(guest, {
      id: "cooldown-block",
      type: "guest.challenge",
      shiftId: shift.id,
      payload: { challenge: "split-check" },
    }), /cooldown/);
    assert.equal(db.prepare("SELECT cash_cents FROM characters WHERE id = ?").get(guest.characterId).cash_cents, afterFirst);

    db.prepare("UPDATE command_log SET created_at = 0 WHERE character_id = ? AND command_type = 'guest.challenge'").run(guest.characterId);
    db.prepare("UPDATE shift_presences SET joined_at = 0 WHERE service_shift_id = ? AND character_id = ?").run(shift.id, guest.characterId);
    assert.throws(() => live.handleCommand(guest, {
      id: "stack-block",
      type: "guest.challenge",
      shiftId: shift.id,
      payload: { challenge: "split-check", targetTaskId: targetTask.id, dimension: "interruptions", intensity: 1 },
    }), /already has a rival modifier/);
    assert.equal(db.prepare("SELECT cash_cents FROM characters WHERE id = ?").get(guest.characterId).cash_cents, afterFirst);

    live.handleCommand(guest, { id: "second-valid", type: "guest.challenge", shiftId: shift.id, payload: { challenge: "split-check" } });
    db.prepare("UPDATE command_log SET created_at = 0 WHERE character_id = ? AND command_type = 'guest.challenge'").run(guest.characterId);
    assert.throws(() => live.handleCommand(guest, { id: "visit-cap", type: "guest.challenge", shiftId: shift.id, payload: { challenge: "tasting-menu" } }), /per visit/);

    live.leave(guest, shift.id);
    live.join(guest, shift.id, { kind: "guest", partySize: 2 });
    db.prepare("UPDATE command_log SET created_at = 0 WHERE character_id = ? AND command_type = 'guest.challenge'").run(guest.characterId);
    live.handleCommand(guest, { id: "third-valid", type: "guest.challenge", shiftId: shift.id, payload: { challenge: "tasting-menu" } });
    db.prepare("UPDATE command_log SET created_at = 0 WHERE character_id = ? AND command_type = 'guest.challenge'").run(guest.characterId);
    live.leave(guest, shift.id);
    live.join(guest, shift.id, { kind: "guest", partySize: 2 });
    assert.throws(() => live.handleCommand(guest, { id: "party-cap", type: "guest.challenge", shiftId: shift.id, payload: { challenge: "impatient-pace" } }), /guest party/);
  } finally {
    live.stop();
    db.close();
  }
});

test("a worker cannot challenge their own workplace even after joining it as a guest", () => {
  const registry = loadContent();
  const db = createDatabase(":memory:", registry);
  const live = new LiveService(db, registry, 10, 5);
  live.ensureNpcShifts();
  const shift = live.listShifts()[0];
  const target = db.prepare("SELECT id, region_id FROM restaurants WHERE id = ?").get(shift.restaurantId);
  const account = signupAccount(db, registry, "Inside Worker");
  db.prepare("INSERT INTO employments (id, character_id, restaurant_id, region_id, role_id, hired_at) VALUES (?, ?, ?, ?, ?, ?)")
    .run(randomUUID(), account.characterId, target.id, target.region_id, "server", Date.now());
  try {
    live.join(account, shift.id, { kind: "guest", partySize: 1 });
    assert.throws(() => live.handleCommand(account, { id: "self-challenge", type: "guest.challenge", shiftId: shift.id, payload: { challenge: "special-request" } }), /another local restaurant|Work at or own/);
  } finally {
    live.stop();
    db.close();
  }
});
