// Run after building the server and staging the client. Set GODOT to its executable.
// node tools/three/sense-fixture.mjs [--walk] [--render]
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

const registry=loadContent(), db=createDatabase(":memory:",registry);
const live=new LiveService(db,registry,10,5,false,true);
const http=createHttpServer(db,registry,live), realtime=attachRealtime(http,db,live);
const scratch=mkdtempSync(join(tmpdir(),"rro-sense-"));
const walk=process.argv.includes("--walk");
let pulse;
try {
  const create=name=>signup(db,registry,{
    username:"fixture_"+name,displayName:name,email:name+"@example.invalid",password:randomUUID()+"Z9!"
  });
  const {account:chef,sessionToken}=create("Reese");
  const worker=chef.characterId;
  train(db,registry,worker,{starter:true,points:5,strengths:["palate","composure"],
    skills:["chef-fundamental-1","chef-fundamental-2","chef-cuisine-1","chef-cuisine-2","chef-expo-1"]});
  buyStartingCar(db,registry,worker,{sku:"switchback-rally-hatch-00"});
  db.prepare("UPDATE style_profiles SET pending=0 WHERE character_id=?").run(worker);
  db.prepare("INSERT INTO career_paths VALUES(?,?)").run(worker,"solo");
  const house=db.prepare("SELECT id,region_id FROM restaurants WHERE is_npc=1 AND build_width>0 ORDER BY id LIMIT 1").get();
  db.prepare("UPDATE characters SET home_region_id=? WHERE id=?").run(house.region_id,worker);
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
    .run(randomUUID(),worker,house.id,house.region_id,"chef",Date.now());
  const shift=live.openShift(house.id,null);
  // Fast-forward one NPC to delivery. Let the real service code generate the follow-up.
  const party=db.prepare("SELECT id FROM parties WHERE service_shift_id=? LIMIT 1").get(shift.id)?.id
    ?? live.createParty(shift.id,"npc",null,2);
  let label=5;
  for(const other of db.prepare("SELECT id FROM parties WHERE service_shift_id=? AND id<>?").all(shift.id,party))
    db.prepare("UPDATE parties SET table_label=? WHERE id=?").run("T"+label++,other.id);
  db.prepare("UPDATE service_tasks SET state='completed' WHERE party_id=?").run(party);
  db.prepare(`UPDATE parties SET traits_json='["high-touch"]',table_label='T4',service_phase='server-delivery-seat-match'
    WHERE id=?`).run(party);
  live.advanceParty(party,"server-delivery-seat-match");
  const call=()=>db.prepare(`SELECT * FROM service_tasks WHERE party_id=? AND json_extract(context_json,'$.reorderStage')='call'`).get(party);
  const taskId=call().id;
  function setRoll(roll){
    db.prepare(`UPDATE service_tasks SET context_json=json_set(json_remove(context_json,'$.senseSalt'),'$.senseRoll',?) WHERE id=?`)
      .run(roll,taskId);
  }
  setRoll(100);
  assert.ok(!live.view(live.snapshot(shift.id),worker).tasks.some(t=>t.id===taskId));
  let revealed=false;
  pulse=setInterval(()=>{
    if(walk)live.applyMovement(.1);
    live.emitSnapshot(shift.id);
  },walk?100:200);
  http.listen(0,"127.0.0.1");
  await once(http,"listening");
  const render=process.argv.includes("--render");
  if(render)mkdirSync("run/models",{recursive:true});
  const game=spawn(process.env.GODOT || "godot",[
    ...(render?["--resolution","1600x900","--position","4000,4000","--disable-vsync"]:["--headless"]),
    "--path","apps/client-godot","--log-file",join(scratch,"sense.log"),
    "--script","../../tools/three/check-sense.gd","--",shift.id,taskId,...(walk?["--walk",party]:[])
  ],{windowsHide:true,timeout:40000,env:{...process.env,APPDATA:scratch,LOCALAPPDATA:scratch,
    HOME:scratch,XDG_DATA_HOME:scratch,XDG_CACHE_HOME:scratch,XDG_CONFIG_HOME:scratch,
    RRO_CAREER_TOKEN:sessionToken,RRO_CAREER_URL:"http://127.0.0.1:"+http.address().port}});
  let output="";
  for(const stream of [game.stdout,game.stderr])stream.on("data",chunk=>{
    output+=chunk;
    process.stdout.write(chunk);
    // Reveal only once the live client has verified both its snapshot and queue.
    if(!walk && !revealed && output.includes("Verified hidden call")){
      revealed=true;
      setRoll(0);
      live.emitSnapshot(shift.id);
    }
  });
  const [status,signal]=await once(game,"close");
  clearInterval(pulse);
  assert.equal(status,0,"Godot sense fixture failed "+(signal??""));
  assert.doesNotMatch(output,/SCRIPT ERROR/);
  assert.equal(revealed,!walk);
  assert.match(output,walk?/Verified manual checks/:/Verified spotted call/);
  const task=call(), context=JSON.parse(task.context_json);
  assert.ok(context.answeredAt>0);
  assert.equal(task.state,"open");
  assert.equal(task.claimed_by_character_id,null);
  assert.equal(task.phase_index,0);
  assert.equal(task.due_at,context.answeredAt+75000);
  if(walk){
    assert.equal(context.senseRoll,100);
    const claims=db.prepare("SELECT count(*) AS n FROM service_tasks WHERE service_shift_id=? AND claimed_by_character_id=?")
      .get(shift.id,worker).n;
    assert.equal(claims,0);
  }
  console.log("Verified the answered ticket remains available with its original execution time.");
} finally {
  clearInterval(pulse);
  await realtime.close();
  http.close();
  live.stop();
  db.close();
  rmSync(scratch,{recursive:true,force:true});
}
