// Run after npm run build:server. The argument is an extracted client package containing both engines.
// Exercise the current game scripts with isolated user data and a throwaway loopback career.
import {spawn} from "node:child_process";
import {once} from "node:events";
import {mkdtempSync,mkdirSync,writeFileSync} from "node:fs";
import {rm} from "node:fs/promises";
import {createInterface} from "node:readline";
import {resolve} from "node:path";
import {tmpdir} from "node:os";
import {setTimeout as delay} from "node:timers/promises";
import {createHttpServer} from "../../dist/server/http-server.js";
import {attachRealtime} from "../../dist/server/realtime.js";
import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import {signup} from "../../dist/server/auth.js";
import {loadContent} from "../../dist/server/content.js";
import {createDatabase} from "../../dist/server/database.js";
import {LiveService} from "../../dist/server/live-service.js";
import {generatePlots} from "../../dist/server/plots.js";
import {commitLayoutDraft,foundRestaurant,getLayout} from "../../dist/server/layout-service.js";
import {setMenu} from "../../dist/server/menu.js";
import {produce,storeIngredient} from "../../dist/server/pantry.js";
let now=Date.UTC(2027,3,16,16);
Date.now=()=>now;
let seed=159;
Math.random=()=>{seed= (Math.imul(1664525,seed)+1013904223)>>>0;return seed/4294967296};
const content=loadContent(),db=createDatabase(":memory:",content);
const regionId="us-mid-atlantic";
const person=(username,roleId)=>({...signup(db,content,{username,password:randomUUID(),email:username+"@example.invalid",displayName:username}),roleId});
const ground=person("LowerLobby","manager"),upper=person("UpperDeck","server");
const {account}=ground;
const plot=generatePlots(account.characterId).find(p=>!p.building[0]);
const {id}=foundRestaurant(db,content,account,{regionId,name:"Terrace",finance:true,ownerOptIn:true,plotId:plot.id});
db.prepare("UPDATE restaurants SET treasury_cents=100000000,npc_staff=1 WHERE id=?").run(id);
const base=getLayout(db,content,id);
function floor(level) {
  const cells=Array.from({length:320},(_,i)=>({x:2+i%20,y:2+Math.floor(i/20),surfaceId:"sealed-concrete"}));
  const walls=[];
  for(const {x,y} of cells)for(const [on,edge] of [[x===2,"west"],[x===21,"east"],[y===2,"north"],[y===17,"south"]])if(on)
    walls.push({x,y,edge,openingType:edge==="south"?(level===0&&x===10?"door":x%3===0?"window":"solid"):"solid",wallStyleId:"painted-plaster"});
  return {cells,walls};
}
const site={floors:[floor(0),floor(1)],stairs:[{x:3,y:4,level:0}],bays:[],outside:[],clear:base.lot.obstacles.map(o=>o.id)};
const group=process.argv.includes("--group");
const table=group?"table-four":"table-two";
const place=(definitionId,x,y,level=0)=>({action:"place",definitionId,x,y,level,rotation:0});
const objects=[place("range",12,4),place("prep",17,4),place("pass",12,12),place("dish-machine",7,4),
  place("service-station",17,12),place("mop-bucket",7,12),place("host-stand",13,15),place(table,15,8),place(table,15,8,1)];
const {layout}=commitLayoutDraft(db,content,account,id,{draftVersion:base.draftVersion,site,objects});
assert.ok(layout.openingChecklist.ready);
setMenu(db,id,account.characterId,{mains:["house"],drinks:["soda"],pricing:"value",bulk:false});
storeIngredient(db,id,null,produce.find(p=>p.ingredient==="tomato"),1,0,Date.now());
db.prepare("INSERT INTO protein_lots(restaurant_id,protein,thickness,portions,unit_cents) VALUES (?,'patty',0,30,125)").run(id);
db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
    .run(randomUUID(),upper.account.characterId,id,regionId,upper.roleId,Date.now());
