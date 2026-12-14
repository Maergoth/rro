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
import {regionalMarket} from "../dist/server/market.js";
import {PREP_MS} from "../dist/server/shift-prep.js";
import {visualAnswer} from "./visual-inputs.mjs";

const registry=loadContent(),regionId="us-mid-atlantic",hour=3_600_000;
function room(t,persistent=false){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,14,15,0,1)});
  const dir=persistent?mkdtempSync(join(tmpdir(),"rro-visit-")):null;
  const file=dir?join(dir,"world.sqlite"):":memory:";
  const f={};
  const start=()=>{
    f.db=createDatabase(file,registry);
    f.live=new LiveService(f.db,registry,1,1,false,true);
  };
  start();
  t.after(()=>{f.live.stop();f.db.close();if(dir)rmSync(dir,{recursive:true,force:true});});
  const {db,live}=f;
  const person=username=>signup(db,registry,{username,email:username+"@example.invalid",displayName:username,password:"AcrossTown!234"}).account;
  const server=person("Maya"),visitor=person("Paul");
  const home=foundRestaurant(db,registry,server,{name:"Late Lunch",regionId,finance:true}).id;
  db.prepare("UPDATE restaurants SET npc_staff=0 WHERE id=?").run(home);
  db.prepare(`INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at)
    SELECT ?,?,id,region_id,'server',? FROM restaurants WHERE is_npc=1 AND region_id=? LIMIT 1`)
    .run(randomUUID(),visitor.characterId,Date.now(),regionId);
  const shift=live.openShift(home,server,1,3).id;
  for(const protein of ["patty","steak","medallion"])
    db.prepare("INSERT INTO protein_lots(restaurant_id,protein,thickness,portions,unit_cents) VALUES(?,?,0,200,0)").run(home,protein);
  live.join(server,shift,{kind:"employee",roleId:"server"});
  t.mock.timers.tick(PREP_MS);
  live.advancePrep(Date.now());
  const npc=live.snapshot(shift).parties[0];
  assert.equal(npc.admittedAt,Date.now());
  db.prepare("UPDATE parties SET special_guest='regular' WHERE id=?").run(npc.id);
  const task=id=>f.db.prepare("SELECT * FROM service_tasks WHERE id=?").get(id);
  const party=id=>f.db.prepare("SELECT * FROM parties WHERE id=?").get(id);
  const cash=actor=>f.db.prepare("SELECT cash_cents AS n FROM characters WHERE id=?").get(actor.characterId).n;
  const count=(table,id)=>f.db.prepare("SELECT COUNT(*) n FROM "+table+" WHERE party_id=?").get(id).n;
  const send=(who,type,payload)=>f.live.handleCommand(who,{id:randomUUID(),type,shiftId:shift,payload});
  const restart=()=>{f.db.close();start();f.live.start(false);};
  return Object.assign(f,{home,server,visitor,shift,npc,task,party,cash,count,send,restart});
}

