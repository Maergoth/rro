// Temporary account and HTTP server. No launcher, active save or network needed.
import {spawn} from "node:child_process";
import {once} from "node:events";
import {mkdirSync} from "node:fs";
import {resolve} from "node:path";
import assert from "node:assert/strict";
import {loadContent} from "../../dist/server/content.js";
import {createDatabase} from "../../dist/server/database.js";
import {createHttpServer} from "../../dist/server/http-server.js";
import {LiveService} from "../../dist/server/live-service.js";
import {attachRealtime} from "../../dist/server/realtime.js";
import {signup} from "../../dist/server/auth.js";
import {train} from "../../dist/server/training.js";
import {buyStartingCar,previewNewCars} from "../../dist/server/starting-car.js";
import {changeHousing} from "../../dist/server/housing.js";
import {foundRestaurant} from "../../dist/server/layout-service.js";
import {currentPresence} from "../../dist/server/home-visits.js";

const root=resolve(process.env.RRO_COMMUTE_CAPTURE_DIR||"run/commute-live");
mkdirSync(root,{recursive:true});
const reg=loadContent(),db=createDatabase(":memory:",reg),regionId="us-mid-atlantic";
const {account,sessionToken}=signup(db,reg,{username:"BayTraveler",password:"TestingTrip123",email:"trip@test.invalid",displayName:"Morgan"});
const id=account.characterId;
train(db,reg,id,{starter:true,points:1,strengths:["dexterity","dexterity","luck","stamina","intellect"],skills:["cook-fundamental-1"]});
buyStartingCar(db,reg,id,{bike:true});
db.prepare("INSERT INTO career_paths VALUES(?,'solo')").run(id);
db.prepare("UPDATE characters SET home_region_id=?,cash_cents=9000000 WHERE id=?").run(regionId,id);
db.prepare("INSERT INTO personal_vehicles (character_id,sku,selected) VALUES(?, 'boardwalk-surf-wagon-00',1)").run(id);
changeHousing(db,id,{action:"buy",area:"city",listingId:"townhouse",regionId,version:0});
foundRestaurant(db,reg,account,{name:"Maple Terrace",regionId,finance:true});
const diner=signup(db,reg,{username:"TripDiner",password:"TestingTrip123",email:"diner@test.invalid",displayName:"Sam"});
const guest=diner.account.characterId;
train(db,reg,guest,{starter:true,points:1,strengths:["dexterity","dexterity","luck","stamina","intellect"],skills:["cook-fundamental-1"]});
buyStartingCar(db,reg,guest,{bike:true});
db.prepare("INSERT INTO career_paths VALUES(?,'solo')").run(guest);
db.prepare("UPDATE characters SET home_region_id=?,cash_cents=9000000 WHERE id=?").run(regionId,guest);
db.prepare(`INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at)
  SELECT 'job-test',?,id,region_id,'server',? FROM restaurants WHERE is_npc=1 AND region_id=? LIMIT 1`).run(guest,Date.now(),regionId);
// Legacy character with no home should receive the family fallback.
const live=LiveService.career(db,reg),server=createHttpServer(db,reg,live);
const sockets=attachRealtime(server,db,live);
server.listen(0,"127.0.0.1");
await once(server,"listening");
// Advance the NPC's work only. The client must request its own check, receive
// the paid snapshot over the socket and leave via the normal HTTP endpoint.
const visit=db.prepare(`SELECT v.stage,v.party_id,p.service_shift_id FROM dining_visits v
  JOIN parties p ON p.id=v.party_id WHERE p.guest_character_id=?`);
const service=setInterval(()=>{
  const row=visit.get(guest);
  if(!row||row.stage==="paid"||row.stage==="closed")return;
  const task=db.prepare("SELECT * FROM service_tasks WHERE party_id=? AND state='open' ORDER BY rowid LIMIT 1").get(row.party_id);
  if(task){
    db.prepare("UPDATE service_tasks SET state='completed',completed_at=? WHERE id=?").run(Date.now(),task.id);
    live.finishTask(task,reg.activityById.get(task.activity_id),null,92);
  }
  live.emitSnapshot(row.service_shift_id);
},150);
async function checkClient(name,env){
  const mode=process.argv.includes("--capture")?["--rendering-method","gl_compatibility","--position","-32000,-32000","--resolution","1600x900"]:["--headless"];
  const child=spawn(process.env.GODOT??"godot",[...mode,"--audio-driver","Dummy","--path","apps/client-godot",
    "--script","../../tools/three/check-"+name+".gd","--",root],{env:{...process.env,APPDATA:root,LOCALAPPDATA:root,XDG_DATA_HOME:root,...env},
    timeout:65000,windowsHide:true});
  let log="";
  for(const pipe of [child.stdout,child.stderr])pipe.on("data",data=>{log+=data;process.stdout.write(data);});
  const [code]=await once(child,"close");
  assert.equal(code,0);
  assert.doesNotMatch(log,/SCRIPT ERROR|ERROR: (?!Failed to read the root certificate store)/i);
  return log;
}
try{
  const offers=previewNewCars(reg,400000,"first-lot");
  assert.equal(offers[0].priceCents,400000);
  assert.match(await checkClient("first-cars",{RRO_FIRST_CARS:JSON.stringify(offers)}),/First dealership errors \[\]/);
  const log=await checkClient("commute-live",{
    RRO_TEST_URL:"http://127.0.0.1:"+server.address().port,RRO_TEST_TOKEN:sessionToken,RRO_TEST_DINER:diner.sessionToken});
  assert.match(log,/Commute round trip complete/);
  assert.equal(currentPresence(db,id),null);
  assert.equal(currentPresence(db,guest),null);
  assert.equal(visit.get(guest).stage,"paid");
  assert.equal(db.prepare("SELECT count(*) n FROM service_shifts").get().n,2);
  assert.equal(db.prepare("SELECT count(*) n FROM shift_presences WHERE left_at IS NULL").get().n,0);
  assert.equal(db.prepare("SELECT count(*) n FROM street_parking WHERE character_id=?").get(id).n,2);
  const purchased = log.match(/Bought and boarded ([\w-]+)/)?.[1];
  assert.match(purchased, /^puddlejumper-city-car-0[0-5]$/);
  assert.deepEqual(db.prepare("SELECT sku FROM personal_vehicles WHERE character_id=? AND selected=1").all(id).map(row=>row.sku),[purchased]);
  assert.equal(db.prepare("SELECT count(*) n FROM property_exteriors").get().n,1);
}finally{
  clearInterval(service);
  await sockets.close();
  server.close();
  live.stop();
  db.close();
}
