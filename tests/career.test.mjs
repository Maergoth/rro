import {test} from "node:test";
import assert from "node:assert/strict";
import {mkdtempSync,rmSync} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";
import {signup,desktopSession} from "../dist/server/auth.js";
import {createDatabase} from "../dist/server/database.js";
import {loadContent} from "../dist/server/content.js";
import {LiveService} from "../dist/server/live-service.js";
import {foundRestaurant} from "../dist/server/layout-service.js";
import {expandDistrict,freeAddress} from "../dist/server/opponents.js";
import {activeEvents,midnight,worldDate,adjustedDemand} from "../dist/server/calendar.js";
import {schedule,setSchedule,isOpen} from "../dist/server/operations.js";
import {careerStatus,startOver} from "../dist/server/career.js";

const reg=loadContent(),regionId="us-mid-atlantic";
const noon=day=>Date.parse(day+"T17:00:00Z");
const HOUR=3600000;
function fixture(t,date="2027-01-01"){
  t.mock.timers.enable({apis:["Date"],now:noon(date)});
  const db=createDatabase(":memory:",reg),live=new LiveService(db,reg,10,5,false,true);
  t.after(()=>{live.stop();db.close()});
  const signupAs=username=>signup(db,reg,{username,displayName:username,email:username+"@example.invalid",password:"abc123456!"}).account;
  const owner=signupAs("owner"),other=signupAs("worker");
  const buy=(account=owner,site)=>foundRestaurant(db,reg,account,{name:"Cedar House",regionId,site,finance:true}).id;
  const advance=day=>{t.mock.timers.setTime(noon(day));live.updateCalendar()};
  const money=id=>db.prepare("SELECT treasury_cents FROM restaurants WHERE id=?").get(id).treasury_cents;
  const status=(account=owner)=>careerStatus(db,account.characterId);
  const days=(id,week,exceptions={},who=owner)=>setSchedule(db,who,id,{week,exceptions,today:worldDate().ordinal});
  return {db,live,owner,other,buy,advance,money,status,days};
}

test("civil days follow DST, leap February and recurring cross-year demand",()=>{
  for(const [date,hours] of [["2027-03-14",23],["2027-11-07",25],["2028-02-29",24]]){
    const day=worldDate(noon(date)).ordinal;
    assert.equal(midnight(day+1)-midnight(day),hours*HOUR);
    assert.equal(worldDate(midnight(day)-1).ordinal,day-1);
  }
  assert.equal(worldDate(noon("2028-02-01")).monthDays,29);
  for(const date of ["2026-12-12","2027-01-02","2029-12-30"])
    assert.equal(adjustedDemand(80,activeEvents(reg,noon(date))),86);
  assert.equal(adjustedDemand(80,activeEvents(reg,noon("2027-01-03"))),80);
});

test("only the owner sets days, exceptions survive, closed dates pay fixed expenses once, unattended dates use NPCs",t=>{
  const {db,buy,owner,other,money,days,advance,live}=fixture(t);
  const id=buy(),today=worldDate().ordinal;
  assert.throws(()=>days(id,0,{},other),/owner/);
  assert.throws(()=>days(id,1,{[today-1]:false}),/year/);
  assert.equal(schedule(db,id).week,127);
  days(id,1,{[today+1]:true});
  assert.equal(isOpen(db,id,today+3),true); // Monday
  assert.throws(()=>live.openShift(id,owner),/Closed/);
  const before=money(id);
  advance("2027-01-02");
  const closed=schedule(db,id).recent[0];
  assert.equal(closed.source,"closed");
  assert.equal(closed.covers+closed.revenue+closed.expenses,0);
  assert.equal(closed.passive,0);
  assert.equal(money(id),before-closed.passive);
  const second=money(id);
  advance("2027-01-03");
  const day=schedule(db,id).recent[0];
  assert.equal(day.source,"npc");
  assert(day.covers>0 && day.covers<=90 && day.revenue>0 && day.expenses>0);
  assert.equal(money(id),second+day.revenue-day.expenses-day.passive);
  new LiveService(db,reg,10,5).updateCalendar();
  assert.equal(schedule(db,id).recent.length,2);
  assert.equal(db.prepare("SELECT SUM(xp) n FROM characters").get().n,0);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM service_shifts WHERE restaurant_id=?").get(id).n,0);
});

test("whole-hour shifts reserve their dates and replace unattended service without double posting",t=>{
  const {db,buy,owner,days,advance,live,money}=fixture(t);
  const id=buy(),today=worldDate().ordinal;
  for(const h of [0,1.5,25,"3"])assert.throws(()=>live.openShift(id,owner,1,h),/whole/);
  days(id,127,{[today+1]:false});
  assert.throws(()=>live.openShift(id,owner,1,14),/Closed/);
  const before=money(id),s=live.openShift(id,owner,1,2);
  assert.equal(s.closesAt-s.openedAt,2*HOUR);
  assert.throws(()=>days(id,0),/shift/);
  assert.throws(()=>startOver(db,reg,owner.characterId,{confirm:"START OVER",generation:1}),/shift/);
  advance("2027-01-02");
  const day=schedule(db,id).recent[0];
  assert.equal(day.source,"crew");
  // Scheduled service with no human clock-ins uses the $310 hourly estimate.
  assert(day.expenses>=62000 && day.passive===0);
  assert.equal(db.prepare("SELECT amount_cents FROM ledger_entries WHERE reference_id=? AND category='shift-costs'").get(s.id).amount_cents,-62000);
  assert.equal(money(id),before+day.revenue-day.expenses-day.passive);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM ledger_entries WHERE restaurant_id=? AND category='npc-sales'").get(id).n,0);
});

