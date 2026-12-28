// Run two separate Godot clients in one SceneTree against a throwaway server.
import {spawn} from "node:child_process";
import {once} from "node:events";
import {mkdirSync} from "node:fs";
import {resolve} from "node:path";
import assert from "node:assert/strict";
import {loadContent} from "../../dist/server/content.js";
import {createDatabase} from "../../dist/server/database.js";
import {createHttpServer} from "../../dist/server/http-server.js";
import {LiveService} from "../../dist/server/live-service.js";
import {signup} from "../../dist/server/auth.js";
import {train} from "../../dist/server/training.js";
import {buyStartingCar} from "../../dist/server/starting-car.js";
import {changeHousing,housing} from "../../dist/server/housing.js";
import {currentPresence,visitDirectory} from "../../dist/server/home-visits.js";

const root=resolve(process.env.RRO_VISITS_TEST_ROOT??"run/visits-client");
mkdirSync(root,{recursive:true});
const reg=loadContent(),db=createDatabase(":memory:",reg),regionId="us-mid-atlantic";
function create(name){
  const {account:{characterId:id},sessionToken}=signup(db,reg,{username:name,password:"TestingHomes123",email:name+"@test.invalid",displayName:name});
  train(db,reg,id,{starter:true,points:1,strengths:["dexterity","dexterity","luck","stamina","intellect"],skills:["cook-fundamental-1"]});
  buyStartingCar(db,reg,id,{bike:true});
  db.prepare("UPDATE characters SET home_region_id=?,cash_cents=2500000 WHERE id=?").run(regionId,id);
  return {id,sessionToken};
}
const a=create("Morgan"),b=create("Cameron");
const lease=changeHousing(db,a.id,{action:"rent",listingId:"townhouse",regionId,version:0});
lease.home.layout.objects.push({id:"new-chair",definitionId:"chair",x:0,y:0,rotation:0});
lease.home.layout.upperFloors[0].objects.push({id:"new-bed",definitionId:"bed",x:6,y:0,rotation:0});
const before=changeHousing(db,a.id,{action:"save",layout:lease.home.layout,regionId,version:lease.version});
const live=new LiveService(db,reg,10,5),server=createHttpServer(db,reg,live);
server.listen(0,"127.0.0.1");
await once(server,"listening");
try{
  const mode=process.argv.includes("--capture")?["--rendering-method","forward_plus","--rendering-driver","vulkan","--position","-32000,-32000","--resolution","1600x900"]:["--headless"];
  const child=spawn(process.env.GODOT??"godot",[...mode,"--audio-driver","Dummy","--path","apps/client-godot",
    "--script","../../tools/three/check-home-visits.gd"],{env:{...process.env,APPDATA:root,LOCALAPPDATA:root,XDG_DATA_HOME:root,
    RRO_TEST_URL:"http://127.0.0.1:"+server.address().port,RRO_TEST_OWNER:a.sessionToken,RRO_TEST_FRIEND:b.sessionToken},
    timeout:35000,windowsHide:true});
  let log="";
  for(const pipe of [child.stdout,child.stderr])pipe.on("data",data=>{log+=data;process.stdout.write(data);});
  const [code]=await once(child,"close");
  assert.equal(code,0);
  assert.match(log,/Two-client visits verified/);
  assert.match(log,/Shared bed, respawn and move-out verified/);
  assert.doesNotMatch(log,/SCRIPT ERROR|ERROR: (?!Failed to read the root certificate store)/i);
  assert.equal(currentPresence(db,a.id),null);
  assert.equal(currentPresence(db,b.id),null);
  assert.deepEqual(visitDirectory(db,b.id).homes,[]);
  const after=housing(db,a.id);
  assert.equal(after.home.layout.objects.length,1);
  const upstairs=after.home.layout.upperFloors[0].objects;
  assert.equal(upstairs.length,3);
  const chair=upstairs.find(o=>o.definitionId==="chair");
  assert.equal(chair.x,3);
  assert.equal(chair.id,before.home.layout.objects[0].id);
  assert.equal(upstairs.find(o=>o.definitionId==="bed").id,before.home.layout.upperFloors[0].objects[0].id);
  assert.equal(after.residents,1);
  assert.equal(after.bonuses.stamina,before.bonuses.stamina);
  assert.equal(before.cashCents-2*7500,after.cashCents);
  assert.equal(housing(db,b.id).home,null);
}finally{
  server.close();
  live.stop();
  db.close();
}
