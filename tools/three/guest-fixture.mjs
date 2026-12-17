// Build the server and stage the client first. Set GODOT to the executable.
// node tools/three/guest-fixture.mjs [--render] [--reorder-only | --challenge-only]
import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { randomUUID } from "node:crypto";
import { once } from "node:events";
import { existsSync, mkdirSync, mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { signup } from "../../dist/server/auth.js";
import { loadContent } from "../../dist/server/content.js";
import { createDatabase } from "../../dist/server/database.js";
import { createHttpServer } from "../../dist/server/http-server.js";
import { LiveService } from "../../dist/server/live-service.js";
import { attachRealtime } from "../../dist/server/realtime.js";
import { train } from "../../dist/server/training.js";
import { buyStartingCar } from "../../dist/server/starting-car.js";
import { orderTotals } from "../../dist/server/guest-experience.js";
import { courseDish } from "../../dist/server/menu.js";

const registry = loadContent();
if (!process.argv.includes("--reorder-only")) {
  await visit(false);
  await visit(true);
}
if (!process.argv.includes("--challenge-only")) await visit(true, true);

async function visit(bulk, regular = false) {
  const db = createDatabase(":memory:", registry);
  // This fixture exercises single-item purchases. Complete each test
  // table immediately so diner pauses do not gate the receipt assertions.
  const live = new LiveService(db, registry, 10, 5, false, false);
  const http = createHttpServer(db, registry, live), realtime = attachRealtime(http, db, live);
  const scratch = mkdtempSync(join(tmpdir(), "rro-guest-"));
  let pulse;
  try {
    const create = name => signup(db, registry, {
      username: "fixture_" + name, displayName: name, email: name + "@example.invalid", password: randomUUID() + "Z9!",
    });
    const { account: guest, sessionToken } = create("Avery");
    const { account: worker } = create("Reese");
    const id = guest.characterId;
    train(db, registry, id, {
      starter: true, points: 1, strengths: ["intellect", "intellect", "luck", "intellect", "intellect"],
      skills: ["chef-expo-1"],
    });
    buyStartingCar(db, registry, id, {bike:true});
    db.prepare("UPDATE style_profiles SET pending=0 WHERE character_id=?").run(id);
    db.prepare("INSERT INTO career_paths VALUES(?,?)").run(id, "solo");
    const house = db.prepare("SELECT id,region_id FROM restaurants WHERE is_npc=1 AND build_width>0 ORDER BY id LIMIT 1").get();
    const rival = db.prepare("SELECT id FROM restaurants WHERE region_id=? AND id<>? AND is_npc=1 ORDER BY id LIMIT 1")
      .get(house.region_id, house.id);
    // A guest dining at their own workplace may order food but cannot challenge it.
    for (const [person, address, role] of [[id, regular ? house.id : rival.id, "chef"], [worker.characterId, house.id, "host-busser"]]) {
      db.prepare("UPDATE characters SET home_region_id=? WHERE id=?").run(house.region_id, person);
      db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
        .run(randomUUID(), person, address, house.region_id, role, Date.now());
    }
    if (bulk) {
      db.prepare("INSERT INTO restaurant_menus(restaurant_id,mains_json,bulk) VALUES(?,?,1)")
        .run(house.id, JSON.stringify(regular ? ["house","tasting","salmon"] : ["house","special","tasting"]));
    }
    const shiftId = live.openShift(house.id, null).id;
    live.join(worker, shiftId, { kind: "employee", roleId: "host-busser" });
    const { partyId } = live.join(guest, shiftId, { kind: "guest", partySize: 2 });
    db.prepare("UPDATE parties SET table_label='T4' WHERE id=?").run(partyId);
    const taskId = db.prepare("SELECT id FROM service_tasks WHERE party_id=? AND state='open'").get(partyId).id;
    const party = () => db.prepare("SELECT satisfaction, patience FROM parties WHERE id=?").get(partyId);
    const cash = () => db.prepare("SELECT cash_cents FROM characters WHERE id=?").get(id).cash_cents;
    const houses = () => db.prepare("SELECT id, rating, treasury_cents FROM restaurants WHERE id IN (?,?) ORDER BY id")
      .all(house.id, rival.id);
    const before = { party: party(), wallet: cash(), houses: houses() };
    const marker = join(scratch, "ticket-selected");
    let claimed = false, released = false, raceError, atPayment;
    const service = () => live.snapshot(shiftId).parties.find(p => p.id === partyId);
    const seen = new Set();
    function signaled(step) {
      if (seen.has(step) || !existsSync(marker + "." + step)) return false;
      seen.add(step);
      return true;
    }
    function runOrders() {
      if (signaled("greet")) {
        live.leave(worker, shiftId);
        for (let step = 0; step < 16 && !service()?.order.canReorder; ++step) live.simulateNpc(shiftId);
        assert.equal(service().order.canReorder, true);
        // Hold the main meal while the customer places three separate calls.
        // Each follow-up still uses the full normal NPC service chain.
        db.prepare("UPDATE service_tasks SET created_at=? WHERE party_id=? AND state='open'").run(Date.now()+90000,partyId);
      }
      for (const [index, cost] of [2500, 3300, 4250].entries()) {
        if (signaled("answer" + index)) {
          assert.equal(cash(), before.wallet - cost);
          const { reorder } = service().order;
          assert.equal(reorder.stage, "call");
          assert.equal(reorder.respondBy - reorder.calledAt, 120000);
          assert.equal(reorder.answeredAt, 0);
          for (let step = 0; step < 32 && !service()?.order.reorder?.answeredAt; ++step) live.simulateNpc(shiftId);
          assert.ok(service().order.reorder.answeredAt >= reorder.calledAt);
        }
        if (signaled("deliver" + index)) {
          for (let step = 0; step < 32 && service()?.order.reorder; ++step) live.simulateNpc(shiftId);
          assert.equal(service().order.reorder, null);
          assert.equal(service().order.canReorder, true);
        }
      }
      if (signaled("check")) {
        db.prepare("UPDATE service_tasks SET created_at=? WHERE party_id=? AND state='open'").run(Date.now(),partyId);
        for (let step = 0; step < 32 && service()?.order.canReorder; ++step) live.simulateNpc(shiftId);
        assert.equal(service().order.canReorder,false);
      }
      if (signaled("finish")) {
        for (let step = 0; step < 32 && service(); ++step) live.simulateNpc(shiftId);
        assert.equal(service(),undefined);
      }
    }
    // Wait for the visible guest picker selection before a second player takes
    // that exact ticket. The client only learns this from a live snapshot.
    pulse = setInterval(() => {
      if (regular && !raceError) {
        try { runOrders(); }
        catch (error) { raceError = error; console.error(error); }
      }
      if (!claimed && existsSync(marker)) {
        claimed = true;
        try {
          live.handleCommand(worker, { id: randomUUID(), type: "task.claim", shiftId, payload: { taskId } });
          assert.throws(() => live.handleCommand(guest, {
            id: randomUUID(), type: "guest.challenge", shiftId,
            payload: { challenge: "tasting-menu", intensity: "expert", targetTaskId: taskId },
          }), /claimed/);
          assert.equal(cash(), before.wallet);
        } catch (error) { raceError = error; }
      }
      if (!released && existsSync(marker + ".reselect")) {
        released = true;
        live.handleCommand(worker, { id: randomUUID(), type: "task.release", shiftId, payload: { taskId } });
      }
      if (!atPayment && existsSync(marker + ".paid")) {
        // Freeze the evidence immediately after purchase, before any work is
        // complete. Then let NPCs run the full party through checkout and reset.
        atPayment = {
          party: party(), wallet: cash(), houses: houses(), totals: orderTotals(db, shiftId),
          evidence: db.prepare("SELECT COUNT(*) n FROM review_evidence WHERE party_id=?").get(partyId).n,
        };
        live.leave(worker, shiftId);
        const reviewed = db.prepare("SELECT 1 FROM restaurant_reviews WHERE party_id=?");
        for (let step = 0; step < 48 && !reviewed.get(partyId); ++step) live.simulateNpc(shiftId);
      }
      live.emitSnapshot(shiftId);
    }, 150);
    http.listen(0, "127.0.0.1");
    await once(http, "listening");
    const render = process.argv.includes("--render");
    if (render) mkdirSync("run/models", { recursive: true });
    const game = spawn(process.env.GODOT || "godot", [
      ...(render ? ["--resolution", "1600x900", "--position", "4000,4000", "--disable-vsync"] : ["--headless"]),
      "--path", "apps/client-godot", "--log-file", join(scratch, "guest.log"),
      "--script", "../../tools/three/check-guest.gd", "--", shiftId, taskId, regular ? "regular" : "challenge",
    ], { windowsHide: true, timeout: 40000, env: {
      ...process.env, APPDATA: scratch, LOCALAPPDATA: scratch, HOME: scratch,
      XDG_DATA_HOME: scratch, XDG_CACHE_HOME: scratch, XDG_CONFIG_HOME: scratch,
      RRO_GUEST_MARKER: marker, RRO_CAREER_TOKEN: sessionToken, RRO_CAREER_URL: "http://127.0.0.1:" + http.address().port,
    } });
    let output = "";
    for (const stream of [game.stdout, game.stderr]) stream.on("data", chunk => { output += chunk; process.stdout.write(chunk); });
    const [status, signal] = await once(game, "close");
    clearInterval(pulse);
    if (raceError) throw raceError;
    assert.equal(status, 0, "Godot guest fixture failed " + (signal ?? ""));
    assert.doesNotMatch(output, /SCRIPT ERROR/);
    assert.match(output, /Verified guest order/);
    if (regular) {
      assert.ok(seen.has("finish"));
      assert.equal(cash(), before.wallet - 4250);
      const commands = db.prepare("SELECT command_type FROM command_log WHERE character_id=? AND command_type LIKE 'guest.%'").all(id);
      assert.deepEqual(commands.map(row => row.command_type), ["guest.reorder", "guest.reorder", "guest.reorder"]);
      const charges = db.prepare(`SELECT category,amount_cents FROM ledger_entries WHERE character_id=?
        AND category IN ('guest-reorder','rivalry-challenge-spend') ORDER BY amount_cents`).all(id);
      assert.deepEqual(charges.map(row => [row.category,row.amount_cents]), [
        ["guest-reorder",-2500], ["guest-reorder",-950], ["guest-reorder",-800],
      ]);
      const stages = db.prepare(`SELECT json_extract(context_json,'$.reorderStage') step, COUNT(*) n
        FROM service_tasks WHERE party_id=? AND state='completed' AND json_extract(context_json,'$.reorderStage') IS NOT NULL
        GROUP BY step`).all(partyId);
      // The opening drawer already contains tomato for the burger and
      // salmon. The tasting order needs a separate garnish prep ticket.
      const completed = db.prepare(`SELECT context_json FROM service_tasks WHERE party_id=? AND state='completed'
        AND json_extract(context_json,'$.reorderStage') IN ('prep','cook')`).all(partyId).map(row=>JSON.parse(row.context_json));
      const cooked = completed.filter(c=>c.reorderStage==="cook");
      assert.deepEqual(cooked.map(c=>c.menuId).sort(),["house","salmon","tasting"]);
      for(const c of cooked) assert.equal(c.preparedUsed, courseDish(c.menuId,1).garnish.length);
      const prepped = completed.filter(c=>c.reorderStage==="prep");
      assert.deepEqual(prepped.map(c=>c.calledAt),[cooked.find(c=>c.menuId==="tasting").calledAt]);
      assert.deepEqual(Object.fromEntries(stages.map(row => [row.step,row.n])), {call:3,prep:1,cook:3,inspect:3,deliver:3});
      assert.equal(db.prepare("SELECT COUNT(*) n FROM restaurant_reviews WHERE party_id=?").get(partyId).n, 1);
      console.log("Verified three regular orders during a restricted visit, delivery gates, three personal charges, and checkout.");
      return;
    }
    assert.ok(claimed && released);
    const total = 6000;
    assert.equal(cash(), before.wallet - total);
    assert.deepEqual(atPayment, {
      ...before, wallet: before.wallet - total, totals: { sales: 0, supplies: 0 }, evidence: 0,
    });
    assert.equal(db.prepare("SELECT COUNT(*) n FROM restaurant_reviews WHERE party_id=?").get(partyId).n, 1);
    const spends = db.prepare("SELECT * FROM ledger_entries WHERE category='rivalry-challenge-spend'").all();
    assert.equal(spends.length, 1);
    assert.equal(spends.reduce((sum, row) => sum + row.amount_cents, 0), -total);
    assert.ok(spends.every(row => row.character_id === id && row.reference_id !== taskId && row.amount_cents === -6000));
    const tickets = db.prepare(`SELECT * FROM service_tasks WHERE party_id = ?
      AND json_extract(context_json, '$.rivalry.challengeId') = 'tasting-menu'`).all(partyId);
    assert.equal(tickets.length, 1);
    assert.deepEqual(new Set(tickets.map(t => t.id)), new Set(spends.map(row => row.reference_id)));
    for (const ticket of tickets) {
      assert.notEqual(ticket.id, taskId);
      assert.equal(ticket.activity_id, "chef-taste-calibration");
      assert.equal(ticket.state, "completed");
      assert.equal(ticket.action_count, 3);
      const context = JSON.parse(ticket.context_json);
      assert.equal(context.orderCents, 2500);
      assert.equal(context.rivalry.intensity, "expert");
      assert.equal(context.rivalry.dimension, "precision");
    }
    console.log("Verified $" + total / 100 + " personal payment, single tasting ticket, no review or restaurant changes at purchase and one read-only review at checkout.");
  } finally {
    clearInterval(pulse);
    await realtime.close();
    http.close();
    live.stop();
    db.close();
    rmSync(scratch, { recursive: true, force: true });
  }
}
