import assert from "node:assert/strict";
import test from "node:test";
import {randomUUID} from "node:crypto";
import {signup} from "../dist/server/auth.js";
import {addCovers,busTable} from "../dist/server/cleanup.js";
import {plateSettings,queuePiece} from "../dist/server/dishware.js";
import {spend} from "../dist/server/vitals.js";
import {healthCare} from "../dist/server/health-care.js";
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
    const spot=target.outside?target:points.sort((a,b)=>dist(a)-dist(b))[0];
    assert.ok(spot,"target must be reachable");
    db.prepare("UPDATE shift_presences SET position_x=?,position_y=? WHERE service_shift_id=? AND character_id=?")
      .run(spot.x,spot.y,shiftId,account.characterId);
  };
  const pit=workStop(layout,reg,"scrub",{},0),pass=workStop(layout,reg,"inspect",{},0);
  return {db,live,shiftId,account,snapshot,layout,job,read,send,pickup,claim,release,play,move,pit,pass};
}

test("a live pan reaches the pit once, keeps scrub progress on release and enters storage only when clean",t=>{
  const {db,live,layout,shiftId,snapshot,job,send,claim,release,move,pit,pass,pickup,play}=floor(t,.1,0);
  db.prepare("INSERT INTO protein_lots(restaurant_id,protein,thickness,portions,unit_cents,drawer_qty) VALUES('rr-bellwether','patty',0,1,125,1)").run();
  const taskId=live.createTask(shiftId,"cook-heat-control",null,null,{menuId:"house"});
  move(workStop(layout,reg,"sear",{},0));
  const {challenge}=claim({id:taskId});
  const payload={taskId,phase:0};
  const start=send("kitchen.start",{...payload,thicknessPct:0,handCut:false});
  assert.equal(snapshot().cleanup.dishes,0);
  assert.equal(job("dishes"),undefined);
  t.mock.timers.tick(Math.ceil(challenge.target*start.panScale));
  const request=randomUUID();
  const result=send("kitchen.turn",{...payload,rotation:90},request);
  assert.equal(result.completed,true);
  assert.deepEqual(send("kitchen.turn",{...payload,rotation:90},request),result);
  const dirty=()=>snapshot().cleanup;
  assert.equal(dirty().dishes,1);
  assert.equal(dirty().pans,1);
  assert.equal(dirty().pit.clean,0);
  const wash=job("dishes");
  assert.equal(wash.context.washPieces[0].residue,"pan");
  assert.equal(wash.rackSteps,undefined);
  move(pit);
  assert.throws(()=>claim(wash,{dishMethod:"rack"}),/load changed/);
  const scrub=claim(wash).challenge;
  assert.ok(scrub.stains.pan);
  const step={taskId:wash.id,phase:0};
  const first=send("task.action",{...step,inputs:scrub.sequence.slice(0,1)});
  assert.equal(first.rewash,true);
  assert.equal(dirty().pans,1);
  assert.equal(job("storage"),undefined);
  release(wash);
  assert.deepEqual(claim(wash).challenge.stains.hp,first.challenge.stains.hp);
  const pad=1<<19,hit=1<<18;
  const finish=send("task.action",{...step,inputs:scrub.sequence.flatMap(p=>[p+pad+hit,p+pad+hit])});
  assert.equal(finish.pansCleared,1);
  assert.equal(dirty().dishes,0);
  assert.equal(dirty().pit.clean,1);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM shift_dishware WHERE shift_id=?").get(shiftId).n,0);
  const clean=job("storage");
  assert.deepEqual(clean.context.cleanLoad,[3]);
  pickup(clean);
  assert.deepEqual(job("storage").context.cleanLoad,[3]);
  release(clean);
  assert.deepEqual(job("storage").context.cleanLoad,[3]);
  pickup(clean);
  move(pass);
  const sorting=claim(clean).challenge;
  assert.deepEqual(sorting.washLoad,[3]);
  assert.equal(sorting.panRack,2);
  assert.equal(send("task.action",{taskId:clean.id,phase:0,inputs:[0]}).retrySort,true);
  assert.equal(dirty().pit.stored,0);
  play(clean);
  assert.equal(dirty().pit.clean,0);
  assert.equal(dirty().pit.stored,1);
  assert.equal(dirty().pit.storedPans,1);
});

test("a released mixed wash keeps each pan and plate in scrub order through storage",t=>{
  const {db,live,shiftId,snapshot,job,send,claim,release,move,pit,pass,pickup,play}=floor(t,.1,0);
  for(const soil of ["sauce","pan","grease"])queuePiece(db,shiftId,soil,Date.now());
  db.prepare("UPDATE shift_cleanup SET dishes=3,pans=1 WHERE shift_id=?").run(shiftId);
  live.refillCleanup(shiftId);
  move(pit);
  const wash=job("dishes");
  const pan=claim(wash).challenge;
  assert.ok(pan.stains.pan);
  send("task.action",{taskId:wash.id,phase:0,inputs:visualAnswer(pan)});
  release(wash);
  assert.equal(job("dishes").phaseIndex,1);
  assert.ok(!claim(wash).challenge.stains.pan);
  play(wash);
  const clean=job("storage");
  assert.deepEqual(clean.context.cleanLoad,[3,0,0]);
  pickup(clean);
  move(pass);
  assert.deepEqual(claim(clean).challenge.sequence,[2,0,0]);
  play(clean);
  const state=snapshot().cleanup.pit;
  assert.equal(state.stored,3);
  assert.equal(state.storedPans,1);
  assert.equal(state.clean,0);
});

