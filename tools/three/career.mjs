// One persistent local world. Opening Play again seats the next local profile.
import {spawn} from "node:child_process";
import {randomUUID} from "node:crypto";
import {once} from "node:events";
import {existsSync,mkdirSync,readFileSync,realpathSync,rmSync,unlinkSync,writeFileSync} from "node:fs";
import {createServer,connect} from "node:net";
import {createServer as createHttpFixture} from "node:http";
import {resolve} from "node:path";
import {desktopPaths,failedBeforeStartup,launchDesktop,runDesktopWindow} from "./desktop.mjs";
import {loadContent} from "../../dist/server/content.js";
import {createDatabase} from "../../dist/server/database.js";
import {desktopSession,logout} from "../../dist/server/auth.js";
import {createHttpServer} from "../../dist/server/http-server.js";
import {LiveService} from "../../dist/server/live-service.js";
import {serverTiming} from "../../dist/server/server-timing.js";
import {capacity} from "../../dist/server/capacity.js";
import {near,workStop} from "../../dist/server/floor-work.js";
import {freeTables} from "../../dist/server/floor-visits.js";
import {attachRealtime} from "../../dist/server/realtime.js";
import {registerLocalGuest} from "../../dist/server/guest-cadence.js";

const flags=process.argv.slice(2),test=flags.includes("--test");
// Direct desktop launches use the same bounded log as the shortcuts.
// The managed host passes GODOT and RRO_RENDERERS to local and remote
// clients through the inherited environment. Tests keep their own stdio.
if(!test && !flags.includes("--desktop-host"))process.exit(await launchDesktop(flags));
const rtx=flags.includes("--rtx");
const vulkan=rtx || flags.includes("--vulkan");
const rendererFlag=rtx?"--rtx":vulkan?"--vulkan":"--gl";
function clientArgs(flag){
  if(flag==="--rtx")return ["--path","run/rtx-test/client","--rendering-driver","vulkan"];
  const args=process.env.RRO_CLIENT_PACK?["--main-pack",process.env.RRO_CLIENT_PACK]:["--path","apps/client-godot"];
  if(flag==="--vulkan")args.push("--rendering-method","forward_plus","--rendering-driver","vulkan");
  else if(process.platform==="linux")args.push("--rendering-method","gl_compatibility","--rendering-driver","opengl3");
  return args;
}
function playWindow(flag,args,session){
  const play=async runtime=>{
    const fallback=!test && runtime.flag!=="--gl";
    const game=spawn(runtime.env.GODOT||"godot",[...clientArgs(runtime.flag),...args],{stdio:fallback?["inherit","pipe","inherit"]:"inherit",windowsHide:test,
      env:{...runtime.env,...session},...(test?{timeout:180000}:{})});
    // Retry only if Vulkan fails before the client starts. Never relaunch
    // after a gameplay crash, renderer switch or normal exit.
    let started=false,tail="";
    if(fallback)game.stdout.setEncoding("utf8").on("data",chunk=>{
      process.stdout.write(chunk);
      tail=(tail+chunk).slice(-512);
      if(/Client v[^\r\n]+ started/.test(tail))started=true;
    });
    const [code]=await once(game,"close");
    if(fallback && !started && code!==0 && code!==75 && code!==null){
      return failedBeforeStartup;
    }
    return code??1;
  };
  return (test?play({env:process.env,flag}):runDesktopWindow(flag,play)).catch(error=>{
    console.error("Game launch failed",error.code??"unknown");
    return 1;
  });
}
const testPath=rtx?"../../../tools/three/":"../../tools/three/";
const graphics=test && flags.includes("--graphics");
// Never inherit an actor path into remote worlds or disposable test games.
delete process.env.RRO_LOCAL_GUEST_BANK;
// A configured group uses the same Career client and signs in on its shared server.
if(!test && existsSync("world.cfg")){
  const url=new URL(readFileSync("world.cfg","utf8").trim());
  if(!["http:","https:"].includes(url.protocol)||url.username||url.password||url.pathname!=="/"||url.search||url.hash)
    throw new Error("Enter the server origin only in world.cfg.");
  process.exit(await playWindow(rendererFlag,["--resolution","1440x810"],{RRO_REMOTE_WORLD:url.origin}));
}
const paths=desktopPaths();
const marker=resolve(paths.run,"career-host.json");
mkdirSync(paths.run,{recursive:true,mode:0o700});
// Only a freshly created, test-owned directory can be disposed of at exit.
const scratch=test?resolve(paths.run,"check-"+randomUUID()):null;
const profile=scratch??paths.profile;
mkdirSync(profile,{recursive:!test,mode:0o700});
async function openAnotherWindow(){
  if(test||!existsSync(marker))return false;
  const {port,nonce,perWindow,rtx:runningRTX=false,vulkan:runningVulkan=runningRTX}=JSON.parse(readFileSync(marker,"utf8"));
  return new Promise((done,reject)=>{
    const socket=connect(port,"127.0.0.1",()=>{
      if(perWindow)return socket.write(nonce+" "+rendererFlag+"\n");
      if(runningRTX!==rtx || runningVulkan!==vulkan)return socket.destroy(new Error("Close the running game before switching renderers."));
      socket.write(nonce+"\n");
    });
    socket.setTimeout(5000,()=>socket.destroy(new Error("Local world did not respond.")));
    socket.on("error",e=>e.code==="ECONNREFUSED"?done(false):reject(e));
    socket.on("data",line=>line.toString().trim()==="ready"?done(true):reject(new Error("No more local seats available.")));
  });
}
if(await openAnotherWindow())process.exit(0);

