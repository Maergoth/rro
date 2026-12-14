// Isolated authenticated client, real wash receipts and practice submissions.
import assert from "node:assert/strict";
import {spawn} from "node:child_process";
import {randomUUID} from "node:crypto";
import {once} from "node:events";
import {mkdirSync,mkdtempSync,rmSync} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";
import {signup} from "../../dist/server/auth.js";
import {loadContent} from "../../dist/server/content.js";
import {createDatabase} from "../../dist/server/database.js";
import {createHttpServer} from "../../dist/server/http-server.js";
import {LiveService} from "../../dist/server/live-service.js";
import {attachRealtime} from "../../dist/server/realtime.js";
import {addCovers} from "../../dist/server/cleanup.js";
import {useStation} from "../../dist/server/sanitation.js";
import {train} from "../../dist/server/training.js";
import {buyStartingCar} from "../../dist/server/starting-car.js";

const reg=loadContent(),db=createDatabase(":memory:",reg);
const live=new LiveService(db,reg,1,1,false,true);
const http=createHttpServer(db,reg,live);
const realtime=attachRealtime(http,db,live);
const scratch=mkdtempSync(join(tmpdir(),"rro-wash-"));
try {
  const {account,sessionToken}=signup(db,reg,{username:"wash_station",displayName:"Riley",email:"wash@example.invalid",password:randomUUID()+"Z9!"});
  const worker=account.characterId;
  train(db,reg,worker,{starter:true,points:1,strengths:["intellect","charisma","dexterity","luck","stamina"],
    skills:["server-timing-1"]});
  buyStartingCar(db,reg,worker,{walk:true});
  db.prepare("UPDATE style_profiles SET pending=0 WHERE character_id=?").run(worker);
  db.prepare("INSERT INTO career_paths VALUES(?,?)").run(worker,"solo");
  const house=db.prepare("SELECT id,region_id FROM restaurants WHERE is_npc=1 AND build_width>0 ORDER BY id LIMIT 1").get();
  db.prepare("UPDATE characters SET home_region_id=? WHERE id=?").run(house.region_id,worker);
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
    .run(randomUUID(),worker,house.id,house.region_id,"dishwasher",Date.now());
  const shift=live.openShift(house.id,null).id;
  live.simulateNpc=()=>{};
  db.prepare("UPDATE service_shifts SET seating_limit=0 WHERE id=?").run(shift);
  addCovers(db,shift,3);
  live.refillCleanup(shift);
  useStation(db,house.id,"prep",live.offerWipe(shift),60);
  live.start(false);
  http.listen(0,"127.0.0.1");
  await once(http,"listening");
  const render=process.argv.includes("--render");
  mkdirSync("run/models",{recursive:true});
  const game=spawn(process.env.GODOT || "godot",[
    ...(process.argv.includes("--verbose")?["--verbose"]:[]),
    ...(render?["--resolution","1600x900","--position","5000,5000","--disable-vsync","--audio-driver","Dummy"]:["--headless"]),
    "--path","apps/client-godot","--log-file",join(scratch,"wash.log"),
    "--script","../../tools/three/check-wash.gd","--",shift
  ],{windowsHide:true,timeout:48000,env:{...process.env,APPDATA:scratch,LOCALAPPDATA:scratch,
    HOME:scratch,XDG_DATA_HOME:scratch,XDG_CACHE_HOME:scratch,XDG_CONFIG_HOME:scratch,
    RRO_CAREER_TOKEN:sessionToken,RRO_CAREER_URL:"http://127.0.0.1:"+http.address().port}});
  let output="";
  for(const stream of [game.stdout,game.stderr])stream.on("data",chunk=>{output+=chunk;process.stdout.write(chunk)});
  const [status,signal]=await once(game,"close");
  assert.equal(status,0,"Godot wash fixture failed "+(signal??""));
  assert.doesNotMatch(output,/SCRIPT ERROR/);
  assert.match(output,/Verified wash/);
  assert.equal(live.snapshot(shift).cleanup.dishes,0);
  const result=db.prepare("SELECT action_count FROM service_tasks WHERE service_shift_id=? AND activity_id='dishwasher-rack-geometry' AND state='completed'").get(shift);
  assert.equal(result.action_count,4);
}finally{
  await realtime.close();
  http.close();
  live.stop();
  db.close();
  rmSync(scratch,{recursive:true,force:true});
}