test("an overnight shift bills the two dates once each and posts earnings in the closing month",t=>{
  const {db,buy,owner,advance,live,money,status}=fixture(t,"2027-01-31");
  const id=buy(),before=money(id);
  live.openShift(id,owner,1,14);
  advance("2027-02-02");
  const [second,first]=schedule(db,id).recent;
  assert.equal(first.source,"crew");
  assert.equal(second.source,"crew");
  assert.equal(first.expenses,0);
  assert(first.passive===0 && second.passive===0 && second.expenses>0);
  const upkeep=db.prepare("SELECT amount_cents cost FROM ledger_entries WHERE category='monthly-upkeep' AND restaurant_id=?").get(id);
  assert(upkeep.cost<0);
  assert.equal(status().last.closingCents,before+upkeep.cost);
  assert.equal(money(id),before+upkeep.cost+second.revenue-second.expenses);
});

test("12 broke month ends without logging in release the exact address, increase APR and allow a clean reset",t=>{
  const {db,buy,owner,days,advance,status,other}=fixture(t);
  const site=freeAddress(db,regionId);
  const id=buy(owner,site);
  days(id,0);
  db.prepare("UPDATE restaurants SET treasury_cents=0 WHERE id=?").run(id);
  advance("2027-12-01");
  assert.equal(status().streak,11);
  assert.throws(()=>freeAddress(db,regionId,site),/unavailable/);
  advance("2028-01-01");
  assert.equal(status().generation,2);
  assert.equal(status().aprBps,100);
  assert.equal(status().streak,0);
  assert.equal(status(other).aprBps,0);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM operating_days WHERE restaurant_id=?").get(id).n,365);
  assert.equal(db.prepare("SELECT status FROM restaurants WHERE id=?").get(id).status,"failed");
  const resident=cell=>db.prepare("SELECT restaurant_id FROM district_sites WHERE region_id=? AND cell=?").get(regionId,cell);
  assert.equal(resident(site),undefined);
  const replacement=buy(other);
  const nextSite=freeAddress(db,regionId);
  const next=buy(owner,nextSite);
  days(next,0);
  const principal=status().debtCents;
  assert(principal>0);
  advance("2028-02-01");
  assert.equal(status().debtCents,principal+Math.round(principal/1200));
  const reset=gen=>startOver(db,reg,owner.characterId,{confirm:"START OVER",generation:gen});
  assert.throws(()=>reset(1),/Review/);
  assert.equal(reset(2).aprBps,0);
  assert.throws(()=>reset(2),/Review/);
  assert.equal(status().generation,3);
  assert.equal(resident(nextSite),undefined);
  assert.equal(db.prepare("SELECT status FROM restaurants WHERE id=?").get(replacement).status,"active");
});

test("positive balances break the streak and a worker restart carries no owner penalty",t=>{
  const {db,owner,advance,status}=fixture(t);
  const wallet=c=>db.prepare("UPDATE characters SET cash_cents=? WHERE id=?").run(c,owner.characterId);
  wallet(0);
  advance("2027-06-01");
  assert.equal(status().streak,5);
  wallet(1);
  advance("2027-07-01");
  assert.equal(status().streak,0);
  wallet(0);
  advance("2028-07-01");
  assert.equal(status().generation,2);
  assert.equal(status().aprBps,0);
  assert.equal(db.prepare("SELECT cash_cents FROM characters WHERE id=?").get(owner.characterId).cash_cents,reg.startingCashCents);
});

test("host-only expansion retains addresses, capacity and profile on disk and rejects stale retries",t=>{
  const dir=mkdtempSync(join(tmpdir(),"rro-career-")),file=join(dir,"career.sqlite");
  let db=createDatabase(file,reg);
  t.after(()=>{db.close();rmSync(dir,{recursive:true,force:true})});
  desktopSession(db,reg,0);
  const local=()=>db.prepare("SELECT value FROM application_meta WHERE key='local_profile_0'").get().value;
  const account=local();
  const sites=()=>db.prepare("SELECT * FROM district_sites ORDER BY restaurant_id").all();
  const before=sites();
  assert.throws(()=>freeAddress(db,regionId,79),/unavailable/);
  assert.throws(()=>expandDistrict(db,regionId,70,0),/whole/);
  assert.equal(expandDistrict(db,regionId,70,1),80);
  assert.throws(()=>expandDistrict(db,regionId,70,1),/capacity changed/);
  db.close();
  db=createDatabase(file,reg);
  desktopSession(db,reg,0);
  assert.equal(local(),account);
  assert.equal(db.prepare("SELECT capacity FROM regions WHERE id=?").get(regionId).capacity,80);
  assert.ok(freeAddress(db,regionId)<80);
  for(const row of before)assert(sites().some(r=>r.restaurant_id===row.restaurant_id&&r.cell===row.cell));
});