// Play.cmd embeds its own server and never runs the dedicated entry point.
const timingDir=resolve(test?profile:paths.run,"logs");
mkdirSync(timingDir,{recursive:true});
serverTiming.enable(resolve(timingDir,"server-hitches.jsonl"));

const bank=resolve(paths.run,"voice/local-guest.bank");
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
// Exercise a packaged sign-in without desktop SSO. Replay the old rejection
// across a real HTTP request before handing off to the current world.
const accounts=test && flags.includes("--roster") && flags.includes("--accounts");
const previous=accounts?createHttpFixture((req,res)=>{
  req.resume();
  res.writeHead(400,{"Content-Type":"application/json"});
  res.end(JSON.stringify({error:{message:"Character name must be at least two characters."}}));
}):null;
if(previous){
  previous.listen(0,"127.0.0.1");
  await once(previous,"listening");
  delete process.env.RRO_CAREER_TOKEN;
}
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
    // A preview can be opened anywhere, but starting lineup requires the
    // employee at the host stand. Use an actual interaction point in this plan.
    const {layout}=snapshot,stand=workStop(layout,reg,"staff",{},0);
    const spot=layout.interactionPoints[stand.objectId]?.find(p=>near({position_x:p.x,position_y:p.y},stand,layout));
    if(!spot)throw new Error("Career fixture needs a reachable host stand");
    db.prepare("UPDATE shift_presences SET position_x=?,position_y=? WHERE service_shift_id=? AND character_id=?")
      .run(spot.x,spot.y,id,worker.characterId);
    // Move the isolated fixture from the host stand to a reachable chair.
    // The client still has to sit, train and stand via the normal actions.
    live.on("snapshot",function chair(shift,s){
      if(shift!==id || !db.prepare(`SELECT 1 FROM service_tasks WHERE service_shift_id=?
        AND activity_id='manager-lineup-deployment' AND state='completed'`).get(id))return;
      for(const table of freeTables(db,id,layout,reg.furnitureById)){
        const stop=workStop(layout,reg,"order",{},0,table.tableObjectId);
        const chairPoint=stop && layout.interactionPoints[stop.objectId]?.find(p=>
          near({position_x:p.x,position_y:p.y},stop,layout));
        if(!chairPoint)continue;
        db.prepare("UPDATE shift_presences SET position_x=?,position_y=? WHERE service_shift_id=? AND character_id=?")
          .run(chairPoint.x,chairPoint.y,id,worker.characterId);
        live.off("snapshot",chair);
        break;
      }
    });
    if(!flags.includes("--loot"))return;
    db.prepare("UPDATE shift_presences SET joined_at=joined_at-3600000 WHERE service_shift_id=? AND character_id=?")
      .run(id,worker.characterId);
  });
}
live.start();
capacity.start(db,1,resolve(timingDir,"server-capacity.jsonl"));
const clients=new Set(),nonce=randomUUID();
const control=createServer(s=>{
  s.setTimeout(5000,()=>s.destroy());
  s.once("data",line=>{
    const [key,flag=rendererFlag]=line.toString().trim().split(" ");
    s.end(key===nonce && ["--gl","--vulkan","--rtx"].includes(flag) && launch(flag)?"ready":"busy");
  });
});
if(!test){
  control.listen(0,"127.0.0.1");
  await once(control,"listening");
  writeFileSync(marker,JSON.stringify({port:control.address().port,nonce,rtx,vulkan,perWindow:true}),{mode:0o600});
}
function launch(flag=rendererFlag){
  let slot=0;
  while(clients.has(slot))slot++;
  if(slot>=12)return false;
  clients.add(slot);
  const token=accounts?null:desktopSession(db,reg,slot);
  const args=[];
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
  const url="http://127.0.0.1:"+server.address().port;
  const auth=previous?{RRO_REMOTE_WORLD:url,RRO_TEST_OLD_URL:"http://127.0.0.1:"+previous.address().port}:{RRO_CAREER_TOKEN:token,RRO_CAREER_URL:url};
  playWindow(flag,args,{...isolated,...auth}).then(async code=>{
    clients.delete(slot);
    if(token)logout(db,token);
    previous?.close();
    if(clients.size)return;
    if(!test){
      control.close();
      if(existsSync(marker)&&JSON.parse(readFileSync(marker,"utf8")).nonce===nonce)unlinkSync(marker);
    }
    live.stop();
    await ws.close();
    server.close();
    await capacity.stop();
    db.close();
    await serverTiming.drain();
    if(scratch && code===0 && realpathSync(scratch)===scratch){
      rmSync(scratch,{recursive:true,maxRetries:3});
    }
    process.exitCode=code??1;
  });
  return true;
}
launch();
