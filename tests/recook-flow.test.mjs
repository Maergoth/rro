import test from "node:test";
import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {foundRestaurant} from "../dist/server/layout-service.js";
import {orderTotals} from "../dist/server/guest-experience.js";
import {setMenu} from "../dist/server/menu.js";
import {availableMains} from "../dist/server/protein-stock.js";
import {ServiceAfterPrep} from "./serving.mjs";
import {visualAnswer} from "./visual-inputs.mjs";

const registry=loadContent();
const heat="cook-heat-control",inspect="chef-plate-inspection",serve="server-delivery-seat-match";

function kitchen(t){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  const db=createDatabase(":memory:",registry);
  const live=new ServiceAfterPrep(db,registry,10,5,false,true);
  t.after(()=>{live.stop();db.close();});
  const player=username=>signup(db,registry,{username,displayName:username,
    email:username+"@example.invalid",password:"Meals4All!"}).account;
  const server=player("Runner"),cook=player("LineCook");
  const regionId="us-mid-atlantic";
  const {id}=foundRestaurant(db,registry,server,{name:"Two Burgers",regionId,finance:true});
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
    .run(randomUUID(),cook.characterId,id,regionId,"cook",Date.now());
  setMenu(db,id,server.characterId,{mains:["house"],drinks:["soda"],bulk:true});
  const roll=t.mock.method(Math,"random",()=>0);
  const shiftId=live.openShift(id,server).id;
  roll.mock.restore();
  live.join(server,shiftId,{kind:"employee",roleId:"server"});
  live.join(cook,shiftId,{kind:"employee",roleId:"cook"});
  const snapshot=()=>live.snapshot(shiftId);
  const party=snapshot().parties[0].id;
  assert.equal(snapshot().parties[0].order.quantity,2);
  db.prepare("UPDATE parties SET special_guest='regular',traits_json='[]' WHERE id=?").run(party);
  for(const seat of [1,2])db.prepare("INSERT OR REPLACE INTO guest_standards(party_id,seat,standards,attention_roll) VALUES(?,?,?,99)")
    .run(party,seat,seat===2?100:0);
  const stock=()=>db.prepare("SELECT SUM(portions) n FROM protein_lots WHERE restaurant_id=? AND protein='patty'").get(id).n;
  const reviews=()=>db.prepare("SELECT count(*) n FROM restaurant_reviews WHERE party_id=?").get(party).n;
  const pass=()=>live.view(snapshot(),server.characterId).pass.filter(o=>o.partyId===party);
  const tasks=()=>snapshot().tasks.filter(o=>o.partyId===party);
  const send=(who,type,payload,id=randomUUID())=>live.handleCommand(who,{id,type,payload,shiftId});
  const claim=(who,task)=>send(who,"task.claim",{taskId:task.id,visual:true});
  const context=id=>JSON.parse(db.prepare("SELECT context_json FROM service_tasks WHERE id=?").get(id).context_json);
  function play(activity){
    const task=tasks().find(row=>row.activityId===activity);
    assert.ok(task,"Missing "+activity+" among "+tasks().map(x=>x.activityId));
    const who=task.ownerRoleId==="cook"?cook:server;
    claim(who,task);
    let result;
    for(let phase=0;phase<task.phaseCount;phase++){
      const {challenge}=tasks().find(row=>row.id===task.id);
      if(challenge.kind==="pour")t.mock.timers.tick(challenge.target);
      const id=randomUUID(),payload={taskId:task.id,phase,inputs:visualAnswer(challenge)};
      result=send(who,"task.action",payload,id);
      assert.equal(result.success,true);
      if(activity===serve && result.completed)assert.deepEqual(send(who,"task.action",payload,id),result);
    }
    return result;
  }
  function fire(){
    const orders=tasks().filter(r=>r.activityId===heat);
    assert.ok(orders.length);
    // Independent cooks start at the same instant so only the diner differs.
    const pans=orders.map((job,i)=>{
      const who=i?server:cook;
      const {challenge}=claim(who,job);
      const payload={taskId:job.id,phase:0};
      const id=randomUUID(),pan=send(who,"kitchen.start",payload,id);
      assert.deepEqual(send(who,"kitchen.start",payload,id),pan);
      return {who,payload,ms:Math.ceil(challenge.target*pan.panScale)};
    });
    if(pans.length===2)assert.equal(pans[0].ms,pans[1].ms);
    t.mock.timers.tick(pans[0].ms);
    for(const {who,payload} of pans)assert.equal(send(who,"kitchen.turn",{...payload,rotation:90}).completed,true);
    return orders.map(o=>context(o.id));
  }
  const free=()=>availableMains(db,id,shiftId,true).get("house");
  return {db,live,id,shiftId,party,stock,free,reviews,pass,tasks,play,fire,context};
}

