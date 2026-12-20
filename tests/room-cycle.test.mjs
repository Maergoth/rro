import assert from "node:assert/strict";
import test from "node:test";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {LiveService} from "../dist/server/live-service.js";
import {Capacity} from "../dist/server/capacity.js";

function fixture(t){
  t.mock.timers.enable({apis:["Date","setTimeout"],now:1797756000000});
  const content=loadContent(),db=createDatabase(":memory:",content);
  const live=new LiveService(db,content,1,1,true);
  t.after(()=>{live.stop();db.close()});
  const rooms=db.prepare("SELECT id FROM restaurants WHERE is_npc=1 LIMIT 4").all().map(({id})=>{
    live.openShift(id,null);
    return db.prepare("SELECT * FROM service_shifts WHERE restaurant_id=? AND state='open'").get(id);
  });
  assert.equal(rooms.filter(Boolean).length,4);
  live.timer=setTimeout(()=>{},20000);
  t.mock.method(live,"armTick",()=>{});
  t.mock.method(live,"finishTick",()=>{});
  return {db,live,rooms};
}

test("service yields between restaurants, rechecks state and uses a single common input boundary",t=>{
  const {db,live,rooms}=fixture(t);
  const seen=[],now=Date.now();
  let monotonic=0;
  t.mock.method(performance,"now",()=>monotonic);
  t.mock.method(live,"simulateNpc",(id,cutoff)=>{
    seen.push([id,cutoff,db.isTransaction]);
    monotonic+=5;
  });
  live.scheduleService(rooms,now);
  assert.deepEqual(seen,[]);
  t.mock.timers.tick(1);
  assert.deepEqual(seen,[[rooms[0].id,now-1000,true]]);
  assert.equal(db.isTransaction,false);
  db.prepare("UPDATE service_shifts SET state='closed' WHERE id IN (?,?)").run(rooms[0].id,rooms[1].id);
  db.prepare("UPDATE service_shifts SET service_mode='prep' WHERE id=?").run(rooms[2].id);
  t.mock.timers.tick(1);
  assert.deepEqual(seen,[[rooms[0].id,now-1000,true],[rooms[3].id,now-1000,true]]);
  assert.equal(live.armTick.mock.callCount(),1);
  assert.equal(live.finishTick.mock.callCount(),1);
  assert.deepEqual(live.finishTick.mock.calls[0].arguments[0].map(r=>r.id).sort(),rooms.slice(2).map(r=>r.id).sort());
  assert.equal(db.isTransaction,false);
});

test("shutdown cancels the outstanding service timer and prevents rearming",t=>{
  const {live,rooms}=fixture(t);
  t.mock.method(live,"simulateNpc",()=>{});
  live.scheduleService(rooms,Date.now());
  live.stop();
  t.mock.timers.tick(1001);
  assert.equal(live.simulateNpc.mock.callCount(),0);
  assert.equal(live.finishTick.mock.callCount(),0);
  assert.equal(live.armTick.mock.callCount(),0);
});

test("server health includes deferred work, reports overtime, and resets cleanly",t=>{
  const {db}=fixture(t),meter=new Capacity();
  meter.roomSlice(44,{npc:43});
  meter.roomSlice(3,{npc:2});
  meter.roomCycle(1150);
  const first=meter.sample(db,1);
  assert.ok(first.flags.includes("isolated-stall")&&first.flags.includes("late-service"));
  assert.equal(first.rooms.stageTotalsMs.npc,45);
  assert.equal(first.rooms.slice.maxMs,44);
  const next=meter.sample(db,1);
  assert.equal(next.rooms.slice.samples+next.rooms.cycle.samples,0);
  assert.deepEqual(next.rooms.stageTotalsMs,{});
});
