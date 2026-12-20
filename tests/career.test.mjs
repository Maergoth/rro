import {test} from "node:test";
import assert from "node:assert/strict";
import {recoverStakes,holdStakes,settleStakes} from "../dist/server/parlor-stakes.js";
import {mkdtempSync,rmSync} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";
import {DatabaseSync} from "node:sqlite";
import {signup,desktopSession,addCharacter,authenticateToken} from "../dist/server/auth.js";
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

test("an empty treasury never starts an account streak and a funded treasury cannot stop one",t=>{
  const {db,buy,owner,days,advance,status,other,money}=fixture(t);
  const site=freeAddress(db,regionId),id=buy(owner,site);
  const treasury=db.prepare("UPDATE restaurants SET treasury_cents=? WHERE id=?");
  const resident=()=>db.prepare("SELECT restaurant_id FROM district_sites WHERE region_id=? AND cell=?").get(regionId,site)?.restaurant_id;
  days(id,0);
  treasury.run(0,id);
  advance("2027-03-26");
  assert.ok(status().accountCents>0);
  assert.equal(status().streak,0);
  assert.equal(status().nextWeekAt,null);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM operating_days WHERE restaurant_id=?").get(id).n,84);
  assert.equal(resident(),id);

  treasury.run(8000000,id);
  db.prepare("UPDATE characters SET cash_cents=0,xp=427 WHERE id=?").run(owner.characterId);
  advance("2027-06-18");
  assert.ok(money(id)>0);
  assert.equal(status().balance,"Account");
  assert.equal(status().accountCents,0);
  assert.equal(status().streak,12);
  assert.equal(status().nextWeekAt,null);
  assert.equal(status().generation,1);
  assert.equal(status().defaults,0);
  assert.equal(status().aprBps,0);
  assert.equal(status(other).streak,0);
  assert.equal(db.prepare("SELECT xp FROM characters WHERE id=?").get(owner.characterId).xp,427);
  assert.equal(db.prepare("SELECT owner_character_id FROM restaurants WHERE id=? AND status='active'").get(id).owner_character_id,owner.characterId);
  assert.equal(resident(),id);
});

test("a live wager blocks a reset, and the fresh grant cannot be transferred using the old career's profits",t=>{
  const {db,owner,other,status}=fixture(t);
  recoverStakes(db);
  db.prepare("UPDATE account_wallets SET cash_cents=cash_cents+500").run();
  const reset=()=>startOver(db,reg,owner.characterId,{confirm:"START OVER",generation:1});
  const play=()=>holdStakes(db,"table",owner.characterId,other.characterId,500,reg.startingCashCents);
  play();
  assert.throws(reset,/wager/);
  assert.equal(status().generation,1);
  settleStakes(db,"table",0);
  assert.equal(status().accountCents,reg.startingCashCents+1000);
  reset();
  assert.equal(status().accountCents,reg.startingCashCents);
  assert.throws(play,/earned/);
  assert.equal(db.prepare("SELECT count(*) n FROM parlor_stakes").get().n,0);
});

test("only a confirmed manual restart retires a solo owner's restaurant and resets their career",t=>{
  const {db,buy,owner,other,days,advance,status}=fixture(t);
  const site=freeAddress(db,regionId),house=buy(owner,site);
  days(house,0);
  db.prepare("UPDATE restaurants SET treasury_cents=0 WHERE id=?").run(house);
  db.prepare("UPDATE characters SET cash_cents=0,xp=427 WHERE id=?").run(owner.characterId);
  advance("2027-03-26");
  assert.equal(status().streak,12);
  assert.equal(status().generation,1);
  const neighbor=buy(other);
  const reset=(generation,confirm)=>startOver(db,reg,owner.characterId,{confirm,generation});
  assert.throws(()=>reset(1,""),/Review/);
  assert.equal(db.prepare("SELECT status FROM restaurants WHERE id=?").get(house).status,"active");
  const result=reset(1,"START OVER");
  assert.equal(result.generation,2);
  assert.equal(result.streak,0);
  assert.equal(result.nextWeekAt,null);
  assert.equal(result.accountCents,reg.startingCashCents);
  assert.equal(db.prepare("SELECT xp FROM characters WHERE id=?").get(owner.characterId).xp,0);
  assert.equal(db.prepare("SELECT status FROM restaurants WHERE id=?").get(house).status,"failed");
  assert.equal(db.prepare("SELECT 1 FROM district_sites WHERE region_id=? AND cell=?").get(regionId,site),undefined);
  assert.equal(db.prepare("SELECT status FROM restaurants WHERE id=?").get(neighbor).status,"active");
  assert.throws(()=>reset(1,"START OVER"),/Review/);
});

test("a positive balance even during the same day clears all weeks and starts a new seven-day clock",t=>{
  const {db,owner,advance,status}=fixture(t);
  const wallet=c=>db.prepare("UPDATE characters SET cash_cents=? WHERE id=?").run(c,owner.characterId);
  wallet(0);
  advance("2027-02-05");
  assert.equal(status().streak,5);
  assert.equal(status().hardship.vehicleDisabled,true);
  wallet(1);
  assert.equal(status().streak,0);
  assert.deepEqual(status().hardship.active,[]);
  assert.equal(status().nextWeekAt,null);
  wallet(0);
  advance("2027-02-11");
  assert.equal(status().streak,0);
  assert.equal(status().nextWeekAt,midnight(worldDate().ordinal+1));
  advance("2027-02-12");
  assert.equal(status().streak,1);
  assert.equal(status().hardship.mentalMax,95);
});

