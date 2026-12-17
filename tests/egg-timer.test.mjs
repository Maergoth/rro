import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import test from "node:test";
import {signup} from "../dist/server/auth.js";
import {markWorkPoints} from "../dist/server/floor-work.js";
import {getLayout} from "../dist/server/layout-service.js";
import {details} from "../dist/server/equipment-ranks.js";
import {installStationTimers} from "../dist/server/house-upkeep.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {LiveService} from "../dist/server/live-service.js";
import {PREP_MS} from "../dist/server/shift-prep.js";
import {EGG_TIMER_ID} from "../dist/server/work-gear.js";

const registry=loadContent();
function kitchen(t) {
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  const db=createDatabase(":memory:",registry);
  const live=new LiveService(db,registry,1,1);
  t.after(()=>{live.stop();db.close();});
  const house=db.prepare("SELECT id,region_id FROM restaurants WHERE is_npc=1 AND build_width>0 ORDER BY id LIMIT 1").get();
  function hire(name,roleId) {
    const {account}=signup(db,registry,{username:name,displayName:name,email:name+"@example.invalid",password:randomUUID()});
    db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
      .run(randomUUID(),account.characterId,house.id,house.region_id,roleId,Date.now());
    return account;
  }
  const owner=hire("LeeOwner","server"), cook=hire("SamCook","cook"), manager=hire("JoManager","manager");
  db.prepare("UPDATE restaurants SET is_npc=0,owner_character_id=? WHERE id=?").run(owner.characterId,house.id);
  const shiftId=live.openShift(house.id,owner).id;
  for(const [employee,roleId] of [[owner,"server"],[cook,"cook"],[manager,"manager"]])
    live.join(employee,shiftId,{kind:"employee",roleId});
  const view=(who=cook)=>live.view(live.snapshot(shiftId),who.characterId);
  const station=db.prepare("SELECT id FROM object_instances WHERE restaurant_id=? AND definition_id='range'").get(house.id).id;
  db.prepare("UPDATE object_instances SET equipment_rank=2 WHERE id=?").run(station);
  const stand=(who,applianceId=station)=>{
    const layout=getLayout(db,registry,house.id,false);
    markWorkPoints(layout,registry);
    const p=layout.interactionPoints[applianceId][0];
    db.prepare("UPDATE shift_presences SET position_x=?,position_y=? WHERE service_shift_id=? AND character_id=?")
      .run(p.x,p.y,shiftId,who.characterId);
  };
  for(const who of [owner,cook,manager])stand(who);
  const alarm=(who=cook,applianceId=station)=>view(who).kitchen.timers?.find(t=>t.applianceId===applianceId)?.alarm;
  const command=(type,grip,seconds,applianceId=station)=>({id:randomUUID(),shiftId,type:"timer."+type,payload:{applianceId,grip,seconds}});
  const send=(who,...args)=>live.handleCommand(who,command(...args)).eggTimer;
  return {db,live,house,shiftId,owner,cook,manager,hire,alarm,stand,station,view,command,send};
}

test("crew can wind a built-in station dial during prep or closed training",t=>{
  const {live,shiftId,owner,cook,manager,alarm,view,send}=kitchen(t);
  assert.equal(view().shift.prepUntil,Date.now()+PREP_MS);
  assert.equal(send(cook,"wind","prep").dueAt,null);
  assert.equal(alarm(manager).worker,cook.characterId);
  t.mock.timers.tick(2000);
  const first=send(cook,"set","prep",10);
  live.declareTraining(owner,{shiftId});
  assert.ok(view().shift.closedTraining);
  assert.equal(alarm(owner).dueAt,first.dueAt);
  assert.equal(send(owner,"clear","prep"),null);
  send(cook,"wind","practice");
  t.mock.timers.tick(2000);
  assert.equal(send(cook,"set","practice",3600).dueAt,Date.now()+3_600_000);
  assert.equal(alarm(manager).grip,"practice");
  assert.equal(send(manager,"clear","practice"),null);
});