function openTable(play){
  for(const activity of ["host-busser-arrival-dialogue","server-contextual-greeting","server-beverage-discovery",
    "server-seat-order","cook-knife-prep"])play(activity);
}

function settle(t,play,live){
  t.mock.timers.tick(8000);
  live.tick();
  play("server-two-bite-check");
  t.mock.timers.tick(12000);
  live.tick();
  play("server-dessert-check-read");
  play("server-split-payment");
  play("host-busser-reset-sequence");
}

test("ordinary and demanding guests keep good burgers after 17s, with a lamp deduction and no stock churn",t=>{
  const {db,live,party,stock,reviews,pass,tasks,play,fire}=kitchen(t);
  db.prepare("UPDATE guest_standards SET standards=CASE seat WHEN 1 THEN 50 ELSE 92 END WHERE party_id=?").run(party);
  const before=stock();
  openTable(play);
  fire();
  const assessment=play(inspect).assessment;
  assert.ok(assessment.plates.every(p=>p>=75));
  t.mock.timers.tick(17000);
  const served=play(serve);
  assert.ok(served.lampLoss>0);
  assert.equal(served.returnedPlates,0);
  assert.equal(served.unavailablePlates,0);
  assert.equal(stock(),before-2);
  assert.deepEqual(pass(),[]);
  assert.ok(!tasks().some(t=>t.context.recook));
  settle(t,play,live);
  assert.equal(reviews(),1);
});

test("a poorly made plate is less likely to survive the same delay than a good one at the same table",t=>{
  const {db,party,play,fire,tasks,context}=kitchen(t);
  db.prepare("UPDATE guest_standards SET standards=92 WHERE party_id=?").run(party);
  openTable(play);
  fire();
  // Hold guest, cook duration and plating constant. Only pan two failed.
  db.prepare(`UPDATE service_tasks SET score_total=action_count*CASE json_extract(context_json,'$.plate') WHEN 1 THEN 100 ELSE 5 END
    WHERE party_id=? AND activity_id=?`).run(party,heat);
  play(inspect);
  db.prepare("UPDATE service_tasks SET score_total=action_count*85 WHERE party_id=? AND activity_id=?").run(party,inspect);
  t.mock.timers.tick(21000);
  const served=play(serve);
  assert.equal(served.returnedPlates,1);
  assert.deepEqual(context(tasks()[0].id).replacing,[2]);
});

for(const coolAgain of [false,true])test("a maximum-standards seat sends back only its burger and the replacement "+(coolAgain?"cannot loop":"is accepted fresh"),t=>{
  const {db,live,shiftId,party,stock,free,reviews,pass,tasks,play,fire,context}=kitchen(t);
  const start=stock();
  openTable(play);
  const original=fire();
  assert.equal(original.length,2);
  assert.equal(original[0].originalCookMs,original[1].originalCookMs);
  assert.equal(stock(),start-2);
  play(inspect);
  const available=free();
  t.mock.timers.tick(17000);
  const first=play(serve);
  assert.equal(first.returnedPlates,1);
  assert.equal(first.unavailablePlates,0);
  assert.ok(first.lampLoss>0);
  assert.equal(first.mealLateSeconds,0);
  assert.deepEqual(pass(),[]);
  assert.equal(reviews(),0);
  assert.equal(stock(),start-2);
  assert.equal(free(),available-1);
  const [retry]=tasks();
  const repeat=context(retry.id);
  assert.equal(repeat.recook,true);
  assert.deepEqual(repeat.replacing,[2]);
  assert.equal(repeat.quantity,1);
  assert.equal(repeat.orderedAt,original[0].orderedAt);
  if(retry.activityId==="cook-knife-prep")play(retry.activityId);
  assert.equal(fire().length,1);
  assert.equal(stock(),start-3);
  assert.equal(free(),available-1);
  assert.equal(pass()[0].oldestReadyAt,Date.now());
  assert.equal(pass()[0].quantity,1);
  assert.equal(pass()[0].recook,true);
  play(inspect);
  if(coolAgain)t.mock.timers.tick(17000);
  const last=play(serve);
  assert.equal(last.returnedPlates,0);
  assert.equal(last.unavailablePlates,Number(coolAgain));
  assert.equal(last.lampLoss>0,coolAgain);
  assert.equal(last.mealLateSeconds,Math.max(0,Math.floor((Date.now()-repeat.orderedAt-45000)/1000)));
  assert.deepEqual(pass(),[]);
  assert.equal(reviews(),0);
  settle(t,play,live);
  assert.equal(reviews(),1);
  assert.equal(stock(),start-3);
  assert.deepEqual(tasks(),[]);
  assert.equal(orderTotals(db,shiftId).sales,800);
  assert.equal(db.prepare("SELECT count(*) n FROM service_tasks WHERE party_id=? AND activity_id=?").get(party,heat).n,3);
});

