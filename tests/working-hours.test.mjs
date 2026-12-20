import assert from "node:assert/strict";
import test from "node:test";
import {randomUUID} from "node:crypto";
import {createDatabase} from "../dist/server/database.js";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {foundRestaurant} from "../dist/server/layout-service.js";
import {LiveService} from "../dist/server/live-service.js";
import {orderProteins} from "../dist/server/protein-stock.js";
import {PREP_MS} from "../dist/server/shift-prep.js";
import {addCovers} from "../dist/server/cleanup.js";
import {regionalMarket} from "../dist/server/market.js";
import {setSchedule} from "../dist/server/operations.js";
import {worldDate} from "../dist/server/calendar.js";

const region="us-mid-atlantic",reg=loadContent(),minute=60000;
function store(t,now=Date.UTC(2027,1,2,18),npc=false){
  t.mock.timers.enable({apis:["Date"],now});
  const db=createDatabase(":memory:",reg),live=new LiveService(db,reg,10,5,false,true,true);
  t.after(()=>{live.stop();db.close()});
  const worker=username=>signup(db,reg,{username,displayName:username,email:username+"@test.invalid",password:randomUUID()}).account;
  const owner=worker("NewLead");
  const house=npc?db.prepare("SELECT id FROM restaurants WHERE is_npc=1 AND build_width>0 AND region_id=? LIMIT 1").get(region).id:
    foundRestaurant(db,reg,owner,{name:"All Hours",regionId:region,finance:true}).id;
  const employ=(a,role)=>db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
    .run(randomUUID(),a.characterId,house,region,role,Date.now());
  if(npc)employ(owner,"cook");
  const id=live.openShift(house,owner).id;
  const join=(a=owner,roleId="cook")=>live.join(a,id,{kind:"employee",roleId}).snapshot;
  join();
  const hire=(name,role)=>{const a=worker(name);employ(a,role);join(a,role);return a};
  const view=(a=owner)=>live.view(live.snapshot(id),a.characterId);
  const command=(type,payload={},a=owner,key=randomUUID())=>live.handleCommand(a,{id:key,type,payload,shiftId:id});
  const tick=(ms,who=owner)=>{t.mock.timers.tick(ms);if(who)live.heartbeat(who,id);live.tick()};
  const lock=(locked=true,a=owner)=>command("shift.door",{locked},a);
  const state=()=>live.shiftSummary(id);
  const amount=category=>Number(db.prepare("SELECT SUM(amount_cents) n FROM ledger_entries WHERE reference_id=? AND category=?").get(id,category).n);
  return {db,live,house,id,owner,hire,command,view,tick,lock,state,amount,join};
}

test("Door lock dismisses the prep queue. An attended shift outlives the hour and closes on elapsed costs and cleanup",t=>{
  const {live,db,id,owner,view,tick,lock,command,state,amount}=store(t);
  assert.equal(view().shift.canClose,true);
  assert.equal(state().manualClose,true);
  assert.ok(view().shift.openingQueue.length);
  assert.throws(()=>command("shift.close"),/Lock the door/);
  lock();assert.equal(view().shift.openingQueue.length,0);
  tick(PREP_MS);
  assert.equal(view().parties.length,0);
  assert.equal(regionalMarket(db,reg,region).places.find(p=>p.shift===id).eligible,false);
  assert.equal(live.createParty(id,"npc",null,2),null);
  tick(85*minute);
  assert.equal(state().state,"open");
  assert.equal(state().doorLocked,true);
  assert.equal(view().balance.costCents-view().balance.cleaningCents,(7750+27000)*1.5);
  lock(false);
  assert.equal(state().seatingLimit,8);
  assert.equal(state().lastSeatingReached,false);
  lock();
  const once=randomUUID();
  addCovers(db,id,1);
  const result=command("shift.close",{},owner,once);
  assert.equal(result.state,"closing");
  assert.deepEqual(command("shift.close",{},owner,once),result);
  assert.equal(state().state,"closing");
  assert.throws(()=>lock(false));
  tick(minute);
  live.leave(owner,id);
  assert.equal(state().state,"closed");
  assert.equal(amount("shift-costs"),-7750*1.5);
  assert.equal(amount("staff-wages"),-3400*1.5);
  assert.equal(amount("npc-wages"),-(27000-3400)*1.5);
  assert.equal(amount("closing-labor"),-Math.round(3400/60));
  assert.equal(amount("closing-facility"),-200);
  assert.equal(amount("closing-relief"),-300);
  assert.equal(amount("loan-payment"),-25000);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM ledger_entries WHERE reference_id=? AND category='shift-costs'").get(id).n,1);
});

test("Only the attending owner and manager have the door until they leave. Tables and occupied jobs stay intact",t=>{
  const {live,db,house,id,owner,view,tick,lock,command,hire,state}=store(t);
  const host=hire("Hoster","host-busser"),manager=hire("Overseer","manager");
  assert.equal(view(host).shift.canClose,false);
  assert.equal(view(manager).shift.canClose,true);
  assert.throws(()=>lock(true,host),{status:403});
  orderProteins(db,house,owner.characterId,{firstOrder:true,requestId:randomUUID(),items:[{protein:"patty",portions:25}]});
  t.mock.timers.tick(PREP_MS);
  for(const a of [host,manager,owner])live.heartbeat(a,id);
  tick(0);
  const tables=view().parties.map(p=>p.id);
  assert.ok(tables.length);
  lock(true,manager);
  assert.equal(view().shift.openingQueue.length,0);
  assert.throws(()=>command("shift.close"),/remaining tables/);
  assert.deepEqual(view().parties.map(p=>p.id),tables);
  assert.equal(live.createParty(id,"npc",null,1),null);
  assert.throws(()=>live.createParty(id,"player",host.characterId,2),/finishing/);
  live.leave(owner,id);assert.equal(view(host).shift.canClose,false);
  live.leave(manager,id);assert.equal(view(host).shift.canClose,true);
  lock(false,host);assert.equal(state().doorLocked,false);
  live.leave(host,id);
  assert.equal(state().state,"open");
  assert.deepEqual(live.snapshot(id).parties.map(p=>p.id),tables);
  tick(60*minute,null);
  assert.equal(state().state,"closed");
  assert.equal(db.prepare("SELECT COUNT(*) n FROM parties WHERE service_shift_id=? AND state='walked-out'").get(id).n,tables.length);
});