test("earliest employee input owns the dial, including a late batch and a retried command",t=>{
  const {live,shiftId,owner,cook,manager,command,send,alarm,view}=kitchen(t);
  t.mock.timers.tick(900);
  const first={...command("wind","first"),issuedAt:Date.now()-640,ageMs:640};
  const second={...command("wind","second"),issuedAt:Date.now()-130,ageMs:130};
  const [[late],[early]]=live.resolveFrame(shiftId,[
    {account:manager,commands:[second]}, {account:cook,commands:[first]},
  ]);
  assert.equal(late.error.status,409);
  assert.equal(early.result.eggTimer.windingAt,first.issuedAt);
  assert.equal(alarm(manager).grip,"first");
  assert.throws(()=>send(manager,"set","first",10),{status:409});
  t.mock.timers.tick(1360);
  const set=command("set","first",15);
  const timer=live.handleCommand(cook,set).eggTimer;
  assert.equal(timer.dueAt,first.issuedAt+2000+15000);
  t.mock.timers.tick(500);
  assert.equal(live.handleCommand(cook,set).eggTimer.dueAt,timer.dueAt);
  assert.throws(()=>send(cook,"set","first",20),{status:409});
  assert.throws(()=>send(manager,"wind","second"),{status:409});
  send(owner,"clear","first");
  send(manager,"wind","second");
  assert.throws(()=>send(cook,"set","first",20),{status:409});
  assert.throws(()=>send(owner,"clear","first"),{status:409});
  assert.throws(()=>send(cook,"clear","second"),{status:403});
  assert.equal(alarm(owner).grip,"second");
  assert.equal(send(manager,"clear","second"),null);
});

test("turning for two seconds is mandatory and the duration must be 1–3600 whole seconds",t=>{
  const {owner,cook,alarm,view,send}=kitchen(t);
  for(const grip of [null,"",42,"x".repeat(81)])assert.throws(()=>send(cook,"wind",grip),{status:400});
  const grip="x".repeat(80);
  send(cook,"wind",grip);
  t.mock.timers.tick(1999);
  assert.throws(()=>send(cook,"set",grip,5),/at least two seconds/);
  t.mock.timers.tick(1);
  for(const seconds of [undefined,null,-1,0,1.25,"20",3601])
    assert.throws(()=>send(cook,"set",grip,seconds),{status:400});
  assert.equal(alarm(owner).dueAt,null);
  const end=send(cook,"set",grip,1).dueAt;
  assert.equal(end,Date.now()+1000);
  t.mock.timers.tick(999);
  assert.throws(()=>send(owner,"wind","replacement"),{status:409});
  t.mock.timers.tick(1);
  assert.equal(alarm().dueAt,end);
  assert.equal(send(owner,"wind","replacement").worker,owner.characterId);
  t.mock.timers.tick(2000);
  send(owner,"set","replacement",1);
  t.mock.timers.tick(5999);
  assert.ok(alarm(),"the alarm is visible for five seconds");
  t.mock.timers.tick(1);
  assert.equal(alarm(),null);
  assert.throws(()=>send(owner,"clear","replacement"),{status:409});
});

test("abandoned grips expire or release on clock-out, running countdowns survive",t=>{
  const {live,shiftId,owner,cook,manager,alarm,send}=kitchen(t);
  send(cook,"wind","stuck");
  t.mock.timers.tick(29999);
  assert.throws(()=>send(manager,"wind","b"),{status:409});
  t.mock.timers.tick(1);
  assert.equal(alarm(),null);
  send(manager,"wind","b");
  live.leave(manager,shiftId);
  assert.equal(alarm(),null);
  assert.throws(()=>send(manager,"wind","c"),{status:403});
  send(cook,"wind","d");
  t.mock.timers.tick(2000);
  const due=send(cook,"set","d",120).dueAt;
  live.leave(cook,shiftId);
  assert.equal(alarm(owner).dueAt,due);
});

test("visitors can neither read nor change the staff timer",t=>{
  const {live,shiftId,owner,cook,manager,hire,alarm,view,send}=kitchen(t);
  const guest=hire("AriGuest","server");
  t.mock.timers.tick(PREP_MS);
  for(const staff of [owner,cook,manager])live.heartbeat(staff,shiftId);
  live.tick();
  live.join(guest,shiftId,{kind:"guest",partySize:1});
  send(cook,"wind","private");
  t.mock.timers.tick(2000);
  assert.equal(alarm(guest),undefined);
  for(const action of ["wind","set","clear"])assert.throws(()=>send(guest,action,"private",5),{status:403});
  assert.equal(alarm(cook).dueAt,null);
  send(cook,"set","private",30);
  assert.equal(alarm(guest),undefined);
  assert.throws(()=>send(guest,"clear","private"),{status:403});
});

