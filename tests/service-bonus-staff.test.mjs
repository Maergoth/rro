import assert from "node:assert/strict";
import test from "node:test";
import {mkdtempSync,rmSync} from "node:fs";
import {join} from "node:path";
import {tmpdir} from "node:os";
import {signup} from "../dist/server/auth.js";
import {midnight,worldDate} from "../dist/server/calendar.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {LiveService} from "../dist/server/live-service.js";
import {setNpcStaff} from "../dist/server/npc-staff.js";
import {PREP_MS,storeDoor} from "../dist/server/shift-prep.js";
import {bonusHistory,settleDaily} from "../dist/server/service-bonus.js";

const reg=loadContent(),H=3600000;
function setup(t,onDisk=false){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,14)});
  const dir=onDisk?mkdtempSync(join(tmpdir(),"rro-service-pay-")):null;
  const file=dir?join(dir,"world.sqlite"):":memory:";
  let db,live;
  function reopen(){
    db?.close();
    db=createDatabase(file,reg);
    live=new LiveService(db,reg,1,1,false,true);
    return {db,live};
  }
  reopen();
  t.after(()=>{if(db?.isOpen){live.stop();db.close();}if(dir)rmSync(dir,{recursive:true,force:true});});
  const user=username=>signup(db,reg,{username,email:username+"@example.invalid",displayName:username,password:"Training123!"}).account;
  const owner=user("Patron"),worker=user("Helper");
  const {id:house,region_id:region}=db.prepare("SELECT id,region_id FROM restaurants WHERE is_npc=1 AND build_width>0 ORDER BY id LIMIT 1").get();
  db.prepare("UPDATE restaurants SET is_npc=0,owner_character_id=? WHERE id=?").run(owner.characterId,house);
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES('helper',?,?,?,'server',?)")
    .run(worker.characterId,house,region,Date.now());
  const policy=enabled=>setNpcStaff(db,house,owner.characterId,{enabled});
  function open(enabled){
    const shift=live.openShift(house,owner,1,8).id;
    // Use the same ten positions regardless of the seeded venue's bar layout.
    db.prepare("DELETE FROM duty_slots WHERE service_shift_id=? AND role_id='bartender'").run(shift);
    db.prepare(`INSERT INTO duty_slots(id,service_shift_id,role_id,slot_index,label,updated_at)
      VALUES(?,?,'server',2,'Server 3',?)`).run(shift+"extra",shift,Date.now());
    live.join(owner,shift,{kind:"employee",roleId:"cook"});
    policy(!enabled);
    policy(enabled);
    t.mock.timers.tick(PREP_MS);
    live.heartbeat(owner,shift);
    live.advancePrep(Date.now());
    const slots=live.shiftSummary(shift).dutySlots;
    assert.equal(slots.length,10);
    assert.equal(slots.filter(s=>s.staffing===(enabled?"npc":"vacant")).length,9);
    assert.throws(()=>policy(!enabled),/Staffing is set/);
    const at=Date.now();
    db.prepare(`INSERT INTO service_tasks(id,service_shift_id,activity_id,owner_role_id,lane,priority,state,created_at,due_at,updated_at,completed_at)
      VALUES(?,?,'server-split-payment','server','room',1,'completed',?,?,?,?)`).run(shift+"bill",shift,at,at,at,at);
    return shift;
  }
  const receipt=(person=owner)=>bonusHistory(db,person.characterId)[0];
  const settle=()=>settleDaily(db,midnight(worldDate().ordinal+1));
  return {db,live,owner,worker,open,policy,reopen,settle,receipt};
}

for(const enabled of [false,true])test("six hours solo at ten positions with NPC relief "+(enabled?"on":"off"),t=>{
  const {open,live,policy,settle,receipt}=setup(t);
  const shift=open(enabled);
  t.mock.timers.tick(6*H);
  live.closeShift(shift);
  policy(!enabled); // A new shift's settings cannot alter the previous one.
  settle();
  assert.equal(receipt().pool,60000);
  assert.equal(receipt().minutes,360);
  assert.equal(receipt().total_minutes,enabled?3600:360);
  assert.equal(receipt().gross,enabled?6000:60000);
});

test("reopening and changing duties preserve split time across covered and unstaffed shifts",t=>{
  const {db,open,live,owner,worker,settle,receipt}=setup(t);
  const shift=open(false);
  t.mock.timers.tick(H);
  storeDoor(db,shift,true);
  t.mock.timers.tick(H/2);
  live.join(worker,shift,{kind:"employee",roleId:"server"});
  t.mock.timers.tick(H/2);
  storeDoor(db,shift,false);
  t.mock.timers.tick(H/2);
  live.join(owner,shift,{kind:"employee",roleId:"chef"});
  t.mock.timers.tick(H/2);
  live.leave(worker,shift);
  live.closeShift(shift);
  const next=open(true);
  t.mock.timers.tick(H/2);
  live.join(worker,next,{kind:"employee",roleId:"server"});
  t.mock.timers.tick(H/2);
  live.closeShift(next);
  settle();
  assert.equal(receipt().pool,30000);
  assert.equal(receipt().total_minutes,13*60);
  assert.equal(receipt().minutes,180);
  assert.equal(receipt(worker).minutes,90);
  assert.equal(receipt().gross,6923);
  assert.equal(receipt(worker).gross,3461);
});

test("legacy periods recover the prior payroll and active relief setting without rewriting paid days",t=>{
  const {db,live,open,reopen,settle,receipt}=setup(t,true);
  const first=open(true);
  t.mock.timers.tick(H);
  live.closeShift(first);
  const second=open(false);
  t.mock.timers.tick(H);
  const now=Date.now();
  db.prepare("UPDATE shift_presences SET last_seen_at=? WHERE service_shift_id=?").run(now,second);
  db.exec("ALTER TABLE trading_periods DROP COLUMN npc_staff");
  const restored=reopen();
  assert.deepEqual(restored.db.prepare("SELECT npc_staff FROM trading_periods ORDER BY start_ms").all().map(r=>r.npc_staff),[1,0]);
  restored.live.closeShift(second);
  settle();
  assert.equal(receipt().total_minutes,11*60);
  assert.equal(receipt().minutes,120);
  assert.equal(receipt().gross,3636);
  const paid=receipt();
  reopen();
  settle();
  assert.deepEqual(receipt(),paid);
});

test("a crash stops at the heartbeat and a clean shutdown stops at exit, excluding both offline gaps",t=>{
  const {live,open,owner,reopen,receipt,settle}=setup(t,true);
  const shift=open(false);
  t.mock.timers.tick(H);
  live.heartbeat(owner,shift);
  t.mock.timers.tick(H);
  const recovered=reopen();
  recovered.live.start(false);
  recovered.live.join(owner,shift,{kind:"employee",roleId:"cook"});
  t.mock.timers.tick(H);
  recovered.live.stop();
  t.mock.timers.tick(H);
  const fresh=reopen();
  fresh.live.start(false);
  fresh.live.join(owner,shift,{kind:"employee",roleId:"server"});
  t.mock.timers.tick(H);
  fresh.live.closeShift(shift);
  fresh.live.stop();
  settle();
  assert.equal(receipt().pool,30000);
  assert.equal(receipt().minutes,180);
  assert.equal(receipt().gross,30000);
});