test("an hour starts at admission, permits no last-second reorder extension and releases a visitor's seat",t=>{
  const {db,live,shift,npc,server,visitor,send,party,cash,count,task}=room(t);
  t.mock.timers.tick(15000);
  const visit=()=>live.join(visitor,shift,{kind:"guest",partySize:1}).partyId;
  const id=visit(),at=Date.now();
  // A diner is eating while the next table is still waiting for attention.
  db.prepare("UPDATE parties SET state='dining',service_phase='server-two-bite-check',unbussed_covers=1 WHERE id=?").run(id);
  db.prepare("UPDATE service_tasks SET state='dining',created_at=? WHERE party_id=?").run(at+hour+60000,id);
  const request=()=>send(visitor,"guest.reorder",{main:"house",quantity:1});
  const active=()=>live.snapshot(shift).parties.map(p=>p.id);
  db.prepare("UPDATE service_shifts SET seating_limit=3 WHERE id=?").run(shift);
  t.mock.timers.tick(hour-1);
  assert.equal(visit(),id,"reconnect keeps the admission timestamp");
  assert.equal(party(npc.id).state,"walked-out");
  assert.equal(count("restaurant_reviews",npc.id),0);
  assert.ok(active().includes(id));
  const before=cash(visitor),order=request();
  assert.equal(cash(visitor),before-order.costCents);
  assert.equal(party(id).created_at,at);
  t.mock.timers.tick(1);
  assert.throws(request,{status:403},"no command after the deadline, even before the next tick");
  assert.equal(cash(visitor),before-order.costCents);
  assert.equal(task(order.taskId).state,"expired");
  assert.equal(party(id).state,"walked-out");
  assert.equal(party(id).departed_at,null);
  assert.equal(party(id).unbussed_covers,0);
  assert.equal(live.settlementPreview(shift).balance.covers,0);
  assert.equal(count("restaurant_reviews",id),0);
  assert.equal(count("server_tips",id),0);
  assert.equal(db.prepare("SELECT left_at FROM shift_presences WHERE character_id=?").get(visitor.characterId).left_at,at+hour);
  assert.ok(live.snapshot(shift).presences.some(p=>p.characterId===server.characterId));
  assert.equal(live.snapshot(shift).cleanup.dishes,2);
  assert.equal(active().length,0);
  assert.ok(regionalMarket(db,registry,regionId).places.find(p=>p.shift===shift).eligible);
  assert.doesNotThrow(()=>live.leave(visitor,shift),"the Leave button works after automatic release");
  assert.notEqual(visit(),id,"a later visit is a new table");
  assert.equal(live.snapshot(shift).cleanup.dishes,2);
});

test("late delivery of a paid visitor's receipt releases the seat without evicting a visitor who switched to work",t=>{
  const {db,live,visitor,shift,npc,home,count,party}=room(t);
  const id=live.join(visitor,shift,{kind:"guest",partySize:1}).partyId;
  const server=signup(db,registry,{username:"Troy",displayName:"Troy",email:"troy@example.invalid",password:"ServerHere!77"}).account;
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
    .run(randomUUID(),server.characterId,home,regionId,"server",Date.now());
  const employee=live.join(server,shift,{kind:"guest",partySize:1}).partyId;
  live.join(server,shift,{kind:"employee",roleId:"server"});
  const paid=live.createTask(shift,"server-split-payment",id,null,{menuId:"house"});
  db.prepare("UPDATE service_tasks SET state='completed',score_total=88,action_count=1,completed_at=? WHERE id=?").run(Date.now(),paid);
  db.prepare("UPDATE parties SET state='dining',service_phase='host-busser-reset-sequence' WHERE id=?").run(id);
  t.mock.timers.tick(hour+4500);
  live.heartbeat(server,shift);
  live.tick();
  const snapshot=live.snapshot(shift);
  assert.equal(party(id).departed_at,npc.admittedAt+hour);
  assert.equal(party(employee).state,"walked-out");
  assert.equal(count("restaurant_reviews",id),1);
  assert.equal(snapshot.visitorReviews[0].partyId,id);
  assert.ok(!snapshot.presences.some(p=>p.characterId===visitor.characterId));
  assert.ok(snapshot.presences.some(p=>p.characterId===server.characterId && p.kind==="employee"));
  live.leave(visitor,shift);
  assert.equal(live.settlementPreview(shift).balance.covers,1);
});

