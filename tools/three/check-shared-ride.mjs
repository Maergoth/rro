// GODOT=/path/to/godot node tools/three/check-shared-ride.mjs [--directory|--tow|--services] [image-output-dir]
// Uses two real session tokens in a throwaway world. Does not open the live save.
import {spawn} from "node:child_process";
import {resolve} from "node:path";
import {mkdtempSync,rmSync} from "node:fs";
import {tmpdir} from "node:os";
import {once} from "node:events";
import {loadContent} from "../../dist/server/content.js";
import {createDatabase} from "../../dist/server/database.js";
import {createHttpServer} from "../../dist/server/http-server.js";
import {attachRealtime} from "../../dist/server/realtime.js";
import {LiveService} from "../../dist/server/live-service.js";
import {signup} from "../../dist/server/auth.js";
import {train} from "../../dist/server/training.js";
import {buyStartingCar} from "../../dist/server/starting-car.js";
import {garage} from "../../dist/server/supplier.js";
import {condition,spend} from "../../dist/server/vitals.js";

import {startMove,finishMove,draftRevision} from "../../dist/server/character-checkout.js";
import {foundRestaurant} from "../../dist/server/layout-service.js";
import {manageCrew} from "../../dist/server/crew.js";
import {homeVisit,visitDirectory} from "../../dist/server/home-visits.js";
import {getCity} from "../../dist/server/city-world.js";

