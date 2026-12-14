import assert from "node:assert/strict";
import test from "node:test";
import {randomUUID} from "node:crypto";
import {signup} from "../dist/server/auth.js";
import {addCovers,busTable} from "../dist/server/cleanup.js";
import {plateSettings} from "../dist/server/dishware.js";
import {spend} from "../dist/server/vitals.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {near,workStop} from "../dist/server/floor-work.js";
import {LiveService} from "../dist/server/live-service.js";
import {visualAnswer} from "./visual-inputs.mjs";

const reg=loadContent();
function floor(t,canRoll=.1,initial=1){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  const db=createDatabase(":memory:",reg),live=LiveService.career(db,reg);
  t.after(()=>{live.stop();db.close()});
  const {account}=signup(db,reg,{username:"rinse",displayName:"Rin",email:"pit@test.invalid",password:randomUUID()});
  const venue="rr-bellwether";
  db.prepare("UPDATE restaurants SET is_npc=0,npc_staff=0,owner_character_id=? WHERE id=?").run(account.characterId,venue);
  const shiftId=live.openShift(venue,account).id;
  live.join(account,shiftId,{kind:"employee",roleId:"dishwasher"});
  t.mock.timers.tick(300000);
  live.advancePrep(Date.now());
  // Simulate one cleared place setting arriving at the pit. All subsequent
  // work is created by the service, including the can and pickup locations.
  t.mock.method(Math,"random",()=>canRoll,{times:1});
  if(initial)addCovers(db,shiftId,initial);
  live.refillCleanup(shiftId);
  const snapshot=()=>live.view(live.snapshot(shiftId),account.characterId);
  const {layout}=snapshot();
  const job=kind=>snapshot().tasks.find(task=>task.context.cleanup===kind);
  const read=id=>db.prepare("SELECT state,context_json FROM service_tasks WHERE id=?").get(id);
  const send=(type,payload,id=randomUUID())=>live.handleCommand(account,{id,shiftId,type,payload});
  const pickup=task=>send("floor.pickup",{taskId:task.id});
  const claim=(task,options={})=>send("task.claim",{taskId:task.id,visual:true,...options});
  const release=task=>send("task.release",{taskId:task.id});
  const play=task=>{
    for(let step=0;step<8;step++){
      const current=snapshot().tasks.find(t=>t.id===task.id);
      assert.ok(current.challenge);
      t.mock.timers.tick(3000);
      const answer=send("task.action",{taskId:task.id,phase:current.phaseIndex,inputs:visualAnswer(current.challenge)});
      if(answer.completed)return answer;
    }
    assert.fail("load never completed");
  };
  // Use actual unobstructed aisle cells within reach of each fixture.
  const move=target=>{
    const {collision}=layout;
    const points=layout.cells.map(c=>({x:c.x+.5,y:c.y+.5,walkable:c.walkable}))
      .filter(p=>p.walkable && !collision.boxes.some(([l,t,r,b])=>p.x>l && p.x<r && p.y>t && p.y<b))
      .filter(p=>near({position_x:p.x,position_y:p.y},{reach:2,...target},layout));
    const dist=p=>Math.hypot(target.x-p.x,target.y-p.y);
    const spot=points.sort((a,b)=>dist(a)-dist(b))[0];
    assert.ok(spot,"target must be reachable");
    db.prepare("UPDATE shift_presences SET position_x=?,position_y=? WHERE service_shift_id=? AND character_id=?")
      .run(spot.x,spot.y,shiftId,account.characterId);
  };
  const pit=workStop(layout,reg,"scrub",{},0),pass=workStop(layout,reg,"inspect",{},0);
  return {db,live,shiftId,account,snapshot,layout,job,read,send,pickup,claim,release,play,move,pit,pass};
}

