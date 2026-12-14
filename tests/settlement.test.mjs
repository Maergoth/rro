import assert from "node:assert/strict";
import test from "node:test";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {foundRestaurant,getFurnitureEffects} from "../dist/server/layout-service.js";
import {ServiceAfterPrep} from "./serving.mjs";
import {restaurantMenu,setMenu} from "../dist/server/menu.js";
import {forecast,audience} from "../dist/server/menu-demand.js";
import {schedule} from "../dist/server/operations.js";
import {operatingResult,supplyPressureFor} from "../dist/server/settlement.js";
import {activeEvents,adjustedDemand} from "../dist/server/calendar.js";

const base={hours:1,demand:80,costIndex:75,supplyPressure:35,revenueBonus:0,quality:80};
const registry=loadContent();

test("ordinary service runs a narrow margin at 60 and 200 covers, efficient work wins and waste loses",()=>{
  const overhead=2400+4668+2445+1027; // furnished starter land, upkeep, cleaning and repairs
  for(const covers of [60,200]){
    const margin=quality=>{
      const {revenue,operatingCost}=operatingResult({...base,covers,quality});
      return (revenue-operatingCost-overhead)/revenue;
    };
    assert.ok(margin(80)>.02 && margin(80)<.05);
    assert.ok(margin(95)>.11);
    assert.ok(margin(55)<-.10);
  }
  assert.deepEqual(operatingResult({...base,covers:0,hours:2}),{revenue:0,operatingCost:124000});
  const small=operatingResult({...base,covers:25});
  assert.ok(small.operatingCost>small.revenue);
  const normal=operatingResult({...base,covers:60});
  const premium=operatingResult({...base,covers:60,revenueBonus:10});
  assert.equal(premium.operatingCost,normal.operatingCost);
  assert.ok(premium.revenue>normal.revenue);
  assert.ok(operatingResult({...base,covers:60,supplyPressure:50}).operatingCost>normal.operatingCost);
});

function market(t){
  const today=Date.parse("2027-04-16T16:00:00Z");
  t.mock.timers.enable({apis:["Date"],now:today});
  const db=createDatabase(":memory:",registry), live=new ServiceAfterPrep(db,registry,10,5);
  t.after(()=>{live.stop();db.close();});
  const owner=signup(db,registry,{username:"marketcafe",displayName:"Cafe",email:"market@example.invalid",password:"abc123456!"}).account;
  const regionId="us-mid-atlantic";
  const {id}=foundRestaurant(db,registry,owner,{name:"Market Cafe",regionId,finance:true});
  const region=db.prepare("SELECT * FROM regions WHERE id=?").get(regionId);
  const fx=getFurnitureEffects(db,registry,id);
  const location=live.listWorld().countries.flatMap(c=>c.regions).find(r=>r.id===regionId).sites.find(s=>s.id===id).location;
  const terms={demand:adjustedDemand(region.demand,activeEvents(registry,today)),costIndex:location.costIndex,
    supplyPressure:supplyPressureFor(location.resources),revenueBonus:fx.serviceModifiers.revenue,hours:1};
  const treasury=()=>db.prepare("SELECT treasury_cents FROM restaurants WHERE id=?").get(id).treasury_cents;
  const advance=()=>{
    t.mock.timers.setTime(today+86400000);
    live.updateCalendar();
    return schedule(db,id).recent[0];
  };
  return {db,id,live,owner,terms,fx,treasury,advance};
}

test("unattended opening uses regular service costs and the furnished kitchen's cleaning workload",t=>{
  const {db,id,terms,fx,treasury,advance}=market(t);
  const plan=forecast(restaurantMenu(db,id),audience(db,id,registry)).plans.find(p=>p.id==="standard");
  const before=treasury(),day=advance();
  assert.equal(day.source,"npc");
  const expected=operatingResult({...terms,quality:80,covers:day.covers});
  const extras=Math.round((plan.check-plan.base)*day.covers/3);
  assert.ok(extras>0);
  assert.equal(day.revenue,expected.revenue+extras);
  assert.equal(day.expenses,expected.operatingCost+Math.round(fx.cleaningWorkload*30)+Math.round(extras*.8));
  assert.equal(treasury(),before+day.revenue-day.expenses-day.passive);
});

test("an unattended premium menu loses guests who cannot afford the cheapest pairing",t=>{
  const {db,id,owner,terms,advance}=market(t);
  const menu=setMenu(db,id,owner.characterId,{mains:["tasting"],drinks:["sunset"],bulk:false,pricing:"premium"});
  const plan=forecast(menu,audience(db,id,registry)).plans.find(p=>p.id==="premium");
  const day=advance();
  assert.ok(day.covers>0 && day.covers<=Math.round(90*plan.reach/100));
  const base=operatingResult({...terms,covers:day.covers,quality:80});
  assert.equal(day.revenue,base.revenue+300*day.covers+Math.round(3700*day.covers/3));
});

test("daily report counts paid service recovery and order supplies once and reconciles the shift ledger",t=>{
  const {db,id,owner,live,terms,treasury,advance}=market(t);
  const before=treasury(),shift=live.openShift(id,owner).id;
  db.prepare("UPDATE parties SET departed_at=? WHERE service_shift_id=?").run(Date.now(),shift);
  db.prepare("UPDATE service_tasks SET state='completed',score_total=240,action_count=3,context_json='{}' WHERE service_shift_id=?").run(shift);
  const order=db.prepare(`UPDATE service_tasks SET context_json='{"orderCents":2500,"servedOrder":1}'
    WHERE id=(SELECT id FROM service_tasks WHERE service_shift_id=? AND party_id IS NOT NULL LIMIT 1)`).run(shift);
  assert.equal(order.changes,1);
  db.prepare("UPDATE restaurants SET treasury_cents=treasury_cents-1200 WHERE id=?").run(id);
  db.prepare(`INSERT INTO ledger_entries(id,restaurant_id,category,amount_cents,reference_type,reference_id,created_at)
    VALUES('fixture',?,'service-recovery',-1200,'shift',?,?)`).run(id,shift,Date.now());
  const day=advance();
  assert.equal(day.source,"crew");
  const expected=operatingResult({...terms,quality:80,covers:day.covers});
  const rows=db.prepare("SELECT category,amount_cents FROM ledger_entries WHERE reference_type='shift' AND reference_id=?").all(shift);
  // The shift opened at noon in New York. The 5% lunch premium applies
  // to the base check. The fee for the full board is due only at month end.
  assert.equal(day.revenue,expected.revenue+Math.round(.05*expected.revenue)+2500);
  assert.equal(db.prepare(`SELECT COUNT(*) n FROM ledger_entries WHERE restaurant_id=?
    AND category IN ('menu-upkeep','monthly-upkeep')`).get(id).n,0);
  assert.equal(rows.find(r=>r.category==="order-supplies").amount_cents,-2000);
  assert.equal(rows.find(r=>r.category==="shift-costs").amount_cents,-expected.operatingCost);
  assert.equal(treasury(),before+rows.reduce((sum,r)=>sum+r.amount_cents,0));
  assert.equal(treasury(),before+day.revenue-day.expenses-day.passive);
});