for(const paid of [false,true])test(paid?"paid check survives the limit with a single tip and review":
  "a claimed payment is not a paid check and only the delivered plates need bussing",t=>{
  const {db,live,server,shift,npc,party,task,count,cash,send}=room(t);
  const id=npc.id;
  db.prepare("UPDATE service_tasks SET state='expired' WHERE party_id=?").run(id);
  db.prepare("UPDATE parties SET state='dining',service_phase='server-split-payment',unbussed_covers=2 WHERE id=?").run(id);
  // The employee who took the first drink order owns this check.
  const order=live.createTask(shift,"server-contextual-greeting",id,null,{menuId:"house"});
  db.prepare("UPDATE service_tasks SET state='completed',action_count=2,score_total=190,history_json=? WHERE id=?")
    .run(JSON.stringify([{characterId:server.characterId},{characterId:server.characterId}]),order);
  const amount=()=>live.settlementPreview(shift).balance.covers;
  const claim=taskId=>send(server,"task.claim",{taskId,visual:true});
  const payment=live.createTask(shift,"server-split-payment",id,null,{menuId:"house"});
  const step=claim(payment);
  let unfinished=payment;
  if(paid){
    const receipt=send(server,"task.action",{taskId:payment,phase:0,inputs:visualAnswer(step.challenge)});
    assert.equal(receipt.completed,true);
    unfinished=live.snapshot(shift).tasks.find(t=>t.partyId===id && t.activityId==="host-busser-reset-sequence").id;
    claim(unfinished);
  }
  assert.equal(amount(),0);
  const before=cash(server);
  t.mock.timers.tick(hour-1);
  live.heartbeat(server,shift);
  live.tick();
  assert.equal(task(unfinished).state,"claimed");
  t.mock.timers.tick(1);
  for(let repeat=0;repeat<2;repeat++){
    live.tick();
    assert.equal(task(unfinished).state,"expired");
    assert.equal(task(unfinished).claimed_by_character_id,null);
    assert.equal(party(id).state,paid?"departed":"walked-out");
    assert.equal(party(id).departed_at,paid?npc.admittedAt+hour:null);
    assert.equal(count("restaurant_reviews",id),Number(paid));
    assert.equal(count("server_tips",id),Number(paid));
    const tip=db.prepare("SELECT tip_cents n FROM server_tips WHERE party_id=?").get(id)?.n??0;
    assert.equal(tip>0,paid);
    assert.equal(cash(server),before,"tips stay pending until clock-out");
    assert.equal(amount(),paid?2:0);
    assert.equal(live.snapshot(shift).cleanup.dishes,4);
    assert.throws(()=>claim(unfinished),{status:404});
  }
});

test("restart after a missed deadline clears human and NPC pans and deferred drinks without generating XP or sales",t=>{
  const f=room(t,true),{server,shift,npc,task,party,count,cash}=f;
  const hot=[];
  for(const slot of [1,2]){
    const id=f.live.createTask(shift,"cook-heat-control",npc.id,null,{
      panAt:Date.now(),panLabel:"Heat",burner:slot,visual:true,visualStartedAt:Date.now(),npcPan:slot===2,
    });
    f.db.prepare("UPDATE service_tasks SET state='claimed',claimed_by_character_id=? WHERE id=?")
      .run(slot===1?server.characterId:null,id);
    hot.push(id);
  }
  const drink=f.live.createTask(shift,"server-beverage-discovery",npc.id,null,{});
  f.db.prepare("UPDATE service_tasks SET state='deferred' WHERE id=?").run(drink);
  const before=cash(server),xp=()=>f.db.prepare("SELECT xp FROM characters WHERE id=?").get(server.characterId).xp;
  const prior=xp();
  assert.equal(f.live.snapshot(shift).kitchen.occupied,2);
  t.mock.timers.tick(hour+48000);
  for(let repeat=0;repeat<2;repeat++){
    f.restart();
    assert.equal(party(npc.id).state,"walked-out");
    const state=f.live.snapshot(shift);
    assert.equal(state.kitchen.occupied,0);
    assert.equal(state.cleanup.pans,2);
    assert.equal(state.cleanup.dishes,2);
    assert.equal(count("restaurant_reviews",npc.id),0);
    assert.equal(f.live.settlementPreview(shift).balance.covers,0);
    assert.equal(cash(server),before);
    assert.equal(xp(),prior);
    assert.equal(task(drink).state,"expired");
    for(const id of hot){
      const row=task(id),context=JSON.parse(row.context_json);
      assert.equal(row.updated_at,npc.admittedAt+hour);
      assert.equal(row.state,"expired");
      assert.equal(row.claimed_by_character_id,null);
      for(const key of ["panAt","burner","npcPan"])assert.ok(!(key in context));
    }
    f.live.stop();
  }
});
