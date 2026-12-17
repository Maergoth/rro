import test from "node:test";
import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {LiveService} from "../dist/server/live-service.js";
import {setNpcStaff} from "../dist/server/npc-staff.js";
import {coworkerQuality,workTime} from "../dist/server/coworkers.js";
import {PREP_MS} from "../dist/server/shift-prep.js";
import {orderProteins} from "../dist/server/protein-stock.js";
import {setMenu} from "../dist/server/menu.js";
const reg=loadContent(), region="us-mid-atlantic";
function world(t){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  const db=createDatabase(":memory:",reg),live=new LiveService(db,reg,1,1,false,true);
  live.start();
  t.after(()=>{live.stop();db.close()});
  const {account}=signup(db,reg,{username:"ClockCrew",displayName:"ClockCrew",email:"demo@example.invalid",password:randomUUID()});
  // These fixtures cover the original nine-person crew, including the
  // same room converted into a player-owned operation without NPC cover.
  const venue=live.listRestaurants(region).find(r=>r.buildWidth===24 && r.jobOpenings?.includes("server"));
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,'server',?)")
    .run(randomUUID(),account.characterId,venue.id,region,Date.now());
  const step=ms=>{t.mock.timers.tick(ms);live.tick()};
  return {db,live,venue,account,step};
}

test("idle world simulates no shifts, then the first worker sees one real opening line and a full hour",t=>{
  const {db,live,venue,account,step}=world(t);
  step(13*60000);
  assert.equal(live.listShifts().length,0);
  assert.equal(db.prepare("SELECT count(*) n FROM service_tasks").get().n,0);
  const start=Date.now(),shift=live.openShift(venue.id,account);
  assert.equal(shift.closesAt,start+3600000);
  const read=()=>live.snapshot(shift.id);
  const arrive=()=>live.join(account,shift.id,{kind:"employee",roleId:"server"});
  arrive();
  const first=read().shift.openingQueue;
  assert.deepEqual(first.map(r=>r.size),[2]);
  assert.equal(read().dutySlots.filter(s=>s.npc).length,8);
  for(let i=0;i<5;i++){step(59000);live.heartbeat(account,shift.id);}
  step(4999);
  const waiting=read();
  assert.equal(waiting.parties.length,0);
  assert.equal(waiting.tasks.length,0);
  assert.equal(waiting.shift.prepUntil,start+PREP_MS);
  assert.deepEqual(waiting.shift.openingQueue.map(r=>r.size),[2,3]);
  const [a,b]=waiting.shift.openingQueue;
  assert.equal(a.id,first[0].id);
  assert.equal(live.openShift(venue.id,account).id,shift.id);
  assert.throws(()=>live.visitNpc(venue.id,account),/seating/);
  step(1);
  assert.deepEqual(read().parties.map(p=>p.id),[a.id]);
  assert.deepEqual(read().shift.openingQueue.map(p=>p.id),[b.id]);
  step(9999);
  assert.equal(read().parties.length,1);
  step(1);
  assert.deepEqual(read().parties.map(p=>p.id),[a.id,b.id]);
  assert.equal(read().shift.openingQueue.length,0);
  assert.ok(read().parties.every(p=>p.fromQueue && p.admittedAt>=start+PREP_MS));
  assert.equal(live.listShifts().length,1);
  live.leave(account,shift.id);
  assert.equal(live.listShifts().length,0);
  const next=live.openShift(venue.id,account);
  assert.notEqual(next.id,shift.id);
  assert.equal(next.prepUntil,Date.now()+PREP_MS);
  assert.equal(next.closesAt,Date.now()+3600000);
});

