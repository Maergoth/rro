// Exercise a staged Windows client and the same profile after updating
// guest labels. No external account, launcher or shared server is used.
import assert from "node:assert/strict";
import {spawn} from "node:child_process";
import {randomUUID} from "node:crypto";
import {once} from "node:events";
import {copyFileSync,mkdirSync,mkdtempSync,readFileSync,writeFileSync} from "node:fs";
import {rm} from "node:fs/promises";
import {createServer} from "node:http";
import {resolve} from "node:path";
import {createInterface} from "node:readline";
import {signup} from "../../dist/server/auth.js";
import {loadContent} from "../../dist/server/content.js";
import {createDatabase} from "../../dist/server/database.js";
import {foundRestaurant} from "../../dist/server/layout-service.js";
import {LiveService} from "../../dist/server/live-service.js";
import {setMenu} from "../../dist/server/menu.js";
import {orderProteins} from "../../dist/server/protein-stock.js";
import {attachRealtime} from "../../dist/server/realtime.js";
import {useBasin,useRestroom} from "../../dist/server/sanitation.js";
import {PREP_MS} from "../../dist/server/shift-prep.js";
import {train} from "../../dist/server/training.js";
import {copyCityProject} from "./city-test-package.mjs";

const [source,flag]=process.argv.slice(2);
assert(source&&(!flag||flag==="--rendered"),"Provide an unpacked client directory and optionally --rendered");
const rendered=!!flag;
const release=JSON.parse(readFileSync(resolve(source,"rro-release.json"),"utf8"));
const folder=resolve("run/world-pass");
mkdirSync(folder,{recursive:true});
const base=mkdtempSync(resolve(folder,"service-update-"));
console.log(release.version,base);
let now=Date.UTC(2027,3,16,16);
Date.now=()=>now;
const reg=loadContent(),db=createDatabase(":memory:",reg);
const live=LiveService.career(db,reg);
const {account,sessionToken}=signup(db,reg,{username:"TableLead",displayName:"TableLead",email:"host@example.invalid",password:randomUUID()});
const me=account.characterId;
train(db,reg,me,{starter:true,points:1,skills:[reg.roleById.get("manager").skills[4].id],
  strengths:["intellect","charisma","stamina","dexterity","luck"]});
const house=foundRestaurant(db,reg,account,{regionId:"us-mid-atlantic",name:"Busy Corner",finance:true}).id;
setMenu(db,house,me,{mains:["house"],drinks:["soda"],bulk:false,pricing:"standard"});
orderProteins(db,house,me,{requestId:randomUUID(),firstOrder:true,items:[{protein:"patty",portions:25}]});
const open=()=>{
  const shift=live.openShift(house,account,1,1);
  live.join(account,shift.id,{kind:"employee",roleId:"host-busser"});
  db.prepare("UPDATE service_shifts SET seating_limit=0 WHERE id=?").run(shift.id);
  now+=PREP_MS;
  live.heartbeat(account,shift.id);
  live.advancePrep(now);
  return shift;
};
const first=open();
useBasin(db,house,live.offerWipe(first.id));
useRestroom(db,house,live.offerWipe(first.id),16);
const left=live.snapshot(first.id).sanitation.restroom;
assert.deepEqual([left.paper,left.towels,left.soap],[8,7,7]);
live.leave(account,first.id);
now=first.closesAt;
live.endStore(first.id,now);
assert.equal(live.snapshot(first.id).shift.state,"closed");
const {id}=open();
db.prepare("UPDATE service_shifts SET seating_limit=8 WHERE id=?").run(id);
assert.deepEqual(live.snapshot(id).sanitation.restroom,left);
const party=live.createParty(id,"npc",null,2,.1,"04f192c8-8b99-4935-bb9e-b97f44fb8c71");
assert(party);
db.prepare("UPDATE service_tasks SET state='completed',completed_at=? WHERE party_id=? AND activity_id='host-busser-arrival-dialogue'").run(now,party);
live.advanceParty(party,"host-busser-arrival-dialogue");
const frame=()=>live.view(live.snapshot(id),me);
const {layout}=frame();
const host=layout.objects.find(o=>o.definitionId==="host-stand").id;
const position=db.prepare("UPDATE shift_presences SET position_x=?,position_y=? WHERE character_id=? AND service_shift_id=?");
function place(spot){
  position.run(spot.x,spot.y,me,id);
  live.heartbeat(account,id);
  live.emitSnapshot(id);
}
const start=performance.now();
Date.now=()=>now+Math.floor(performance.now()-start);
const furniture=[...reg.furnitureById.values()].map(({id,width,height})=>({id,width,height}));
writeFileSync(resolve(base,"shift.json"),JSON.stringify({furniture,left,id,party,me}));
const server=createServer(),channel=attachRealtime(server,db,live);
const {exe,project}=copyCityProject(source,base,"game");
const profile=resolve(base,"profile");
mkdirSync(profile);
const env=Object.fromEntries(Object.entries(process.env).filter(([k])=>!k.startsWith("RRO_")));
for(const k of ["APPDATA","LOCALAPPDATA","XDG_DATA_HOME","XDG_CACHE_HOME","HOME","USERPROFILE","TEMP","TMP"])env[k]=profile;
async function check(stage,size){
  const label=stage+"-"+size;
  live.join(account,id,{kind:"employee",roleId:"host-busser"});
  place(layout.interactionPoints[host][0]);
  const child=spawn(exe,[...(rendered?["--position","-25000,-25000","--disable-vsync","--rendering-driver","vulkan",
    "--rendering-method","forward_plus"]:["--headless"]),"--resolution",size,"--audio-driver","Dummy","--max-fps","60",
    "--path",project,"--log-file",resolve(base,label+".log"),"--script",resolve("tools/three/check-service-update.gd")],
    {cwd:base,env:{...env,RRO_HUD_UPDATE:base,RRO_HUD_LABEL:label,RRO_TEST_TOKEN:sessionToken,
      RRO_TEST_URL:"http://127.0.0.1:"+server.address().port},windowsHide:true,timeout:75000});
  let passed=false,failed=false;
  for(const stream of [child.stdout,child.stderr])createInterface({input:stream}).on("line",line=>{
    if(line==="CHECK SINK")place(layout.restroom.sinks?.[0]??layout.restroom.sink);
    if(line==="HOST PASS")passed=true;
    if(/SCRIPT ERROR|ERROR: (?!Failed to read the root certificate store)|ObjectDB instances leaked/i.test(line))failed=true;
    console.log(label,line);
  });
  const [exit]=await once(child,"close");
  assert.equal(exit,0);
  assert(passed&&!failed);
}
try{
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  for(const stage of ["package","updated"]){
    // Update only the files required for names on this isolated project.
    if(stage==="updated")for(const name of ["runtime3d/appearance.gd","scripts/face_hint.gd","scripts/live_diners.gd","scripts/movement.gd"])
      copyFileSync(resolve("apps/client-godot",name),resolve(project,name));
    for(const size of ["800x450","3840x2160"])await check(stage,size);
  }
}finally{
  await channel.close();
  await new Promise(done=>server.close(done));
  live.stop();
  db.close();
  assert.equal(project,resolve(base,"game"));
  await rm(project,{recursive:true,force:true,maxRetries:10,retryDelay:500});
}
