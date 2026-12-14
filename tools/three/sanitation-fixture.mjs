// In-memory room, real WebSocket client, visit scheduled only in this fixture.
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
import {arriveGuests} from "../../dist/server/guest-standards.js";
import {useStation,inspectionTick} from "../../dist/server/sanitation.js";
import {train} from "../../dist/server/training.js";
import {buyStartingCar} from "../../dist/server/starting-car.js";

const reg=loadContent(),db=createDatabase(":memory:",reg);
const live=new LiveService(db,reg,1,1,false,true);
const http=createHttpServer(db,reg,live);
const realtime=attachRealtime(http,db,live);
const scratch=mkdtempSync(join(tmpdir(),"rro-sanitation-"));
try {
  const {account,sessionToken}=signup(db,reg,{username:"sanitation_test",displayName:"Riley",email:"sanitation@example.invalid",password:randomUUID()+"Z9!"});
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
  for(let n=0;n<4 && live.snapshot(shift).parties.length<2;n++)live.createParty(shift,"npc",null,2);
  const guests=live.snapshot(shift).parties;
  assert.ok(guests.length>=2);
  for(const [i,kind] of ["friend","critic"].entries())
    db.prepare("UPDATE parties SET special_guest=?,unbussed_covers=size,state='dining',service_phase='server-two-bite-check' WHERE id=?")
      .run(kind,guests[i].id);
  const critic=guests[1];
  db.prepare("DELETE FROM guest_standards WHERE party_id IN (?,?)").run(guests[0].id,critic.id);
  arriveGuests(db,critic.id,critic.size,1500);
  const offer=live.offerWipe(shift);
  db.prepare("UPDATE service_shifts SET seating_limit=0 WHERE id=?").run(shift);
  const restaurant=live.snapshot(shift);
  assert.equal(restaurant.parties.find(p=>p.id===critic.id).specialGuest,"regular");
  assert.deepEqual(restaurant.specialReviews,[]);
  const occupied=new Set(restaurant.parties.map(p=>p.tableObjectId));
  const tables=restaurant.layout.objects.filter(o=>reg.furnitureById.get(o.definitionId)?.stats.seats);
  const furniture=tables.find(o=>!occupied.has(o.id));
  assert.ok(furniture);
  useStation(db,house.id,"chairs:"+furniture.id,offer,14,"T"+(tables.indexOf(furniture)+1));
  useStation(db,house.id,"prep",offer,60);
  useStation(db,house.id,"floor",offer,80);
  db.prepare("UPDATE service_shifts SET opened_at=opened_at-360000 WHERE id=?").run(shift);
  const row=db.prepare("SELECT * FROM service_shifts WHERE id=?").get(shift);
  db.prepare("INSERT INTO sanitation_visits(shift_id,hour,due_at) VALUES(?,0,?)").run(shift,Date.now()-5000);
  assert.ok(inspectionTick(db,row,Date.now()-5000));
  live.simulateNpc=()=>{};
  live.start(false);
  http.listen(0,"127.0.0.1");
  await once(http,"listening");
  const render=process.argv.includes("--render");
  if(render)mkdirSync("run/models",{recursive:true});
  const game=spawn(process.env.GODOT || "godot",[
    ...(render?["--resolution","1600x900","--position","4000,4000","--disable-vsync","--audio-driver","Dummy"]:["--headless"]),
    "--path","apps/client-godot","--log-file",join(scratch,"sanitation.log"),
    "--script","../../tools/three/check-sanitation.gd","--",shift
  ],{windowsHide:true,timeout:50000,env:{...process.env,APPDATA:scratch,LOCALAPPDATA:scratch,
    HOME:scratch,XDG_DATA_HOME:scratch,XDG_CACHE_HOME:scratch,XDG_CONFIG_HOME:scratch,
    RRO_CAREER_TOKEN:sessionToken,RRO_CAREER_URL:"http://127.0.0.1:"+http.address().port}});
  let output="";
  let posted=false;
  for(const stream of [game.stdout,game.stderr])stream.on("data",chunk=>{
    output+=chunk;
    process.stdout.write(chunk);
    if(posted || !output.includes("Verified anonymous meal"))return;
    posted=true;
    // The client has seen the anonymous diner seated. Feed the tested room a
    // favorable meal and complete the last reset using the real review path.
    db.prepare("UPDATE service_tasks SET state='completed' WHERE party_id=?").run(critic.id);
    db.prepare("UPDATE parties SET unbussed_covers=0 WHERE id=?").run(critic.id);
    for(const dimension of ["food","service","ambience"])
      db.prepare("INSERT INTO review_evidence(id,service_shift_id,party_id,dimension,delta,fact,created_at) VALUES(?,?,?,?,?,'Fixture meal',?)")
        .run(randomUUID(),shift,critic.id,dimension,25,Date.now());
    live.advanceParty(critic.id,"host-busser-reset-sequence");
  });
  const [status,signal]=await once(game,"close");
  assert.equal(status,0,"Godot sanitation fixture failed "+(signal??""));
  assert.doesNotMatch(output,/SCRIPT ERROR/);
  assert.match(output,/Verified inspection/);
  assert.match(output,/Verified critic reveal/);
  assert.ok(posted);
  assert.equal(live.snapshot(shift).specialReviews[0].label,critic.tableLabel);
  assert.equal(db.prepare("SELECT COUNT(*) AS n FROM station_soil WHERE restaurant_id=? AND station='prep'").get(house.id).n,0);
} finally {
  await realtime.close();
  http.close();
  live.stop();
  db.close();
  rmSync(scratch,{recursive:true,force:true});
}
