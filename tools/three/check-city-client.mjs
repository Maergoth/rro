// Temporary API, account, car and house. Never open a player's save.
// Add --package=path/to/extracted/client and optionally --rtx for a release check.
// --night shifts only this fixture's service clock to 21:30 local time.
// --approach=left|right [--wet] drives a Great Lakes Relay turn from a parked bay.
// --local-lane overlays development scripts on the disposable copy of --package.
import assert from "node:assert/strict";
import {spawn} from "node:child_process";
import {once} from "node:events";
import {mkdirSync,mkdtempSync} from "node:fs";
import {rm} from "node:fs/promises";
import {tmpdir} from "node:os";
import {copyCityProject} from "./city-test-package.mjs";
import {regionalTime} from "../../dist/server/regional-time.js";
import {resolve} from "node:path";
import {loadContent} from "../../dist/server/content.js";
import {createDatabase} from "../../dist/server/database.js";
import {createHttpServer} from "../../dist/server/http-server.js";
import {LiveService} from "../../dist/server/live-service.js";
import {attachRealtime} from "../../dist/server/realtime.js";
import {authenticateSession,signup} from "../../dist/server/auth.js";
import {train} from "../../dist/server/training.js";
import {buyStartingCar} from "../../dist/server/starting-car.js";
import {startingDevice} from "../../dist/server/personal-devices.js";
import {getCity,cityRestaurant,cityRestaurants} from "../../dist/server/city-world.js";
import {getLayout} from "../../dist/server/layout-service.js";
import {housing,housingCheckout} from "../../dist/server/housing.js";
import {currentPresence,homeVisit,visitDirectory} from "../../dist/server/home-visits.js";
import {changeStyle} from "../../dist/server/style-shop.js";
import {cityPresence,leaveCity,doorstep} from "../../dist/server/city-presence.js";
import {cityCourt} from "../../dist/server/city-guest-parking.js";
import {saveCar,readCar,ensureCityPresence,saveReturn} from "../../dist/server/city-presence-store.js";
import {cityDealers,cityServices,cityPiers} from "../../dist/server/city-services.js";
import {spend,condition} from "../../dist/server/vitals.js";

const first=process.argv.includes("--first-family")?"family":process.argv.includes("--first-view")?"rent":"";
const apply=process.argv.includes("--apply");
const work=apply||process.argv.includes("--work");
const invite=process.argv.includes("--invite");
const games=process.argv.includes("--games");
const furnish=games||process.argv.includes("--furnish");
const stop=process.argv.includes("--flood")?"flood":process.argv.includes("--clinic")?"clinic":process.argv.includes("--relay")?"fuel":
  process.argv.includes("--pier")?"fishing":process.argv.includes("--dealer")?"dealer":"";
const studio=process.argv.includes("--studio");
const captureDir=process.argv.slice(2).find(x=>x.startsWith("--capture-cabin="))?.slice(16);
const cabin=process.argv.includes("--capture-cabin")||!!captureDir;
const approach=process.argv.slice(2).find(x=>x.startsWith("--approach="))?.slice(11);
if(approach)assert.ok(["right","left"].includes(approach));
const ride=!approach&&(process.argv.includes("--ride")||(cabin&&!stop));
const stream=process.argv.includes("--stream");
const root=resolve(captureDir||(approach?"run/client-city-lane-"+approach:cabin?"run/client-city-cabin"+(stop?"-"+stop:""):stream?"run/client-city-stream":ride?"run/client-city-ride":studio?"run/client-city-studio":furnish?"run/client-city-furniture":first?"run/client-city-"+first:stop?"run/client-city-"+stop:invite?"run/client-city-invite":work?"run/client-city-work":"run/client-city"));
mkdirSync(root,{recursive:true});
const host=process.argv.includes("--host")||work;
const regionId=approach?"ca-great-lakes":host?"us-gulf-coast":process.argv.slice(2).find(x=>!x.startsWith("--"))??"us-mid-atlantic";
if(process.argv.includes("--night")){
  // Anchor the server before signup so session, rental and fishing clocks
  // all advance normally with real elapsed time, including across midnight.
  const start=Date.UTC(2027,3,16,12);
  const [h,m]=regionalTime(regionId,start).localTime.split(":").map(Number);
  const tick=Date.now,offset=start+(21*60+30-h*60-m)*60000-tick();
  Date.now=()=>tick()+offset;
  assert.equal(regionalTime(regionId).localTime,"21:30");
}
const content=loadContent(),db=createDatabase(":memory:",content);
const setup=(username)=>{
  const {account,sessionToken}=signup(db,content,{username,password:"TestingHomes123",email:username+"@test.invalid",displayName:username});
  const id=account.characterId;
  train(db,content,id,{starter:true,points:1,strengths:["dexterity","dexterity","luck","stamina","intellect"],skills:["cook-fundamental-1"]});
  buyStartingCar(db,content,id,{bike:true});
  startingDevice(db,id);
  db.prepare("INSERT INTO career_paths VALUES(?,'solo')").run(id);
  db.prepare("UPDATE characters SET home_region_id=?,cash_cents=9000000 WHERE id=?").run(regionId,id);
  db.prepare("INSERT INTO personal_vehicles (character_id,sku,selected) VALUES(?, 'boardwalk-surf-wagon-00',1)").run(id);
  return {id,sessionToken};
};
const {id,sessionToken}=setup("Morgan");
const other=setup("AJones");
const city=getCity(regionId);
const live=LiveService.career(db,content),server=createHttpServer(db,content,live);
const sockets=attachRealtime(server,db,live);
server.listen(0,"127.0.0.1");
await once(server,"listening");
const url="http://127.0.0.1:"+server.address().port;
const sku="boardwalk-surf-wagon-00";
let timer,curb,studioTile,workdir;
const env={...process.env,APPDATA:root,LOCALAPPDATA:root,XDG_DATA_HOME:root,
  RRO_TEST_URL:url,RRO_TEST_TOKEN:sessionToken,RRO_TEST_SHIFT:"",RRO_TEST_WORK:work?"yes":"",RRO_TEST_INVITE:invite?"yes":"",
  RRO_TEST_NIGHT:process.argv.includes("--night")?"1":""};
