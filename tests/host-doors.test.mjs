import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import test from "node:test";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {getFurnitureEffects} from "../dist/server/layout-service.js";
import {LiveService} from "../dist/server/live-service.js";
import {PREP_MS} from "../dist/server/shift-prep.js";

const reg=loadContent(),house="rr-harbor-light";
function lobby(t,role="host-busser"){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  const db=createDatabase(":memory:",reg),live=LiveService.career(db,reg);
  t.after(()=>{live.stop();db.close()});
  const {account}=signup(db,reg,{username:"Welcome",displayName:"Welcome",email:"service@test.invalid",password:randomUUID()});
  const worker=account.characterId;
  db.prepare(`INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at)
    SELECT ?,?,id,region_id,?,? FROM restaurants WHERE id=?`).run(randomUUID(),worker,role,Date.now(),house);
  const shift=live.openShift(house,account).id;
  live.join(account,shift,{kind:"employee",roleId:role});
  const limit=db.prepare("UPDATE service_shifts SET seating_limit=? WHERE id=?");
  limit.run(0,shift);
  t.mock.timers.tick(PREP_MS);
  live.heartbeat(account,shift);
  live.advancePrep(Date.now());
  limit.run(8,shift);
  const partyId=live.createParty(shift,"npc",null,2,.1);
  const send=(step,id=randomUUID(),party=partyId)=>live.handleCommand(account,{id,shiftId:shift,type:"host.welcome",payload:{partyId:party,step}});
  const view=()=>live.view(live.snapshot(shift),worker);
  const {layout}=view();
  const at=({x,y}=layout.entrance,feet=0)=>db.prepare("UPDATE shift_presences SET position_x=?,position_y=? WHERE character_id=? AND service_shift_id=?")
    .run(x,y+feet*.6096,worker,shift);
  const score=()=>db.prepare("SELECT xp FROM characters WHERE id=?").get(worker).xp;
  const happy=()=>db.prepare("SELECT satisfaction FROM parties WHERE id=?").get(partyId).satisfaction;
  return {db,live,worker,shift,view,at,score,happy,send,partyId};
}

test("15/10/5, smile and farewell each credit one host once, with final reviews locked",t=>{
  const {db,live,worker,view,at,score,happy,send,partyId}=lobby(t);
  const start=score(),before=happy();
  const key=randomUUID();
  for(const [step,feet] of [15,10,5].entries()){
    at(undefined,feet+.05);
    assert.throws(()=>send(step),/closer/);
    at(undefined,feet-.05);
    assert.equal(send(step,step?randomUUID():key).step,step);
    if(!step)assert.equal(send(step,key).step,0);
    assert.throws(()=>send(step),/already/);
    if(!step)assert.throws(()=>send(1),/moment/);
    t.mock.timers.tick(600);
  }
  assert.equal(score(),start+3);
  assert.equal(happy(),Math.min(before+3,100));
  assert.equal(view().shift.hostVisits.find(v=>v.id===partyId).flags,7);
  assert.throws(()=>send(3),/moved/);
  assert.throws(()=>send(4),/moved/);
  live.finishNpcWork(db.prepare("SELECT * FROM service_tasks WHERE party_id=? AND activity_id='host-busser-arrival-dialogue'").get(partyId),house,getFurnitureEffects(db,reg,house),5);
  const table=view().parties.find(p=>p.id===partyId).tableObjectId;
  at(view().layout.interactionPoints[table][0]);
  assert.equal(send(3).step,3);
  at();
  const locked=happy();
  db.prepare("UPDATE parties SET state='departed',departed_at=? WHERE id=?").run(Date.now(),partyId);
  for(let i=4;i<=6;i++){
    t.mock.timers.tick(500);
    assert.equal(send(i).satisfaction,0);
  }
  const visit=view().shift.hostVisits.find(v=>v.id===partyId);
  assert.equal(visit.flags,127);
  assert.equal(visit.openedAt,Date.now());
  assert.equal(happy(),locked);
  assert.equal(score(),start+7);
  assert.equal(db.prepare("SELECT xp FROM role_progress WHERE role_id='host-busser' AND character_id=?").get(worker).xp,7);
});

test("host interactions reject stale arrivals, forged stages and another role",t=>{
  const {send,at,db,partyId}=lobby(t);
  at();
  assert.throws(()=>send(9),/Choose/);
  assert.throws(()=>send(1,randomUUID(),"wrong"),/moved/);
  db.prepare("UPDATE parties SET created_at=created_at-26000 WHERE id=?").run(partyId);
  assert.throws(()=>send(0),/moved/);
  db.prepare("UPDATE parties SET state='departed',departed_at=? WHERE id=?").run(Date.now()-91000,partyId);
  assert.throws(()=>send(6),/moved/);
});
test("a server cannot steal lobby credit",t=>{
  const {send,at}=lobby(t,"server");
  at();
  assert.throws(()=>send(0),/Hosts only/);
});
