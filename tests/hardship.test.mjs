import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import test from "node:test";
import {addCharacter,signup} from "../dist/server/auth.js";
import {worldDate} from "../dist/server/calendar.js";
import {settleWeeks} from "../dist/server/career.js";
import {commuteBonus} from "../dist/server/commute-xp.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {editionBonus,editionPreview,gearForAction} from "../dist/server/gear-stats.js";
import {characterHardship,hardship} from "../dist/server/hardship.js";
import {LiveService} from "../dist/server/live-service.js";
import {styleRatings} from "../dist/server/style-shop.js";
import {BREAK_MS,condition,requireFit,settleVitals,spend} from "../dist/server/vitals.js";

const reg=loadContent();
function setup(t){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,0,7,15)});
  const db=createDatabase(":memory:",reg),live=new LiveService(db,reg,1,1);
  t.after(()=>{live.stop();db.close();});
  const {account}=signup(db,reg,{username:"Payday",email:"payday@test.invalid",displayName:"Sam",password:randomUUID()});
  const id=account.characterId;
  const venue=db.prepare("SELECT id,region_id FROM restaurants WHERE is_npc=1 AND build_width>0 ORDER BY id LIMIT 1").get();
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,'server',?)")
    .run(randomUUID(),id,venue.id,venue.region_id,Date.now());
  db.prepare("INSERT INTO personal_vehicles(character_id,sku,selected) VALUES(?,'switchback-rally-hatch-00',1)").run(id);
  const shift=live.openShift(venue.id,null).id;
  const week=n=>{
    db.prepare("UPDATE characters SET cash_cents=? WHERE id=?").run(n?0:1,id);
    if(n)db.prepare("UPDATE account_wallets SET empty_since=? WHERE account_id=?").run(worldDate().ordinal-n*7,account.id);
    settleWeeks(db,Date.now());
  };
  const join=()=>live.join(account,shift,{kind:"employee",roleId:"server"});
  return {db,live,account,id,house:venue.id,shift,week,join};
}

test("weekly penalties stop increasing at week eleven and bankruptcy has no further stages",()=>{
  assert.deepEqual(hardship(0).active,[]);
  const caps=[[100,100],[95,100],[95,95],[90,95],[90,90],[90,90],[85,90],[85,85],[85,85],[80,85],[80,85],[80,80]];
  for(let week=1;week<=11;week++){
    const current=hardship(week),previous=hardship(week-1);
    assert.deepEqual([current.mentalMax,current.physicalMax],caps[week]);
    assert.equal(current.vehicleDisabled,week>=5);
    assert.equal(current.styleDisabled,week>=8);
    assert.equal(current.gearDisabled,week>=10);
    assert.deepEqual(current.active.filter(effect=>!previous.active.includes(effect)),[previous.next]);
  }
  assert.equal(hardship(11).next,"Bankruptcy");
  const last=hardship(11);
  assert.deepEqual(hardship(12),{...last,active:[...last.active,"Bankruptcy"],next:""});
  assert.deepEqual(hardship(52),hardship(12));
});

test("shift caps apply on joins, after exertion, while resting and through a forced break",t=>{
  const {db,id,shift,week,join}=setup(t);
  week(1);
  const first=join().snapshot.vitals;
  assert.deepEqual([first.physical,first.physicalMax,first.mental,first.mentalMax],[100,100,95,95]);
  week(11);
  assert.deepEqual(characterHardship(db,id),hardship(11));
  const read=()=>condition(db,shift,id,Date.now());
  const levels=()=>[read().physical,read().mental];
  assert.deepEqual(levels(),[80,80]);
  spend(db,shift,id,Date.now(),5,4);
  assert.deepEqual(levels(),[75,76]);
  settleVitals(db,shift,id,Date.now(),read(),101,0,0);
  assert.equal(db.prepare("SELECT body FROM shift_vitals WHERE worker=?").get(id).body,80);
  t.mock.timers.tick(60000);
  assert.deepEqual(levels(),[80,80]);
  spend(db,shift,id,Date.now(),0,80);
  assert.throws(()=>requireFit(db,shift,id),{status:409});
  db.prepare("UPDATE worker_recovery SET shift_id=?,spot='walkIn',ready_at=? WHERE worker=?")
    .run(shift,Date.now()+BREAK_MS,id);
  t.mock.timers.tick(BREAK_MS);
  requireFit(db,shift,id);
  assert.deepEqual(levels(),[80,80]);
  assert.deepEqual({...db.prepare("SELECT body,focus FROM shift_vitals WHERE worker=?").get(id)},{body:80,focus:80});
  db.prepare("UPDATE characters SET cash_cents=1 WHERE id=?").run(id);
  assert.deepEqual(characterHardship(db,id),hardship(0));
  t.mock.timers.tick(90000);
  assert.deepEqual(levels(),[100,100]);
});

