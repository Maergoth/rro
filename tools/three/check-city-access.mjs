// Build two households and one unfinished site entirely on a disposable
// server. The scene check reads the same per-viewer plans as /v1/city.
import {buildDeed} from "./deed-fixture.mjs";
import assert from "node:assert/strict";
import {spawnSync} from "node:child_process";
import {mkdirSync,writeFileSync} from "node:fs";
import {resolve} from "node:path";
import {authenticateSession,signup} from "../../dist/server/auth.js";
import {cityHouses,cityRestaurant,getCity} from "../../dist/server/city-world.js";
import {cityPresence} from "../../dist/server/city-presence.js";
import {loadContent} from "../../dist/server/content.js";
import {createDatabase} from "../../dist/server/database.js";
import {visitDirectory,homeVisit} from "../../dist/server/home-visits.js";
import {cityResidences,housing,housingCheckout} from "../../dist/server/housing.js";
import {streetDiningRoom} from "../../dist/server/layout-service.js";
import {buyStartingCar} from "../../dist/server/starting-car.js";
import {train} from "../../dist/server/training.js";
const target=resolve("run/world-pass/city-access");
mkdirSync(target,{recursive:true});
const registry=loadContent(),db=createDatabase(":memory:",registry);
const regionId="us-gulf-coast",now=Date.now();
const project=getCity(regionId),trip=cityRestaurant(db,regionId);
trip.room=streetDiningRoom(db,registry,trip.restaurantId);
const plot=project.lots.find(p=>p.model==="plot");
function purchase(name,site,floor){
  const {account,sessionToken}=signup(db,registry,{username:name,email:name+"@test.invalid",password:"LocalTesting123!",displayName:name});
  const id=account.characterId,{sessionId}=authenticateSession(db,sessionToken);
  train(db,registry,id,{starter:true,points:1,strengths:["dexterity","dexterity","luck","stamina","intellect"],skills:["cook-fundamental-1"]});
  buyStartingCar(db,registry,id,{bike:true});
  db.prepare("UPDATE characters SET cash_cents=200000000 WHERE id=?").run(id);
  const presence=(body,time)=>cityPresence(db,id,sessionId,{regionId,revision:project.revision,...body},time);
  presence({action:"start"},now-1700000);
  presence({action:"presence",mode:"foot",x:site.sign[0],z:site.sign[1],y:site.padCm*.01,yaw:0},now);
  const quote=housing(db,id,regionId,undefined,undefined,"single",site.lot);
  const result=housingCheckout(db,id,sessionId,{action:"buy",parcel:quote.streetParcel,version:quote.version,
    regionId,area:site.area,move:true,listingId:site.model,apartmentFloor:floor,expectedCents:-quote.listings[0].priceCents},now);
  return {id,sessionId,result,presence};
}
const first=purchase("FirstResident",trip.unit,1),second=purchase("SecondResident",trip.unit,2);
const yard=purchase("OwnerBuilder",plot);
const code=visitDirectory(db,second.id,now).code;
const states={};
for(const access of ["none","key","none"]){
  if(Object.keys(states).length)homeVisit(db,first.id,first.sessionId,{action:"grant",code,access},now);
  states[access==="key"?"key":states.locked?"revoked":"locked"]=cityResidences(db,regionId,second.id,now);
}
const empty=cityResidences(db,regionId,yard.id,now);
const layout=buildDeed(yard.result.home.layout);
const buildAt=[plot.x+1,plot.z+plot.depth-2];
yard.presence({action:"presence",mode:"foot",x:buildAt[0],z:buildAt[1],y:plot.padCm*.01,yaw:0},now+120000);
housingCheckout(db,yard.id,yard.sessionId,{action:"save",layout,version:yard.result.version,regionId},now+120000);
const garage=cityResidences(db,regionId,yard.id,now+120000);
db.close();
const file=resolve(target,"scene.json");
writeFileSync(file,JSON.stringify({project,trip,houses:cityHouses,plot,states,empty,garage,buildAt,editor:yard.result}));
const dining=process.argv.includes("--dining");
const run=spawnSync(process.env.GODOT??"godot",["--headless","--audio-driver","Dummy","--path","apps/client-godot",
  "--script",dining?"../../tools/three/check-city-dining.gd":"../../tools/three/check-city-access.gd"],{env:{...process.env,APPDATA:target,LOCALAPPDATA:target,
  XDG_DATA_HOME:target,RRO_CITY_ACCESS:file},encoding:"utf8",windowsHide:true,timeout:100000});
process.stdout.write(run.stdout??"");
process.stderr.write(run.stderr??"");
assert.equal(run.status,0);
assert.match(run.stdout,dining?/City dining return passed/:/City door and lot checks passed/);
assert.doesNotMatch(run.stdout+run.stderr,/SCRIPT ERROR|ERROR: (?!Failed to read the root certificate store)|ObjectDB instances leaked/i);
