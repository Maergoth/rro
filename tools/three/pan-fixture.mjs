// After building the server and staging the client, set GODOT to the executable.
// node tools/three/pan-fixture.mjs [--render] [--shared]
import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { randomUUID } from "node:crypto";
import { once } from "node:events";
import { mkdirSync, mkdtempSync, rmSync } from "node:fs";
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
import { visualChallenge } from "../../dist/server/visual-tasks.js";
import { panScale } from "../../dist/server/pans.js";

const registry = loadContent(), db = createDatabase(":memory:", registry);
const live = new LiveService(db, registry, 10, 5, false, true);
const http = createHttpServer(db, registry, live), realtime = attachRealtime(http, db, live);
const scratch = mkdtempSync(join(tmpdir(), "rro-pan-"));
const shared = process.argv.includes("--shared");
let pulse;
try {
  const { account, sessionToken } = signup(db, registry, {
    username: "fixture_Reese", displayName: "Reese", email: "cook@example.invalid", password: randomUUID() + "Z9!",
  });
  const worker = account.characterId;
  train(db, registry, worker, {
    starter: true, points: 1, strengths: ["dexterity", "dexterity", "luck", "stamina", "intellect"],
    skills: ["cook-fundamental-1"],
  });
  buyStartingCar(db, registry, worker, { walk: true });
  db.prepare("UPDATE style_profiles SET pending=0 WHERE character_id=?").run(worker);
  db.prepare("INSERT INTO career_paths VALUES(?,?)").run(worker, "solo");
  const house = db.prepare("SELECT id,region_id FROM restaurants WHERE is_npc=1 AND build_width>0 ORDER BY id LIMIT 1").get();
  db.prepare("UPDATE characters SET home_region_id=? WHERE id=?").run(house.region_id, worker);
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
    .run(randomUUID(), worker, house.id, house.region_id, "cook", Date.now());
  const shift = live.openShift(house.id, null);
  const parties = db.prepare("SELECT id FROM parties WHERE service_shift_id=?").all(shift.id).map(p => p.id);
  while (parties.length < 4) parties.push(live.createParty(shift.id, "npc", null, 2));
  parties.forEach((id, i) => db.prepare("UPDATE parties SET table_label=? WHERE id=?").run("T" + (4 + i), id));
  // The later assertions inspect unfinished tickets. Use multi-step steaks
  // explicitly, regardless of which dish a synthetic customer first drew.
  const panId = live.createTask(shift.id, "cook-heat-control", parties[0], null, {menuId:"special",unitCents:0}, 110);
  const otherId = live.createTask(shift.id, "cook-heat-control", parties[2], null, {menuId:"tasting",unitCents:0}, 109);
  const thirdId = live.createTask(shift.id, "cook-heat-control", parties[3], null, {menuId:"house",unitCents:0}, 108);
  const prepId = live.createTask(shift.id, "cook-mise-plan", null, null, {menuId:"tasting"}, 108);
  const timedId = live.createTask(shift.id, "cook-heat-control", null, null, {menuId:"special",orderCents:800}, 108);
  const extra = [];
  const checkpoints = [];
  let arranging = shared;
  if (shared) {
    db.prepare("INSERT INTO house_stock(id,restaurant_id,item_id,acquired_at) VALUES(?,?,?,?)")
      .run(randomUUID(),house.id,"cook-four-channel-timer",Date.now());
    // Reese uses the client. Maya is a second authenticated cook, using the
    // same live commands on the same stock range as Reese.
    const { account: maya } = signup(db, registry, {
      username: "fixture_Maya", displayName: "Maya", email: "maya@example.invalid", password: randomUUID() + "Z9!",
    });
    db.prepare("UPDATE characters SET home_region_id=? WHERE id=?").run(house.region_id, maya.characterId);
    db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
      .run(randomUUID(), maya.characterId, house.id, house.region_id, "cook", Date.now());
    live.join(maya, shift.id, {kind:"employee", roleId:"cook"});
    const send = (type, payload) => live.handleCommand(maya,{ id:randomUUID(),shiftId:shift.id,type,payload });
    const range = db.prepare("UPDATE object_instances SET state=? WHERE restaurant_id=? AND definition_id='range'");
    assert.equal(range.run("broken", house.id).changes, 1);
    const sear = () => live.createTask(shift.id, "cook-heat-control", null, null, {}, 88);
    const theirs = Array.from({length: 6}, sear);
    extra.push(...Array.from({length: 4}, sear));
    checkpoints.push(
      ["Repair the range", () => range.run("operational", house.id)],
      ["Maya takes six burners", () => {
        for (const taskId of theirs) {
          send("task.claim", {taskId, visual:true});
          send("kitchen.start", {taskId, phase:0});
          send("kitchen.leave", {taskId, phase:0});
        }
      }],
      ["Maya frees three burners", () => {
        send("floor.check", {spotId:"kitchen"});
        for(let i = 0; i < 128; i++) live.applyMovement(.1);
        for(const taskId of theirs.slice(3)) send("kitchen.turn", {taskId, phase:0});
      }],
      ["Install second range", () => {
        db.prepare(`INSERT INTO object_instances (id,restaurant_id,definition_id,grid_x,grid_y,rotation,placed_at,updated_at)
          VALUES(?,?,'range',20,3,0,?,?)`).run(randomUUID(), house.id, Date.now(), Date.now());
      }],
      ["Inspect the larger kitchen", () => {
        arranging = false;
        setHeat(panId,-2,0);
        setHeat(otherId,-.9,0);
        setHeat(extra[3],-.95,3);
      }],
    );
  }
  // A sensed table competes with the player's own pan for the cue strip.
  live.createTask(shift.id, "server-seat-order", parties[1], null, {
    menuId: "house", quantity: 1, reorderStage: "call", senseRoll: 0, answeredAt: 0,
    calledAt: Date.now() - 82000, respondBy: Date.now() + 38000,
  }, 107);
  const read = id => db.prepare("SELECT * FROM service_tasks WHERE id=?").get(id);
  let warmed = false, scorched = false, resumed = false;
  function setHeat(id, difference, rank) {
    const pan = read(id), context = JSON.parse(pan.context_json);
    const challenge = visualChallenge(pan, context);
    const heat = challenge.target + challenge.tolerance * difference;
    const start = Date.now() - Math.round(heat * panScale(challenge));
    db.prepare(`UPDATE service_tasks SET context_json=json_set(context_json,
      '$.panAt',?,'$.visualSenseRank',?,'$.visualStartedAt',?) WHERE id=?`).run(start, rank, start, id);
  }
  // Verify that a turn receipt may arrive before the next visible recipe.
  const resolve=live.resolveFrame.bind(live);
  live.resolveFrame=(id,packets)=>resolve(id,packets,false);
  pulse = setInterval(() => {
    // This fixture measures occupancy across ten simultaneous pans. Keep
    // them cold while arranging the two cooks, then resume the real clock.
    if (arranging) db.prepare(`UPDATE service_tasks SET context_json=json_set(context_json,'$.panAt',?)
      WHERE service_shift_id=? AND json_extract(context_json,'$.panAt') IS NOT NULL`).run(Date.now(),shift.id);
    // The in-person sample needs all three fixed readings. Hold them while
    // the client takes screenshots and traverses the furnished dining room.
    // Skip minutes of unattended cooking, once. The real focus response
    // must restore all heat even though it predates this client process.
    if (!shared && !resumed && JSON.parse(read(timedId).context_json).panAttended === false) {
      setHeat(timedId, 0, 0);
      resumed = true;
    }
    if (!warmed && read(prepId).state === "claimed") warmed=true;
    if (warmed && !scorched && read(otherId).action_count === 0) {
      setHeat(panId, -2.5, 0);
      setHeat(otherId, 0, 3);
      setHeat(thirdId, -3, 0);
    }
    if (warmed && !scorched && read(otherId).action_count === 1) {
      // Live grill tolerances are narrower than the fixed burn buffer.
      setHeat(panId, 7, 0);
      scorched = true;
    }
    live.expirePans(shift.id);
    // Run six movement ticks per snapshot. Keep the actual route, collision
    // checks and arrival command while leaving time for GPU readback.
    for (let tick = 0; tick < 6; ++tick) live.applyMovement(.075);
    live.emitSnapshot(shift.id);
  }, 75);
  http.listen(0, "127.0.0.1");
  await once(http, "listening");
  const render = process.argv.includes("--render");
  if (render) mkdirSync("run/models", { recursive: true });
  const game = spawn(process.env.GODOT || "godot", [
    ...(render ? ["--resolution", "1600x900", "--position", "4000,4000", "--disable-vsync"] : ["--headless"]),
    "--path", "apps/client-godot", "--log-file", join(scratch, "pan.log"),
    "--script", "../../tools/three/check-pan.gd", "--", shift.id, panId, otherId, timedId, thirdId, prepId, ...extra,
  ], { windowsHide: true, timeout: 45000, env: {
    ...process.env, APPDATA: scratch, LOCALAPPDATA: scratch, HOME: scratch,
    XDG_DATA_HOME: scratch, XDG_CACHE_HOME: scratch, XDG_CONFIG_HOME: scratch,
    RRO_CAREER_TOKEN: sessionToken, RRO_CAREER_URL: "http://127.0.0.1:" + http.address().port,
  } });
  let output = "";
  for (const stream of [game.stdout, game.stderr]) stream.on("data", chunk => {
    output += chunk;
    process.stdout.write(chunk);
    if (checkpoints.length && output.includes(checkpoints[0][0])) {
      checkpoints.shift()[1]();
      live.emitSnapshot(shift.id);
    }
  });
  const [status, signal] = await once(game, "close");
  clearInterval(pulse);
  assert.equal(status, 0, "Godot pan fixture failed " + (signal ?? ""));
  assert.doesNotMatch(output, /SCRIPT ERROR/);
  assert.equal(db.prepare("SELECT COUNT(*) AS n FROM egg_timers").get().n,0);
  if (shared) {
    assert.equal(checkpoints.length, 0);
    assert.match(output, /Verified shared burners/);
    const turns = JSON.parse(read(extra[3]).history_json);
    assert.equal(turns.length, 1);
    assert.equal(turns[0].visual.success, true);
    assert.equal(read(timedId).action_count, 0);
    const ownStarts = db.prepare("SELECT count(*) AS n FROM command_log WHERE character_id=? AND command_type='kitchen.start'").get(worker);
    assert.equal(ownStarts.n, 7);
    console.log("Verified two players shared six slots before a second installed range added six more.");
  } else {
    assert.match(output, /Verified concurrent pans/);
    assert.ok(warmed && scorched && resumed);
    const pan = read(panId);
    assert.equal(pan.phase_index, 1);
    assert.equal(pan.action_count, 1);
    assert.equal(JSON.parse(pan.context_json).panAt, undefined);
    assert.equal(JSON.parse(pan.history_json)[0].visual.outcome, "Burnt");
    assert.equal(JSON.parse(pan.history_json)[0].visual.success, false);
    for (const id of [otherId, timedId]) {
      const turned = read(id);
      assert.equal(turned.phase_index, 1);
      assert.equal(turned.action_count, 1);
      assert.equal(JSON.parse(turned.history_json)[0].visual.success, true);
    }
    assert.equal(read(prepId).action_count, 0);
    // The third pan was still cooking when Godot quit. Disconnecting is
    // itself a failed step, and cannot silently put the pan back on the rail.
    assert.equal(read(thirdId).action_count, 1);
    assert.equal(JSON.parse(read(thirdId).history_json)[0].visual.outcome, "Abandoned");
    const log = db.prepare("SELECT command_type FROM command_log WHERE character_id=? AND command_type LIKE 'kitchen.%' ORDER BY rowid").all(worker);
    assert.deepEqual(log.map(row => row.command_type), ["kitchen.start", "kitchen.leave", "kitchen.focus", "kitchen.turn",
      "kitchen.start", "kitchen.leave", "kitchen.start", "kitchen.leave", "kitchen.start", "kitchen.leave", "kitchen.turn"]);
    console.log("Verified both turn scores, automatic burn, and independent pan histories.");
  }
} finally {
  clearInterval(pulse);
  await realtime.close();
  http.close();
  live.stop();
  db.close();
  rmSync(scratch, { recursive: true, force: true });
}
