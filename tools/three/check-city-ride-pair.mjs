// node tools/three/check-city-ride-pair.mjs path/to/client [park|passenger-drop|driver-drop|flood|impact] [--swap] [--local-ride]
// Two separate Godot processes, isolated settings, an ephemeral loopback API and a fresh SQLite world per case.
import assert from "node:assert/strict";
import {spawn} from "node:child_process";
import {once} from "node:events";
import {cpSync,existsSync,mkdirSync,mkdtempSync,readFileSync} from "node:fs";
import {rm} from "node:fs/promises";
import {tmpdir} from "node:os";
import {resolve} from "node:path";
import {loadContent} from "../../dist/server/content.js";
import {createDatabase} from "../../dist/server/database.js";
import {createHttpServer} from "../../dist/server/http-server.js";
import {LiveService} from "../../dist/server/live-service.js";
import {attachRealtime} from "../../dist/server/realtime.js";
import {signup} from "../../dist/server/auth.js";
import {train} from "../../dist/server/training.js";
import {buyStartingCar} from "../../dist/server/starting-car.js";
import {startingDevice} from "../../dist/server/personal-devices.js";
import {getCity} from "../../dist/server/city-world.js";
import {cityCourt} from "../../dist/server/city-guest-parking.js";
import {saveCar,readCar,ensureCityPresence,saveReturn} from "../../dist/server/city-presence-store.js";
import {cityPiers,cityServices} from "../../dist/server/city-services.js";
import {inSharedRide} from "../../dist/server/shared-ride.js";

const root=resolve(process.argv[2]),swap=process.argv.includes("--swap");
const cases=["park","passenger-drop","driver-drop","flood","impact"];
const local=process.argv.includes("--local-ride");
const selected=process.argv.slice(3).filter(x=>!["--swap","--local-ride"].includes(x));
assert.ok(selected.every(x=>cases.includes(x)));
const source=JSON.parse(readFileSync(resolve(root,"rro-release.json"),"utf8"));
const content=loadContent(),regionId="us-mid-atlantic",city=getCity(regionId),sku="boardwalk-surf-wagon-00";
const engine={game:resolve(root,"godot.exe"),"rtx-game":resolve(root,"rtx-engine/godot.windows.editor.x86_64.exe")};
const work=mkdtempSync(resolve(tmpdir(),"rro-city-pair-"));
const plans={driver:swap?"rtx-game":"game",passenger:swap?"game":"rtx-game"};
console.log(source,plans,local?"with local city_ride.gd":"pristine package");
try{
  for(const [name,path] of Object.entries(engine)){
    assert.ok(existsSync(path),path);
    cpSync(resolve(root,name),resolve(work,name),{recursive:true});
    if(local)cpSync("apps/client-godot/scripts/city_ride.gd",resolve(work,name,"scripts/city_ride.gd"));
  }
  for(const scenario of selected.length?selected:cases)await run(scenario);
}finally{await rm(work,{force:true,recursive:true,maxRetries:8,retryDelay:250});}

