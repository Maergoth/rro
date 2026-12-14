// One persistent local world. Opening Play again seats the next local profile.
import {spawn} from "node:child_process";
import {randomUUID} from "node:crypto";
import {once} from "node:events";
import {existsSync,mkdirSync,readFileSync,unlinkSync,writeFileSync} from "node:fs";
import {createServer,connect} from "node:net";
import {resolve} from "node:path";
import {loadContent} from "../../dist/server/content.js";
import {createDatabase} from "../../dist/server/database.js";
import {desktopSession,logout} from "../../dist/server/auth.js";
import {createHttpServer} from "../../dist/server/http-server.js";
import {LiveService} from "../../dist/server/live-service.js";
import {attachRealtime} from "../../dist/server/realtime.js";
import {registerLocalGuest} from "../../dist/server/guest-cadence.js";

const flags=process.argv.slice(2),test=flags.includes("--test");
const rtx=flags.includes("--rtx");
const client=rtx?["--path","run/rtx-test/client","--rendering-driver","vulkan"]:["--path","apps/client-godot"];
const testPath=rtx?"../../../tools/three/":"../../tools/three/";
const graphics=test && flags.includes("--graphics");
// Never inherit an actor path into remote worlds or disposable test games.
delete process.env.RRO_LOCAL_GUEST_BANK;
// A configured group uses the same Career client and signs in on its shared server.
if(!test && existsSync("world.cfg")){
  const url=new URL(readFileSync("world.cfg","utf8").trim());
  if(!["http:","https:"].includes(url.protocol)||url.username||url.password||url.pathname!=="/"||url.search||url.hash)
    throw new Error("Enter the server origin only in world.cfg.");
  const connected=spawn(process.env.GODOT||"godot",[...client,"--resolution","1440x810"],{
    stdio:"inherit",env:{...process.env,RRO_REMOTE_WORLD:url.origin}
  });
  const [status]=await once(connected,"close");
  process.exit(status??1);
}
const profile=test?"run/check-"+randomUUID():"data";
const marker="run/career-host.json";
mkdirSync(profile,{recursive:true});
mkdirSync("run/models",{recursive:true});
async function openAnotherWindow(){
  if(test||!existsSync(marker))return false;
  const {port,nonce,rtx:runningRTX=false}=JSON.parse(readFileSync(marker,"utf8"));
  return new Promise((done,reject)=>{
    const socket=connect(port,"127.0.0.1",()=>{
      if(runningRTX!==rtx)return socket.destroy(new Error("Close the running game before switching renderers."));
      socket.write(nonce+"\n");
    });
    socket.setTimeout(5000,()=>socket.destroy(new Error("Local world did not respond.")));
    socket.on("error",e=>e.code==="ECONNREFUSED"?done(false):reject(e));
    socket.on("data",line=>line.toString().trim()==="ready"?done(true):reject(new Error("No more local seats available.")));
  });
}
if(await openAnotherWindow())process.exit(0);