test("an owner who declines NPC cover gets empty stations and real outstanding work",t=>{
  const {db,live,venue,account,step}=world(t);
  // Simulate a fresh player operation, including its patty-based house recipe.
  // Keeping an NPC's regional sandwich on this slot can leave no stocked main.
  db.prepare("DELETE FROM restaurant_menus WHERE restaurant_id=?").run(venue.id);
  db.prepare("UPDATE restaurants SET is_npc=0,owner_character_id=? WHERE id=?").run(account.characterId,venue.id);
  const shift=live.openShift(venue.id,account);
  live.join(account,shift.id,{kind:"employee",roleId:"manager"});
  setMenu(db,venue.id,account.characterId,{mains:["house"],drinks:["soda"],pricing:"value",bulk:false});
  orderProteins(db,venue.id,account.characterId,{requestId:randomUUID(),firstOrder:true,items:[{protein:"patty",portions:10}]});
  setNpcStaff(db,venue.id,account.characterId,{enabled:false});
  for(let i=0;i<6;i++){step(50000);live.heartbeat(account,shift.id);}
  for(let i=0;i<45;i++)step(1000);
  const state=live.snapshot(shift.id);
  assert.equal(state.restaurant.npcStaffEnabled,false);
  assert.equal(state.dutySlots.filter(d=>d.staffing==="vacant" && !d.npc).length,8);
  assert.ok(state.tasks.some(t=>t.ownerRoleId==="host-busser"));
  assert.equal(db.prepare("SELECT count(*) n FROM service_tasks WHERE state='completed'").get().n,0);
  live.leave(account,shift.id);
  assert.equal(live.listShifts().length,1);
});

test("coworkers have consistent skill, work visibly, hand off to players and respect a human performance ceiling",t=>{
  const {live,account,venue,db,step}=world(t);
  assert.ok(workTime(5000,1)>workTime(5000,5));
  assert.ok(coworkerQuality(1,0,0,0,false,.5)<coworkerQuality(5,0,0,0,false,.5));
  assert.equal(coworkerQuality(5,40,0,0,false,.99),92);
  const {id}=live.openShift(venue.id,account);
  const read=()=>live.snapshot(id);
  const regular=read().dutySlots.find(s=>s.roleId==="server" && s.slotIndex===0);
  assert.ok(regular.npc.name);
  live.join(account,id,{kind:"employee",roleId:"server"});
  assert.equal(read().dutySlots.find(s=>s.id===regular.id).npc,null);
  const staffed=read().dutySlots.filter(s=>s.npc).map(s=>s.npc.name);
  assert.equal(new Set(staffed).size,8);
  for(let i=0;i<6;i++){step(50000);live.heartbeat(account,id);}
  step(1000);
  const host=read().dutySlots.find(s=>s.roleId==="host-busser" && s.npc.activityId);
  assert.ok(host.npc.tableObjectId);
  for(let i=0;i<Math.ceil(workTime(22_000,host.npc.level)/1000);i++)step(1000);
  const data=db.prepare("SELECT history_json FROM service_tasks WHERE owner_role_id='host-busser' AND state='completed'").get();
  const history=JSON.parse(data.history_json);
  assert.ok(history.length && history.every(s=>s.npc && s.npcLevel===host.npc.level && s.score<=92));
  assert.equal(read().dutySlots.find(s=>s.id===host.id).npc.name,host.npc.name);
});

test("a host handoff stays with the player across NPC ticks until explicitly released",t=>{
  const {live,account,venue,step}=world(t);
  const {id}=live.openShift(venue.id,account);
  live.join(account,id,{kind:"employee",roleId:"server"});
  for(let i=0;i<6;i++){step(50000);live.heartbeat(account,id);}
  const read=()=>live.view(live.snapshot(id),account.characterId);
  const arrival=read().tasks.find(job=>job.activityId==="host-busser-arrival-dialogue");
  const task=()=>read().tasks.find(job=>job.id===arrival.id);
  const send=type=>live.handleCommand(account,{id:randomUUID(),shiftId:id,type,payload:{taskId:arrival.id,visual:true}});
  for(let i=0;i<9;i++)step(1000);
  assert.equal(task().state,"open");
  const claim=send("task.claim");
  assert.equal(claim.claimVersion,read().version);
  assert.deepEqual(claim.challenge.seating,task().challenge.seating);
  assert.ok(!read().dutySlots.some(slot=>slot.npc?.activityId===arrival.activityId));
  for(let i=0;i<35;i++)step(1000);
  assert.equal(task().claimedByCharacterId,account.characterId);
  send("task.release");
  assert.equal(task().state,"open");
  for(let i=0;i<36;i++)step(1000);
  assert.equal(task(),undefined);
});