async function run(scenario){
  const shared=resolve(work,scenario);
  mkdirSync(shared);
  const db=createDatabase(":memory:",content);
  ensureCityPresence(db);
  const live=LiveService.career(db,content),server=createHttpServer(db,content,live);
  const sockets=attachRealtime(server,db,live);
  const running=new Set();
  try{
    const origin=cityCourt(city.trip)[4];
    // Point across the public parking court at the rider's parked car.
    if(scenario==="impact")origin.yaw=Math.PI*.5;
    let level=city.trip.access.padCm*.01;
    if(scenario==="flood"){
      const [a,b]=city.trip.route.slice(-2),dx=Math.sign(b[0]-a[0]),dz=Math.sign(b[1]-a[1]);
      Object.assign(origin,{x:b[0]+dx*31+dz*100,z:b[1]+dz*31-dx*100,yaw:Math.atan2(-dx,-dz)});
      level=cityPiers(city)[0].level;
    }
    const {x,z,yaw}=origin;
    function player(username,side,leader){
      const {account,sessionToken}=signup(db,content,{username,password:"TestingHomes123",email:username+"@test.invalid",displayName:username});
      const id=account.characterId;
      train(db,content,id,{starter:true,points:1,strengths:["dexterity","dexterity","luck","stamina","intellect"],skills:["cook-fundamental-1"]});
      buyStartingCar(db,content,id,{bike:true});
      startingDevice(db,id);
      if(!leader)db.prepare("INSERT INTO crews VALUES(?,?)").run(id,id);
      db.prepare("INSERT INTO crew_members VALUES(?,?,?,0)").run(id,leader??id,"auto");
      db.prepare("INSERT INTO career_paths VALUES(?,?)").run(id,leader?"join":"create");
      db.prepare("UPDATE characters SET home_region_id=?,cash_cents=9000000 WHERE id=?").run(regionId,id);
      db.prepare("INSERT INTO personal_vehicles (character_id,sku,selected) VALUES(?,?,1)").run(id,sku);
      const bay=leader?cityCourt(city.trip)[0]:origin;
      saveCar(db).run(id,sku,regionId,city.revision,bay.x,bay.z,bay.yaw);
      saveReturn(db).run(id,regionId,city.revision,x+1.75*side*Math.cos(yaw),level,z-1.75*side*Math.sin(yaw),yaw+side*Math.PI*.5);
      return {id,sessionToken,bay};
    }
    const driver=player("Morgan",-1),passenger=player("AJones",1,driver.id);
    server.listen(0,"127.0.0.1");
    await once(server,"listening");
    const url="http://127.0.0.1:"+server.address().port;
    async function launch(role,who,reconnect=false){
      const build=plans[role],profile=resolve(shared,role);
      mkdirSync(profile,{recursive:true});
      const env={...process.env,APPDATA:profile,LOCALAPPDATA:profile,XDG_DATA_HOME:profile,
        RRO_TEST_URL:url,RRO_TEST_TOKEN:who.sessionToken,RRO_TEST_RIDE:"pair",RRO_TEST_CABIN:"",RRO_TEST_SHIFT:"",
        PAIR_ROLE:role,PAIR_CASE:scenario,PAIR_RECONNECT:reconnect?"1":"",PAIR_DRIVER:driver.id,PAIR_DIR:shared};
      const child=spawn(engine[build],["--headless","--max-fps","60","--audio-driver","Dummy",
        "--path",resolve(work,build),"--script",resolve("tools/three/check-city-ride-pair.gd")],
        {env,windowsHide:true,timeout:96000});
      running.add(child);
      let log="",cut=false;
      for(const stream of [child.stdout,child.stderr])stream.on("data",chunk=>{
        log+=chunk;
        process.stdout.write(chunk);
        if(log.includes("SCRIPT ERROR:"))child.kill();
        if(!cut && log.includes("PAIR_DROP_NOW")){
          cut=true;
          child.kill();
        }
      });
      const [code]=await once(child,"close");
      running.delete(child);
      assert.doesNotMatch(log,/SCRIPT ERROR|ERROR: (?!Failed to read the root certificate store)|ObjectDB instances leaked/i);
      if(!reconnect&&scenario===role+"-drop")return assert.ok(cut);
      assert.equal(code,0);
      assert.ok(log.includes(role+" "+scenario+" complete"));
    }
    await Promise.all([launch("driver",driver),launch("passenger",passenger)]);
    if(scenario==="driver-drop")await launch("driver",driver,true);
    if(scenario==="passenger-drop")await launch("passenger",passenger,true);
    const row=person=>readCar(db).get(person.id,sku,regionId,city.revision);
    const at=row(driver),dist=p=>Math.hypot(at.x-p.x,at.z-p.z);
    assert.equal(inSharedRide(db,driver.id,Date.now()),false);
    assert.ok(scenario==="driver-drop"?dist(origin)<.05:dist(origin)>.2);
    assert.deepEqual({...row(passenger)},{x:passenger.bay.x,z:passenger.bay.z,yaw:passenger.bay.yaw});
    const seen=role=>JSON.parse(readFileSync(resolve(shared,role+".json"),"utf8"));
    const a=seen("driver"),b=seen("passenger");
    assert.ok(dist(a)<.05&&dist(b)<.05);
    assert.ok(Math.hypot(...b.own.map((v,i)=>v-[passenger.bay.x,passenger.bay.z][i]))<.05);
    assert.ok(Math.hypot(a.player[0]-b.player[0],a.player[1]-b.player[1])>.65);
    if(scenario==="impact"){
      assert.ok(db.prepare("SELECT damage FROM vehicle_contracts WHERE sku=? AND character_id=?").get(sku,driver.id).damage>0);
    }else if(scenario==="flood"){
      assert.ok(cityServices(db,regionId).some(p=>p.kind==="fuel"&&dist(p)<25));
      assert.equal(db.prepare("SELECT damage FROM vehicle_contracts WHERE sku=? AND character_id=?").get(sku,driver.id).damage,100);
      assert.ok(Math.hypot(a.player[0]-b.player[0],a.player[1]-b.player[1])<2.);
    }
    assert.ok(!db.prepare("SELECT damage FROM vehicle_contracts WHERE sku=? AND character_id=?").get(sku,passenger.id)?.damage);
    console.log("Verified",scenario,{parking:at,driver:a,passenger:b});
  }finally{
    await Promise.all([...running].map(async child=>{const closed=once(child,"close");child.kill();await closed;}));
    await sockets.close();
    server.close();
    live.stop();
    db.close();
  }
}
