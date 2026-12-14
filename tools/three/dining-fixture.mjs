// A disposable server drives real Godot clicks. Stage completed crew work
// between guest choices. The shift test independently clocks the jobs.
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
const registry=loadContent();
const db=createDatabase(":memory:",registry);
const live=new LiveService(db,registry,10,5,false,true,true);
const http=createHttpServer(db,registry,live),realtime=attachRealtime(http,db,live);
const scratch=mkdtempSync(join(tmpdir(),"rro-dining-"));
let pulse;
try{
    const create = name => signup(db, registry, {
      username: "fixture_" + name, displayName: name, email: name + "@example.invalid", password: randomUUID() + "Z9!",
    });
    const { account: guest, sessionToken } = create("Avery");
    const id = guest.characterId;
    train(db, registry, id, {
      starter: true, points: 1, strengths: ["intellect", "intellect", "luck", "intellect", "intellect"],
      skills: ["chef-expo-1"],
    });
    buyStartingCar(db, registry, id, {walk:true});
    db.prepare("UPDATE style_profiles SET pending=0 WHERE character_id=?").run(id);
    const venue=live.listRestaurants("us-mid-atlantic").find(r=>r.isNpc);
    db.prepare("UPDATE characters SET home_region_id=? WHERE id=?").run("us-mid-atlantic",id);
    db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
      .run(randomUUID(),id,venue.id,"us-mid-atlantic","server",Date.now());
    const shiftId=live.visitNpc(venue.id,guest).id;
    const {partyId}=live.join(guest,shiftId,{kind:"guest",partySize:1});
    const state=()=>live.view(live.snapshot(shiftId),id).visit;
    const complete=()=>{
      const task=db.prepare("SELECT * FROM service_tasks WHERE party_id=? AND state='open' ORDER BY rowid LIMIT 1").get(partyId);
      assert.ok(task);
      db.prepare("UPDATE service_tasks SET state='completed',completed_at=? WHERE id=?").run(Date.now(),task.id);
      live.finishTask(task,registry.activityById.get(task.activity_id),null,92,false);
      live.emitSnapshot(shiftId);
    };
    complete();
    assert.equal(state().stage,"drink");
    const marker=join(scratch,"order");
    live.on("error",console.error);
    let sent=false;
    pulse=setInterval(()=>{
      if(!sent && existsSync(marker)){
        sent=true;
        assert.equal(state().lines[0].course,"drink");
        complete();complete();complete();
        assert.equal(state().lines[0].delivered,true);
      }
    },150);
    http.listen(0, "127.0.0.1");
    await once(http, "listening");
    const render = process.argv.includes("--render");
    if (render) mkdirSync("run/models", { recursive: true });
    const game = spawn(process.env.GODOT || "godot", [
      ...(render ? ["--resolution", "1600x900", "--position", "4000,4000", "--disable-vsync"] : ["--headless"]),
      "--path", "apps/client-godot", "--log-file", join(scratch, "guest.log"),
      "--script", "../../tools/three/check-dining.gd", "--", shiftId,
    ], { windowsHide: true, timeout: 40000, env: {
      ...process.env, APPDATA: scratch, LOCALAPPDATA: scratch, HOME: scratch,
      XDG_DATA_HOME: scratch, XDG_CACHE_HOME: scratch, XDG_CONFIG_HOME: scratch,
      RRO_GUEST_MARKER: marker, RRO_CAREER_TOKEN: sessionToken, RRO_CAREER_URL: "http://127.0.0.1:" + http.address().port,
    } });
    let output = "";
    for (const stream of [game.stdout, game.stderr]) stream.on("data", chunk => { output += chunk; process.stdout.write(chunk); });
    const [status, signal] = await once(game, "close");
    clearInterval(pulse);

    assert.equal(status,0);
    assert.doesNotMatch(output,/SCRIPT ERROR|ERROR:(?! Failed to read the root certificate)/);
    assert.equal(state().lines.length,2);
    const steak=state().lines[1];
    assert.equal(steak.course,"main");
    assert.equal(steak.temperature,"medium-rare");
    assert.deepEqual(steak.modifiers,["garlic-butter"]);
    assert.equal(steak.side,"potatoes");
    assert.deepEqual(steak.sideModifiers,["chives"]);
    console.log("Verified user choices, hand delivery and billed meal",state().lines.map(l=>l.label));
  } finally {
    clearInterval(pulse);
    await realtime.close();
    http.close();
    live.stop();
    db.close();
    rmSync(scratch, { recursive: true, force: true });
  }