test("bankruptcy preserves work in progress and one paycheck restores the whole account",t=>{
  const {db,id,shift,account,live,week,join}=setup(t);
  const sibling=addCharacter(db,reg,account,"Riley").characterId;
  week(11);
  const {dutySlotId}=join();
  const taskId=live.createTask(shift,"server-contextual-greeting",null,null,{});
  live.handleCommand(account,{id:randomUUID(),shiftId:shift,type:"task.claim",payload:{taskId}});
  week(12);
  assert.deepEqual(characterHardship(db,id),hardship(12));
  assert.deepEqual(characterHardship(db,sibling),hardship(12));
  const presence=()=>db.prepare("SELECT left_at FROM shift_presences WHERE service_shift_id=? AND character_id=?").get(shift,id);
  assert.equal(presence().left_at,null);
  assert.equal(db.prepare("SELECT occupant_character_id FROM duty_slots WHERE id=?").get(dutySlotId).occupant_character_id,id);
  assert.equal(db.prepare("SELECT status FROM employments WHERE character_id=?").get(id).status,"active");
  assert.equal(db.prepare("SELECT claimed_by_character_id FROM service_tasks WHERE id=? AND state='claimed'").get(taskId).claimed_by_character_id,id);
  assert.equal(db.prepare("SELECT cash_cents FROM characters WHERE id=?").get(id).cash_cents,0);
  t.mock.timers.tick(300000);
  live.leave(account,shift);
  assert.equal(db.prepare("SELECT cash_cents FROM account_wallets WHERE account_id=?").get(account.id).cash_cents,125);
  for(const worker of [id,sibling]){
    assert.equal(db.prepare("SELECT cash_cents FROM characters WHERE id=?").get(worker).cash_cents,125);
    assert.deepEqual(characterHardship(db,worker),hardship(0));
  }
  assert.ok(presence().left_at);
  assert.deepEqual(db.prepare("PRAGMA foreign_key_check").all(),[]);
});

test("vehicle XP is paused in place, keeping the original hour and earned fractions",t=>{
  const {db,id,shift,week,join}=setup(t);
  week(4);
  const arrival=join();
  const pay=amount=>commuteBonus(db,shift,id,amount,Date.now());
  assert.equal(arrival.carXp.percent,8);
  assert.equal(pay(12),0);
  week(5);
  assert.equal(join().carXp,null);
  assert.equal(pay(100),0);
  assert.equal(db.prepare("SELECT remainder FROM shift_commutes WHERE character_id=?").get(id).remainder,96);
  t.mock.timers.tick(10000);
  week(0);
  assert.deepEqual(join().carXp,arrival.carXp);
  assert.equal(pay(1),1);
  t.mock.timers.tick(3600000);
  assert.equal(pay(100),0);
});

test("hardship pauses style and personal gear effects without removing equipment or spending queued items",t=>{
  const {db,live,account,id,house,shift,week,join}=setup(t);
  join();
  db.prepare("INSERT INTO style_items VALUES(?,'opal-cuff',7200,'bracelet',0,0)").run(id);
  db.prepare("INSERT INTO character_inventory VALUES(?,'the-regular-shirt',1,?,?)").run(id,Date.now(),Date.now());
  db.prepare("INSERT INTO character_role_loadouts VALUES(?,'server','server-carry','the-regular-shirt',?)").run(id,Date.now());
  db.prepare("INSERT INTO queued_gear(character_id,role_id,item_id,quantity) VALUES(?,'server','server-palate-mints',2)").run(id);
  db.prepare("INSERT INTO house_stock(id,restaurant_id,item_id,acquired_at,shift_id,borrower) VALUES('loan',?,'the-regular-tool',?,?,?)")
    .run(house,Date.now(),shift,id);
  const gear=()=>gearForAction(db,reg,id,"server",shift,"server","server-contextual-greeting");
  const edition=()=>editionBonus(db,reg,id,"server","server",{activityId:"server-contextual-greeting",first:true,
    final:true,controlled:true,success:true,guest:false,rush:true,late:0,pressure:0,timing:0},shift);
  const set=()=>editionPreview(db,reg,id)(reg.roleEquipmentById.get("the-regular-shirt")).edition;
  week(7);
  const normal=gear(),style=styleRatings(db,id),points=edition();
  assert.ok(normal.stats.charisma>0 && normal.stats.intellect>0 && style.charisma>0 && points>0);
  assert.equal(set().activeByRole.server,true);
  week(8);
  assert.deepEqual(styleRatings(db,id),{});
  assert.deepEqual(gear(),normal);
  week(10);
  assert.equal(edition(),0);
  assert.equal(set().activeByRole.server,false);
  assert.deepEqual(gear().stats,{intellect:normal.stats.intellect});
  assert.equal(gear().boost,undefined);
  week(12);
  assert.equal(edition(),0);
  assert.deepEqual(styleRatings(db,id),{});
  const taskId=live.createTask(shift,"server-contextual-greeting",null,null,{});
  const result=live.handleCommand(account,{id:randomUUID(),shiftId:shift,type:"task.action",
    payload:{taskId,action:reg.activityById.get("server-contextual-greeting").phases[0].actions[0]}});
  assert.deepEqual(result.gearStats,{intellect:normal.stats.intellect});
  assert.equal(db.prepare("SELECT quantity FROM queued_gear WHERE character_id=?").get(id).quantity,2);
  week(0);
  assert.deepEqual(styleRatings(db,id),style);
  assert.deepEqual(gear(),normal);
  assert.equal(edition(),points);
});