let entered=false;
try{
  if(approach){
    // Begin one block from the turn, in a legal bay on the travelling side.
    const {nodes,edges}=city.network;
    const relay=cityServices(db,regionId).find(p=>p.kind==="fuel");
    assert.equal(relay.address,"642 Dundas Street");
    const [cx,cz]=relay.entrance,dir=approach==="right"?1:-1;
    const [a,b]=edges.find(([a,b])=>{
      const [x,z]=nodes[a],[u,v]=nodes[b];
      return x<=cx&&cx<=u&&Math.abs(z+(cx-x)*(v-z)/(u-x)-cz)<.01;
    });
    const [x,z]=nodes[a],[u,v]=nodes[b],angle=Math.atan2(v-z,u-x);
    const lead=dir===1?22:52,dx=Math.cos(angle)*dir,dz=Math.sin(angle)*dir;
    const bay={x:cx-dx*lead-5.85*dz,z:cz-dz*lead+5.85*dx,yaw:Math.atan2(-dx,-dz)};
    ensureCityPresence(db);
    saveCar(db).run(id,sku,regionId,city.revision,bay.x,bay.z,bay.yaw);
    saveReturn(db).run(id,regionId,city.revision,bay.x+1.75*dz,relay.level,bay.z-1.75*dx,bay.yaw-Math.PI*.5);
    env.RRO_TEST_RIDE="approach";
    env.RRO_APPROACH=approach;
    env.RRO_TEST_RAIN=process.argv.includes("--wet")?"yes":"";
  }else if(ride){
    ensureCityPresence(db);
    const {x,z,yaw}=curb=cityCourt(city.trip)[4];
    env.RRO_TEST_RIDE=other.sessionToken;
    saveCar(db).run(id,sku,regionId,city.revision,x,z,yaw);
    for(const [character,side] of [[id,-1],[other.id,1]]){
      saveReturn(db).run(character,regionId,city.revision,x+1.75*side*Math.cos(yaw),city.trip.access.padCm*.01,
        z-1.75*side*Math.sin(yaw),yaw+side*Math.PI*.5);
    }
  }else if(first){
    db.prepare("UPDATE career_paths SET choice='moving' WHERE character_id=?").run(id);
    env.RRO_TEST_FIRST=first;
  }else if(studio){
    const target=cityRestaurant(db,regionId);
    env.RRO_TEST_STUDIO=target.restaurantId;
    db.prepare("UPDATE restaurants SET owner_character_id=?,is_npc=0,treasury_cents=10000000 WHERE id=?").run(id,target.restaurantId);
    const layout=getLayout(db,content,target.restaurantId);
    studioTile=layout.cells.find(c=>c.roomTag==="dining"&&c.surfaceId!=="ink-checker");
    assert.ok(studioTile);
    env.RRO_TEST_TILE=JSON.stringify(studioTile);
    ensureCityPresence(db);
    const [x,z]=target.access.path.at(-1),[dx,dz]=target.access.doorNormal;
    saveReturn(db).run(id,regionId,city.revision,x,target.access.padCm*.01,z,Math.atan2(dx,dz));
  }else if(stop==="flood"){
    ensureCityPresence(db);
    const [a,b]=city.trip.route.slice(-2),dx=Math.sign(b[0]-a[0]),dz=Math.sign(b[1]-a[1]);
    const x=b[0]+dx*31+dz*100,z=b[1]+dz*31-dx*100,yaw=Math.atan2(-dx,-dz);
    env.RRO_TEST_STOP=stop;
    saveReturn(db).run(id,regionId,city.revision,x+1.75*Math.cos(yaw),cityPiers(city)[0].level,z-1.75*Math.sin(yaw),yaw);
    saveCar(db).run(id,sku,regionId,city.revision,x,z,yaw);
  }else if(stop==="dealer"){
    ensureCityPresence(db);
    db.prepare("INSERT INTO vehicle_energy VALUES(?,?,?,?)").run(id,sku,0,24000);
    const site=cityDealers(db,regionId)[0];
    env.RRO_TEST_STOP=stop;
    saveReturn(db).run(id,regionId,city.revision,site.x,site.level,site.z-8,Math.PI);
    saveCar(db).run(id,sku,regionId,city.revision,site.x+18,site.z+4,Math.PI*.5);
  }else if(stop==="fishing"){
    ensureCityPresence(db);
    const site=cityPiers(city)[0];
    env.RRO_TEST_STOP=stop;
    saveReturn(db).run(id,regionId,city.revision,site.x-site.dx*4,site.level,site.z-site.dz*4,Math.atan2(-site.dx,-site.dz));
  }else if(stop){
    ensureCityPresence(db);
    const {x,z,level}=cityServices(db,regionId).find(p=>p.kind===stop);
    env.RRO_TEST_STOP=stop;
    saveReturn(db).run(id,regionId,city.revision,x+(stop==="fuel"?1.6:0),level,z-8,Math.PI);
    saveCar(db).run(id,sku,regionId,city.revision,x+3.7,z,0);
    spend(db,"",id,Date.now(),45,20);
    db.prepare("INSERT INTO vehicle_energy VALUES(?,?,?,?)").run(id,sku,0,1900);
  }else if(host){
    const target=cityRestaurant(db,regionId);
    // Restore this pedestrian on the far sidewalk across from the host.
    // The region's starter apartment need not face the restaurant.
    const {doorNormal:[nx,nz],path,entrance,driveway,padCm}=target.access;
    const [x,z]=path.at(-1),dx=entrance[0]-driveway[0],dz=entrance[1]-driveway[1];
    const road=((entrance[1]-z)*dx-(entrance[0]-x)*dz)/(nz*dx-nx*dz);
    assert.ok(Number.isFinite(road)&&road>0,"No street opposite the test restaurant");
    ensureCityPresence(db);
    saveReturn(db).run(id,regionId,city.revision,x+nx*(road+9.5),padCm*.01,z+nz*(road+9.5),Math.atan2(nx,nz));
    const job=cityRestaurants(db,regionId).find(w=>w.restaurantId!==target.restaurantId);
    if(apply)env.RRO_TEST_APPLY="yes";
    for(const who of (apply?[other.id]:[id,other.id]))db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,'server',?)")
      .run("job-"+who,who,work&&who===id?target.restaurantId:job.restaurantId,regionId,Date.now());
    const post=async(path,body)=>{
      const r=await fetch(url+"/v1/"+path,{method:"POST",headers:{Authorization:"Bearer "+other.sessionToken,"content-type":"application/json"},body:JSON.stringify(body)});
      const data=await r.json();
      assert.ok(r.ok,JSON.stringify(data.error));
      return data;
    };
    const {id:shift}=await post("restaurants/"+target.restaurantId+"/visit",{partySize:1});
    await post("shifts/"+shift+"/join",{kind:"guest",roleId:"",partySize:1});
    live.createParty(shift,"npc",null,2);
    live.snapshot(shift);
    env.RRO_TEST_SHIFT=shift;
  }else if(invite||furnish){
    const owner=furnish?{sessionToken,id}:other;
    const {sessionId}=authenticateSession(db,owner.sessionToken);
    const lot=city.trip.unit;
    cityPresence(db,owner.id,sessionId,{regionId,action:"start"});
    cityPresence(db,owner.id,sessionId,{regionId,action:"presence",revision:city.revision,mode:"foot",
      x:lot.sign[0],z:lot.sign[1],y:lot.padCm*.01,yaw:0});
    const market=housing(db,owner.id,regionId,undefined,undefined,lot.shape,lot.lot);
    housingCheckout(db,owner.id,sessionId,{regionId,action:"rent",listingId:lot.model,area:lot.area,move:true,
      apartmentFloor:1,expectedCents:-market.listings[0].rentCents,parcel:market.streetParcel,version:market.version});
    if(furnish){
      env.RRO_TEST_FURNISH="yes";
      changeStyle(db,id,{action:"buy",itemId:"top-1"});
      const home=housing(db,id);
      const layout=home.home.layout;
      if(games){
        env.RRO_TEST_FURNISH="games";
        layout.objects=[["pool-table",0,5],["pinball",0,0],["dart-board",5,0],["chair",7,5],
          ["table-two",8,5],["mini-fridge",7,7],["mini-range",6,7],["plants",2,0]].map(([definitionId,x,y],i)=>
          ({id:"play-"+i,definitionId,x,y,rotation:i===3?270:0}));
        db.prepare("UPDATE player_housing SET layout_json=? WHERE character_id=?").run(JSON.stringify(layout),id);
      }
      const request={action:"sleep",street:true,ownerId:id,siteId:home.home.siteId,version:home.version,
        x:1.5,y:2.5,bedId:home.home.layout.objects.find(p=>p.definitionId==="bed")?.id??"absent"};
      assert.throws(()=>homeVisit(db,id,sessionId,request),/Walk inside/);
      leaveCity(db,id);
      const p=doorstep(lot);
      saveReturn(db).run(id,regionId,city.revision,p.x,p.y,p.z,p.yaw);
    }else{
      homeVisit(db,other.id,sessionId,{action:"grant",access:"invite",code:visitDirectory(db,id).code});
      timer=setInterval(()=>{if(currentPresence(db,id)===other.id)entered=true;},25);
    }
  }else{
    const peer=cityPresence(db,other.id,"test",{regionId,action:"start"}).spawn;
    curb={x:peer.x+4,z:peer.z+city.trip.unit.facing*2};
    saveCar(db).run(id,sku,regionId,city.revision,curb.x,curb.z,Math.PI/2);
    const broadcast=()=>cityPresence(db,other.id,"test",{regionId,action:"presence",revision:city.revision,...peer,x:peer.x+2});
    broadcast();
    timer=setInterval(broadcast,2000);
  }
  if(stream)env.RRO_TEST_STREAM="1";
  if(cabin)env.RRO_TEST_CABIN=root;
  const mode=cabin?["--position","-32000,-32000","--resolution","1600x900","--rendering-method","forward_plus","--rendering-driver","vulkan","--max-fps","60"]:["--headless"];
  const source=process.argv.slice(2).find(x=>x.startsWith("--package="))?.slice(10);
  env.RRO_TEST_PACKAGE=source?"1":"";
  let target={exe:process.env.GODOT??"godot",project:"apps/client-godot"};
  if(source||cabin){
    workdir=mkdtempSync(resolve(tmpdir(),"rr-"));
    if(source){
      const local=!!approach&&process.argv.includes("--local-lane");
      if(local)console.log("Checking temporary package copy with development scripts");
      target=copyCityProject(source,workdir,process.argv.includes("--rtx")?"rtx-game":"game",local);
    }
    env.APPDATA=env.LOCALAPPDATA=env.XDG_DATA_HOME=workdir;
  }
  const child=spawn(target.exe,[...mode,"--audio-driver","Dummy","--path",target.project,
    "--script",resolve(approach?"tools/three/check-relay-lane.gd":"tools/three/check-city-client.gd")],{env,timeout:100000,windowsHide:true});
  let log="";
  for(const pipe of [child.stdout,child.stderr])pipe.on("data",data=>{
    log+=data;
    process.stdout.write(data);
    if(log.includes("SCRIPT ERROR:"))child.kill();
  });
  const [code]=await once(child,"close");
  assert.equal(code,0);
  assert.match(log,approach?/Relay lane complete/:stream?/Regional streaming complete/:ride?/Regional crew ride complete/:studio?/Restaurant studio round trip complete/:games?/Games and seated breakfast complete/:furnish?/Bed and wardrobe complete/:first?/First address complete/:stop?/Street service complete/:invite?/City invitation round trip complete/:work?/Work trip and cancellation complete/:host?/City host round trip complete/:/City client round trip complete/);
  assert.doesNotMatch(log,/SCRIPT ERROR|ERROR: (?!Failed to read the root certificate store)|ObjectDB instances leaked/i);
  if(approach){
    const parked=readCar(db).get(id,sku,regionId,city.revision);
    const site=cityServices(db,regionId).find(p=>p.kind==="fuel");
    assert.ok(Math.abs(Math.abs(parked.x-site.x)-3.7)<1.1&&Math.abs(parked.z-site.z)<1.1);
  }else if(ride){
    const parked=readCar(db).get(id,sku,regionId,city.revision);
    assert.ok(Math.hypot(parked.x-curb.x,parked.z-curb.z)>.2);
  }else if(studio){
    const layout=getLayout(db,content,env.RRO_TEST_STUDIO,false);
    assert.equal(layout.cells.find(c=>c.x===studioTile.x&&c.y===studioTile.y).surfaceId,"ink-checker");
  }else if(apply){
    assert.ok(db.prepare("SELECT id FROM employments WHERE character_id=?").get(id));
  }else if(first){
    assert.doesNotMatch(log,/City request failed:/);
    const moved=housing(db,id);
    assert.equal(moved.cashCents,9000000);
    if(first==="family"){
      assert.equal(moved.home.tenure,"family");
      assert.ok(moved.home.cityLot);
    }else assert.equal(moved.home,null);
  }else if(stop==="flood"){
    const parked=readCar(db).get(id,sku,regionId,city.revision);
    assert.ok(cityServices(db,regionId).some(p=>p.kind==="fuel"&&Math.hypot(parked.x-p.x,parked.z-p.z)<25));
    assert.equal(db.prepare("SELECT damage FROM vehicle_contracts WHERE sku=? AND character_id=?").get(sku,id).damage,100);
  }else if(stop==="dealer"){
    assert.equal(db.prepare("SELECT meters FROM vehicle_energy WHERE character_id=? AND sku=?").get(id,sku).meters,24000);
    const collected=db.prepare("SELECT p.sku,x,z FROM city_parking p JOIN personal_vehicles v USING(character_id,sku) WHERE p.character_id=? AND v.selected=1").get(id);
    assert.notEqual(collected.sku,sku);
    assert.equal(Math.abs(collected.x-cityDealers(db,regionId)[0].x),18);
    assert.equal(db.prepare("SELECT COUNT(*) AS n FROM street_parking WHERE character_id=?").get(id).n,0);
  }else if(stop==="fishing"){
    const gear=JSON.parse(db.prepare("SELECT gear FROM fishing_gear WHERE character_id=?").get(id).gear);
    assert.ok(gear.equipped.rod);
    assert.ok(!gear.cast);
  }else if(stop==="clinic"){
    const health=condition(db,"",id,Date.now(),Date.now());
    assert.equal(health.physical,health.physicalMax);
    assert.equal(health.mental,health.mentalMax);
  }else if(stop==="fuel"){
    assert.ok(db.prepare("SELECT meters FROM vehicle_energy WHERE character_id=?").get(id).meters<1900);
    assert.ok(db.prepare("SELECT snack_id FROM station_snacks WHERE character_id=?").get(id).snack_id);
  }else if(games){
    assert.equal(db.prepare("SELECT remaining FROM rested_xp WHERE character_id=?").get(id).remaining,75);
    assert.equal(JSON.parse(db.prepare("SELECT provisions FROM households WHERE character_id=?").get(id).provisions).meal,undefined);
  }else if(furnish){
    assert.equal(db.prepare("SELECT owner_id FROM home_sleep WHERE character_id=?").get(id).owner_id,id);
    assert.equal(JSON.parse(db.prepare("SELECT creator_json FROM characters WHERE id=?").get(id).creator_json).top,1);
  }else if(invite){
    assert.ok(entered);
    assert.equal(currentPresence(db,id),null);
    assert.deepEqual(visitDirectory(db,id).homes,[]);
  }else if(!host&&!stream){
    const result=housing(db,id);
    assert.equal(result.home.tenure,"own");
    assert.equal(result.home.parcel.lot,city.trip.unit.lot);
    assert.equal(result.home.layout.cells[0].surfaceId,"ink-checker");
    const parked=readCar(db).get(id,sku,regionId,city.revision);
    assert.ok(parked.x<curb.x-.25 && Math.abs(parked.z-curb.z)<.1);
  }
}finally{
  clearInterval(timer);
  await sockets.close();
  server.close();
  live.stop();
  db.close();
  if(workdir)await rm(workdir,{force:true,recursive:true,maxRetries:8,retryDelay:250});
}
