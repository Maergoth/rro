// node tools/three/closing-fixture.mjs after building the server and staging Godot.
// Set GODOT to a local Godot 4.4+ binary. Add --render to capture both stages.
import assert from "node:assert/strict";
import {spawn} from "node:child_process";
import {randomUUID} from "node:crypto";
import {once} from "node:events";
import {mkdirSync,mkdtempSync,rmSync} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";
import {setTimeout as sleep} from "node:timers/promises";
import {signup} from "../../dist/server/auth.js";
import {loadContent} from "../../dist/server/content.js";
import {createDatabase,transaction} from "../../dist/server/database.js";
import {createHttpServer} from "../../dist/server/http-server.js";
import {LiveService} from "../../dist/server/live-service.js";
import {attachRealtime} from "../../dist/server/realtime.js";
import {addCovers} from "../../dist/server/cleanup.js";
import {train} from "../../dist/server/training.js";
import {buyStartingCar} from "../../dist/server/starting-car.js";

const reg=loadContent(),db=createDatabase(":memory:",reg);
const mixed=process.argv.includes("--mixed");
const live=new LiveService(db,reg,10,5);
const http=createHttpServer(db,reg,live);
const realtime=attachRealtime(http,db,live);
const scratch=mkdtempSync(join(tmpdir(),"rro-closing-"));
try {
  const {account,sessionToken}=signup(db,reg,{username:"closing_test",displayName:"Riley",email:"closing@example.invalid",password:randomUUID()+"Z9!"});
  const worker=account.characterId;
  train(db,reg,worker,{starter:true,points:1,strengths:["intellect","charisma","dexterity","luck","stamina"],
    skills:["server-timing-1"]});
  buyStartingCar(db,reg,worker,{bike:true});
  db.prepare("UPDATE style_profiles SET pending=0 WHERE character_id=?").run(worker);
  db.prepare("INSERT INTO career_paths VALUES(?,?)").run(worker,"solo");
  const house=db.prepare("SELECT id,region_id FROM restaurants WHERE is_npc=1 AND build_width>0 ORDER BY id LIMIT 1").get();
  db.prepare("UPDATE characters SET home_region_id=? WHERE id=?").run(house.region_id,worker);
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
    .run(randomUUID(),worker,house.id,house.region_id,"server",Date.now());
  const shift=live.openShift(house.id,null).id;
  // A seated party creates no dirty plates. Simulate delivered covers
  // and a final guest reporting a clog through the host.
  assert.equal(db.prepare("SELECT dishes FROM shift_cleanup WHERE shift_id=?").get(shift).dishes,0);
  addCovers(db,shift,64);
  live.refillCleanup(shift,db.prepare("SELECT id FROM parties WHERE service_shift_id=? LIMIT 1").get(shift).id);
  // Keep the fixture's mess in place while the first client loads its
  // models. The station worker would otherwise clear it before first paint.
  const advanceNPC=live.simulateNpc.bind(live);
  live.simulateNpc=()=>{};
  live.start(false);
  // Use an ordinary list request as a synchronization point so a slow renderer
  // cannot miss the open shift. Only this isolated process advances last call.
  let lastCall=0;
  http.prependListener("request",req=>{
    if(req.url!=="/v1/shifts?fixture=last-call" || lastCall)return;
    live.simulateNpc=advanceNPC;
    lastCall=Date.now();
    transaction(db,()=>{
      // Leave one small batch. The normal closing tick builds its ticket.
      db.prepare("UPDATE shift_cleanup SET dishes=?,pans=?,trash=0,spills=0,maintenance=0 WHERE shift_id=?").run(mixed?11:2,mixed?3:0,shift);
      db.prepare(`UPDATE service_tasks SET state='expired' WHERE service_shift_id=? AND state='open'
        AND json_extract(context_json,'$.cleanup') IS NOT NULL`).run(shift);
      db.prepare("UPDATE service_shifts SET closes_at=? WHERE id=?").run(lastCall,shift);
    });
  });
  http.listen(0,"127.0.0.1");
  await once(http,"listening");
  const render=process.argv.includes("--render");
  if(render)mkdirSync("run/models",{recursive:true});
  const game=spawn(process.env.GODOT || "godot",[
    ...(process.argv.includes("--verbose")?["--verbose"]:[]),
    ...(render?["--resolution","1600x900","--position","4000,4000","--disable-vsync"]:["--headless"]),
    "--path","apps/client-godot","--log-file",join(scratch,"closing.log"),
    "--script","../../tools/three/check-closing.gd","--",shift,...(mixed?["mixed"]:[])
  ],{windowsHide:true,timeout:40000,env:{...process.env,APPDATA:scratch,LOCALAPPDATA:scratch,
    HOME:scratch,XDG_DATA_HOME:scratch,XDG_CACHE_HOME:scratch,XDG_CONFIG_HOME:scratch,
    RRO_CAREER_TOKEN:sessionToken,RRO_CAREER_URL:"http://127.0.0.1:"+http.address().port}});
  let output="";
  for(const stream of [game.stdout,game.stderr])stream.on("data",chunk=>{output+=chunk;process.stdout.write(chunk);});
  const [status,signal]=await once(game,"close");
  assert.equal(status,0,"Godot closing fixture failed "+(signal??""));
  assert.doesNotMatch(output,/SCRIPT ERROR/);
  assert.match(output,/Verified cleanup and clock out/);
  assert.ok(lastCall,"Client did not reach last call");
  const readShift=db.prepare("SELECT state,closed_at FROM service_shifts WHERE id=?");
  for(let i=0;i<60 && readShift.get(shift).state!=="closed";i++)await sleep(50);
  const presence=db.prepare("SELECT role_id,left_at FROM shift_presences WHERE service_shift_id=? AND character_id=?").get(shift,worker);
  assert.equal(presence.role_id,"server");
  assert.ok(presence.left_at>lastCall,"Clock out must follow the last order");
  assert.equal(readShift.get(shift).closed_at,presence.left_at,"No unfinished batch should require relief");
  const covered=db.prepare(`SELECT activity_id,action_count FROM service_tasks WHERE service_shift_id=?
    AND owner_role_id='dishwasher' AND state='completed' AND claimed_by_character_id=?
    AND completed_at>=? AND json_extract(context_json,'$.cleanup')='dishes'
    AND json_extract(context_json,'$.offRole')=1`).all(shift,worker,lastCall);
  assert.equal(covered.length,mixed?2:1);
  for(const entry of covered)assert.equal(entry.action_count,entry.activity_id==="dishwasher-rack-geometry"?2:3);
  const overtime=presence.left_at-lastCall;
  assert.equal(db.prepare("SELECT labor_ms FROM shift_cleanup WHERE shift_id=?").get(shift).labor_ms,overtime);
  const charges=db.prepare(`SELECT category,amount_cents FROM ledger_entries WHERE reference_id=?
    AND category IN ('closing-facility','closing-labor') ORDER BY category`).all(shift);
  assert.deepEqual(charges.map(c=>[c.category,c.amount_cents]),[
    ["closing-facility",-Math.round(overtime*200/60000)],["closing-labor",-Math.round(overtime*100/60000)]]);
  console.log("Verified dishwasher cover and both closing charges exactly once.",{tickets:covered.length,overtimeMs:overtime});
} finally {
  await realtime.close();
  http.close();
  live.stop();
  db.close();
  rmSync(scratch,{recursive:true,force:true});
}
