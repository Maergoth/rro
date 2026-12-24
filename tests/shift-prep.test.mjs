import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import test from "node:test";
import {signup} from "../dist/server/auth.js";
import {worldDate} from "../dist/server/calendar.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {LiveService} from "../dist/server/live-service.js";
import {regionalMarket} from "../dist/server/market.js";
import {PREP_MS} from "../dist/server/shift-prep.js";
import {train} from "../dist/server/training.js";
import {visualAnswer} from "./visual-inputs.mjs";

const reg=loadContent();
const HOUR=3_600_000;
function setup(t,hours=1,now=Date.UTC(2027,3,16,16)){
  t.mock.timers.enable({apis:["Date"],now});
  const db=createDatabase(":memory:",reg),live=new LiveService(db,reg,1,1);
  t.after(()=>{live.stop();db.close();});
  const site=db.prepare("SELECT id,region_id FROM restaurants WHERE is_npc=1 AND build_width>0 ORDER BY id LIMIT 1").get();
  function hire(name){
    const {account}=signup(db,reg,{username:name,email:name+"@example.invalid",displayName:name,password:randomUUID()});
    db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,'server',?)")
      .run(randomUUID(),account.characterId,site.id,site.region_id,Date.now());
    train(db,reg,account.characterId,{starter:true,points:1,skills:["server-timing-1"],strengths:Array(5).fill("luck")});
    return account;
  }
  const owner=hire("OwnerA"),manager=hire("ManagerA"),worker=hire("CrewA");
  db.prepare("UPDATE restaurants SET is_npc=0,owner_character_id=? WHERE id=?").run(owner.characterId,site.id);
  const open=()=>live.openShift(site.id,owner,1,hours);
  const shift=open(),shiftId=shift.id;
  const join=(account,roleId="server",id=shiftId)=>live.join(account,id,{kind:"employee",roleId}).snapshot;
  const declare=(account,id=shiftId)=>live.declareTraining(account,{shiftId:id});
  const guest=()=>live.join(worker,shiftId,{kind:"guest"});
  const snap=()=>live.snapshot(shiftId);
  const market=()=>regionalMarket(db,reg,site.region_id).places.some(p=>p.id===site.id);
  return {db,live,site,open,shift,shiftId,join,declare,guest,owner,manager,worker,snap,market};
}

test("prep is inside the booked hour and opening admits parties exactly once around an existing drill",t=>{
  const {live,shift,shiftId,join,owner,worker,snap,market,guest,declare}=setup(t);
  assert.equal(shift.prepUntil,Date.now()+300000);
  assert.equal(shift.closesAt,Date.now()+HOUR);
  assert.equal(join(owner,"cook").canDeclareTraining,true);
  assert.equal(join(worker).canDeclareTraining,false);
  assert.throws(()=>declare(worker),{status:403});
  assert.throws(guest,/preparing/);
  const seat=live.practice(owner,{shiftId,kind:"prep",roleId:"cook",requestId:randomUUID()});
  t.mock.timers.tick(PREP_MS-1);
  live.heartbeat(owner,shiftId);
  live.tick();
  assert.equal(market(),false);
  assert.equal(snap().tasks.length+snap().parties.length,0);
  t.mock.timers.tick(1);
  assert.throws(()=>declare(owner),/before guests/);
  live.tick();
  const opened=snap();
  assert.equal(opened.shift.prepUntil,null);
  assert.equal(opened.shift.serviceMode,"open");
  assert.equal(market(),true);
  assert.ok(opened.parties.length);
  assert.ok(opened.parties.every(p=>p.tableObjectId!==seat.tableObjectId));
  assert.equal(opened.trainingTables.length,1);
  live.tick();
  assert.equal(snap().tasks.filter(t=>t.activityId==="owner-cash-runway").length,0);
  live.practice(owner,{shiftId,leave:true});
  assert.equal(snap().trainingTables.length,0);
});