test("an owner and worker spend the same balance and share one bankruptcy clock",t=>{
  const {db,advance,status,other:outside,buy,days}=fixture(t);
  const {account,sessionToken}=signup(db,reg,{username:"team",password:"123456",displayName:"One",email:"team@example.test"});
  const id=account.characterId,other=addCharacter(db,reg,account,"Two");
  const house=buy(account);
  days(house,0,{},account);
  db.prepare("UPDATE sessions SET expires_at=? WHERE account_id=?").run(noon("2027-12-01"),account.id);
  const update=db.prepare("UPDATE characters SET cash_cents=? WHERE id=?");
  const spendable=who=>db.prepare("SELECT cash_cents FROM characters WHERE id=?").get(who.characterId).cash_cents;
  const wallet=()=>db.prepare("SELECT * FROM account_wallets WHERE account_id=?").get(account.id);
  const assertBalance=cents=>{
    assert.equal(wallet().cash_cents,cents);
    for(const who of [account,other]){
      assert.equal(spendable(who),cents);
      assert.equal(status(who).accountCents,cents);
    }
  };
  update.run(100001,other.characterId);
  assertBalance(100001);
  db.prepare("UPDATE characters SET cash_cents=cash_cents-100000 WHERE id=?").run(id);
  assertBalance(1);
  advance("2027-04-01");
  assert.equal(wallet().empty_since,null);
  assertBalance(1);
  assert.equal(status(account).streak,0);
  update.run(0,other.characterId);
  assertBalance(0);
  assert.equal(wallet().empty_since,worldDate().ordinal);
  db.prepare("UPDATE characters SET xp=4321 WHERE id=?").run(other.characterId);
  db.prepare("INSERT INTO style_items(character_id,item_id,price_cents) VALUES(?,'towel',50)").run(id);
  advance("2027-06-23");
  for(const who of [account,other]){
    assert.equal(status(who).streak,11);
    assert.equal(status(who).nextWeekAt,midnight(worldDate().ordinal+1));
  }
  advance("2027-06-24");
  assert.equal(wallet().broke_weeks,12);
  advance("2027-09-01");
  assertBalance(0);
  for(const who of [account,other]){
    assert.equal(status(who).streak,12);
    assert.equal(status(who).nextWeekAt,null);
    assert.equal(status(who).generation,1);
    assert.equal(status(who).hardship.gearDisabled,true);
  }
  assert.equal(status(outside).streak,0);
  assert.equal(authenticateToken(db,sessionToken).characterId,id);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM characters WHERE account_id=?").get(account.id).n,2);
  assert.equal(db.prepare("SELECT xp FROM characters WHERE id=?").get(other.characterId).xp,4321);
  assert.ok(db.prepare("SELECT 1 FROM style_items WHERE character_id=? AND item_id='towel'").get(id));
  assert.equal(db.prepare("SELECT status FROM restaurants WHERE id=?").get(house).status,"active");

  update.run(1,other.characterId);
  assertBalance(1);
  assert.equal(wallet().empty_since,null);
  for(const who of [account,other]){
    assert.equal(status(who).streak,0);
    assert.deepEqual(status(who).hardship.active,[]);
    assert.equal(status(who).nextWeekAt,null);
  }
  assert.deepEqual(db.prepare("PRAGMA foreign_key_check").all(),[]);
});

test("legacy monthly strikes start a fresh account clock on upgrade and never erase the character",t=>{
  t.mock.timers.enable({apis:["Date"],now:noon("2027-01-01")});
  const dir=mkdtempSync(join(tmpdir(),"rro-weeks-")),file=join(dir,"legacy.sqlite");
  let db=createDatabase(file,reg);
  t.after(()=>{if(db.isOpen)db.close();rmSync(dir,{recursive:true,force:true})});
  const id=authenticateToken(db,desktopSession(db,reg,0)).characterId;
  db.prepare("UPDATE characters SET cash_cents=0,xp=427 WHERE id=?").run(id);
  db.close();
  db=new DatabaseSync(file);
  db.exec(`DELETE FROM application_meta WHERE key='account_solvency_since';
    ALTER TABLE account_wallets DROP COLUMN empty_since;
    ALTER TABLE account_wallets DROP COLUMN broke_weeks;
    ALTER TABLE careers ADD COLUMN broke_months INTEGER NOT NULL DEFAULT 0;
    UPDATE careers SET broke_months=11;`);
  db.close();
  t.mock.timers.setTime(noon("2027-06-01"));
  db=createDatabase(file,reg);
  const live=new LiveService(db,reg,10,5);
  live.updateCalendar();
  assert.equal(careerStatus(db,id).streak,0);
  assert.equal(careerStatus(db,id).nextWeekAt,midnight(worldDate().ordinal+7));
  assert.ok(careerStatus(db,id).last);
  t.mock.timers.setTime(noon("2027-08-24"));
  live.updateCalendar();
  live.stop();
  assert.equal(careerStatus(db,id).streak,12);
  assert.equal(careerStatus(db,id).nextWeekAt,null);
  assert.equal(db.prepare("SELECT xp FROM characters WHERE id=?").get(id).xp,427);
  assert.deepEqual(db.prepare("PRAGMA foreign_key_check").all(),[]);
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