const live=LiveService.career(db,content);
const shiftId=live.openShift(id,account,2).id;
for(const p of [ground,upper])live.join(p.account,shiftId,{kind:"employee",roleId:p.roleId});
const snapshot=()=>live.view(live.snapshot(shiftId),ground.account.characterId);
const snap=snapshot();
const host=snap.layout.objects.find(o=>o.definitionId==="host-stand").id;
const [down,up]=[0,1].map(level=>snap.layout.objects.find(o=>o.definitionId===table&&(o.level??0)===level).id);
const point=snap.layout.interactionPoints[host][0];
db.prepare("UPDATE shift_presences SET position_x=?, position_y=?,elevation=? WHERE character_id=?").run(point.x,point.y,0,ground.account.characterId);
live.handleCommand(account,{id:randomUUID(),type:"host.block",shiftId,payload:{tableObjectId:down,blocked:true}});
const beat=()=>{for(const p of [ground,upper])live.heartbeat(p.account,shiftId)};
let where=snap.presences.find(p=>p.characterId===upper.account.characterId),seq=0;
function walk(x,y){
  for(let i=0;i<10;i++){
    const d=Math.hypot(x-where.x,y-where.y);
    if(d<.06)return;
    const n=Math.min(40, Math.max(1,Math.round(d*60/content.walkCellsPerSecond)));
    now+=1000;
    seq+=n;
    where=live.handleCommand(upper.account,{id:randomUUID(),type:"move",shiftId,
      payload:{seq,runs:[[(x-where.x)/d,(y-where.y)/d,n]]}});
  }
  throw Error("blocked at "+x+","+y);
}
walk(4.5,16.5);
walk(4.5,11.5);
walk(4.5,7.5);
walk(4.5,4.5);
walk(10.5,4.5);
assert.equal(where.elevation,3);
now=Date.UTC(2027,3,16,16)+300000;
beat();
if(group)db.prepare("UPDATE opening_line SET size=4 WHERE shift_id=? AND size=2").run(shiftId);
live.advancePrep(now);
const first=snapshot().parties[0];
assert.equal(first.tableObjectId,up);
assert.equal(first.size,group?4:2);
// Hold further arrivals while this party orders, pays and leaves.
const command=(type,payload={})=>live.handleCommand(account,{id:randomUUID(),type,shiftId,payload});
command("shift.door",{locked:true});
db.prepare("UPDATE parties SET traits_json='[\"quiet\"]' WHERE id=?").run(first.id);
db.prepare("UPDATE party_orders SET drink_id='soda', guest_voice=json_remove(guest_voice,'$.npcDrinks','$.plan.opening') WHERE party_id=?").run(first.id);

