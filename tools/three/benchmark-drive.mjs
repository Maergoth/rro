// Windows native 4K replay. Use the extracted, initialized game directory.
// node tools/three/benchmark-drive.mjs run/world-pass/playtest-<id>/client jp-kanto run/drive/01
import assert from "node:assert/strict";
import {spawn} from "node:child_process";
import {once} from "node:events";
import {existsSync,readFileSync,mkdirSync,writeFileSync,mkdtempSync} from "node:fs";
import {dirname,resolve} from "node:path";
import {fileURLToPath} from "node:url";
import {setTimeout as delay} from "node:timers/promises";
import {loadContent} from "../../dist/server/content.js";
import {createDatabase} from "../../dist/server/database.js";
import {createHttpServer} from "../../dist/server/http-server.js";
import {LiveService} from "../../dist/server/live-service.js";
import {attachRealtime} from "../../dist/server/realtime.js";
import {signup} from "../../dist/server/auth.js";
import {train} from "../../dist/server/training.js";
import {buyStartingCar} from "../../dist/server/starting-car.js";
import {startingDevice} from "../../dist/server/personal-devices.js";
import {getCity,cityRestaurant,cityRestaurants} from "../../dist/server/city-world.js";
import {cityCourt} from "../../dist/server/city-guest-parking.js";
import {saveCar,ensureCityPresence,saveReturn} from "../../dist/server/city-presence-store.js";
import {watchDrive} from "./drive-watch.mjs";