test("Clocking out hands service to NPCs for one hour. A returning employee extends the same shift",t=>{
  const {live,db,house,id,owner,tick,state,join,amount,lock}=store(t);
  const start=Date.now();
  lock();
  tick(30*minute);
  live.leave(owner,id);
  assert.equal(state().closesAt,start+90*minute);
  let frames=0;
  live.on("snapshot",()=>frames++);
  tick(30*minute,null);
  assert.equal(frames,0);
  assert.equal(live.openShift(house,owner).id,id);
  join();
  assert.equal(state().closesAt,start+120*minute);
  assert.equal(state().doorLocked,true);
  tick(5*minute);
  live.leave(owner,id);
  assert.equal(state().closesAt,start+125*minute);
  t.mock.timers.tick(15*minute);
  const recovered=new LiveService(db,reg,10,5,false,true,true);
  recovered.start(false);
  recovered.stop();
  assert.equal(state().closesAt,start+125*minute);
  tick(45*minute-1,null);
  assert.equal(state().state,"open");
  tick(1,null);
  assert.equal(state().state,"closed");
  assert.equal(amount("staff-wages"),-Math.round(3400*35/60));
  assert.equal(amount("shift-costs"),-Math.round(7750*125/60));
});

test("A handoff during prep opens the dining room on time and keeps serving without viewers",t=>{
  const {live,id,owner,tick,state}=store(t,Date.UTC(2027,1,2,18),true);
  tick(minute);
  live.leave(owner,id);
  const cutoff=Date.now()+60*minute;
  tick(PREP_MS-minute,null);
  assert.equal(state().state,"open");
  assert.ok(live.snapshot(id).parties.length);
  assert.equal(state().closesAt,cutoff);
  tick(cutoff-Date.now(),null);
  assert.equal(state().state,"closed");
});

test("Switching the final worker to a guest keeps frames coming without renewing the clock",t=>{
  const {live,id,owner,tick,state}=store(t,Date.UTC(2027,1,2,18),true);
  tick(PREP_MS);
  const cutoff=Date.now()+60*minute;
  const diner={kind:"guest",partySize:1};
  assert.ok(live.join(owner,id,diner).partyId);
  assert.equal(state().closesAt,cutoff);
  let frames=0;
  live.on("snapshot",()=>frames++);
  tick(minute);
  assert.ok(frames>0);
  live.join(owner,id,{...diner,resume:true});
  live.leave(owner,id);
  tick(2*minute,null);
  assert.equal(state().closesAt,cutoff);
  assert.equal(state().state,"open");
});

test("NPC staff can lock too. Lost connection uses the last clock-out time, not an offline hour",t=>{
  const {live,id,owner,view,tick,lock,state,amount,join}=store(t,Date.UTC(2027,1,2,18),true);
  assert.equal(view().shift.canClose,true);
  lock();tick(12*minute);
  live.leave(owner,id,false);
  tick(30_000,null);
  assert.equal(state().state,"open");
  join();
  assert.equal(view().shift.doorLocked,true);
  live.leave(owner,id,false);
  tick(2*60*minute,null);
  assert.equal(state().state,"closed");
  assert.equal(amount("shift-costs"),-Math.round(7750*12.5/60));
  assert.equal(amount("staff-wages"),-Math.round(3400*12/60));
  assert.equal(amount("closing-labor"),0);
});

for(const restart of [false,true])test((restart?"Host restart":"Silent timeout")+" charges only until the final heartbeat",t=>{
  const {db,tick,lock,amount,state}=store(t);
  lock();
  tick(12*minute);
  if(restart){
    t.mock.timers.tick(90*minute);
    const recovered=new LiveService(db,reg,10,5,false,true,true);
    recovered.start(false);
    recovered.stop();
  }else{
    tick(89_000,null);
    assert.equal(state().state,"open");
    tick(1_000,null);
  }
  assert.equal(state().state,"closed");
  assert.equal(amount("shift-costs"),-1550);
  assert.equal(amount("staff-wages"),-680);
  assert.equal(amount("closing-labor"),0);
});

test("A running service can cross New York midnight without booking a closed future day. Monthly training still ends at one hour",t=>{
  const {live,db,id,house,owner,view,tick,lock,state,amount}=store(t,Date.parse("2027-03-01T04:58:00Z"));
  const today=worldDate().ordinal;
  setSchedule(db,owner,house,{today,week:127,exceptions:{[today+1]:false}});
  lock();
  live.declareTraining(owner,{shiftId:id});
  assert.equal(view().shift.closedTraining,true);
  assert.ok(!view().shift.manualClose);
  assert.throws(()=>lock(false));
  tick(59*minute);
  assert.equal(state().state,"open");
  tick(minute);
  assert.equal(state().state,"closed");
  assert.equal(amount("shift-costs"),-7750);
  assert.equal(amount("staff-wages"),-3400);
  assert.equal(amount("npc-wages"),0);
  assert.throws(()=>live.openShift(house,owner),/Closed on/);
});