const render=process.argv.includes("--rendered");
const parent=render?resolve("run/world-pass"):tmpdir();
mkdirSync(parent,{recursive:true});
const work=mkdtempSync(resolve(parent,"rro-upstairs-"));
console.log("Profiles",work);
const root=resolve(process.argv[2]);
const server=createHttpServer(db,content,live),sockets=attachRealtime(server,db,live);
const children=new Set();
let failure;
function launch(p,role) {
  const profile=resolve(work,role);
  mkdirSync(profile);
  const engine=resolve(root,p===upper&&!render?"rtx-engine/godot.windows.editor.x86_64.exe":"godot.exe");
  const env={...Object.fromEntries(Object.entries(process.env).filter(([k])=>!k.startsWith("RRO_"))),
    APPDATA:profile,LOCALAPPDATA:profile,XDG_DATA_HOME:profile,XDG_CACHE_HOME:profile,TEMP:profile,TMP:profile,USERPROFILE:profile,HOME:profile,
    RRO_FLOOR_CAPTURE:render?profile:"",
    RRO_TEST_URL:"http://127.0.0.1:"+server.address().port,RRO_TEST_TOKEN:p.sessionToken,
    RRO_FLOOR_ACTOR:p.account.characterId,RRO_FLOOR_PEER:upper.account.characterId,RRO_FLOOR_SHIFT:shiftId,
    RRO_FLOOR_ROLE:role,RRO_FLOOR_MARK:resolve(profile,"end"),RRO_FLOOR_PARTY:first.id,
    RRO_FLOOR_TABLE:up,RRO_FLOOR_OTHER:down,RRO_FLOOR_COUNT:String(first.size)};
  const options=render?["--position","-25000,-25000","--resolution","1280x720","--disable-vsync",
    "--rendering-method","forward_plus","--rendering-driver","vulkan"]:["--headless"];
  const child=spawn(engine,[...options,"--max-fps",render?"60":"240","--audio-driver","Dummy",
    "--path","apps/client-godot","--script",resolve("tools/three/check-upstairs-service.gd")],
    {env,windowsHide:true,timeout:180000});
  children.add(child);
  const info={time:0,mark:env.RRO_FLOOR_MARK,role};
  for(const stream of [child.stdout,child.stderr]){
    createInterface({input:stream}).on("line",line=>{
      if(line.startsWith("FRAME "))info.time=Number(line.slice(6));
      else if(line && !line.includes("is signed by NVIDIA and the signature was verified.")){
        console.log(role,line);
        if(line.includes("UPSTAIRS PASS"))info.pass=true;
        if(/SCRIPT ERROR|ERROR: (?!Failed to read the root certificate store)|ObjectDB instances leaked/i.test(line))failure??=Error(line);
      }
    });
  }
  child.on("error",err=>failure??=err);
  child.on("close",code=>{
    info.closed=true;
    children.delete(child);
    if(code!==0 || !info.pass)failure??=Error(role+" exited without finishing checks "+code);
  });
  return info;
}
async function until(done,reason){
  const deadline=performance.now()+30000;
  while(!done()){
    if(failure)throw failure;
    if(performance.now()>deadline)throw Error(reason());
    await delay(3);
  }
  if(failure)throw failure;
}
async function sync(...clients){
  await until(()=>clients.every(c=>c.time>=now),()=>JSON.stringify({now,clients}));
}
async function finish(...clients){
  for(const c of clients)writeFileSync(c.mark,"end");
  await until(()=>clients.every(c=>c.closed),()=>"clients did not close");
}
try {
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  const downstairs=launch(ground,"lobby");
  let upstairs=launch(upper,"balcony");
  await sync(downstairs,upstairs);
  const checks=new Set();
  let left,meal=false;
  live.on("snapshot",(_id,frame)=>{
    const party=frame.parties.find(p=>p.id===first.id);
    if(!party)left??=now;
    else {
      assert.equal(party.tableObjectId,up);
      if(party.platesOnTable && party.drinksServed)meal=true;
    }
    for(const slot of frame.dutySlots){
      const npc=slot.npc;
      if(!npc?.activityId)continue;
      const pos=frame.layout.crewPositions.find(p=>p.id===slot.id);
      if(!pos)continue;
      if(pos.elevation>0 && pos.elevation<3){
        if(npc.leadingPartyId===first.id)checks.add("escort");
        if(npc.tray)checks.add("tray");
      }
      if(live.paths.at(shiftId,slot.id,up)){
        assert.equal(pos.elevation,3);
        checks.add(npc.activityId);
      }
    }
  });
  for(let i=1;i<=3200;i++){
    now+=1000;
    beat();
    live.tick();
    // Stop on the exact packet that first places a loaded server on the
    // flight. Reconnect before the next step, then again during the meal.
    const handoff=group && checks.has("tray") && upstairs.role==="balcony";
    if(i%8 && !handoff)continue;
    await sync(downstairs,upstairs);
    if(handoff || (meal && upstairs.role===(group?"delivery":"balcony"))){
      // Resume a still-active session. Only after the replacement receives its baseline
      // do we retire the old socket, matching the server's overlapping reconnect path.
      live.join(upper.account,shiftId,{kind:"employee",resume:true});
      const next=launch(upper,handoff?"delivery":"reconnected");
      await sync(next);
      await finish(upstairs);
      upstairs=next;
    }
    if(left && now-left>=40000)break;
  }
  console.log("Service checkpoints",Array.from(checks).join(", "));
  assert.ok(left && meal && upstairs.role==="reconnected");
  for(const check of ["escort","tray","host-busser-arrival-dialogue","server-delivery-seat-match","host-busser-reset-sequence"])
    assert.ok(checks.has(check),check);
  for(const task of ["host-busser-arrival-dialogue","server-delivery-seat-match","server-split-payment","host-busser-reset-sequence"])
    assert.ok(db.prepare("SELECT 1 FROM service_tasks WHERE party_id=? AND activity_id=? AND state='completed'").get(first.id,task),task);
  assert.equal(command("shift.close").state,"closing");
  await finish(downstairs,upstairs);
  assert.equal(live.shiftSummary(shiftId).state,"closed");
  assert.throws(()=>live.join(upper.account,shiftId,{kind:"employee",resume:true}),{status:404});
  console.log("Two-storey service passed in",(now-first.admittedAt)/1000,"simulated seconds including departure.");
} finally {
  await Promise.all([...children].map(c=>{const stopped=once(c,"close");c.kill();return stopped;}));
  await sockets.close();
  live.stop();
  await new Promise(done=>server.close(done));
  db.close();
  if(!render)await rm(work,{recursive:true,force:true,maxRetries:6,retryDelay:250});
}
