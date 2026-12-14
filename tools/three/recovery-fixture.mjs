// Run after building the server and staging Godot. Set GODOT to the binary.
// node tools/three/recovery-fixture.mjs [--render] [--manager]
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

const registry = loadContent(), db = createDatabase(":memory:",registry);
const live = new LiveService(db,registry,10,5,false,true);
const http = createHttpServer(db,registry,live);
const realtime = attachRealtime(http,db,live);
const scratch = mkdtempSync(join(tmpdir(),"rro-recovery-"));
try {
  const {account,sessionToken} = signup(db,registry,{
    username:"recovery_test", displayName:"Ellis", email:"recovery@example.invalid", password:randomUUID()+"Z9!"
  });
  const worker = account.characterId;
  train(db,registry,worker,{starter:true,points:1,strengths:["intellect","luck","intellect","charisma","stamina"],
    skills:["manager-flow-1"]});
  buyStartingCar(db,registry,worker,{bike:true});
  db.prepare("UPDATE style_profiles SET pending=0 WHERE character_id=?").run(worker);
  db.prepare("INSERT INTO career_paths VALUES(?,?)").run(worker,"solo");
  const house = db.prepare("SELECT id,region_id FROM restaurants WHERE is_npc=1 AND build_width>0 ORDER BY id LIMIT 1").get();
  db.prepare("UPDATE characters SET home_region_id=? WHERE id=?").run(house.region_id,worker);
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
    .run(randomUUID(),worker,house.id,house.region_id,"manager",Date.now());
  const shift = live.openShift(house.id,null).id;
  const manager=process.argv.includes("--manager");
  if(manager)db.prepare("INSERT INTO station_soil(restaurant_id,station,uses,label) VALUES(?,?,?,?)")
    .run(house.id,"prep",3,"Prep counter");
  const party = db.prepare("SELECT id FROM parties WHERE service_shift_id=? ORDER BY rowid LIMIT 1").get(shift).id;
  db.prepare("UPDATE parties SET table_label='T7',satisfaction=56 WHERE id=?").run(party);
  for (const fact of ["Late order","Missed refill"]) {
    db.prepare(`INSERT INTO review_evidence (id,service_shift_id,party_id,dimension,delta,fact,created_at)
      VALUES(?,?,?,'service',-7,?,?)`).run(randomUUID(),shift,party,fact,Date.now());
  }
  // Give even a slow renderer time to inspect the same complaint before the
  // host NPC advances this table. Other customers keep receiving service.
  db.prepare("UPDATE service_tasks SET created_at=?,due_at=? WHERE party_id=?").run(Date.now()+60000,Date.now()+135000,party);
  const treasury = () => db.prepare("SELECT treasury_cents FROM restaurants WHERE id=?").get(house.id).treasury_cents;
  const wallet = () => db.prepare("SELECT cash_cents FROM characters WHERE id=?").get(worker).cash_cents;
  const before = treasury(), personal = wallet();
  let preview;
  http.prependListener("request",req=>{
    if (req.url==="/v1/shifts?fixture=recovery-preview") {
      preview={ money:treasury(), count:db.prepare("SELECT COUNT(*) n FROM service_recoveries").get().n };
    }
  });
  http.listen(0,"127.0.0.1");
  await once(http,"listening");
  live.start(false);
  const render = process.argv.includes("--render");
  if(render)mkdirSync("run/models",{recursive:true});
  const game = spawn(process.env.GODOT || "godot",[
    ...(render?["--resolution","1600x900","--position","4000,4000","--disable-vsync"]:["--headless"]),
    "--path","apps/client-godot","--log-file",join(scratch,"recovery.log"),
    "--script","../../tools/three/check-recovery.gd","--",shift,party,...(manager?["manager"]:[])
  ],{windowsHide:true,timeout:manager?65000:40000,env:{...process.env,APPDATA:scratch,LOCALAPPDATA:scratch,
    HOME:scratch,XDG_DATA_HOME:scratch,XDG_CACHE_HOME:scratch,XDG_CONFIG_HOME:scratch,
    RRO_CAREER_TOKEN:sessionToken,RRO_CAREER_URL:"http://127.0.0.1:"+http.address().port}});
  let output = "";
  for(const stream of [game.stdout,game.stderr])stream.on("data",chunk=>{output+=chunk;process.stdout.write(chunk);});
  const [status,signal] = await once(game,"close");
  assert.equal(status,0,"Godot manager recovery failed "+(signal??""));
  assert.doesNotMatch(output,/SCRIPT ERROR/);
  assert.match(output,/Verified manager recovery/);
  assert.deepEqual(preview,{money:before,count:0},"Opening and choosing an offer must not spend money");
  assert.equal(treasury(),before-1200);
  assert.equal(wallet(),personal);
  const receipt = db.prepare("SELECT * FROM service_recoveries WHERE party_id=?").get(party);
  assert.equal(receipt.character_id,worker);
  assert.equal(receipt.choice,"dish");
  assert.equal(receipt.offset,3);
  const costs = db.prepare("SELECT amount_cents FROM ledger_entries WHERE reference_id=? AND category='service-recovery'").all(shift);
  assert.deepEqual(costs.map(entry=>entry.amount_cents),[-1200]);
  assert.equal(db.prepare("SELECT SUM(delta) n FROM review_evidence WHERE party_id=? AND dimension='service'").get(party).n,-11);
  const commands = db.prepare("SELECT command_type FROM command_log WHERE character_id=? ORDER BY rowid").all(worker);
  assert.match(output,/Verified voluntary cover request and cancel/);
  const walkthrough=manager?["manager.assign","manager.assign","manager.inspect","manager.visit"]:[];
  assert.deepEqual(commands.map(row=>row.command_type),["manager.call","manager.call",...walkthrough,"manager.recover"],"Guest care must never auto-start another activity");
  if(manager){
    assert.match(output,/Verified manager coverage, walkthrough and visit/);
    assert.equal(db.prepare("SELECT count(*) n FROM duty_slots WHERE service_shift_id=? AND cover_role IS NOT NULL").get(shift).n,0);
    assert.equal(db.prepare(`SELECT count(*) n FROM service_tasks WHERE service_shift_id=?
      AND activity_id='dishwasher-clean-inspection' AND json_extract(context_json,'$.surface')='prep'`).get(shift).n,1);
  }
  console.log("Verified one $12 restaurant expense, unchanged manager cash and three points of service recovery.");
} finally {
  await realtime.close();
  http.close();
  live.stop();
  db.close();
  rmSync(scratch,{recursive:true,force:true});
}