const directory=process.argv[2]==="--directory";
const tow=process.argv[2]==="--tow";
const services=process.argv[2]==="--services";
const registry=loadContent(),db=createDatabase(":memory:",registry);
const live=LiveService.career(db,registry,20,10);
const server=createHttpServer(db,registry,live);
const sockets=attachRealtime(server,db,live);
const pickupRegion="us-mid-atlantic";
const people=["Rory","Jules"].map(name=>{
  const person=signup(db,registry,{username:name+"travel",password:"TestingTrip123",email:name+"@test.invalid",displayName:name});
  const id=person.account.characterId;
  train(db,registry,id,{starter:true,points:1,strengths:["dexterity","dexterity","luck","stamina","intellect"],skills:["cook-fundamental-1"]});
  startMove(db,id);
  buyStartingCar(db,registry,id,{bike:true});
  const parcel=tow&&name==="Jules"?getCity(pickupRegion).ordinary.find(s=>s.model==="house"&&!s.lateral&&s.width>=21.1&&s.hasGarage!==false):undefined;
  finishMove(db,id,{action:"family",regionId:pickupRegion,area:parcel?.area??"suburb",parcel,revision:draftRevision(db,id)});
  db.prepare("UPDATE characters SET home_region_id=?,cash_cents=20000000 WHERE id=?").run(pickupRegion,id);
  return person;
});
const {account}=people[0],now=8*21600000;
const lot=garage(db,registry,account,{action:"view"},now);
const {sku,priceCents,monthlyCents,paintSeed}=lot.offers.find(o=>o.sku==="puddlejumper-city-car-00");
garage(db,registry,account,{action:"buy",sku,priceCents,monthlyCents,revision:lot.revision,financing:"cash",pickupRegion},now);
if(services){
  const second=people[1].account.characterId,ev="comet-electric-fastback-00";
  db.prepare("INSERT INTO personal_vehicles (character_id,sku,selected) VALUES(?,?,1)").run(second,ev);
  for(const [driver,vehicle,meters,cash] of [[account.characterId,sku,6000,1300],[second,ev,9000,20000]]){
    db.prepare("UPDATE characters SET cash_cents=? WHERE id=?").run(cash,driver);
    db.prepare("INSERT INTO vehicle_energy(character_id,sku,revision,meters) VALUES(?,?,0,?)").run(driver,vehicle,meters);
    spend(db,"",driver,Date.now(),40,55);
  }
}else if(tow){
  const id=people[1].account.characterId,vehicle="comet-electric-fastback-00";
  db.prepare("INSERT INTO personal_vehicles (character_id,sku,selected) VALUES(?,?,1)").run(id,vehicle);
  db.prepare("INSERT INTO vehicle_energy(character_id,sku,revision,meters) VALUES(?,?,0,18000)").run(id,vehicle);
  const {cityLot}=await import("../../dist/server/city-world.js");
  const {ensureCityPresence,saveReturn,saveCar,readCar}=await import("../../dist/server/city-presence-store.js");
  const {leaveCity}=await import("../../dist/server/city-presence.js");
  const {ensureResidence}=await import("../../dist/server/housing.js");
  const {cityCourt}=await import("../../dist/server/city-guest-parking.js");
  ensureCityPresence(db);
  ensureResidence(db,id,Date.now());
  const city=getCity(pickupRegion),bay=cityCourt(city.trip)[4];
  const {lot}=db.prepare("SELECT lot FROM residential_sites WHERE character_id=?").get(id);
  const site=cityLot(pickupRegion,lot);
  server.on("request",req=>{
    if(req.url==="/v1/bootstrap?directoryFixture=driver"){
      leaveCity(db,id);
      saveCar(db).run(id,vehicle,pickupRegion,city.revision,bay.x,bay.z,bay.yaw);
      saveReturn(db).run(id,pickupRegion,city.revision,bay.x+1.75*Math.cos(bay.yaw),city.trip.access.padCm*.01,bay.z-1.75*Math.sin(bay.yaw),bay.yaw);
    }else if(req.url==="/v1/bootstrap?directoryFixture=outlet"){
      leaveCity(db,id);
      // Walk up to the car in the actual garage assigned by the tow.
      const {x,z,yaw}=readCar(db).get(id,vehicle,pickupRegion,city.revision);
      saveReturn(db).run(id,pickupRegion,city.revision,x+1.55*Math.cos(yaw),site.padCm*.01,z-1.55*Math.sin(yaw),yaw);
    }
  });
}else if(directory){
  foundRestaurant(db,registry,account,{name:"Lantern Cafe",regionId:pickupRegion,finance:true});
  const {getCity}=await import("../../dist/server/city-world.js");
  const {ensureCityPresence,saveReturn,saveCar}=await import("../../dist/server/city-presence-store.js");
  const {doorstep,leaveCity}=await import("../../dist/server/city-presence.js");
  const {cityCourt}=await import("../../dist/server/city-guest-parking.js");
  const id=people[1].account.characterId,city=getCity(pickupRegion);
  db.prepare("INSERT INTO personal_vehicles (character_id,sku,selected) VALUES(?,?,1)").run(id,sku);
  ensureCityPresence(db);
  const bay=cityCourt(city.trip)[4];
  saveCar(db).run(id,sku,pickupRegion,city.revision,bay.x,bay.z,bay.yaw);
  // Start each leg at a real address, using normal street reconnects. The
  // client must still aim, inspect, sign and pay through the live endpoints.
  const starts={
    driver:{x:bay.x+1.75*Math.cos(bay.yaw),z:bay.z-1.75*Math.sin(bay.yaw),y:city.trip.access.padCm*.01,yaw:bay.yaw},
    plot:doorstep(city.ordinary.find(p=>p.model==="plot")),
    apartment:doorstep(city.trip.unit)
  };
  server.on("request",req=>{
    for(const [key,p] of Object.entries(starts))if(req.url==="/v1/bootstrap?directoryFixture="+key){
      leaveCity(db,id);
      saveReturn(db).run(id,pickupRegion,city.revision,p.x,p.y,p.z,p.yaw);
    }
  });
}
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
const profile=mkdtempSync(resolve(tmpdir(),"rro-ride-"));
try{
  const target=tow||services?null:process.argv[directory?3:2];
  const images=target?resolve(target):"";
  const script=services?"road-services":tow?"phone-tow":directory?"local-directory":"shared-ride";
  const args=["--path","apps/client-godot","--script","../../tools/three/check-"+script+".gd",
    ...(images?["--position","-32000,-32000","--resolution","1280x720"]:["--headless",...(process.env.RRO_VERBOSE?["--verbose"]:[])]),
    "--max-fps","60","--audio-driver","Dummy","--quit-after",directory?"4200":(services||tow)?"3000":"1200","--",...(images?[images]:[])];
  const env={...process.env,APPDATA:profile,LOCALAPPDATA:profile,XDG_DATA_HOME:profile,RIDE_PORT:String(server.address().port),
    RIDE_PAINT:String(paintSeed),RIDE_A:people[0].sessionToken,RIDE_B:people[1].sessionToken};
  const child=spawn(process.env.GODOT||"godot",args,{env,windowsHide:true,timeout:directory?105000:60000});
  let messages="";
  for(const pipe of [child.stdout,child.stderr])pipe.on("data",data=>{
    messages+=data;
    process.stdout.write(data);
  });
  const [status]=await once(child,"close");
  const expected=services?"Road services checks []":tow?"Tow and charging checks []":directory?"Local directory checks []":"Shared ride checks []";
  process.exitCode=status||!messages.includes(expected)||/ERROR: (?!Failed to read the root certificate store)/.test(messages)?1:0;
  if(services&&!process.exitCode){
    for(const [user,wallet,snack,treated] of [[people[0],35,"oat-bar",false],[people[1],16225,"citrus-cup",true]]){
      const id=user.account.characterId,v=condition(db,"",id,Date.now());
      const receipt=db.prepare(`SELECT cash_cents,revision,meters,snack_id FROM characters c
        JOIN vehicle_energy e ON e.character_id=c.id JOIN station_snacks s ON s.character_id=c.id WHERE c.id=?`).get(id);
      if(!receipt||receipt.cash_cents!==wallet||receipt.revision!==1||receipt.meters!==0||receipt.snack_id!==snack||
         (v.physical===v.physicalMax&&v.mental===v.mentalMax)!==treated)throw Error("Road service receipt mismatch");
    }
  }
}finally{
  await sockets.close();
  server.close();
  live.stop();
  db.close();
  rmSync(profile,{recursive:true,force:true});
}
