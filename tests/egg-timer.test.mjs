import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import test from "node:test";
import {signup} from "../dist/server/auth.js";
import {closet} from "../dist/server/closet.js";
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
  const supply=(who,action="list")=>closet(db,registry,who.characterId,{shiftId,action,itemId:EGG_TIMER_ID});
  const view=(who=cook)=>live.view(live.snapshot(shiftId),who.characterId);
  const command=(type,grip,seconds)=>({id:randomUUID(),shiftId,type:"timer."+type,payload:{grip,seconds}});
  const send=(who,...args)=>live.handleCommand(who,command(...args)).eggTimer;
  return {db,live,house,shiftId,owner,cook,manager,hire,supply,view,command,send};
}

test("the house buys one shared dial and crew can wind it during prep or closed training",t=>{
  const {live,shiftId,owner,cook,manager,supply,view,send}=kitchen(t);
  const before=supply(manager);
  assert.equal(before.timerSource,null);
  assert.equal(view().shift.prepUntil,Date.now()+PREP_MS);
  assert.throws(()=>send(cook,"wind","a"),{status:409});
  assert.throws(()=>supply(cook,"buy"),{status:403});
  const bought=supply(manager,"buy");
  assert.equal(bought.treasuryCents,before.treasuryCents-before.eggTimer.priceCents);
  assert.equal(bought.timerSource,"house");
  assert.equal(view().kitchen.timerSource,"house");
  assert.ok(!bought.stock.some(item=>item.id===EGG_TIMER_ID));
  assert.throws(()=>supply(cook,"borrow"),{status:400});
  assert.throws(()=>supply(owner,"timer"),{status:409});
  assert.equal(supply(owner).treasuryCents,bought.treasuryCents);
  assert.equal(send(cook,"wind","prep").dueAt,null);
  assert.equal(view(manager).eggTimer.worker,cook.characterId);
  t.mock.timers.tick(2000);
  const first=send(cook,"set","prep",10);
  live.declareTraining(owner,{shiftId});
  assert.ok(view().shift.closedTraining);
  assert.equal(view(owner).eggTimer.dueAt,first.dueAt);
  assert.equal(send(owner,"clear","prep"),null);
  send(cook,"wind","practice");
  t.mock.timers.tick(2000);
  assert.equal(send(cook,"set","practice",3600).dueAt,Date.now()+3_600_000);
  assert.equal(view(manager).eggTimer.grip,"practice");
  assert.equal(send(manager,"clear","practice"),null);
});

test("earliest employee input owns the dial, including a late batch and a retried command",t=>{
  const {live,shiftId,owner,cook,manager,command,send,supply,view}=kitchen(t);
  supply(owner,"timer");
  t.mock.timers.tick(900);
  const first={...command("wind","first"),issuedAt:Date.now()-640,ageMs:640};
  const second={...command("wind","second"),issuedAt:Date.now()-130,ageMs:130};
  const [[late],[early]]=live.resolveFrame(shiftId,[
    {account:manager,commands:[second]}, {account:cook,commands:[first]},
  ]);
  assert.equal(late.error.status,409);
  assert.equal(early.result.eggTimer.windingAt,first.issuedAt);
  assert.equal(view(manager).eggTimer.grip,"first");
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
  assert.equal(view(owner).eggTimer.grip,"second");
  assert.equal(send(manager,"clear","second"),null);
});

test("turning for two seconds is mandatory and the duration must be 1–3600 whole seconds",t=>{
  const {owner,cook,supply,view,send}=kitchen(t);
  supply(owner,"buy");
  for(const grip of [null,"",42,"x".repeat(81)])assert.throws(()=>send(cook,"wind",grip),{status:400});
  const grip="x".repeat(80);
  send(cook,"wind",grip);
  t.mock.timers.tick(1999);
  assert.throws(()=>send(cook,"set",grip,5),/at least two seconds/);
  t.mock.timers.tick(1);
  for(const seconds of [undefined,null,-1,0,1.25,"20",3601])
    assert.throws(()=>send(cook,"set",grip,seconds),{status:400});
  assert.equal(view(owner).eggTimer.dueAt,null);
  const end=send(cook,"set",grip,1).dueAt;
  assert.equal(end,Date.now()+1000);
  t.mock.timers.tick(999);
  assert.throws(()=>send(owner,"wind","replacement"),{status:409});
  t.mock.timers.tick(1);
  assert.equal(view().eggTimer.dueAt,end);
  assert.equal(send(owner,"wind","replacement").worker,owner.characterId);
  t.mock.timers.tick(2000);
  send(owner,"set","replacement",1);
  t.mock.timers.tick(5999);
  assert.ok(view().eggTimer,"the alarm is visible for five seconds");
  t.mock.timers.tick(1);
  assert.equal(view().eggTimer,null);
  assert.throws(()=>send(owner,"clear","replacement"),{status:409});
});

test("abandoned grips expire or release on clock-out, running countdowns survive",t=>{
  const {live,shiftId,owner,cook,manager,supply,send,view}=kitchen(t);
  supply(owner,"buy");
  send(cook,"wind","stuck");
  t.mock.timers.tick(29999);
  assert.throws(()=>send(manager,"wind","b"),{status:409});
  t.mock.timers.tick(1);
  assert.equal(view().eggTimer,null);
  send(manager,"wind","b");
  live.leave(manager,shiftId);
  assert.equal(view().eggTimer,null);
  assert.throws(()=>send(manager,"wind","c"),{status:403});
  send(cook,"wind","d");
  t.mock.timers.tick(2000);
  const due=send(cook,"set","d",120).dueAt;
  live.leave(cook,shiftId);
  assert.equal(view(owner).eggTimer.dueAt,due);
});

test("visitors can neither read nor change the staff timer",t=>{
  const {live,shiftId,owner,cook,manager,hire,supply,view,send}=kitchen(t);
  const guest=hire("AriGuest","server");
  supply(owner,"timer");
  t.mock.timers.tick(PREP_MS);
  for(const staff of [owner,cook,manager])live.heartbeat(staff,shiftId);
  live.tick();
  live.join(guest,shiftId,{kind:"guest",partySize:1});
  send(cook,"wind","private");
  t.mock.timers.tick(2000);
  assert.equal(view(guest).eggTimer,undefined);
  for(const action of ["wind","set","clear"])assert.throws(()=>send(guest,action,"private",5),{status:403});
  assert.equal(view(cook).eggTimer.dueAt,null);
  send(cook,"set","private",30);
  assert.equal(view(guest).eggTimer,undefined);
  assert.throws(()=>send(guest,"clear","private"),{status:403});
});

test("a functioning premium range supplies the shared dial without a second purchase",t=>{
  const {db,house,owner,cook,supply,send,view}=kitchen(t);
  const range=[...registry.furnitureById.values()].find(d=>d.burners && d.tier==="premium");
  assert.ok(range);
  const row=db.prepare("SELECT id FROM object_instances WHERE restaurant_id=? AND definition_id='range'").get(house.id);
  db.prepare("UPDATE object_instances SET definition_id=? WHERE id=?").run(range.id,row.id);
  assert.equal(view().kitchen.timerSource,"built-in");
  assert.throws(()=>supply(owner,"buy"),{status:409});
  send(cook,"wind","built-in");
  send(cook,"clear","built-in");
  db.prepare("UPDATE object_instances SET state='broken' WHERE id=?").run(row.id);
  assert.equal(view().kitchen.timerSource,null);
  assert.throws(()=>send(cook,"wind","offline"),{status:409});
  assert.equal(supply(owner,"timer").timerSource,"house");
});
