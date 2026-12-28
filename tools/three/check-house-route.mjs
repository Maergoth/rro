// A disposable street, actual client requests, no saved credentials or display.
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
import {housing,housingParcels} from "../../dist/server/housing.js";
import {commute} from "../../dist/server/commute.js";
import {location} from "../../dist/server/district-lots.js";
import {startingDevice} from "../../dist/server/personal-devices.js";

const root=resolve(process.env.RRO_HOUSING_TEST_ROOT??"run/housing-test/house-route");
mkdirSync(root,{recursive:true});
const content=loadContent(),db=createDatabase(":memory:",content),regionId="us-mid-atlantic";
const {account,sessionToken}=signup(db,content,{username:"CottageDriver",password:"StreetHomes123",email:"trip@example.invalid",displayName:"Morgan"});
const id=account.characterId;
train(db,content,id,{starter:true,points:1,strengths:["dexterity","dexterity","luck","stamina","intellect"],skills:["cook-fundamental-1"]});
buyStartingCar(db,content,id,{bike:true});
startingDevice(db,id);
db.prepare("INSERT INTO career_paths VALUES(?,'solo')").run(id);
db.prepare("UPDATE characters SET cash_cents=9000000,home_region_id=? WHERE id=?").run(regionId,id);
const vehicle="boardwalk-surf-wagon-00";
db.prepare("INSERT INTO personal_vehicles (character_id,sku,selected) VALUES(?,?,1)").run(id,vehicle);
const live=LiveService.career(db,content),server=createHttpServer(db,content,live);
server.listen(0,"127.0.0.1");
await once(server,"listening");
try{
  const area="suburb";
  const offers=housingParcels(db,regionId,area,"wide");
  const lot=offers.vacant.find(n=>n%2===0&&location(n).facing===1);
  assert.notEqual(lot,undefined);
  const {x,z,facing}=location(lot);
  commute(db,id,{action:"park",vehicle,regionId,kind:"street",x:x+6,z:z+7.2*facing,yaw:Math.PI/2});
  const child=spawn(process.env.GODOT??"godot",["--headless","--audio-driver","Dummy","--path","apps/client-godot",
    "--script","../../tools/three/check-house-route.gd"],{env:{...process.env,APPDATA:root,LOCALAPPDATA:root,XDG_DATA_HOME:root,
    RRO_TEST_URL:"http://127.0.0.1:"+server.address().port,RRO_TEST_TOKEN:sessionToken,RRO_HOUSE_LOT:String(lot)},timeout:65000,windowsHide:true});
  let log="";
  for(const pipe of [child.stdout,child.stderr])pipe.on("data",data=>{log+=data;process.stdout.write(data);});
  const [code]=await once(child,"close");
  assert.equal(code,0);
  assert.match(log,/Detached house route complete/);
  assert.doesNotMatch(log,/SCRIPT ERROR|ERROR: (?!Failed to read the root certificate store)|ObjectDB instances leaked/i);
  const result=housing(db,id),layout=result.home.layout;
  assert.equal(result.home.tenure,"own");
  assert.equal(result.home.listingId,"cottage");
  assert.equal(result.home.parcel.shape,"wide");
  assert.equal(result.home.parcel.lot,lot);
  assert.equal(layout.buildSite,true);
  assert.deepEqual(layout.garage,{x:1,y:17});
  assert.ok(layout.walls.some(w=>w.x===12&&w.edge==="east"&&w.y===4));
  assert.ok(!layout.walls.some(w=>w.x===13&&w.edge==="east"&&w.y===4));
  const parking=commute(db,id,{action:"start",regionId}).parking;
  assert.equal(parking.kind,"garage");
  assert.equal(parking.placeId,result.home.siteId);
}finally{
  server.close();
  live.stop();
  db.close();
}