for(const [id,roll] of [["sink",.1],["prep",.5],["pass",.9]]){
test("waste from the "+id+" can produces one bag for physical pickup and disposal at the selected exit",t=>{
  const {snapshot,layout,job,read,send,pickup,claim,release,play,move}=floor(t,roll);
  const sort=job("trash");
  const can=snapshot().cleanup.cans.find(c=>c.id===sort.context.canId);
  assert.equal(can.id,id);
  assert.equal(can.count,1);
  assert.equal(job("haul"),undefined);
  const door=layout.exits.find(d=>d.edge==="north");
  move(door);
  assert.throws(()=>claim(sort),/Walk to/);
  assert.throws(()=>pickup(sort),/waiting/);
  move(can);
  claim(sort);
  play(sort);
  const bag=job("haul");
  assert.equal(bag.context.canId,can.id);
  assert.equal(bag.context.trashBag,true);
  assert.deepEqual(bag.context.worldPosition,{x:can.bagX??can.x,y:can.bagY??can.y});
  assert.equal(snapshot().cleanup.cans.find(c=>c.id===can.id).count,0);
  assert.equal(snapshot().cleanup.trash,0);
  const unload=(target,id)=>send("floor.unload",{bagTaskId:bag.id,x:target.x,y:target.y},id);
  move(door);
  assert.throws(()=>unload(door),/Pick up/);
  assert.throws(()=>pickup(bag),/Walk to/);
  move(bag.context.worldPosition);
  assert.throws(()=>claim(bag),/bag/);
  assert.equal(pickup(bag).bagCarried,true);
  assert.equal(read(bag.id).state,"claimed");
  assert.throws(()=>pickup(bag),/waiting/);
  assert.throws(()=>claim(job("dishes")),/carrying/);
  assert.throws(()=>send("task.action",{taskId:bag.id,phase:0,inputs:[1]}),/destination/);
  assert.throws(()=>unload(door),/outside door/);
  assert.throws(()=>unload(bag.context.worldPosition),/outside door/);
  assert.equal(read(bag.id).state,"claimed");
  release(bag);
  assert.equal(job("haul").context.bagCarried,undefined);
  assert.deepEqual(job("haul").context.worldPosition,bag.context.worldPosition);
  assert.equal(pickup(bag).bagCarried,true);
  move(door);
  assert.throws(()=>unload(layout.exits.find(d=>d.edge==="east")),/outside door/);
  const request=randomUUID();
  assert.equal(unload(door,request).bagRemoved,true);
  assert.equal(unload(door,request).bagRemoved,true);
  assert.equal(read(bag.id).state,"completed");
  assert.throws(()=>unload(door),/Pick up/);
  assert.equal(job("haul"),undefined);
  assert.equal(snapshot().hygiene.dirty,true);
});
}

test("a real wash separates pickup from storage, with no remote sort or duplicated pieces on release",t=>{
  const {snapshot,job,read,send,pickup,claim,release,play,move,pit,pass}=floor(t);
  const wash=job("dishes");
  assert.equal(snapshot().cleanup.pit.dirty,2);
  assert.equal(job("storage"),undefined);
  move(pit);
  claim(wash,{dishMethod:"rack"});
  play(wash);
  const load=job("storage");
  const shapes=load.context.cleanLoad;
  assert.equal(shapes.length,2);
  assert.equal(snapshot().cleanup.pit.dirty,0);
  assert.equal(snapshot().cleanup.pit.clean,2);
  assert.equal(snapshot().cleanup.pit.stored,0);
  move(pass);
  assert.throws(()=>claim(load),/Collect/);
  assert.throws(()=>pickup(load),/dish pit/);
  move(pit);
  assert.equal(pickup(load).cleanCarried,true);
  assert.throws(()=>claim(load),/pass/);
  assert.throws(()=>send("task.action",{taskId:load.id,phase:0,inputs:shapes}),/destination/);
  release(load);
  assert.equal(read(load.id).state,"open");
  assert.equal(job("storage").context.cleanCarried,undefined);
  assert.deepEqual(job("storage").context.cleanLoad,shapes);
  assert.equal(pickup(load).cleanCarried,true);
  move(pass);
  claim(load);
  assert.deepEqual(job("storage").challenge.sequence,shapes);
  move(pit);
  assert.throws(()=>send("task.action",{taskId:load.id,phase:0,inputs:shapes}),/pass/);
  move(pass);
  play(load);
  assert.equal(read(load.id).state,"completed");
  assert.equal(job("storage"),undefined);
  assert.equal(snapshot().cleanup.pit.clean,0);
  assert.equal(snapshot().cleanup.pit.stored,2);
  assert.throws(()=>pickup(load),/Available task not found/);
});