test("closed training survives rejoin and host restart, pays overhead without guests, ratings, sales or loot",t=>{
  const {db,live,open,shiftId,join,declare,guest,owner,manager,worker,snap,market}=setup(t);
  assert.throws(()=>declare(owner),{status:403});
  assert.equal(join(manager,"manager").canDeclareTraining,true);
  assert.deepEqual(declare(manager),{closedTraining:true});
  live.leave(manager,shiftId);
  assert.equal(join(manager,"manager").shift.closedTraining,true);
  assert.deepEqual(declare(manager),{closedTraining:true});
  assert.equal(db.prepare("SELECT count(*) n FROM training_months").get().n,1);
  assert.throws(guest,/Closed for training/);
  assert.equal(join(worker).canDeclareTraining,false);
  const request={shiftId,kind:"order",roleId:"server",requestId:randomUUID()};
  const drill=live.practice(worker,request);
  const result=live.practice(worker,{...request,example:drill.example,inputs:visualAnswer(drill.challenge),
    tableNumber:Number(drill.challenge.conversation.table.slice(1))});
  assert.equal(result.restedGranted,1000);
  const restarted=new LiveService(db,reg,1,1);
  assert.equal(restarted.openShift(open().restaurantId,owner).closedTraining,true);
  restarted.stop();
  t.mock.timers.tick(45*60_000);
  live.heartbeat(manager,shiftId);
  live.heartbeat(worker,shiftId);
  live.tick();
  assert.equal(market(),false);
  assert.equal(snap().tasks.length+snap().parties.length,0);
  assert.equal(snap().shift.closedTraining,true);
  t.mock.timers.tick(15*60_000);
  live.heartbeat(manager,shiftId);
  live.heartbeat(worker,shiftId);
  live.tick();
  assert.equal(snap().shift.state,"closed");
  assert.equal(snap().trainingTables.length,0);
  for(const table of ["rival_attempts","shift_loot","restaurant_reviews","service_tasks","parties"])
    assert.equal(db.prepare("SELECT count(*) n FROM "+table).get().n,0,table);
  const charges=db.prepare("SELECT category,amount_cents cents FROM ledger_entries WHERE reference_id=?").all(shiftId);
  assert.equal(charges.find(i=>i.category==="shift-revenue").cents,0);
  assert.equal(charges.find(i=>i.category==="shift-costs").cents,-7750);
  assert.equal(charges.find(i=>i.category==="staff-wages").cents,-5300);
  assert.equal(charges.some(i=>i.category==="npc-wages"),false);
  const next=open();
  assert.equal(next.trainingAvailable,false);
  assert.equal(join(owner,"server",next.id).canDeclareTraining,false);
  assert.throws(()=>declare(owner,next.id),/already used/);
});

test("monthly allowance belongs to the restaurant and follows the New York start month across midnight",t=>{
  const {db,live,open,shiftId,join,declare,owner,site}=setup(t,1,Date.parse("2027-05-01T03:58:00Z"));
  const month=worldDate().period;
  t.mock.timers.tick(3*60_000);
  join(owner);
  declare(owner);
  assert.equal(worldDate().period,month+1);
  assert.equal(db.prepare("SELECT period FROM training_months WHERE restaurant_id=?").get(site.id).period,month);
  live.closeShift(shiftId);
  const next=open();
  assert.equal(next.trainingAvailable,true);
  join(owner,"chef",next.id);
  declare(owner,next.id);
  assert.equal(db.prepare("SELECT count(*) n FROM training_months WHERE restaurant_id=?").get(site.id).n,2);
});

test("long bookings get one prep window, NPC restaurants admit guests immediately",t=>{
  const {live,shift,owner,join,declare,db}=setup(t,2);
  assert.equal(shift.prepUntil,Date.now()+PREP_MS);
  assert.equal(join(owner).canDeclareTraining,false);
  assert.throws(()=>declare(owner),/one-hour/);
  const npc=db.prepare("SELECT id FROM restaurants WHERE is_npc=1 AND build_width>0 LIMIT 1").get();
  const guestHouse=live.openShift(npc.id,null);
  assert.equal(guestHouse.prepUntil,null);
  assert.equal(guestHouse.trainingAvailable,false);
  assert.ok(live.snapshot(guestHouse.id).parties.length);
});
