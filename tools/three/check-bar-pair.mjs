// Two fresh Godot clients, isolated profiles and one in-memory shift.
// The fixture controls position and clock. Both clients use production
// sockets and the real floor renderer. No session or endpoint is reused.
import assert from "node:assert/strict";
import {spawn} from "node:child_process";
import {randomUUID} from "node:crypto";
import {once} from "node:events";
import {mkdirSync,mkdtempSync,writeFileSync,renameSync} from "node:fs";
import {createServer} from "node:http";
import {resolve} from "node:path";
import {createInterface} from "node:readline";
import {setTimeout as delay} from "node:timers/promises";
import {signup} from "../../dist/server/auth.js";
import {barRecipe} from "../../dist/server/bar-stock.js";
import {loadContent} from "../../dist/server/content.js";
import {createDatabase} from "../../dist/server/database.js";
import {workStop} from "../../dist/server/floor-work.js";
import {getFurnitureEffects} from "../../dist/server/layout-service.js";
import {seatParty} from "../../dist/server/host-service.js";
import {LiveService} from "../../dist/server/live-service.js";
import {checkCents} from "../../dist/server/pos-checks.js";
import {attachRealtime} from "../../dist/server/realtime.js";
import {PREP_MS} from "../../dist/server/shift-prep.js";
import {train} from "../../dist/server/training.js";
import {visualAnswer} from "../../tests/visual-inputs.mjs";

const render=process.argv.includes("--rendered");
const reflections=process.argv.includes("--reflections");
const workstation=reflections||process.argv.includes("--workstation");
const base=resolve("run/world-pass/bar-pair");
mkdirSync(base,{recursive:true});
const out=mkdtempSync(resolve(base,render?"vulkan-":"headless-"));
console.log(out);
let now=Date.UTC(2027,3,16,16),seed=159;
Date.now=()=>now;
Math.random=()=>{seed=(Math.imul(seed,1664525)+1013904223)>>>0;return seed/4294967296;};
const house="rr-harbor-light",reg=loadContent(),db=createDatabase(":memory:",reg);
const live=LiveService.career(db,reg);
function hire(name,role){
  const {account,sessionToken}=signup(db,reg,{username:name,displayName:name,password:randomUUID(),email:name+"@example.invalid"});
  train(db,reg,account.characterId,{starter:true,points:1,skills:["server-timing-1"],strengths:Array(5).fill("luck")});
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) SELECT ?,?,id,region_id,?,? FROM restaurants WHERE id=?")
    .run(randomUUID(),account.characterId,role,now,house);
  return {account,sessionToken,role};
}
const bartender=hire("Pourer","bartender"),manager=hire("Watcher","manager");
const shift=live.openShift(house,bartender.account).id;
const players=[bartender,manager];
for(const p of players)live.join(p.account,shift,{kind:"employee",roleId:p.role});
const limit=db.prepare("UPDATE service_shifts SET seating_limit=? WHERE id=?");
limit.run(0,shift);
const beat=()=>players.forEach(p=>live.heartbeat(p.account,shift));
now+=PREP_MS;
beat();
live.advancePrep(now);
limit.run(8,shift);
// This adult at the second stool presents a different face on the first
// card. The server still issues and judges both physical documents.
const party=live.createParty(shift,"npc",null,2,.1,workstation?"9f672394-36bd-4584-98ad-1c5783dcfda5":undefined);
const drink=workstation?"sunset":"berry";
const task=db.prepare("SELECT * FROM service_tasks WHERE party_id=? AND activity_id='host-busser-arrival-dialogue'").get(party);
const frame=()=>live.view(live.snapshot(shift),bartender.account.characterId);
const {layout}=frame();
const object=key=>layout.objects.find(o=>o.definitionId===key).id;
const wellId=object("bar-well"),table=object("bar-pair"),objectId=object("pos-terminal");
const choices=JSON.parse(task.context_json).seating;
const pair=choices.choices.find(c=>c.members.length===2&&c.members.every(m=>[table,table+"/2"].includes(m.tableObjectId)));
assert.ok(pair,"Harbor Light needs two free adjoining stools");
seatParty(db,reg,shift,house,party,choices,[pair.code,0,1]);
live.finishNpcWork(task,house,getFurnitureEffects(db,reg,house),5);
db.prepare("UPDATE service_tasks SET state='completed',completed_at=? WHERE party_id=? AND activity_id='server-contextual-greeting'").run(now,party);
if(workstation)db.prepare("UPDATE service_tasks SET history_json=? WHERE party_id=? AND activity_id='server-contextual-greeting'")
  .run(JSON.stringify([now-1000,now].map(at=>({at,characterId:bartender.account.characterId,score:94}))),party);
