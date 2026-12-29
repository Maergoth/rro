// node tools/three/check-city-ride-pair.mjs path/to/client [park|dashboard|passenger-drop|driver-drop|flood|curb-flood|impact|gas|electric|tow] [--swap] [--local-ride]
// Two separate Godot processes, isolated settings, an ephemeral loopback API and a fresh SQLite world per case.
// Rendered review only with explicit approval. Pass --capture=run/ride-review to save the two views.
import assert from "node:assert/strict";
import {spawn} from "node:child_process";
import {once} from "node:events";
import {cpSync,existsSync,mkdirSync,mkdtempSync,readdirSync,readFileSync,writeFileSync} from "node:fs";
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
import {pumpPrice} from "../../dist/server/vehicle-energy.js";
import {copyCityProject} from "./city-test-package.mjs";

const root=resolve(process.argv[2]),swap=process.argv.includes("--swap");
const cases=["park","dashboard","passenger-drop","driver-drop","flood","curb-flood","impact","gas","electric","tow"];
const local=process.argv.includes("--local-ride");
const cold=process.argv.includes("--cold-board");
const cabinDelay=process.argv.includes("--cold-cabin");
const capture=process.argv.slice(3).find(x=>x.startsWith("--capture="))?.slice(10);
const selected=process.argv.slice(3).filter(x=>!["--swap","--local-ride","--cold-board","--cold-cabin"].includes(x)&&!x.startsWith("--capture="));
assert.ok(selected.every(x=>cases.includes(x)));
const source=JSON.parse(readFileSync(resolve(root,"rro-release.json"),"utf8"));
const content=loadContent(),regionId="us-mid-atlantic",city=getCity(regionId);
const engine={};
// Keep the user directory short. Vulkan appends shader keys that approach
// the Windows path limit even with a short profile name.
const work=mkdtempSync(resolve(tmpdir(),"rr-"));
const plans={driver:swap?"rtx-game":"game",passenger:swap?"game":"rtx-game"};
console.log(source,plans,local?"with development scripts":"pristine package");
try{
  for(const name of Object.values(plans)){
    engine[name]=copyCityProject(root,work,name).exe;
    // Keep ride, city streaming and its helpers in step. Preserve the fork's
    // engine-specific logger and imports even when testing development code.
    if(local)for(const dir of ["scripts","runtime3d"]){
      const from=resolve("apps/client-godot",dir);
      for(const file of readdirSync(from))if(/\.(gd|gdshader|gdshaderinc)$/.test(file)&&file!=="streamline_watch.gd"){
        cpSync(resolve(from,file),resolve(work,name,dir,file));
      }
    }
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
    const ev=scenario==="electric"||scenario==="dashboard",sku=ev?"comet-electric-fastback-00":"boardwalk-surf-wagon-00";
    const fill=["electric","gas"].includes(scenario);
    const relay=(fill||scenario==="tow")&&cityServices(db,regionId).find(site=>site.kind==="fuel");
    const origin=relay?{x:relay.x+3.7,z:relay.z,yaw:0}:cityCourt(city.trip)[4];
    // Point across the public parking court at the rider's parked car.
    if(scenario==="impact")origin.yaw=Math.PI*.5;
    let level=relay?relay.level:city.trip.access.padCm*.01;
    const sidewalk=scenario==="curb-flood";
    const witness={};
    if(scenario==="flood"||sidewalk){
      const [a,b]=city.trip.route.slice(-2),dx=Math.sign(b[0]-a[0]),dz=Math.sign(b[1]-a[1]);
      // Stand on Shore Walk on the same coast as the driver. Leave room
      // between the car and the water for several real presence updates.
      const lead=sidewalk?6:31;
      Object.assign(origin,{x:b[0]+dx*lead+dz*100,z:b[1]+dz*lead-dx*100,yaw:Math.atan2(-dx,-dz)});
      Object.assign(witness,{x:b[0]+dz*106,z:b[1]-dx*106});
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
      const bay=leader?(relay?{x:relay.x-3.7,z,yaw:0}:cityCourt(city.trip)[0]):origin;
      saveCar(db).run(id,sku,regionId,city.revision,bay.x,bay.z,bay.yaw);
      if(relay){
        // Stand the observer behind the driver's car with a view down the hose.
        saveReturn(db).run(id,regionId,city.revision,relay.x+(ev?5.8:1.6),level,z+(leader?5:-6),leader?0:Math.PI);
        if(fill&&!leader)db.prepare("INSERT INTO vehicle_energy VALUES(?,?,?,?)").run(id,sku,0,12600);
      }else if(sidewalk&&leader)saveReturn(db).run(id,regionId,city.revision,witness.x,level,witness.z,yaw);
      else saveReturn(db).run(id,regionId,city.revision,x+1.75*side*Math.cos(yaw),level,z-1.75*side*Math.sin(yaw),yaw+side*Math.PI*.5);
      return {id,sessionToken,bay};
    }
    const driver=player("Morgan",-1),passenger=player("AJones",1,driver.id);
    // Observe the first boarding confirmation at the real server. The test
    // driver deliberately yields no frames until this response has left.
    const coldBoard=cold&&["park","dashboard"].includes(scenario);
    if(coldBoard)server.on("request",(req,res)=>{
      const board=resolve(shared,"boarded");
      if(req.url==="/v1/city"&&req.headers.authorization==="Bearer "+driver.sessionToken&&!existsSync(board)&&existsSync(resolve(shared,"boarding"))){
        res.once("finish",()=>{if(res.statusCode===200)writeFileSync(board,"");});
      }
    });
    server.listen(0,"127.0.0.1");
    await once(server,"listening");
    const url="http://127.0.0.1:"+server.address().port;
    async function launch(role,who,reconnect=false){
      // Profiles remain separate. After the first (cold) run the same
      // engine may reuse its shader cache across street destinations.
      const build=plans[role],profile=resolve(work,role[0]);
      mkdirSync(profile,{recursive:true});
      const output=capture?resolve(capture,scenario,role):"";
      if(output)mkdirSync(output,{recursive:true});
      const env={...process.env,APPDATA:profile,LOCALAPPDATA:profile,XDG_DATA_HOME:profile,
        RRO_TEST_URL:url,RRO_TEST_TOKEN:who.sessionToken,RRO_TEST_RIDE:"pair",RRO_TEST_CABIN:output,RRO_TEST_SHIFT:"",
        PAIR_ROLE:role,PAIR_CASE:scenario,PAIR_RECONNECT:reconnect?"1":"",PAIR_DRIVER:driver.id,PAIR_DIR:shared,PAIR_COLD:coldBoard?"1":"",
        PAIR_CABIN_DELAY:cabinDelay?"1":"",PAIR_GRIP:local?"1":""};
      const mode=output?["--position","-32000,-32000","--resolution","1600x900","--rendering-method","forward_plus","--rendering-driver","vulkan"]:["--headless"];
      const child=spawn(engine[build],[...mode,"--max-fps","60","--audio-driver","Dummy",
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
    assert.ok(scenario==="driver-drop"||fill?dist(origin)<.05:dist(origin)>.2);
    assert.deepEqual({...row(passenger)},{x:passenger.bay.x,z:passenger.bay.z,yaw:passenger.bay.yaw});
    const seen=role=>JSON.parse(readFileSync(resolve(shared,role+".json"),"utf8"));
    const a=seen("driver"),b=seen("passenger");
    assert.ok(dist(a)<.05);
    if(sidewalk){
      assert.ok(b.cleared&&b.travel>(local?24:18));
      assert.ok(Math.hypot(b.player[0]-witness.x,b.player[1]-witness.z)<.05);
    }else assert.ok(dist(b)<.05);
    assert.ok(Math.hypot(...b.own.map((v,i)=>v-[passenger.bay.x,passenger.bay.z][i]))<.05);
    assert.ok(Math.hypot(a.player[0]-b.player[0],a.player[1]-b.player[1])>.65);
    if(scenario==="tow"){
      assert.ok(dist(relay)<25);
      assert.equal(db.prepare("SELECT cash_cents FROM characters WHERE id=?").get(driver.id).cash_cents,9000000-750);
    }else if(fill){
      const {meters}=db.prepare("SELECT meters FROM vehicle_energy WHERE character_id=? AND sku=?").get(driver.id,sku);
      const cash=id=>db.prepare("SELECT cash_cents FROM characters WHERE id=?").get(id).cash_cents;
      assert.ok(meters>=0&&meters<12600);
      assert.equal(9000000-cash(driver.id),pumpPrice(scenario,ev?60:48,ev?18000:24000,12600-meters));
      assert.equal(cash(passenger.id),9000000);
      console.log("Relay receipt",{metersRestored:12600-meters,paidCents:9000000-cash(driver.id)});
    }else if(scenario==="impact"){
      assert.ok(db.prepare("SELECT damage FROM vehicle_contracts WHERE sku=? AND character_id=?").get(sku,driver.id).damage>0);
    }else if(scenario==="flood"||sidewalk){
      assert.ok(cityServices(db,regionId).some(p=>p.kind==="fuel"&&dist(p)<25));
      assert.equal(db.prepare("SELECT damage FROM vehicle_contracts WHERE sku=? AND character_id=?").get(sku,driver.id).damage,100);
      const apart=Math.hypot(a.player[0]-b.player[0],a.player[1]-b.player[1]);
      assert.ok(sidewalk?apart>100:apart<2.);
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
