// Fresh in-memory employer, normal 1 Hz connection and a second claim on the same order.
// Fast-forward prep, seating, drink service and menu browsing between conversations.
import assert from "node:assert/strict";
import {spawn} from "node:child_process";
import {randomUUID} from "node:crypto";
import {once} from "node:events";
import {mkdtempSync,rmSync} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";
import {signup} from "../../dist/server/auth.js";
import {loadContent} from "../../dist/server/content.js";
import {createDatabase} from "../../dist/server/database.js";
import {createHttpServer} from "../../dist/server/http-server.js";
import {LiveService} from "../../dist/server/live-service.js";
import {attachRealtime} from "../../dist/server/realtime.js";
import {train} from "../../dist/server/training.js";
import {buyStartingCar} from "../../dist/server/starting-car.js";

const reg=loadContent(),db=createDatabase(":memory:",reg);
const live=new LiveService(db,reg,1,5,false,true);
const http=createHttpServer(db,reg,live),ws=attachRealtime(http,db,live);
const scratch=mkdtempSync(join(tmpdir(),"rro-conversation-"));
let waits;
try{
  const {account,sessionToken}=signup(db,reg,{username:"talk_qa",displayName:"Sam",email:"talk@example.invalid",password:randomUUID()+"Z9!"});
  const id=account.characterId,region="us-mid-atlantic";
  train(db,reg,id,{starter:true,points:1,strengths:["dexterity","dexterity","luck","stamina","intellect"],skills:["cook-fundamental-1"]});
  buyStartingCar(db,reg,id,{bike:true});
  db.prepare("INSERT INTO households(character_id,phone,provisions) VALUES(?,1,'{}')").run(id);
  db.prepare("UPDATE style_profiles SET pending=0 WHERE character_id=?").run(id);
  db.prepare("INSERT INTO career_paths VALUES(?,?)").run(id,"solo");
  db.prepare("UPDATE characters SET home_region_id=? WHERE id=?").run(region,id);
  const house=db.prepare("SELECT id FROM restaurants WHERE region_id=? AND is_npc=1 AND build_width>0 ORDER BY id LIMIT 1").get(region).id;
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
    .run(randomUUID(),id,house,region,"server",Date.now());
  live.start(false);
  const shift=live.openShift(house,account).id;
  let started=false;
  waits=setInterval(()=>{
    if(!started && db.prepare("SELECT 1 FROM shift_presences WHERE service_shift_id=?").get(shift)){
      db.prepare("UPDATE service_shifts SET opened_at=opened_at-300000 WHERE id=?").run(shift);
      // One diner orders one main and one side in the two-phase example below.
      db.prepare("UPDATE opening_line SET size=1,admit_at=admit_at-300000,arrived_at=arrived_at-300000 WHERE shift_id=?").run(shift);
      started=true;
    }
    const now=Date.now();
    // This flow checks the first main and a second claim. The paired starter
    // is exercised with two cooks in the separate timed menu test.
    db.prepare(`UPDATE party_orders SET guest_voice=json_set(guest_voice,'$.plan.starter','','$.plan.pair',json('false'))
      WHERE party_id IN (SELECT id FROM parties WHERE state='waiting') AND guest_voice IS NOT NULL`).run();
    // Both pouring and walking the glass to the table reserve first refusal
    // for the player. This fixture only plays the conversations.
    db.prepare(`UPDATE service_tasks SET created_at=? WHERE state='open' AND created_at>? AND
      (activity_id='server-beverage-discovery' OR
      (activity_id='server-delivery-seat-match' AND json_extract(context_json,'$.drinkOnly')=1))`).run(now-16000,now-16000);
    if(db.prepare(`SELECT 1 FROM service_tasks WHERE service_shift_id=? AND state='open' AND
      (activity_id IN ('host-busser-arrival-dialogue','server-beverage-discovery') OR
      (activity_id='server-delivery-seat-match' AND json_extract(context_json,'$.drinkOnly')=1))`).get(shift))
      live.simulateNpc(shift);
    db.prepare("UPDATE service_tasks SET due_at=due_at-created_at+?,created_at=? WHERE activity_id='server-seat-order' AND state='dining' AND created_at>?").run(now,now,now);
  },200);
  http.listen(0,"127.0.0.1");
  await once(http,"listening");
  const game=spawn(process.env.GODOT||"godot",[
    "--headless",...(process.argv.includes("--verbose")?["--verbose"]:[]),"--path","apps/client-godot","--log-file",join(scratch,"check.log"),"--script","../../tools/three/check-conversation.gd"
  ],{windowsHide:true,timeout:105000,env:{...process.env,APPDATA:scratch,LOCALAPPDATA:scratch,HOME:scratch,
    XDG_DATA_HOME:scratch,XDG_CACHE_HOME:scratch,XDG_CONFIG_HOME:scratch,RRO_CAREER_TOKEN:sessionToken,
    RRO_CAREER_URL:"http://127.0.0.1:"+http.address().port}});
  let output="";
  for(const stream of [game.stdout,game.stderr])stream.on("data",chunk=>{output+=chunk; if(!process.argv.includes("--verbose"))process.stdout.write(chunk)});
  const [code]=await once(game,"close");
  if(process.argv.includes("--verbose"))console.log(output.split("\n").filter(line=>/Leaked instance|ERROR|WARNING|verified|claim|spoken once|TASK/.test(line)).join("\n"));
  assert.equal(code,0);
  assert.doesNotMatch(output,/SCRIPT ERROR|ERROR:(?! Failed to read the root certificate store\.)|WARNING/);
  assert.match(output,/Live conversation verified/);
  const rows=db.prepare("SELECT party_id,activity_id,action_count FROM service_tasks WHERE claimed_by_character_id=? AND activity_id IN ('server-contextual-greeting','server-seat-order')").all(id);
  assert.equal(rows.length,2);
  assert.equal(rows[0].party_id,rows[1].party_id);
  assert.deepEqual(rows.map(r=>r.action_count),[2,2]);
} finally {
  clearInterval(waits);
  live.stop();
  ws.close();
  http.close();
  db.close();
  rmSync(scratch,{recursive:true,force:true});
}
