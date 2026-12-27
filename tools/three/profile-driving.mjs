// One isolated driving pass. Use the same server and driver for each client revision.
import assert from "node:assert/strict";
import {spawn} from "node:child_process";
import {once} from "node:events";
import {closeSync,mkdirSync,openSync,readFileSync} from "node:fs";
import {resolve} from "node:path";
import {fileURLToPath} from "node:url";
import {loadContent} from "../../dist/server/content.js";
import {createDatabase} from "../../dist/server/database.js";
import {createHttpServer} from "../../dist/server/http-server.js";
import {LiveService} from "../../dist/server/live-service.js";
import {attachRealtime} from "../../dist/server/realtime.js";
import {signup} from "../../dist/server/auth.js";
import {train} from "../../dist/server/training.js";
import {buyStartingCar} from "../../dist/server/starting-car.js";
import {changeHousing} from "../../dist/server/housing.js";
import {startingDevice} from "../../dist/server/personal-devices.js";
import {foundRestaurant} from "../../dist/server/layout-service.js";

const [projectDir,godotExe,outDir,preset,...args]=process.argv.slice(2);
if(!preset)throw new Error("Usage: node tools/three/profile-driving.mjs <projectDir> <godotExe> <outDir> <preset> [--smoke] [script options]");
const root=resolve(outDir),script=fileURLToPath(new URL("./profile-driving.gd",import.meta.url));
mkdirSync(root,{recursive:true});
const mode=args.includes("--smoke")?["--headless","--fixed-fps","60"]:
  ["--position","-32000,-32000","--rendering-method","forward_plus","--resolution","1920x1080","--disable-vsync"];
const reg=loadContent(),db=createDatabase(":memory:",reg),regionId="us-mid-atlantic";
function traveler(username,email,displayName){
  const user=signup(db,reg,{username,password:"TestingTrip123",email,displayName});
  const id=user.account.characterId;
  train(db,reg,id,{starter:true,points:1,strengths:["dexterity","dexterity","luck","stamina","intellect"],skills:["cook-fundamental-1"]});
  buyStartingCar(db,reg,id,{bike:true});
  db.prepare("INSERT INTO career_paths VALUES(?,'solo')").run(id);
  db.prepare("UPDATE characters SET home_region_id=?,cash_cents=9000000 WHERE id=?").run(regionId,id);
  return user;
}
const {account,sessionToken}=traveler("BayTraveler","trip@test.invalid","Morgan");
const id=account.characterId;
db.prepare("INSERT INTO personal_vehicles (character_id,sku,selected) VALUES(?, 'vesper-wedge-supercar-00',1)").run(id);
changeHousing(db,id,{action:"buy",area:"city",listingId:"townhouse",regionId,version:0});
foundRestaurant(db,reg,account,{name:"Maple Terrace",regionId,finance:true});
const diner=traveler("TripDiner","diner@test.invalid","Sam");
const guest=diner.account.characterId;
for(const key of [id,guest])startingDevice(db,key);
db.prepare(`INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at)
  SELECT 'job-test',?,id,region_id,'server',? FROM restaurants WHERE is_npc=1 AND region_id=? LIMIT 1`).run(guest,Date.now(),regionId);

const live=LiveService.career(db,reg),server=createHttpServer(db,reg,live);
const sockets=attachRealtime(server,db,live);
const logs=["stdout.log","stderr.log"].map(name=>resolve(root,name));
const descriptors=[];
try{
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  for(const file of logs)descriptors.push(openSync(file,"w"));
  const child=spawn(godotExe,[...mode,"--audio-driver","Dummy","--path",resolve(projectDir),
    "--log-file",resolve(root,"godot.log"),"--script",script,"--",root,preset,...args],{
    env:{...process.env,APPDATA:root,LOCALAPPDATA:root,XDG_DATA_HOME:root,XDG_CONFIG_HOME:root,XDG_CACHE_HOME:root,
      RRO_TEST_URL:"http://127.0.0.1:"+server.address().port,RRO_TEST_TOKEN:sessionToken,RRO_TEST_DINER:diner.sessionToken},
    stdio:["ignore",...descriptors],timeout:180000,windowsHide:true});
  const stop=()=>child.kill();
  process.once("SIGINT",stop);
  process.once("SIGTERM",stop);
  try{
    const [code,signal]=await once(child,"close");
    const log=logs.map(file=>readFileSync(file,"utf8")).join("\n");
    process.stdout.write(log);
    assert.equal(code,0,`Godot exited with ${signal??code}. See ${root}`);
    assert.doesNotMatch(log,/SCRIPT ERROR|ERROR: (?!Failed to read the root certificate store)/i);
  }finally{
    process.off("SIGINT",stop);
    process.off("SIGTERM",stop);
  }
}finally{
  for(const fd of descriptors)closeSync(fd);
  await sockets.close();
  server.close();
  live.stop();
  db.close();
}