const [client,region,output,...requested]=process.argv.slice(2);
assert(client && region && output,"Expected client directory, region, output directory and optional preset names");
const presets=["Performance","Balanced","High","Ultra","Ultra RT"];
const order=requested.length?requested:presets;
assert(order.every(x=>presets.includes(x)));
const pkg=resolve(client),engine=resolve(pkg,"rtx-engine/godot.windows.editor.x86_64.exe");
const project=resolve(pkg,"rtx-game");
const release=JSON.parse(readFileSync(resolve(pkg,"rro-release.json"),"utf8"));
const script=fileURLToPath(new URL("benchmark-drive.gd",import.meta.url));
const address=process.env.RRO_DRIVE_ADDRESS||"";
const distance=Number(process.env.RRO_DRIVE_LENGTH||384);
assert(distance>=32 && distance<=2048);
assert(existsSync(engine) && existsSync(resolve(project,"scripts/main.gd")),"Initialize both import caches and common files from a trusted package first.");
mkdirSync(output,{recursive:true});
const wall=Date.now.bind(Date);
// Offset only this fixture's simulation calendar. Continue ticking at real
// time and start each preset at the same local lunch period.
const instant=Date.parse(process.env.RRO_DRIVE_UTC??(region==="jp-kanto"?"2026-12-28T03:15:00Z":"2026-12-28T18:15:00Z"));
assert(Number.isFinite(instant));
let offset=0;
Date.now=()=>wall()+offset;
function player(db,content,username){
  const {account,sessionToken}=signup(db,content,{username,password:"TestingHomes123",email:username+"@test.invalid",displayName:username});
  const id=account.characterId;
  train(db,content,id,{starter:true,points:1,strengths:["dexterity","dexterity","luck","stamina","intellect"],skills:["cook-fundamental-1"]});
  buyStartingCar(db,content,id,{bike:true});
  startingDevice(db,id);
  db.prepare("INSERT INTO career_paths VALUES(?,'solo')").run(id);
  db.prepare("UPDATE characters SET home_region_id=?,cash_cents=9000000 WHERE id=?").run(region,id);
  return {id,sessionToken};
}
async function drive(name,monitor,holder){
  offset=instant-wall();
  const content=loadContent(),db=createDatabase(":memory:",content);
  const driver=player(db,content,"Morgan"),guest=player(db,content,"AJones");
  const city=getCity(region),target=cityRestaurant(db,region);
  const sku="boardwalk-surf-wagon-00";
  db.prepare("INSERT INTO personal_vehicles (character_id,sku,selected) VALUES(?,?,1)").run(driver.id,sku);
  const live=LiveService.career(db,content),server=createHttpServer(db,content,live);
  const sockets=attachRealtime(server,db,live);
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  const url="http://127.0.0.1:"+server.address().port;
  try{
    live.start();
    const job=cityRestaurants(db,region).find(x=>x.restaurantId!==target.restaurantId);
    db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,'server',?)")
      .run("guest-job",guest.id,job.restaurantId,region,Date.now());
    async function post(path,body){
      const r=await fetch(url+"/v1/"+path,{method:"POST",headers:{Authorization:"Bearer "+guest.sessionToken,"content-type":"application/json"},body:JSON.stringify(body)});
      const data=await r.json();
      assert.ok(r.ok,JSON.stringify(data.error));
      return data;
    }
    const {id:shift}=await post("restaurants/"+target.restaurantId+"/visit",{partySize:1});
    await post("shifts/"+shift+"/join",{kind:"guest",roleId:"",partySize:1});
    for(const size of [2,3,2])live.createParty(shift,"npc",null,size);
    live.snapshot(shift);
    ensureCityPresence(db);
    const {x,z,yaw}=cityCourt(city.trip)[4];
    saveCar(db).run(driver.id,sku,region,city.revision,x,z,yaw);
    let view=null;
    if(address){
      const matches=city.ordinary.filter(s=>s.address===address);
      assert.equal(matches.length,1,"Expected a single surveyed entrance at "+address);
      const lot=matches[0];
      const heading=Math.atan2(lot.entrance[0]-lot.centerX,lot.entrance[1]-lot.centerZ);
      view={address,lot:lot.lot,x:lot.centerX+Math.sin(heading)*2.4,z:lot.centerZ+Math.cos(heading)*2.4,yaw:heading};
      saveReturn(db).run(driver.id,region,city.revision,view.x,lot.padCm*.01,view.z,view.yaw);
    }else{
      saveReturn(db).run(driver.id,region,city.revision,x-1.75*Math.cos(yaw),city.trip.access.padCm*.01,z+1.75*Math.sin(yaw),yaw-Math.PI*.5);
    }
    if(monitor.busy)return false;
    const dir=mkdtempSync(resolve(output,name.replaceAll(" ","-")+"-"));
    const env=Object.fromEntries(Object.entries(process.env).filter(([k])=>!k.startsWith("RRO_")));
    for(const k of ["APPDATA","LOCALAPPDATA","XDG_DATA_HOME","XDG_CONFIG_HOME","XDG_CACHE_HOME","HOME","USERPROFILE","TEMP","TMP"])env[k]=dir;
    Object.assign(env,{RRO_CAREER_TOKEN:driver.sessionToken,RRO_CAREER_URL:url,RRO_REMOTE_WORLD:url,RRO_DRIVE_PRESET:name,
      RRO_DRIVE_FOOT:view?JSON.stringify(view):"",RRO_DRIVE_PATH:JSON.stringify(city.trip.route),RRO_DRIVE_LENGTH:String(distance),RRO_DRIVE_OUT:dir});
    const params=["--position","-25000,-25000","--resolution","3840x2160","--disable-vsync","--rendering-method","forward_plus","--rendering-driver","vulkan",
      "--audio-driver","Dummy","--path",project,"--log-file",resolve(dir,"godot.log"),"--script",script];
    console.log("Starting",region,name,release.tag,dir);
    const child=holder.child=spawn(engine,params,{cwd:dirname(engine),env,windowsHide:true,timeout:420000});
    monitor.start(child.pid);
    let log="";
    for(const pipe of [child.stdout,child.stderr])pipe.on("data",data=>{
      log+=data;
      if(/SCRIPT ERROR:/.test(log))child.kill();
    });
    const [code]=await once(child,"close");
    holder.child=null;
    writeFileSync(resolve(dir,"run.log"),log);
    if(holder.interrupted)return false;
    const checks=log.split(/\r?\n/).filter(x=>/Drive ready|Samples |Drive complete|ERROR|failed|status=4/.test(x));
    console.log(checks.slice(-10).join("\n"));
    assert.equal(code,0);
    assert.match(log,/Drive complete/);
    assert.doesNotMatch(log,/SCRIPT ERROR|HTTP status=[45]\d\d|SHADER ERROR/);
    const data=JSON.parse(readFileSync(resolve(dir,"frames.json")));
    assert(data.legs.length===2 && data.legs.every(x=>x.length>20));
    assert.equal(data.errors,0);
    const times=data.legs.flat().map(row=>row[0]).sort((a,b)=>b-a);
    const fps=x=>(x.length*1e6/x.reduce((a,b)=>a+b,0)).toFixed(1);
    console.log(name,"FPS",fps(times),"1% low",fps(times.slice(0,Math.ceil(.01*times.length))),"max ms",times[0]/1000);
    writeFileSync(resolve(dir,"verified.json"),JSON.stringify({release,region,name,instant,view,target:target.restaurantId,process:monitor.samples}));
    return true;
  }finally{
    await sockets.close();
    server.close();
    live.stop();
    db.close();
  }
}
for(const name of order){
  for(;;){
    const holder={child:null,interrupted:false};
    const monitor=await watchDrive(engine,()=>{
      holder.interrupted=true;
      if(holder.child?.exitCode===null)holder.child.kill();
    });
    try{
      if(monitor.busy)console.log("Waiting for the player to finish before measuring",name);
      await monitor.waitForIdle();
      await delay(3000);
      if(!monitor.busy && await drive(name,monitor,holder))break;
      console.log("Discarding overlapping run and waiting for a clean sample");
    }finally{await monitor.stop();}
  }
}
