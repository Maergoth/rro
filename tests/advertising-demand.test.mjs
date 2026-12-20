import assert from "node:assert/strict";
import test from "node:test";
import {signup} from "../dist/server/auth.js";
import {advertisingPlan,dayAdvertising,renewAdvertising,setAdvertising} from "../dist/server/advertising.js";
import {midnight,worldDate} from "../dist/server/calendar.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {foundRestaurant} from "../dist/server/layout-service.js";
import {regionalMarket} from "../dist/server/market.js";
import {catchUp} from "../dist/server/operations.js";
import {ServiceAfterPrep} from "./serving.mjs";

const reg=loadContent(),region="us-mid-atlantic";
function fixture(t){
  const start=Date.UTC(2027,3,30,4);
  t.mock.timers.enable({apis:["Date"],now:start});
  const db=createDatabase(":memory:",reg);
  const live=new ServiceAfterPrep(db,reg,1,1,false,true);
  t.after(()=>{live.stop();db.close()});
  const owner=signup(db,reg,{username:"basil",displayName:"Basil",email:"basil@example.invalid",password:"House-ad7"}).account;
  const id=foundRestaurant(db,reg,owner,{name:"Basil Cafe",regionId:region,finance:true}).id;
  db.prepare("UPDATE restaurants SET treasury_cents=500000 WHERE id=?").run(id);
  const plan=()=>advertisingPlan(db,id,true,Date.now());
  const save=monthlyCents=>setAdvertising(db,id,{monthlyCents,revision:plan().revision},Date.now());
  const billed=()=>db.prepare("SELECT -amount_cents AS price FROM ledger_entries WHERE restaurant_id=? AND category='advertising' ORDER BY rowid").all(id).map(r=>r.price);
  const day=worldDate(start).ordinal;
  return {id,db,live,owner,plan,save,billed,start,day,end:midnight(day+1)};
}

test("paid reach changes a real walk-in deadline and district draw, without adding seats or guests to the wave",t=>{
  const {id,db,live,owner,save}=fixture(t);
  // A human-run floor isolates the walk-in timer from NPC staffing limits.
  db.prepare("UPDATE restaurants SET npc_staff=0 WHERE id=?").run(id);
  t.mock.method(Math,"random",()=>.01);
  const shift=live.openShift(id,owner,1,3);
  const draw=()=>{
    const wave=regionalMarket(db,reg,region,Date.now(),true);
    return {...wave.places.find(p=>p.id===id),remaining:wave.remaining,budget:wave.budget};
  };
  // Finish the five-minute prep queue and start a fresh wave.
  t.mock.timers.setTime(Date.now()+360000);
  assert.ok(live.allocateCustomers(region,1));
  const base=draw();
  assert.ok(base.nextWalkInAt>Date.now());
  save(150000);
  const ad=draw();
  assert.ok(Math.abs(ad.weight/base.weight-1.3)<1e-8);
  assert.ok(ad.share>base.share && ad.nextWalkInAt<base.nextWalkInAt);
  assert.equal(ad.budget,base.budget);
  assert.equal(ad.remaining,base.remaining);
  assert.equal(ad.covers,base.covers);
  t.mock.timers.setTime(ad.nextWalkInAt-1);
  assert.equal(live.allocateCustomers(region,1,true),null);
  t.mock.timers.setTime(ad.nextWalkInAt);
  assert.ok(Date.now()<base.nextWalkInAt);
  assert.equal(live.allocateCustomers(region,1,true)?.restaurant,id);
  db.prepare("UPDATE service_shifts SET manual_close=1,door_locked=1 WHERE id=?").run(shift.id);
  assert.equal(draw().eligible,false);
});

test("an unattended house competes for more real covers, charges once and renews once across calendar replays",t=>{
  const {id,db,live,save,billed,day,end}=fixture(t);
  const report=()=>db.prepare("SELECT * FROM operating_days WHERE restaurant_id=? AND day=?").get(id,day);
  db.exec("SAVEPOINT control");
  catchUp(db,reg,end);
  const baseline=report();
  db.exec("ROLLBACK TO control; RELEASE control");
  save(150000);
  t.mock.timers.setTime(end);
  live.updateCalendar(end);
  const promoted=report();
  assert.equal(baseline.source,"npc");
  assert.ok(promoted.covers>baseline.covers,`${baseline.covers} to ${promoted.covers}`);
  assert.ok(promoted.revenue>baseline.revenue);
  assert.equal(promoted.passive-baseline.passive,5000);
  assert.deepEqual(billed(),[5000,150000]);
  catchUp(db,reg,end+1000);
  assert.deepEqual(billed(),[5000,150000]);
});

test("late changes apply only to paid time and a cancellation expires cleanly",t=>{
  const {id,db,plan,save,billed,start,end}=fixture(t);
  t.mock.timers.setTime(start+(end-start)/2);
  save(50000);
  t.mock.timers.setTime(start+(end-start)*.75);
  save(150000);
  save(0);
  const row=db.prepare("SELECT * FROM restaurant_advertising WHERE restaurant_id=?").get(id);
  assert.equal(dayAdvertising(row,start,end),1.125);
  assert.equal(plan().boostPercent,30);
  const prepaid=billed();
  t.mock.timers.setTime(end);
  renewAdvertising(db,end);
  assert.equal(plan().boostPercent,0);
  assert.equal(plan().paused,false);
  assert.deepEqual(billed(),prepaid);
});

test("an unaffordable renewal pauses the boost, never borrows or retries until requested",t=>{
  const {id,db,plan,save,billed,end}=fixture(t);
  save(50000);
  db.prepare("UPDATE restaurants SET treasury_cents=30000 WHERE id=?").run(id);
  t.mock.timers.setTime(end);
  renewAdvertising(db,end);
  assert.equal(plan().paused,true);
  assert.equal(plan().activeCents,0);
  assert.equal(db.prepare("SELECT treasury_cents FROM restaurants WHERE id=?").get(id).treasury_cents,30000);
  db.prepare("UPDATE restaurants SET treasury_cents=60000 WHERE id=?").run(id);
  renewAdvertising(db,end);
  assert.equal(billed().length,1);
  save(50000);
  assert.equal(plan().boostPercent,20);
  assert.deepEqual(billed(),[1667,50000]);
});
