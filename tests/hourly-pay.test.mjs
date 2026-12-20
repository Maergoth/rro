import test from "node:test";
import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import {mkdtempSync,rmSync} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {foundRestaurant} from "../dist/server/layout-service.js";
import {LiveService} from "../dist/server/live-service.js";
import {DEFAULT_RATES,hourlyPay,lastPay,setWages,staffedHour,wageSettings} from "../dist/server/payroll.js";
import {audience,forecast} from "../dist/server/menu-demand.js";
import {restaurantMenu} from "../dist/server/menu.js";

const reg=loadContent(),hour=3_600_000;
test("older payroll saves gain an empty rate breakdown without fabricating wages",t=>{
  const dir=mkdtempSync(join(tmpdir(),"rro-pay-")),file=join(dir,"pay.db");
  t.after(()=>rmSync(dir,{recursive:true,force:true}));
  let db=createDatabase(file,reg);
  try{
    const {account}=signup(db,reg,{username:"Historic",email:"historic@test.invalid",displayName:"Lee",password:randomUUID()});
    const id=account.characterId;
    db.exec("ALTER TABLE shift_work DROP COLUMN pending_rates_json");
    db.exec("ALTER TABLE bar_glasses DROP COLUMN bartender");
    db.exec("INSERT INTO service_shifts(id,restaurant_id,state,opened_at,closes_at) VALUES('past','rr-bellwether','closed',1,3600001)");
    const prior={workedMs:hour,wagesCents:1625,tipCents:101};
    db.prepare("INSERT INTO shift_work(shift_id,character_id,wage_cents,last_pay_json) VALUES('past',?,1625,?)").run(id,JSON.stringify(prior));
    db.close();
    db=createDatabase(file,reg);
    assert.deepEqual(lastPay(db,"past",id),prior);
    assert.equal(db.prepare("SELECT dflt_value FROM pragma_table_info('bar_glasses') WHERE name='bartender'").get().dflt_value,"0");
    assert.equal(db.prepare("SELECT pending_rates_json FROM shift_work WHERE shift_id='past'").get().pending_rates_json,null);
  }finally{db.close()}
});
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

test("bar payroll is owner-controlled, validated in basis points and locked with hourly wages",t=>{
  const {db,house,live,owner,staff,settings,save}=team(t);
  const set=(barShareBp,rates)=>setWages(db,house,owner.characterId,{barShareBp,rates});
  assert.equal(settings(owner).barShareBp,500);
  assert.throws(()=>setWages(db,house,staff.characterId,{barShareBp:700}),{status:403});
  for(const invalid of [-1,10001,3.5,"8",null])assert.throws(()=>set(invalid),{status:400});
  assert.equal(set(0).barShareBp,0);
  assert.equal(set(10000).barShareBp,10000);
  assert.equal(set(825,{bartender:4111}).rates.bartender,4111);
  assert.throws(()=>set(0,{server:-1}),{status:400});
  assert.equal(save({server:2000}).barShareBp,825);
  assert.equal(settings(staff).barShareBp,825);
  live.openShift(house,owner);
  assert.throws(()=>set(0),{status:409});
});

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
  const startingCash=db.prepare("SELECT cash_cents FROM characters WHERE id=?").get(staff.characterId).cash_cents;
  t.mock.timers.tick(hour/4);
  live.leave(staff,id);
  const paid={workedMs:hour/4,wagesCents:406,tipCents:0,balanceCents:startingCash+406,
    rates:[{roleId:"server",hourlyCents:1625,workedMs:hour/4}]};
  assert.deepEqual(lastPay(db,id,staff.characterId),paid);
  assert.equal(settings(owner).locked,true);
  assert.throws(()=>save({server:1800}),{status:409});
  t.mock.timers.tick(hour);
  live.tick();
  assert.equal(settings(owner).locked,false);
  save({server:2000});
  assert.deepEqual(lastPay(db,id,staff.characterId),paid);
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
  assert.deepEqual(lastPay(db,id,staff.characterId),{workedMs:1200000,wagesCents:first,tipCents:0,balanceCents:wallet+first,
    rates:[{roleId:"server",hourlyCents:1555,workedMs:600000},{roleId:"cook",hourlyCents:3611,workedMs:600000}]});
  t.mock.timers.tick(900000);
  live.join(staff,id,{roleId:"server"});
  t.mock.timers.tick(1500000);
  const earned=Math.round((1555*2100000+3611*600000)/hour);
  live.leave(staff,id,false);
  assert.equal(lastPay(db,id,staff.characterId).wagesCents,earned-first);
  assert.deepEqual(lastPay(db,id,staff.characterId).rates,[{roleId:"server",hourlyCents:1555,workedMs:1500000}]);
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

test("automatic clock-out groups repeated duties and a repeated close pays only once",t=>{
  const {live,db,house,staff,owner,cash}=team(t);
  const id=live.openShift(house,owner).id;
  const start=cash(staff);
  for(const duty of ["server","cook","server"]){
    live.join(staff,id,{roleId:duty});
    t.mock.timers.tick(10*60*1000);
  }
  live.closeShift(id);
  const statement=lastPay(db,id,staff.characterId);
  assert.deepEqual(statement.rates,[
    {roleId:"server",hourlyCents:1500,workedMs:1200000},
    {roleId:"cook",hourlyCents:3400,workedMs:600000}
  ]);
  assert.equal(statement.workedMs,1800000);
  assert.equal(statement.wagesCents,1067);
  assert.equal(statement.balanceCents,start+1067);
  live.closeShift(id);
  assert.equal(cash(staff),start+1067);
  assert.deepEqual(lastPay(db,id,staff.characterId),statement);
});
