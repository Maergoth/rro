// Run both real clients in a SceneTree. Optional --capture writes PNGs.
import assert from "node:assert/strict";
import {spawn} from "node:child_process";
import {once} from "node:events";
import {mkdirSync} from "node:fs";
import {resolve} from "node:path";
import {createHttpServer} from "../../dist/server/http-server.js";
import {LiveService} from "../../dist/server/live-service.js";
import {attachRealtime} from "../../dist/server/realtime.js";
import {currentPresence} from "../../dist/server/home-visits.js";
import {housing} from "../../dist/server/housing.js";
import {parlorFixture,restaurantGame} from "./parlor-fixture.mjs";

const root=resolve("run/diagnostics/dec17/parlor");
mkdirSync(root,{recursive:true});
const {db,reg,host,guest,saved}=parlorFixture();
const dining=process.argv.includes("--restaurant");
const online=process.argv.includes("--online");
const live=dining?LiveService.career(db,reg):new LiveService(db,reg,10,5),server=createHttpServer(db,reg,live);
const exercise=dining?restaurantGame({db,reg,guest},live):null;
const realtime=dining?attachRealtime(server,db,live):null;
let moved=false;
const pulse=exercise&&setInterval(()=>{
  if(!moved && exercise.presence()?.away){
    exercise.position();
    moved=true;
  }
  live.emitSnapshot(exercise.shiftId);
},120);
let updates=0,uploaded=0;
server.on("request",req=>{
  if(req.url!=="/v1/parlor")return;
  updates++;
  uploaded+=Number(req.headers["content-length"]||0);
});
server.listen(0,"127.0.0.1");
await once(server,"listening");
try {
  const mode=process.argv.includes("--capture")?["--rendering-method","forward_plus","--rendering-driver","vulkan","--position","-32000,-32000","--resolution","1600x900"]:["--headless"];
  const child=spawn(process.env.GODOT??"godot",[...mode,...(process.argv.includes("--verbose")?["--verbose"]:[]),"--audio-driver","Dummy","--path","apps/client-godot",
    "--script",dining?"../../tools/three/check-parlor-visit.gd":"../../tools/three/check-parlor.gd"],{env:{...process.env,APPDATA:root,LOCALAPPDATA:root,XDG_DATA_HOME:root,
      RRO_TEST_SHIFT:exercise?.shiftId??"",
      RRO_TEST_ONLINE:online?"1":"",
      RRO_TEST_URL:"http://127.0.0.1:"+server.address().port,RRO_TEST_OWNER:host.sessionToken,RRO_TEST_FRIEND:guest.sessionToken,
      RRO_TEST_OUT:root},timeout:45000,windowsHide:true});
  let log="";
  for(const pipe of [child.stdout,child.stderr])pipe.on("data",data=>{log+=data;process.stdout.write(data);});
  const [code]=await once(child,"close");
  assert.equal(code,0);
  assert.match(log,dining?/Restaurant games verified/:/Two-client home games verified/);
  if(online)assert.match(log,/Two-client network matches verified/);
  assert.doesNotMatch(log,/SCRIPT ERROR|ERROR: (?!Failed to read the root certificate store)/i);
  assert.equal(currentPresence(db,host.id),null);
  assert.equal(currentPresence(db,guest.id),null);
  assert.equal(housing(db,host.id).version,saved.version);
  assert.equal(housing(db,host.id).cashCents,saved.cashCents);
  if(dining)assert.equal(moved,true);
  assert.ok(updates>=(dining?2:24) && updates<300);
  console.log("Parlor API",updates,"requests,",uploaded,"request bytes total.");
} finally {
  if(pulse)clearInterval(pulse);
  if(realtime)await realtime.close();
  server.close();
  live.stop();
  db.close();
}
