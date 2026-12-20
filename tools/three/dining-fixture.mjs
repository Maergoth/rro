// A disposable server drives real Godot clicks. Stage completed crew work
// between guest choices. The shift test independently clocks the jobs.
import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { randomUUID } from "node:crypto";
import { once } from "node:events";
import { writeFileSync,existsSync, mkdirSync, mkdtempSync, rmSync } from "node:fs";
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
import { actionReport } from "./hitch-report.mjs";
const registry=loadContent();
const automatic=process.argv.includes("--automatic");
const db=createDatabase(":memory:",registry);
const live=LiveService.career(db,registry);
const http=createHttpServer(db,registry,live),realtime=attachRealtime(http,db,live);
const scratch=mkdtempSync(join(tmpdir(),"rro-dining-"));
let pulse;
try{
    const create = name => signup(db, registry, {
      username: "fixture_" + name, displayName: name, email: name + "@example.invalid", password: randomUUID() + "Z9!",
    });
    const { account: guest, sessionToken } = create("Avery");
    const id = guest.characterId;
    db.prepare("INSERT INTO households(character_id,phone,provisions) VALUES(?,1,?)").run(id,JSON.stringify({lots:[]}));
    train(db, registry, id, {
      starter: true, points: 1, strengths: ["intellect", "intellect", "luck", "intellect", "intellect"],
      skills: ["chef-expo-1"],
    });
    buyStartingCar(db, registry, id, {bike:true});
    db.prepare("UPDATE style_profiles SET pending=0 WHERE character_id=?").run(id);
    const venue=live.listRestaurants("us-mid-atlantic").find(r=>r.isNpc);
    // Keep the paper menu deterministic for the soda and steak selections.
    db.prepare(`INSERT INTO restaurant_menus(restaurant_id,mains_json,board_json) VALUES(?,?,?)
      ON CONFLICT(restaurant_id) DO UPDATE SET mains_json=excluded.mains_json,board_json=excluded.board_json`)
      .run(venue.id,'["house","special","tasting"]',JSON.stringify({variations:{},prices:{house:0,soda:100}}));
    db.prepare("UPDATE characters SET home_region_id=? WHERE id=?").run("us-mid-atlantic",id);
    db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
      .run(randomUUID(),id,venue.id,"us-mid-atlantic","server",Date.now());
    // The stockroom can legitimately sell out during the mid-service seed.
    db.prepare("INSERT INTO protein_lots(restaurant_id,protein,thickness,portions,unit_cents,drawer_qty) VALUES(?,'steak',0,80,125,4)").run(venue.id);
    const shiftId=live.visitNpc(venue.id,guest).id;
    const {partyId}=live.join(guest,shiftId,{kind:"guest",partySize:1});
    const state=()=>live.view(live.snapshot(shiftId),id).visit;
    const complete=()=>{
      const task=db.prepare("SELECT * FROM service_tasks WHERE party_id=? AND state='open' ORDER BY rowid LIMIT 1").get(partyId);
      assert.ok(task);
      db.prepare("UPDATE service_tasks SET state='completed',completed_at=? WHERE id=?").run(Date.now(),task.id);
      live.finishTask(task,registry.activityById.get(task.activity_id),null,92);
      live.emitSnapshot(shiftId);
    };
    complete();
    assert.equal(state().stage,"drink");
    const marker=join(scratch,"order");
    live.on("error",console.error);
    let sent=false,served=false,servedMeal;
    pulse=setInterval(()=>{
      if(existsSync(marker+".leave")){
        if(!servedMeal){
          servedMeal=state().lines;
          writeFileSync(marker+".saved","ok");
        }
        return;
      }
      // This fixture advances work by hand. Keep ordinary floor snapshots
      // moving so the server actually walks to the guest between courses.
      if(automatic && !sent && existsSync(marker+".expire") && state().stage==="drink")
        live.automaticOrders(shiftId,state().orderUntil);
      live.emitSnapshot(shiftId);
      if(!served && existsSync(marker+".plate")){
        served=true;
        const lines=state().lines;
        Object.assign(lines[1],{delivered:true,deliveredAt:Date.now()});
        db.prepare("UPDATE dining_visits SET lines_json=?,stage='eating',revision=revision+1 WHERE party_id=?").run(JSON.stringify(lines),partyId);
      }
      if(!sent && existsSync(marker)){
        sent=true;
        assert.equal(state().lines[0].course,"drink");
        assert.ok(state().lines[0].priceCents>0);
        complete();complete();complete();
        assert.equal(state().lines[0].delivered,true);
      }
    },150);
    http.listen(0, "127.0.0.1");
    await once(http, "listening");
    const render = process.argv.includes("--render");
    if (render) mkdirSync("run/models", { recursive: true });
    const game = spawn(process.env.GODOT || "godot", [
      ...(render ? ["--resolution", "1600x900", "--position", "5500,5500","--max-fps","60"] : ["--headless"]),
      "--path", "apps/client-godot", "--log-file", join(scratch, "guest.log"),
      "--script", "../../tools/three/check-dining.gd", "--", shiftId,...(automatic?["automatic"]:[]),
    ], { windowsHide: true, timeout: 65000, env: {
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
    assert.ok(servedMeal,"missing receipt before exit");
    assert.equal(servedMeal.length,2);
    assert.equal(db.prepare("SELECT COUNT(*) AS n FROM shift_presences WHERE character_id=? AND left_at IS NULL").get(id).n,0);
    const steak=servedMeal[1];
    assert.equal(steak.bites,1);
    assert.equal(steak.course,"main");
    assert.equal(steak.temperature,"medium-rare");
    assert.deepEqual(steak.modifiers,["garlic-butter"]);
    assert.equal(steak.side,"potatoes");
    assert.deepEqual(steak.sideModifiers,["chives"]);
    console.log("Verified user choices, hand delivery and billed meal",servedMeal.map(l=>l.label));
    const timing=actionReport(join(scratch,"Godot","app_userdata","Rush & Revenue Online","logs","action-latency.jsonl"));
    if(timing)console.log(timing);
  } finally {
    clearInterval(pulse);
    await realtime.close();
    http.close();
    live.stop();
    db.close();
    rmSync(scratch, { recursive: true, force: true });
  }