function at(id,p=bartender){
  const spot=layout.interactionPoints[id]?.[0];
  assert.ok(spot,id);
  db.prepare("UPDATE shift_presences SET position_x=?,position_y=? WHERE character_id=? AND service_shift_id=?")
    .run(spot.x,spot.y,p.account.characterId,shift);
}
at(wellId);
at(objectId,manager);
function measure(id){
  const recipe=barRecipe(id);
  return {pours:recipe.ingredients.map(i=>({id:i.id,ms:Math.round(i.ml*1000/i.mlPerSec)})),
    garnish:recipe.garnish,blendMs:recipe.blendMs,iceScoops:recipe.iceScoops,shakeStrokes:recipe.shakeStrokes};
}
const mixTime=mix=>mix.pours.reduce((sum,p)=>sum+p.ms,0)+90*(mix.shakeStrokes+mix.iceScoops)+mix.blendMs+100;
const server=createServer(),channel=attachRealtime(server,db,live);
const clients=[];
let failure;
function launch(p){
  const profile=resolve(out,p.role);
  mkdirSync(profile);
  const isRtx=p===manager;
  const engine=resolve(isRtx?process.env.GODOT_RTX:process.env.GODOT);
  const env=Object.fromEntries(Object.entries(process.env).filter(([k])=>!k.startsWith("RRO_")));
  for(const k of ["APPDATA","LOCALAPPDATA","XDG_DATA_HOME","XDG_CACHE_HOME","HOME","USERPROFILE","TEMP","TMP"])env[k]=profile;
  Object.assign(env,{RRO_BAR_PROFILE:profile,RRO_TEST_TOKEN:p.sessionToken,RRO_TEST_URL:"http://127.0.0.1:"+server.address().port,
    RRO_BAR_SHIFT:shift,RRO_BAR_ACTOR:p.account.characterId,RRO_BAR_ROLE:p.role,RRO_BAR_SERVER:bartender.account.characterId,
    RRO_BAR_WELL:wellId,RRO_BAR_PARTY:party,RRO_BAR_DRINK:drink,RRO_BAR_RENDER:render?"1":"0",
    RRO_BAR_REFLECTIONS:reflections?"1":"0"});
  const flags=render?["--position","-25000,-25000","--resolution","1600x900","--rendering-method","forward_plus","--rendering-driver","vulkan","--disable-vsync"]:["--headless"];
  const child=spawn(engine,[...flags,"--audio-driver","Dummy","--max-fps","60","--path",resolve("apps/client-godot"),
    "--log-file",resolve(profile,"room.log"),"--script",resolve("tools/three/check-bar-pair.gd")],{env,windowsHide:true,timeout:180000});
  const client={child,profile,actor:p,sequence:0};
  clients.push(client);
  for(const stream of [child.stdout,child.stderr])createInterface({input:stream}).on("line",line=>{
    if(line.startsWith("DONE ")){
      const msg=JSON.parse(line.slice(5));
      client.sequence=msg.n;
      client.reply=msg.result;
    }else if(line&&!line.includes("is signed by NVIDIA and the signature was verified.")){
      console.log(p.role,line);
      if(line==="SERVICE PASS")client.pass=true;
      if(/SCRIPT ERROR|ERROR: (?!Failed to read the root certificate store)|ObjectDB instances leaked/i.test(line))failure??=Error(line);
    }
  });
  child.on("error",err=>failure??=err);
  child.on("close",code=>{
    client.closed=true;
    if(code!==0||!client.pass)failure??=Error(p.role+" exited "+code);
  });
}
async function waitFor(test,reason){
  const until=performance.now()+(reflections?90000:50000);
  while(!test()){
    if(failure)throw failure;
    if(performance.now()>until)throw Error(reason);
    await delay(5);
  }
  if(failure)throw failure;
}
let sequence=0;
let published=now;
async function step(label,command="",payload={},sender=bartender){
  const n=++sequence;
  for(const c of clients){
    const file=resolve(c.profile,String(n)+".json");
    writeFileSync(file+".tmp",JSON.stringify({n,label,now:published,command:c.actor===sender?command:"",payload}));
    renameSync(file+".tmp",file);
  }
  await waitFor(()=>clients.every(c=>c.sequence===n),"Timed out on "+label);
  console.log("Checked",label);
  return clients.find(c=>c.actor===sender).reply;
}
function publish(){
  published=Date.now();
  beat();
  live.emitSnapshot(shift);
}
try{
  // Playback uses real elapsed time for the socket's input window and
  // the drink's measured pours, scoop and four shaker strokes.
  const start=performance.now();
  Date.now=()=>now+Math.floor(performance.now()-start);
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  for(const p of players)launch(p);
  await step("well");
  const before=checkCents(db,party);
  const {ticketId}=await step("claim","bar.claim",{wellId,recipeId:drink});
  assert.ok(ticketId);
  const mix=measure(drink);
  if(!workstation)await delay(mixTime(mix));
  publish();
  const {carrying}=workstation?await step("remake"):await step("pour","bar.keep",{ticketId,wellId,...mix,destination:"carry"});
  assert.ok(carrying);
  const stock=frame().bar.stock;
  publish();
  await step("carry");
  at(table);
  publish();
  assert.ok((await step("target","table.serve",{taskId:carrying,objectId:table})).openDrink);
  await step("guest","task.claim",{taskId:carrying,visual:true});
  if(workstation){
    publish();
    await step("check-id");
    assert.ok(frame().bar.ids.some(row=>row.partyId===party&&row.seat===2&&row.allowed));
  }
  const served=await step("serve","task.action",{taskId:carrying,phase:1,inputs:[2]});
  assert.ok(served.completed&&served.ringIn);
  const pending=frame().bar.orders.find(o=>o.partyId===party&&o.pendingPriceCents);
  assert.equal(pending.seat,2);
  assert.equal(checkCents(db,party),before);
  publish();
  await step("served");
  at(objectId);
  publish();
  const paid=await step("ring","bar.order",{partyId:party,seat:2,servedId:pending.id,objectId});
  assert.equal(paid.priceCents,pending.pendingPriceCents);
  assert.equal(checkCents(db,party),before+pending.pendingPriceCents);
  assert.deepEqual(frame().bar.stock,stock);
  publish();
  await step("charged");
  // The second employee rings the other stool before the bartender pours.
  // Its receipt appears at the shared well, then clears on direct delivery.
  at(wellId);
  publish();
  const tea=await step("order","bar.order",{partyId:party,seat:1,drinkId:"peach-tea",objectId},manager);
  const teaCents=frame().bar.orders.find(o=>o.id===tea.ticketId)?.priceCents;
  assert.ok(tea.ticketId&&teaCents>0);
  assert.ok(frame().bar.tickets.find(t=>t.id===tea.ticketId)?.counterWells.includes(wellId));
  const total=before+pending.pendingPriceCents+teaCents;
  assert.equal(checkCents(db,party),total);
  publish();
  await step("ticket");
  const peach=measure("peach-tea");
  await step("claim-tea","bar.claim",{ticketId:tea.ticketId,wellId});
  await delay(mixTime(peach));
  publish();
  const direct=await step("serve-tea","bar.keep",{ticketId:tea.ticketId,wellId,...peach,destination:"guest",seat:1});
  assert.ok(direct.handoff);
  assert.equal(checkCents(db,party),total);
  publish();
  await step("both");
  if(workstation){
    at(table,manager);
    db.prepare("UPDATE parties SET state='dining',service_phase='cook-heat-control' WHERE id=?").run(party);
    const order={menuId:"house",course:1,quantity:1,orderedAt:Date.now()-125000,targetSeconds:60};
    const id=live.createTask(shift,"cook-knife-prep",party,null,order);
    db.prepare("UPDATE service_tasks SET context_json=? WHERE id=?").run(JSON.stringify({...order,seatPlan:{targets:[2]}}),id);
    publish();
    const reply=await step("check-in","table.checkin",{partyId:party},manager);
    assert.equal(reply.guestReply.seat,2);
    assert.match(reply.guestReply.text,/where's my food/i);
    // Finish kitchen prep in the fixture. Carry one real plate to the
    // diner who complained, keeping the other guest's place clear.
    db.prepare("UPDATE service_tasks SET state='completed',completed_at=? WHERE id=?").run(Date.now(),id);
    const taskId=live.createTask(shift,"server-delivery-seat-match",party,null,{...order,part:"main",dinnerTray:1});
    const plate=JSON.parse(db.prepare("SELECT context_json FROM service_tasks WHERE id=?").get(taskId).context_json);
    plate.seatPlan.targets=[2];
    plate.quantity=1;
    db.prepare("UPDATE service_tasks SET context_json=? WHERE id=?").run(JSON.stringify(plate),taskId);
    const pass=workStop(layout,reg,"tray",plate,0,table);
    at(pass.objectId,manager);
    publish();
    await step("take-tray","floor.tray",{objectId:pass.objectId,size:"large",operation:"take"},manager);
    const {challenge}=await step("pick-plate","task.claim",{taskId,visual:true},manager);
    await step("load-plate","task.action",{taskId,phase:0,inputs:visualAnswer(challenge)},manager);
    if(reflections){
      publish();
      await step("tray");
    }
    at(table,manager);
    publish();
    await step("offer-plate","task.claim",{taskId,visual:true},manager);
    const result=await step("serve-plate","task.action",{taskId,phase:1,inputs:[2]},manager);
    assert.ok(result.completed);
    const diners=frame().parties.find(p=>p.id===party);
    assert.deepEqual(diners.servedMeals.map(Boolean),[false,true]);
    publish();
    await step("meal");
  }
  await step("end");
  await waitFor(()=>clients.every(c=>c.closed),"Stuck on disconnect");
  console.log("Bar pair passed, charged once each",paid.priceCents,teaCents);
}finally{
  for(const c of clients)if(!c.closed)c.child.kill();
  await channel.close();
  await new Promise(done=>server.close(done));
  live.stop();
  db.close();
}
