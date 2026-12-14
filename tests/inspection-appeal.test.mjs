import test from "node:test";
import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import {signup} from "../dist/server/auth.js";
import {midnight,worldDate} from "../dist/server/calendar.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {foundRestaurant,getFurnitureEffects} from "../dist/server/layout-service.js";
import {LiveService} from "../dist/server/live-service.js";
import {regionalMarket} from "../dist/server/market.js";
import {schedule} from "../dist/server/operations.js";
import {inspectionCleaning,inspectionTick,sanitationState,useStation,wipeStation} from "../dist/server/sanitation.js";
import {PREP_MS} from "../dist/server/shift-prep.js";
import {ServiceAfterPrep} from "./serving.mjs";

const reg=loadContent(),region="us-mid-atlantic",hour=3600000;
function fixture(t,{empty=false}={}){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  const db=createDatabase(":memory:",reg);
  const Engine=empty?LiveService:ServiceAfterPrep;
  const live=new Engine(db,reg,1,1,false,true);
  t.after(()=>{live.stop();db.close()});
  const market=()=>regionalMarket(db,reg,region);
  function open(username,hours=3){
    const owner=signup(db,reg,{username,email:username+"@test.invalid",displayName:username,password:randomUUID()}).account;
    const id=foundRestaurant(db,reg,owner,{name:username,regionId:region,finance:true}).id;
    const session=live.openShift(id,owner,1,hours);
    if(empty)live.advancePrep(session.prepUntil); // No food to sell.
    const shift=db.prepare("SELECT * FROM service_shifts WHERE id=?").get(session.id);
    const card=()=>live.listRestaurants(region).find(r=>r.id===id);
    const draw=()=>market().places.find(r=>r.id===id);
    // Fix only the appointment. Exercise the real inspection, demand and bill logic.
    const visit=()=>{
      const now=Date.now(),n=Math.floor((now-shift.opened_at)/hour);
      db.prepare("INSERT INTO sanitation_visits(shift_id,hour,due_at) VALUES(?,?,?)").run(shift.id,n,now);
      assert.equal(inspectionTick(db,shift,now),true);
      assert.equal(inspectionTick(db,shift,now),false);
      return sanitationState(db,id,shift.id).visit;
    };
    const soil=()=>useStation(db,id,"prep",live.offerWipe(shift.id),56);
    const wipe=()=>wipeStation(db,id,"prep");
    const bill=()=>inspectionCleaning(db,shift.id,10000);
    return {id,owner,shift,draw,card,visit,soil,wipe,bill};
  }
  // The opening pair is admitted at 5:00, the trio at 5:10. Leave
  // another ten seconds before a new walk-in can claim a table.
  const start=()=>t.mock.timers.tick(PREP_MS+21000);
  return {db,live,market,open,start};
}

test("a sole inspected house loses half its appeal and skipped parties leave the regional pool untouched",t=>{
  const {live,market,open,start}=fixture(t);
  const a=open("Basil");
  start();
  a.soil();
  const clean=a.draw(),pool=market().remaining;
  assert.equal(clean.share,100);
  assert.equal(a.visit().change,50);
  assert.equal(a.draw().weight,clean.weight/2);
  assert.equal(a.draw().share,50);
  assert.equal(a.card().market.share,50);
  assert.equal(a.card().attraction,.5);
  const roll=t.mock.method(Math,"random",()=>.5);
  assert.equal(live.allocateCustomers(region,1),null);
  assert.equal(market().remaining,pool);
  roll.mock.mockImplementation(()=>.01);
  assert.equal(live.allocateCustomers(region,1).restaurant,a.id);
  assert.equal(market().remaining,pool-1);
});

test("with competition the healthy venue gains market share and the crowd stays finite",t=>{
  const {db,live,market,open,start}=fixture(t);
  const a=open("Cedar"),b=open("Maple");
  start();
  a.soil();
  const left=a.draw(),right=b.draw();
  assert.equal(a.visit().change,50);
  assert.equal(a.draw().weight,left.weight/2);
  assert.equal(b.draw().weight,right.weight);
  assert.ok(a.draw().share<left.share && b.draw().share>right.share);
  assert.ok(Math.abs(a.draw().share+b.draw().share-100)<.11);
  const total=market().budget,expected=total*a.draw().share/100;
  t.mock.method(Math,"random",()=>.01);
  for(let n=0;n<total;n++){
    db.prepare("UPDATE parties SET departed_at=? WHERE departed_at IS NULL").run(Date.now());
    assert.ok(live.allocateCustomers(region,1));
  }
  assert.equal(live.allocateCustomers(region,1),null);
  assert.equal(market().used,total);
  assert.ok(Math.abs((market().served.get(a.id)??0)-expected)<=2);
  b.soil();
  assert.equal(b.visit().change,50);
  assert.ok(Math.abs(a.draw().share+b.draw().share-50)<.11);
});