test("a plate behind a full pit of pans cannot be washed early or added to clean storage",t=>{
  const {db,live,shiftId,snapshot,job,claim,release,move,pit,play}=floor(t,.1,0);
  for(let i=0;i<18;i++)queuePiece(db,shiftId,"pan",Date.now());
  queuePiece(db,shiftId,"light",Date.now());
  db.prepare("UPDATE shift_cleanup SET dishes=19,pans=18 WHERE shift_id=?").run(shiftId);
  live.refillCleanup(shiftId);
  const wash=job("dishes");
  assert.equal(snapshot().cleanup.pit.waiting,1);
  assert.equal(wash.rackSteps,undefined);
  move(pit);
  assert.throws(()=>claim(wash,{dishMethod:"rack"}),/load changed/);
  claim(wash);
  release(wash);
  assert.throws(()=>claim(wash,{dishMethod:"rack"}),/load changed/);
  claim(wash);
  assert.equal(play(wash).pansCleared,3);
  const rack=job("dishes");
  assert.equal(rack.rackSteps.length,1);
  claim(rack,{dishMethod:"rack"});
  const ordinary=play(rack);
  assert.equal(ordinary.cleared,1);
  assert.equal(ordinary.pansCleared,0);
  assert.equal(snapshot().cleanup.pans,15);
  assert.equal(snapshot().cleanup.pit.clean,4);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM shift_dishware WHERE shift_id=?").get(shiftId).n,15);
});

test("closing collects a used pan once, excluding an unstarted ticket",t=>{
  const {db,live,shiftId,snapshot,claim,layout,move,send}=floor(t,.1,0);
  db.prepare("INSERT INTO protein_lots(restaurant_id,protein,thickness,portions,unit_cents,drawer_qty) VALUES('rr-bellwether','patty',0,1,125,1)").run();
  const ticket=()=>live.createTask(shiftId,"cook-heat-control",null,null,{menuId:"house"});
  const taskId=ticket();
  ticket();
  move(workStop(layout,reg,"sear",{},0));
  claim({id:taskId});
  send("kitchen.start",{taskId,phase:0,thicknessPct:0,handCut:false});
  send("kitchen.leave",{taskId,phase:0});
  db.prepare("UPDATE service_shifts SET closes_at=? WHERE id=?").run(Date.now(),shiftId);
  for(let i=0;i<2;i++){
    live.advanceClosing(shiftId);
    const state=snapshot();
    assert.equal(state.cleanup.dishes,1);
    assert.equal(state.cleanup.pans,1);
    assert.equal(state.cleanup.pit.clean,0);
    assert.equal(state.kitchen.occupied,0);
  }
});

for(const [id,roll] of [["sink",.1],["prep",.5],["pass",.9]]){
test("waste from the "+id+" can produces one bag for physical pickup and disposal at the dumpster",t=>{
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
  const unload=(target,id)=>send("floor.unload",{bagTaskId:bag.id,...target},id);
  const bin={target:"dumpster"};
  const {dx,dy}=layout.dumpster.target;
  const pad={outside:true,x:layout.dumpster.door.x+2*dx,y:layout.dumpster.door.y+2*dy};
  move(pad);
  assert.throws(()=>unload(bin),/Pick up/);
  assert.throws(()=>pickup(bag),/Walk to/);
  move(bag.context.worldPosition);
  assert.throws(()=>claim(bag),/bag/);
  assert.equal(pickup(bag).bagCarried,true);
  assert.equal(read(bag.id).state,"claimed");
  assert.throws(()=>pickup(bag),/waiting/);
  assert.throws(()=>claim(job("dishes")),/carrying/);
  assert.throws(()=>send("task.action",{taskId:bag.id,phase:0,inputs:[1]}),/destination/);
  assert.throws(()=>unload(door),/dumpster/);
  assert.throws(()=>unload(bin),/dumpster/);
  assert.equal(read(bag.id).state,"claimed");
  release(bag);
  assert.equal(job("haul").context.bagCarried,undefined);
  assert.deepEqual(job("haul").context.worldPosition,bag.context.worldPosition);
  assert.equal(pickup(bag).bagCarried,true);
  move(layout.dumpster.door);
  assert.throws(()=>unload(bin),/dumpster/);
  move(pad);
  assert.throws(()=>unload(door),/dumpster/);
  const request=randomUUID();
  assert.equal(unload(bin,request).bagRemoved,true);
  assert.equal(unload(bin,request).bagRemoved,true);
  assert.equal(read(bag.id).state,"completed");
  assert.throws(()=>unload(bin),/Pick up/);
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

for(const spot of ["walkIn","dumpster"])test(`depletion prevents work until deliberate mental care at ${spot}`,t=>{
  const {db,shiftId,account,snapshot,layout,job,claim,move,pit}=floor(t);
  const id=account.characterId;
  const wash=job("dishes");
  move(pit);
  const initial=snapshot().vitals.physical;
  spend(db,shiftId,id,Date.now(),0,100);
  t.mock.timers.tick(301000);
  assert.equal(snapshot().vitals.exhausted,true);
  assert.throws(()=>claim(wash),/mental break/);
  const room=layout[spot];
  const stand=db.prepare("UPDATE shift_presences SET position_x=?,position_y=? WHERE service_shift_id=? AND character_id=?");
  stand.run(room.x+1.5,room.y+1.5,shiftId,id);
  assert.equal(snapshot().vitals.recoverySpot,spot);
  t.mock.timers.tick(120000);
  stand.run(room.x+1.4,room.y+1.5,shiftId,id);
  t.mock.timers.tick(300000);
  assert.equal(snapshot().vitals.exhausted,true);
  healthCare(db,reg,id,"",{shiftId,action:"mental"});
  const v=snapshot().vitals;
  assert.deepEqual([v.exhausted,v.physical,v.mental],[false,initial,5]);
  move(pit);
  assert.ok(claim(wash).challenge);
});
