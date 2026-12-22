// GODOT=/path/to/godot node tools/three/check-shared-ride.mjs [--directory] [image-output-dir]
// Uses two real session tokens in a throwaway world. Does not open the live save.
import {spawn} from "node:child_process";
import {resolve} from "node:path";
import {once} from "node:events";
import {loadContent} from "../../dist/server/content.js";
import {createDatabase} from "../../dist/server/database.js";
import {createHttpServer} from "../../dist/server/http-server.js";
import {LiveService} from "../../dist/server/live-service.js";
import {signup} from "../../dist/server/auth.js";
import {train} from "../../dist/server/training.js";
import {buyStartingCar} from "../../dist/server/starting-car.js";
import {garage} from "../../dist/server/supplier.js";

import {startMove,finishMove,draftRevision} from "../../dist/server/character-checkout.js";
import {foundRestaurant} from "../../dist/server/layout-service.js";
import {manageCrew} from "../../dist/server/crew.js";
import {homeVisit,visitDirectory} from "../../dist/server/home-visits.js";

const directory=process.argv[2]==="--directory";
const registry=loadContent(),db=createDatabase(":memory:",registry);
const live=LiveService.career(db,registry,20,10);
const server=createHttpServer(db,registry,live);
const pickupRegion="us-mid-atlantic";
const people=["Rory","Jules"].map(name=>{
  const person=signup(db,registry,{username:name+"travel",password:"TestingTrip123",email:name+"@test.invalid",displayName:name});
  const id=person.account.characterId;
  train(db,registry,id,{starter:true,points:1,strengths:["dexterity","dexterity","luck","stamina","intellect"],skills:["cook-fundamental-1"]});
  startMove(db,id);
  buyStartingCar(db,registry,id,{bike:true});
  finishMove(db,id,{action:"family",regionId:pickupRegion,area:"suburb",revision:draftRevision(db,id)});
  db.prepare("UPDATE characters SET home_region_id=?,cash_cents=20000000 WHERE id=?").run(pickupRegion,id);
  return person;
});
const {account}=people[0],now=8*21600000;
const lot=garage(db,registry,account,{action:"view"},now);
const {sku,priceCents,monthlyCents,paintSeed}=lot.offers.find(o=>o.sku==="puddlejumper-city-car-00");
garage(db,registry,account,{action:"buy",sku,priceCents,monthlyCents,revision:lot.revision,financing:"cash",pickupRegion},now);
if(directory)foundRestaurant(db,registry,account,{name:"Lantern Cafe",regionId:pickupRegion,finance:true});
else {
  const [ownerId,guest]=people.map(p=>p.account.characterId);
  const session=id=>db.prepare("SELECT id FROM sessions WHERE character_id=?").get(id).id;
  const enter=id=>homeVisit(db,id,session(id),{action:"enter",ownerId});
  const host=enter(ownerId);
  homeVisit(db,ownerId,session(ownerId),{action:"grant",access:"invite",code:visitDirectory(db,guest).code});
  const visitor=enter(guest);
  manageCrew(db,registry,ownerId,{action:"gather",open:true},session(ownerId));
  manageCrew(db,registry,guest,{action:"join",leaderId:ownerId},session(guest));
  for(const [id,visit] of [[ownerId,host],[guest,visitor]])
    homeVisit(db,id,session(id),{action:"leave",ownerId,visitId:visit.visitId});
}
server.listen(0,"127.0.0.1");
await once(server,"listening");
try{
  const target=process.argv[directory?3:2];
  const images=target?resolve(target):"";
  const args=["--path","apps/client-godot","--script",directory?"../../tools/three/check-local-directory.gd":"../../tools/three/check-shared-ride.gd",
    ...(images?["--position","-32000,-32000","--resolution","1280x720"]:["--headless",...(process.env.RRO_VERBOSE?["--verbose"]:[])]),
    "--max-fps","60","--audio-driver","Dummy","--quit-after",directory?"2400":"1200","--",...(images?[images]:[])];
  const env={...process.env,RIDE_PORT:String(server.address().port),RIDE_PAINT:String(paintSeed),RIDE_A:people[0].sessionToken,RIDE_B:people[1].sessionToken};
  const child=spawn(process.env.GODOT||"godot",args,{env,windowsHide:true,timeout:60000});
  let messages="";
  for(const pipe of [child.stdout,child.stderr])pipe.on("data",data=>{
    messages+=data;
    process.stdout.write(data);
  });
  const [status]=await once(child,"exit");
  process.exitCode=status||!messages.includes(directory?"Local directory checks []":"Shared ride checks []")||/ERROR: (?!Failed to read the root certificate store)/.test(messages)?1:0;
}finally{
  server.close();
  live.stop();
  db.close();
}