test("closing the business and reopening cannot bypass the exact 24-hour appeal penalty",t=>{
  const {live,market,open,start}=fixture(t);
  const a=open("Coriander",1);
  start();
  a.soil();
  const failure=a.visit();
  const until=failure.at+24*hour;
  assert.equal(a.card().inspectionWarningUntil,until);
  t.mock.timers.setTime(a.shift.closes_at);
  live.closeShift(a.shift.id);
  t.mock.timers.setTime(until-10*60000);
  live.openShift(a.id,a.owner);
  assert.equal(market().used,2,"a warning also limits the opening tables");
  t.mock.timers.setTime(until-1);
  assert.equal(a.draw().share,50);
  assert.equal(a.card().attraction,.5);
  t.mock.timers.tick(1);
  assert.equal(a.draw().share,100);
  assert.equal(a.card().attraction,1);
});

test("a clean reinspection during active service restores appeal early, a wipe alone cannot",t=>{
  const {open,start}=fixture(t);
  const a=open("Ginger");
  start();
  a.soil();
  assert.equal(a.visit().change,50);
  a.wipe();
  assert.equal(a.draw().attraction,.5);
  assert.equal(a.bill(),15000);
  t.mock.timers.tick(hour);
  assert.equal(a.visit().change,-25);
  assert.equal(a.bill(),7500);
  assert.equal(a.card().inspectionWarningUntil,0);
  assert.equal(a.draw().share,100);
});

test("a sole unattended business draws fewer customers on its warned NPC date",t=>{
  const {db,live,open,start}=fixture(t);
  const a=open("Caraway",1);
  start();
  // Close the seeded rivals to isolate the nightly cap from competition.
  db.prepare("UPDATE restaurants SET build_width=0 WHERE is_npc=1 AND region_id=?").run(region);
  a.soil();
  assert.equal(a.visit().change,50);
  a.wipe();
  t.mock.timers.setTime(a.shift.closes_at);
  live.closeShift(a.shift.id);
  const today=worldDate().ordinal;
  const advance=days=>{
    t.mock.timers.setTime(midnight(today+days)+1000);
    live.updateCalendar();
    return schedule(db,a.id).recent[0];
  };
  assert.equal(advance(1).source,"crew");
  const flagged=advance(2),healthy=advance(3);
  assert.equal(flagged.source,"npc");
  assert.equal(healthy.source,"npc");
  assert.ok(flagged.covers>0 && Math.abs(flagged.covers*2-healthy.covers)<=1);
});

test("without a single guest a clean inspection cannot earn a discount or lift an existing warning",t=>{
  const {db,open,start}=fixture(t,{empty:true});
  const a=open("Pepper");
  start();
  assert.equal(db.prepare("SELECT COUNT(*) n FROM parties WHERE service_shift_id=?").get(a.shift.id).n,0);
  const until=Date.now()+6*hour;
  db.prepare("UPDATE restaurants SET inspection_warning_until=? WHERE id=?").run(until,a.id);
  const visit=a.visit();
  assert.equal(visit.change,0);
  assert.equal(visit.invoiceChange,0);
  assert.equal(a.bill(),10000);
  assert.equal(a.card().inspectionWarningUntil,until);
});

for(const failed of [true,false])test("departed guests cannot earn a new inspection result or erase a prior "+(failed?"surcharge":"discount"),t=>{
  const {db,live,open,start}=fixture(t);
  const a=open("Thyme");
  start();
  if(failed)a.soil();
  const earlier=a.visit();
  assert.equal(earlier.change,failed?50:-25);
  const bill=a.bill(),until=a.card().inspectionWarningUntil;
  a.wipe();
  if(failed)db.prepare("UPDATE parties SET departed_at=?,state='departed' WHERE service_shift_id=?").run(Date.now(),a.shift.id);
  else db.prepare("UPDATE parties SET state='walked-out' WHERE service_shift_id=?").run(a.shift.id);
  t.mock.timers.tick(hour);
  const visit=a.visit();
  assert.equal(visit.change,0);
  assert.equal(visit.invoiceChange,earlier.change);
  assert.equal(a.bill(),bill);
  assert.equal(a.card().inspectionWarningUntil,until);
  assert.equal(a.draw().attraction,failed ? .5 : 1);
  const base=Math.round(Math.min(500,getFurnitureEffects(db,reg,a.id).cleaningWorkload)*30);
  t.mock.timers.setTime(a.shift.closes_at);
  live.closeShift(a.shift.id);
  const paid=db.prepare("SELECT amount_cents FROM ledger_entries WHERE category='furniture-cleaning' AND reference_id=?").get(a.shift.id);
  assert.equal(paid.amount_cents,-Math.round(base*(100+earlier.change)/100));
});