test("only timed stations in working order have a physical timer, with no separate purchase",t=>{
  const {db,station,cook,send,alarm}=kitchen(t);
  for(const [sku,rank,hasTimer] of [["range",1,false],["range",2,true],["essential-plancha-griddle",1,false],
    ["craftsman-plancha-griddle",1,true],["precision-restaurant-range",1,true],["convection-oven",1,true],["prep",10,false]]){
    const def=registry.furnitureById.get(sku);
    assert.equal(details(def,rank).bonuses.includes("Built-in egg timer"),hasTimer);
    db.prepare("UPDATE object_instances SET definition_id=?,equipment_rank=? WHERE id=?").run(sku,rank,station);
    assert.equal(alarm(),hasTimer?null:undefined);
  }
  db.prepare("UPDATE object_instances SET definition_id='range',state='broken' WHERE id=?").run(station);
  assert.equal(alarm(),undefined);
  assert.throws(()=>send(cook,"wind","offline"),{status:409});
});

test("independent dials require the right appliance and operating position at every step",t=>{
  const {db,house,shiftId,station,cook,manager,stand,send,alarm}=kitchen(t);
  const other=db.prepare("SELECT id FROM object_instances WHERE restaurant_id=? AND definition_id='dish-machine'").get(house.id).id;
  db.prepare("UPDATE object_instances SET definition_id='craftsman-plancha-griddle' WHERE id=?").run(other);
  stand(cook);
  stand(manager,other);
  assert.throws(()=>send(cook,"wind","wrong",0,"missing"),{status:409});
  send(cook,"wind","first");
  send(manager,"wind","second",0,other);
  t.mock.timers.tick(2050);
  const away=()=>db.prepare("UPDATE shift_presences SET position_x=0,position_y=0 WHERE service_shift_id=? AND character_id=?").run(shiftId,cook.characterId);
  away();
  assert.throws(()=>send(cook,"set","first",10),/Stand at/);
  stand(cook);
  const first=send(cook,"set","first",10),second=send(manager,"set","second",75,other);
  assert.equal(second.dueAt-first.dueAt,65000);
  assert.equal(alarm(cook,other).grip,"second");
  away();
  assert.throws(()=>send(cook,"clear","first"),/Stand at/);
  stand(cook);
  send(cook,"clear","first");
  assert.equal(alarm(manager,station),null);
  assert.equal(alarm(manager,other).dueAt,second.dueAt);
  away();
  assert.throws(()=>send(cook,"wind","third"),/Stand at/);
});

test("a previous paid timer and running alarm migrate together to one range only",t=>{
  const {db,house,shiftId,station,cook,alarm}=kitchen(t);
  db.exec(`DROP TABLE egg_timers; DROP TABLE timer_retrofits;
    CREATE TABLE egg_timers(shift_id TEXT PRIMARY KEY,character_id TEXT,grip TEXT,started_at INTEGER,due_at INTEGER);`);
  db.prepare("UPDATE object_instances SET equipment_rank=1 WHERE id=?").run(station);
  db.prepare("INSERT INTO house_stock(id,restaurant_id,item_id,acquired_at) VALUES(?,?,?,?)")
    .run(randomUUID(),house.id,EGG_TIMER_ID,Date.now());
  db.prepare("INSERT INTO egg_timers VALUES(?,?,?,?,?)").run(shiftId,cook.characterId,"legacy",Date.now()-3000,Date.now()+12000);
  installStationTimers(db,registry);
  installStationTimers(db,registry);
  assert.equal(db.prepare("SELECT appliance_id FROM timer_retrofits").get().appliance_id,station);
  assert.equal(alarm().grip,"legacy");
  assert.equal(db.prepare("SELECT 1 FROM house_stock WHERE item_id=?").get(EGG_TIMER_ID),undefined);
  db.prepare("DELETE FROM object_instances WHERE id=?").run(station);
  assert.equal(db.prepare("SELECT 1 FROM egg_timers").get(),undefined);
  assert.equal(db.prepare("SELECT 1 FROM timer_retrofits").get(),undefined);
});