test("a plate dries at the table and in the tub, survives a rinse and keeps only the remaining food across release",t=>{
  const {db,live,shiftId,account,move,pit,job,claim,send,release,snapshot,play}=floor(t,.1,0);
  const party=randomUUID();
  db.prepare(`INSERT INTO parties(id,service_shift_id,size,state,service_phase,created_at,unbussed_covers)
    VALUES(?,?,1,'dining','dining',?,1)`).run(party,shiftId,Date.now());
  plateSettings(db,shiftId,party,{menuId:"house",quantity:1},1,Date.now());
  t.mock.timers.tick(15*60000);
  assert.ok(busTable(db,shiftId,party,account.characterId));
  assert.equal(snapshot().cleanup.dishes,0);
  t.mock.timers.tick(5*60000);
  move(pit);
  send("floor.unload",{});
  t.mock.timers.tick(5*60000);
  const wash=job("dishes");
  const original=claim(wash).challenge.stains;
  assert.equal(job("dishes").context.washPieces[0].ageMs,25*60000);
  const machine=snapshot().cleanup.pit.machineId;
  const wear=()=>db.prepare("SELECT wear FROM object_instances WHERE id=?").get(machine).wear;
  const before=wear();
  const retry=send("task.action",{taskId:wash.id,phase:0,inputs:[]});
  assert.equal(retry.rewash,true);
  assert.ok(wear()>before);
  const expected=original.hp.map(h=>Math.max(0,h-original.machine));
  assert.deepEqual(retry.challenge.stains.hp,expected);
  assert.equal(snapshot().cleanup.pit.clean,0);
  release(wash);
  assert.throws(()=>claim(wash,{dishMethod:"rack"}),/load changed/);
  assert.deepEqual(claim(wash).challenge.stains.hp,expected);
  play(wash);
  assert.equal(snapshot().cleanup.pit.clean,2);
  assert.equal(db.prepare("SELECT count(*) n FROM shift_dishware WHERE shift_id=?").get(shiftId).n,0);
});

test("the dirty rack queues overflow, a full clean rack waits for storage and no piece disappears",t=>{
  const {snapshot,job,move,pit,pass,pickup,claim,play}=floor(t,.1,11);
  assert.equal(snapshot().cleanup.pit.waiting,4);
  assert.equal(snapshot().cleanup.pit.dirty,18);
  move(pit);
  for(let i=0;i<2;i++){
    const batch=job("dishes");
    claim(batch);
    play(batch);
  }
  assert.equal(job("dishes"),undefined);
  assert.equal(snapshot().cleanup.pit.clean,6);
  assert.equal(snapshot().cleanup.dishes,16);
  const load=job("storage");
  pickup(load);
  move(pass);
  claim(load);
  play(load);
  assert.equal(snapshot().cleanup.pit.clean,3);
  assert.equal(snapshot().cleanup.pit.stored,3);
  assert.ok(job("dishes"));
});

for(const spot of ["walkIn","dumpster"])test(`depletion prevents work until five minutes standing at ${spot}`,t=>{
  const {db,shiftId,account,snapshot,layout,job,claim,move,pit}=floor(t);
  const id=account.characterId;
  const wash=job("dishes");
  move(pit);
  spend(db,shiftId,id,Date.now(),spot==="walkIn"?100:0,spot==="dumpster"?100:0);
  t.mock.timers.tick(301000);
  assert.equal(snapshot().vitals.exhausted,true);
  assert.throws(()=>claim(wash),/five-minute break/);
  const room=layout[spot];
  const stand=db.prepare("UPDATE shift_presences SET position_x=?,position_y=? WHERE service_shift_id=? AND character_id=?");
  stand.run(room.x+1.5,room.y+1.5,shiftId,id);
  assert.equal(snapshot().vitals.recoverySpot,spot);
  t.mock.timers.tick(120000);
  stand.run(room.x+1.4,room.y+1.5,shiftId,id);
  assert.equal(snapshot().vitals.recoveryUntil,Date.now()+300000);
  t.mock.timers.tick(299999);
  assert.equal(snapshot().vitals.exhausted,true);
  t.mock.timers.tick(1);
  const v=snapshot().vitals;
  assert.deepEqual([v.exhausted,v.physical,v.mental],[false,100,100]);
  move(pit);
  assert.ok(claim(wash).challenge);
});
