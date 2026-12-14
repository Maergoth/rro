import test from "node:test";
import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {foundRestaurant} from "../dist/server/layout-service.js";
import {LiveService} from "../dist/server/live-service.js";
import {DEFAULT_RATES,hourlyPay,lastPay,setWages,staffedHour,wageSettings} from "../dist/server/payroll.js";
import {audience,forecast} from "../dist/server/menu-demand.js";
import {restaurantMenu} from "../dist/server/menu.js";

const reg=loadContent(),hour=3_600_000;
function team(t){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  const db=createDatabase(":memory:",reg),live=new LiveService(db,reg,1,1,false,true,true);
  t.after(()=>{live.stop();db.close()});
  const person=username=>signup(db,reg,{username,email:username+"@test.invalid",displayName:username,password:randomUUID()}).account;
  const owner=person("Fran"),staff=person("Terry"),regionId="us-mid-atlantic";
  const house=foundRestaurant(db,reg,owner,{name:"Hourly Cafe",regionId,finance:true}).id;
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,'manager',?)")
    .run(randomUUID(),staff.characterId,house,regionId,Date.now());
  const cash=who=>db.prepare("SELECT cash_cents FROM characters WHERE id=?").get(who.characterId).cash_cents;
  const settings=who=>wageSettings(db,house,who.characterId);
  const save=rates=>setWages(db,house,owner.characterId,{rates});
  return {db,live,house,owner,staff,cash,settings,save};
}

test("only the owner can publish valid hourly rates before the shift, and a stale offer cannot clock someone in",t=>{
  const {db,house,live,owner,staff,settings,save}=team(t);
  const cost=()=>forecast(restaurantMenu(db,house),audience(db,house,reg)).plans[0].laborCents;
  assert.equal(cost(),staffedHour());
  assert.equal(settings(staff).canEdit,false);
  assert.equal(settings(owner).canEdit,true);
  assert.ok(Object.entries(DEFAULT_RATES).every(([role,rate])=>role==="server" || rate>DEFAULT_RATES.server));
  assert.throws(()=>setWages(db,house,staff.characterId,{rates:{manager:4000}}),{status:403});
  for(const rates of [{},{server:1900,cook:-1},{manager:7501},{chef:1.2},{server:"2500"},{owner:5000}]){
    assert.throws(()=>save(rates),{status:400});
    assert.deepEqual(settings(owner).rates,DEFAULT_RATES);
  }
  const posted=save({server:1625,dishwasher:3700}).rates;
  assert.deepEqual(settings(staff).rates,posted);
  assert.equal(cost(),staffedHour()+2*125+300);
  const id=live.openShift(house,owner).id;
  assert.equal(settings(owner).locked,true);
  assert.throws(()=>save({server:1800}),{status:409});
  assert.throws(()=>live.join(staff,id,{roleId:"server",expectedHourlyCents:1500}),/Hourly pay changed/);
  assert.equal(live.snapshot(id).presences.length,0);
  live.join(staff,id,{roleId:"server",expectedHourlyCents:1625});
  t.mock.timers.tick(hour/4);
  live.leave(staff,id);
  assert.deepEqual(lastPay(db,id,staff.characterId),{workedMs:hour/4,wagesCents:406,tipCents:0});
  assert.equal(settings(owner).locked,false);
  save({server:2000});
  assert.equal(lastPay(db,id,staff.characterId).wagesCents,406);
});

test("role changes accrue without paying, gaps earn nothing, and all payouts reconcile to the final treasury",t=>{
  const {db,house,live,owner,staff,cash,save}=team(t);
  const rates=save({cook:3611,server:1555,manager:4100}).rates;
  const id=live.openShift(house,owner).id;
  live.join(owner,id,{roleId:"manager"});
  const wallet=cash(staff),lead=cash(owner);
  live.join(staff,id,{roleId:"server"});
  t.mock.timers.tick(600000);
  assert.throws(()=>live.join(staff,id,{roleId:"manager"}),/player-staffed/);
  assert.equal(lastPay(db,id,staff.characterId),null);
  live.join(staff,id,{roleId:"cook"});
  t.mock.timers.tick(600000);
  assert.equal(cash(staff),wallet);
  const first=Math.round((1555+3611)/6);
  live.leave(staff,id);
  assert.equal(cash(staff),wallet+first);
  assert.deepEqual(lastPay(db,id,staff.characterId),{workedMs:1200000,wagesCents:first,tipCents:0});
  t.mock.timers.tick(900000);
  live.join(staff,id,{roleId:"server"});
  t.mock.timers.tick(1500000);
  const earned=Math.round((1555*2100000+3611*600000)/hour);
  live.leave(staff,id,false);
  assert.equal(lastPay(db,id,staff.characterId).wagesCents,earned-first);
  assert.equal(cash(staff),wallet+earned);
  assert.equal(cash(owner),lead);
  const balance=live.settlementPreview(id).balance;
  assert.equal(balance.wagesCents,earned+4100);
  assert.equal(balance.npcWagesCents,staffedHour(rates)-balance.wagesCents);
  live.leave(owner,id);
  live.closeShift(id);
  assert.equal(cash(owner),lead+4100);
  assert.equal(cash(staff),wallet+earned);
  assert.equal(db.prepare("SELECT treasury_cents FROM restaurants WHERE id=?").get(house).treasury_cents,balance.cashAfterCents);
});

test("fractional cents carry across rapid rejoins instead of paying a rounded cent every time",t=>{
  const {live,house,staff,owner,cash}=team(t);
  const id=live.openShift(house,owner).id;
  live.join(owner,id,{roleId:"manager"});
  const before=cash(staff);
  for(let i=0;i<5;i++){
    live.join(staff,id,{roleId:"server"});
    t.mock.timers.tick(1400);
    live.leave(staff,id);
  }
  assert.equal(cash(staff)-before,hourlyPay(1500,7000));
  assert.equal(cash(staff)-before,3);
});
