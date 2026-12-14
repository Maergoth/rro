import assert from "node:assert/strict";
import test from "node:test";
import {randomUUID} from "node:crypto";
import {loadContent} from "../dist/server/content.js";
import {signup} from "../dist/server/auth.js";
import {createDatabase} from "../dist/server/database.js";
import {foundRestaurant} from "../dist/server/layout-service.js";
import {setMenu,menuDraft,restaurantMenu} from "../dist/server/menu.js";
import {dressings} from "../dist/server/menu-board.js";
import {menuRates} from "../dist/server/menu-upkeep.js";
import {audience,forecast} from "../dist/server/menu-demand.js";
import {closeMonths} from "../dist/server/career.js";
import {monthBounds} from "../dist/server/proration.js";
import {installHouseStock} from "../dist/server/house-upkeep.js";

const reg=loadContent(),march=2027*12+2;
const simple={mains:["house"],drinks:["soda"],sides:["fries"],starters:[],desserts:[],bulk:false};
const six={...simple,mains:["house","special"],drinks:["lime","soda"],sides:["salad","fries"]};
const seven={...six,desserts:["cake"]};
function setup(t){
  const {start,end}=monthBounds(march);
  t.mock.timers.enable({apis:["Date"],now:start});
  const db=createDatabase(":memory:",reg);
  t.after(()=>db.close());
  const account=signup(db,reg,{username:"Optimizer",displayName:"Owner",email:"menu@example.invalid",password:randomUUID()}).account;
  const id=foundRestaurant(db,reg,account,{name:"The Dressing Room",regionId:"us-mid-atlantic",finance:true}).id;
  const save=body=>setMenu(db,id,account.characterId,body);
  const preview=body=>forecast(menuDraft(db,id,account.characterId,body),audience(db,id,reg),24);
  const intervals=()=>db.prepare("SELECT * FROM house_assets WHERE restaurant_id=? AND source='menu' ORDER BY acquired_at").all(id);
  const balance=()=>db.prepare("SELECT treasury_cents FROM restaurants WHERE id=?").get(id).treasury_cents;
  const bill=period=>db.prepare("SELECT -amount_cents due FROM ledger_entries WHERE restaurant_id=? AND category='monthly-upkeep' AND reference_id=?")
    .all(id,String(period)).map(row=>row.due);
  return {db,id,start,end,save,preview,intervals,balance,bill};
}

test("Menu preview charges only active recipes above six and dressings above four on dishes that use them",t=>{
  const {db,id,preview,intervals,balance}=setup(t);
  const initial=restaurantMenu(db,id),prior=intervals(),cash=balance();
  assert.equal(menuRates(initial).menuUpkeepCents,15000);
  assert.equal(prior.length,1);
  assert.equal(preview({...simple,dressings}).menuUpkeepCents,0);
  assert.equal(preview({...six,dressings:dressings.slice(-4)}).menuUpkeepCents,0);
  assert.equal(preview({...six,dressings:dressings.slice(0,5)}).menuUpkeepCents,500);
  assert.equal(preview({...six,dressings,variations:{salad:"slaw"}}).menuUpkeepCents,0);
  assert.equal(preview({...simple,starters:["garden"],dressings}).menuUpkeepCents,8000);
  assert.equal(preview({...seven,dressings,variations:{salad:"caesar-side"}}).menuUpkeepCents,9500);
  assert.deepEqual(restaurantMenu(db,id),initial);
  assert.deepEqual(intervals(),prior);
  assert.equal(balance(),cash);
});

test("A monthly menu bill reduces forecast profit once without changing food or labor",t=>{
  const {preview}=setup(t);
  const before=preview({...six,dressings:[]}),after=preview({...seven,dressings});
  const share=Math.round(9500/31);
  for(const [i,p] of after.plans.entries()){
    const q=before.plans[i];
    assert.equal(p.menuUpkeepCents,9500);
    assert.equal(p.menuShareCents,share);
    assert.equal(p.overheadCents-q.overheadCents,share);
    assert.equal(q.laborCents,p.laborCents);
    assert.equal(q.suppliesCents,p.suppliesCents);
    assert.equal(q.profitCents-p.profitCents,share);
    assert.equal(p.profitCents,p.revenueCents-p.laborCents-p.suppliesCents-p.overheadCents);
  }
});

test("A mid-month change survives closing without service, proration covers the DST transition and settlement cannot repeat",t=>{
  const {db,id,start,end,save,balance,bill,intervals}=setup(t);
  assert.equal((end-start)/3600000,743);
  const cash=balance();
  // Establish this exact restaurant's non-menu costs, then rewind the
  // in-memory comparison for the same house with an active menu.
  db.exec("SAVEPOINT baseline");
  save(simple);
  closeMonths(db,reg,end);
  const [baseline]=bill(march);
  assert.ok(baseline>0);
  db.exec("ROLLBACK TO baseline; RELEASE baseline");
  save({...seven,dressings});
  const switchAt=start+14*86400000;
  t.mock.timers.setTime(switchAt);
  save({...seven,dressings,pricing:"premium",prices:{soda:125}});
  assert.equal(intervals().length,1);
  save({...six,dressings:dressings.slice(0,5)});
  assert.equal(intervals().length,2);
  assert.equal(balance(),cash);
  const due=Math.round((9500*(switchAt-start)+500*(end-switchAt))/(end-start));
  closeMonths(db,reg,end-1);
  assert.deepEqual(bill(march),[]);
  closeMonths(db,reg,end);
  closeMonths(db,reg,end);
  assert.deepEqual(bill(march),[baseline+due]);
  assert.equal(balance(),cash-baseline-due);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM service_shifts WHERE restaurant_id=?").get(id).n,0);
  closeMonths(db,reg,monthBounds(march+1).end);
  assert.deepEqual(bill(march+1),[baseline+500]);
});

test("An existing restaurant starts its published rate on upgrade and a failed save cannot change that rate",t=>{
  const {db,id,start,save,intervals}=setup(t);
  save({...seven,dressings});
  db.prepare("DELETE FROM application_meta WHERE key='menu_upkeep_v1'").run();
  db.prepare("DELETE FROM house_assets WHERE source='menu' AND restaurant_id=?").run(id);
  const upgrade=start+500000;
  t.mock.timers.setTime(upgrade);
  installHouseStock(db);
  t.mock.timers.tick(5000);
  installHouseStock(db);
  assert.equal(intervals().length,1);
  assert.equal(intervals()[0].acquired_at,upgrade);
  const current=restaurantMenu(db,id);
  db.exec("CREATE TRIGGER fail_rate BEFORE UPDATE ON house_assets WHEN OLD.source='menu' BEGIN SELECT RAISE(ABORT,'failed rate'); END");
  assert.throws(()=>save(simple),/failed rate/);
  assert.deepEqual(restaurantMenu(db,id),current);
  assert.equal(intervals()[0].released_at,null);
});