test("a late order served fresh affects the guest without losing lamp quality",t=>{
  const {db,play,fire,tasks}=kitchen(t);
  openTable(play);
  t.mock.timers.tick(45000);
  const [first]=fire();
  play(inspect);
  const delivery=tasks().find(t=>t.activityId===serve);
  const result=play(serve);
  assert.equal(result.lampLoss,0);
  assert.equal(result.returnedPlates,0);
  assert.equal(result.mealLateSeconds,Math.floor((Date.now()-first.orderedAt-45000)/1000));
  assert.ok(result.mealLateSeconds>0);
  const evidence=db.prepare("SELECT delta,fact FROM review_evidence WHERE source_task_id=?").all(delivery.id);
  assert.equal(evidence.length,1);
  assert.ok(evidence[0].delta<0);
  assert.ok(evidence[0].fact.includes(result.mealLateSeconds+"s late"));
});

test("a return never diverts a patty promised to the next table",t=>{
  const {db,live,id,stock,free,reviews,play,fire}=kitchen(t);
  openTable(play);
  fire();
  play(inspect);
  const promised=stock()-free();
  assert.ok(promised>0);
  db.prepare("UPDATE protein_lots SET portions=? WHERE restaurant_id=? AND protein='patty'").run(promised,id);
  assert.equal(free(),0);
  t.mock.timers.tick(17000);
  const result=play(serve);
  assert.equal(result.returnedPlates,0);
  assert.equal(result.unavailablePlates,1);
  assert.equal(stock(),promised);
  settle(t,play,live);
  assert.equal(reviews(),1);
});

test("an extra burger has its own clock, keeps it through a return and closes on the original bill",t=>{
  const {db,live,party,shiftId,stock,reviews,pass,tasks,play,fire,context}=kitchen(t);
  const start=stock();
  db.prepare(`UPDATE parties SET traits_json='["high-touch"]' WHERE id=?`).run(party);
  db.prepare("UPDATE guest_standards SET standards=100 WHERE party_id=?").run(party);
  openTable(play);
  const [initial]=fire();
  play(inspect);
  assert.equal(play(serve).returnedPlates,0);
  const call=tasks().find(o=>o.context.reorderStage==="call");
  assert.ok(call);
  db.prepare(`UPDATE service_tasks SET context_json=json_set(json_remove(context_json,'$.senseSalt'),'$.senseRoll',0)
    WHERE id=?`).run(call.id);
  t.mock.timers.tick(4000);
  play("server-seat-order");
  if(tasks().some(o=>o.activityId==="cook-knife-prep"))play("cook-knife-prep");
  const [extra]=fire();
  assert.ok(extra.orderedAt>initial.orderedAt);
  assert.ok(extra.orderedAt>extra.calledAt);
  play(inspect);
  t.mock.timers.tick(17000);
  assert.equal(play(serve).returnedPlates,1);
  assert.deepEqual(pass(),[]);
  const pending=tasks().find(o=>o.context.recook);
  assert.ok(pending);
  assert.equal(context(pending.id).calledAt,extra.calledAt);
  if(pending.activityId==="cook-knife-prep")play(pending.activityId);
  const [remade]=fire();
  assert.equal(remade.orderedAt,extra.orderedAt);
  assert.equal(pass()[0].recook,true);
  play(inspect);
  assert.equal(play(serve).returnedPlates,0);
  assert.equal(stock(),start-4);
  assert.deepEqual(pass(),[]);
  settle(t,play,live);
  assert.equal(reviews(),1);
  assert.equal(orderTotals(db,shiftId).sales,1600);
});