const bank=resolve("run/voice/local-guest.bank");
if(!test && existsSync(bank)){
  if(registerLocalGuest(bank))process.env.RRO_LOCAL_GUEST_BANK=bank;
  else console.warn("Local guest bank is incomplete or outdated. Using the six installed voices.");
}
const reg=loadContent(),db=createDatabase(resolve(profile,"career.sqlite"),reg);
const live=LiveService.career(db,reg);
const server=createHttpServer(db,reg,live);
const ws=attachRealtime(server,db,live);
server.listen(0,"127.0.0.1");
await once(server,"listening");
if(test){
  // Practice follows an eight-minute recipe clock. Advance the disposable
  // pan to its final three seconds. The client mirrors this in career-check.
  db.exec(`CREATE TEMP TRIGGER advance_career_grill AFTER UPDATE OF started_at ON practice_pans
    WHEN OLD.started_at IS NULL AND NEW.started_at IS NOT NULL BEGIN
      UPDATE practice_pans SET started_at=NEW.started_at-(SELECT MAX(0,ROUND(
        json_extract(sample_json,'$.challenge.target')*json_extract(sample_json,'$.panScale'))-3000)
        FROM practice_drills WHERE example=NEW.example) WHERE example=NEW.example;
    END`);
  const workMs=live.npcWorkMs.bind(live);
  live.npcWorkMs=task=>task.activity_id==="manager-lineup-deployment"?120000:workMs(task);
  // Fast-forward the disposable profile to the end of prep or the loot
  // threshold. Leave the closing deadline and the production clock alone.
  live.on("snapshot",function workedHour(id,snapshot){
    const worker=snapshot.presences.find(p=>p.kind==="employee" && p.characterId===snapshot.restaurant.ownerCharacterId);
    if(!worker)return;
    live.off("snapshot",workedHour);
    const elapsed=flags.includes("--loot")?3600000:300000;
    db.prepare("UPDATE service_shifts SET opened_at=opened_at-? WHERE id=?").run(elapsed,id);
    // Admissions have their own timestamps. Replay the doors opening even
    // if the worker's clock is advanced farther to test a full hour of loot.
    db.prepare("UPDATE opening_line SET arrived_at=arrived_at-300000,admit_at=admit_at-300000 WHERE shift_id=?").run(id);
    // Live service no longer creates generic role queues. Seed one opening
    // handoff on this isolated shift so a quiet district still tests the job.
    live.createTask(id,"manager-lineup-deployment",null,null,{proactive:true},80);
    if(!flags.includes("--loot"))return;
    db.prepare("UPDATE shift_presences SET joined_at=joined_at-3600000 WHERE service_shift_id=? AND character_id=?")
      .run(id,worker.characterId);
  });
}
live.start();
const clients=new Set(),nonce=randomUUID();
const control=createServer(s=>{
  s.setTimeout(5000,()=>s.destroy());
  s.once("data",line=>s.end(line.toString().trim()===nonce && launch()?"ready":"busy"));
});
if(!test){
  control.listen(0,"127.0.0.1");
  await once(control,"listening");
  writeFileSync(marker,JSON.stringify({port:control.address().port,nonce,rtx}),{mode:0o600});
}
function launch(){
  let slot=0;
  while(clients.has(slot))slot++;
  if(slot>=12)return false;
  clients.add(slot);
  const token=desktopSession(db,reg,slot);
  const args=[...client];
  if(test)args.push("--audio-driver","Dummy");
  if(graphics) {
    args.push("--resolution",flags.includes("--4k")?"3840x2160":"1600x900","--position","5000,5000");
    args.push("--script",testPath+"check-graphics.gd","--",...flags);
  } else {
    args.push(...(test&&!flags.includes("--render")?["--headless"]:["--resolution",test?"1600x900":"1440x810"]));
    if(test){
      if(flags.includes("--render"))args.push("--position","5000,5000");
      args.push("--script",testPath+(flags.includes("--roster")?"check-characters.gd":"career-check.gd"),"--",...flags);
    }
  }
  const isolated=test?{APPDATA:resolve(profile),LOCALAPPDATA:resolve(profile),HOME:resolve(profile),XDG_DATA_HOME:resolve(profile),XDG_CONFIG_HOME:resolve(profile),XDG_CACHE_HOME:resolve(profile)}:{};
  const game=spawn(process.env.GODOT||"godot",args,{stdio:"inherit",windowsHide:test,
    env:{...process.env,...isolated,RRO_CAREER_TOKEN:token,RRO_CAREER_URL:"http://127.0.0.1:"+server.address().port},
    ...(test?{timeout:180000}:{})});
  game.on("error",e=>console.error(e.message));
  game.once("close",async code=>{
    clients.delete(slot);
    logout(db,token);
    if(clients.size)return;
    if(!test){
      control.close();
      if(existsSync(marker)&&JSON.parse(readFileSync(marker,"utf8")).nonce===nonce)unlinkSync(marker);
    }
    live.stop();
    await ws.close();
    server.close();
    db.close();
    process.exitCode=code??1;
  });
  return true;
}
launch();
