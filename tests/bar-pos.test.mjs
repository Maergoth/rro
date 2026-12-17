import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import test from "node:test";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {getFurnitureEffects} from "../dist/server/layout-service.js";
import {LiveService} from "../dist/server/live-service.js";
import {PREP_MS} from "../dist/server/shift-prep.js";
import {barRecipe} from "../dist/server/bar-stock.js";
import {allAdults} from "../dist/server/bar-service.js";
import {visualChallenge,groupedChecks,judgeStep} from "../dist/server/visual-tasks.js";
import {refreshPayment} from "../dist/server/pos-checks.js";
import {checkbackNeeds} from "../dist/server/checkback.js";
import {visualAnswer} from "./visual-inputs.mjs";

function setup(t,primary=false){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  const reg=loadContent(),house="rr-harbor-light";
  const db=createDatabase(":memory:",reg),live=LiveService.career(db,reg);
  t.after(()=>{live.stop();db.close()});
  const {account}=signup(db,reg,{username:"Waiter",displayName:"Waiter",email:"waiter@test.invalid",password:randomUUID()});
  const worker=account.characterId;
  db.prepare(`INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at)
    SELECT ?,?,id,region_id,'server',? FROM restaurants WHERE id=?`).run(randomUUID(),worker,Date.now(),house);
  const shift=live.openShift(house,account).id;
  live.join(account,shift,{kind:"employee",roleId:"server"});
  const limit=db.prepare("UPDATE service_shifts SET seating_limit=? WHERE id=?");
  limit.run(0,shift);
  t.mock.timers.tick(PREP_MS);
  live.heartbeat(account,shift);
  live.advancePrep(Date.now());
  limit.run(8,shift);
  let party;
  for(let i=0;i<20;i++){
    party=live.createParty(shift,"npc",null,2,.1);
    if(party && (!primary || allAdults(party,2)))break;
  }
  assert.ok(party);
  if(primary){
    assert.ok(allAdults(party,2));
    db.prepare(`UPDATE party_orders SET drink_id='sunset',offered_drinks_json='["soda","sunset"]',
      guest_voice=json_set(guest_voice,'$.board.variations.sunset','island','$.board.variations.soda','soda')
      WHERE party_id=?`).run(party);
  }
  const host=db.prepare("SELECT * FROM service_tasks WHERE party_id=? AND activity_id='host-busser-arrival-dialogue'").get(party);
  live.finishNpcWork(host,house,getFurnitureEffects(db,reg,house),5);
  const view=()=>live.view(live.snapshot(shift),worker);
  const {layout}=view();
  const objectId=layout.objects.find(o=>o.definitionId==="pos-terminal").id;
  const spot=layout.interactionPoints[objectId][0];
  const go=point=>db.prepare("UPDATE shift_presences SET position_x=?,position_y=? WHERE service_shift_id=? AND character_id=?")
    .run(point.x,point.y,shift,worker);
  const action=(type,payload)=>live.handleCommand(account,{id:randomUUID(),shiftId:shift,type,payload});
  go(spot);
  return {db,house,party,worker,account,shift,view,live,go,spot,objectId,action};
}

test("a server can add a round to an NPC-started check mid-meal and see its seat, price and original time",t=>{
  const {db,party,shift,view,live,objectId,action}=setup(t);
  const check=()=>view().posChecks.find(c=>c.partyId===party);
  assert.equal(check(),undefined);
  db.prepare("UPDATE service_tasks SET state='completed',completed_at=?,history_json='[]' WHERE party_id=? AND activity_id='server-contextual-greeting'")
    .run(Date.now(),party);
  db.prepare("UPDATE parties SET state='dining',service_phase='server-two-bite-check' WHERE id=?").run(party);
  const bill=check();
  assert.ok(bill.canOrderBar);
  const item=view().bar.menu.find(r=>!r.alcoholic && r.frozen);
  const placed=Date.now();
  const send=()=>action("bar.order",{objectId,partyId:party,seat:2,drinkId:item.id,verified:false});
  const {ticketId}=send();
  t.mock.timers.tick(3500);
  const after=check();
  assert.equal(after.totalCents,bill.totalCents+item.priceCents);
  assert.ok(after.lines.some(line=>line.label===item.label && line.modifier==="Seat 2"));
  assert.ok(view().posHistory.some(row=>row.label===item.label && row.orderedAt===placed && row.modifier==="Seat 2"));
  assert.ok(view().bar.orders.some(row=>row.id===ticketId && row.status==="waiting"));
  assert.throws(send,/Deliver/);
  live.createTask(shift,"server-split-payment",party,null,{});
  assert.equal(check().canOrderBar,false);
  assert.throws(send,/open check/);
});

test("POS reserves mixers for earlier unmade orders and reevaluates stock on submission",t=>{
  const {db,party,house,view,objectId,action}=setup(t);
  db.prepare("UPDATE service_tasks SET state='completed',completed_at=? WHERE party_id=? AND activity_id='server-contextual-greeting'")
    .run(Date.now(),party);
  const drinkId="berry-shake",ingredient=barRecipe(drinkId).ingredients[0];
  const stock=db.prepare("UPDATE bar_stock SET loaded=?,reserve=? WHERE restaurant_id=? AND item=?");
  const available=()=>view().bar.menu.find(m=>m.id===drinkId).available;
  const send=seat=>action("bar.order",{partyId:party,seat,objectId,drinkId,verified:false});
  stock.run(0,0,house,ingredient.id);
  assert.equal(available(),false);
  assert.throws(()=>send(1),/sold out/);
  stock.run(ingredient.ml,0,house,ingredient.id);
  assert.equal(available(),true);
  send(1);
  assert.equal(available(),false);
  assert.throws(()=>send(2),/sold out/);
  stock.run(ingredient.ml,ingredient.ml,house,ingredient.id);
  assert.equal(available(),true);
  send(2);
});

test("seat splits put the extra glass on the right check and preserve every cent after a discount",t=>{
  const {db,party,shift,view,live,objectId,action}=setup(t);
  db.prepare("UPDATE service_tasks SET state='completed',completed_at=? WHERE party_id=? AND activity_id='server-contextual-greeting'")
    .run(Date.now(),party);
  const check=()=>view().posChecks.find(c=>c.partyId===party);
  const base=check().totalCents;
  const item=view().bar.menu.find(r=>!r.alcoholic && r.frozen);
  const {ticketId}=action("bar.order",{objectId,partyId:party,seat:2,drinkId:item.id,verified:false});
  const id=live.createTask(shift,"server-split-payment",party,null,{});
  const payment=()=>JSON.parse(db.prepare("SELECT context_json FROM service_tasks WHERE id=?").get(id).context_json);
  const expected=[Math.ceil(base/2),Math.floor(base/2)+item.priceCents];
  assert.deepEqual(payment().checkSeatCents,expected);
  const totalCents=check().totalCents;
  action("table.receipt",{objectId,partyId:party,action:"discount",percent:10,totalCents});
  const ctx=payment();
  assert.equal(ctx.checkCents,totalCents-Math.round(totalCents*.1));
  assert.equal(ctx.checkSeatCents.reduce((sum,n)=>sum+n),ctx.checkCents);
  ctx.checkSeatCents.forEach((n,i)=>assert.ok(Math.abs(n-expected[i]*ctx.checkCents/totalCents)<1));
  const plans=Array.from({length:20},(_,i)=>visualChallenge({id:"split"+i,activity_id:"server-split-payment",
    owner_role_id:"server",phase_index:0},ctx).service);
  assert.ok(plans.some(p=>!p.checks));
  assert.deepEqual(plans.find(p=>p.checks).checks,
    ctx.checkSeatCents.map((cents,i)=>({from:i+1,to:i+1,cents})));
  assert.deepEqual(groupedChecks(2000,4,[2],[300,1300,200,200]),
    [{from:1,to:2,cents:1600},{from:3,to:4,cents:400}]);
  // No withdrawn glass should survive as an individual seat charge.
  db.prepare("UPDATE bar_glasses SET status='void' WHERE id=?").run(ticketId);
  refreshPayment(db,party);
  assert.equal(payment().checkSeatCents,undefined);
  assert.equal(payment().checkCents,check().totalCents);
});

test("a two-bite visit follows live seats, empty glasses and real plates and freezes on claim",t=>{
  const {db,party,view,live,go,action,shift}=setup(t);
  const at=Date.now();
  const needs=()=>checkbackNeeds(db,shift,party,2,at);
  const add=(id,ctx,time=at,state="completed")=>db.prepare(`INSERT INTO service_tasks
      (id,service_shift_id,party_id,activity_id,owner_role_id,lane,priority,state,context_json,created_at,due_at,updated_at,completed_at)
      VALUES(?,?,?,'server-delivery-seat-match','server','now',100,?,?,?,?,?,?)`)
    .run(id,shift,party,state,JSON.stringify(ctx),time,time+60000,time,state==="completed"?time:null);
  add("soda",{drinkOnly:true,drinkId:"soda",drinkSeats:[1,2]},at-900000);
  add("fresh",{drinkOnly:true,drinkId:"water",drinkSeats:[2]});
  assert.deepEqual(needs().requests,[{seat:1,item:0}]);
  add("pending",{drinkOnly:true,refillSeat:0},at,"open");
  assert.deepEqual(needs().requests,[]);
  db.prepare("UPDATE service_tasks SET state='expired' WHERE id='pending'").run();
  db.prepare("UPDATE parties SET unbussed_covers=2 WHERE id=?").run(party);
  add("meal",{menuId:"house",quantity:2,seatPlan:{targets:[1,2]}});
  assert.deepEqual(needs().requests,[{seat:1,item:0},{seat:2,item:1}]);
  db.prepare("INSERT OR REPLACE INTO guest_restroom(party_id,seat,due_at,started_at) VALUES(?,0,?,?)").run(party,at,at);
  assert.deepEqual(needs().requests,[{seat:2,item:1}]);
  db.prepare("UPDATE service_tasks SET context_json=? WHERE id='meal'")
    .run(JSON.stringify({menuId:"special",quantity:2,orderSide:"salad"}));
  assert.deepEqual(needs().requests,[{seat:2,item:2}]);
  const taskId=live.createTask(shift,"server-two-bite-check",party,null,{menuId:"special"});
  const line=()=>view().tasks.find(t=>t.id===taskId);
  go(view().layout.interactionPoints[line().stop.objectId][0]);
  const {challenge}=action("task.claim",{taskId,visual:true});
  assert.deepEqual(challenge.service.seats,[2]);
  assert.deepEqual(challenge.sequence,[2]);
  db.prepare("DELETE FROM guest_restroom WHERE party_id=?").run(party);
  assert.equal(needs().requests.length,2);
  assert.deepEqual(line().challenge.sequence,[2]);
  assert.deepEqual(line().challenge.service.seats,[2]);
  db.prepare("UPDATE parties SET unbussed_covers=0 WHERE id=?").run(party);
  add("beer",{drinkOnly:true,drinkId:"lager",drinkSeats:[1]},at-800000);
  assert.deepEqual(needs(),{allAway:false,requests:[]});
  const quiet=visualChallenge({id:"quiet",activity_id:"server-two-bite-check",owner_role_id:"server",phase_index:0},
    {menuId:"special",partySize:2,checkback:needs()});
  assert.deepEqual(quiet.service.seats,[]);
  assert.equal(judgeStep(quiet,quiet.sequence,100,0).success,true);
  assert.throws(()=>judgeStep(quiet,[0],100,0),/Finish/);
  for(const i of [0,1])db.prepare("INSERT OR REPLACE INTO guest_restroom(party_id,seat,due_at,started_at) VALUES(?,?,?,?)")
    .run(party,i,at,at);
  assert.deepEqual(needs(),{allAway:true,requests:[]});
});

test("primary alcohol requires a server ID check before taking notes and never charges a mistyped item",t=>{
  const {db,party,worker,account,view,live,go,spot,action,shift}=setup(t,true);
  const line=()=>view().tasks.find(t=>t.partyId===party && t.activityId==="server-contextual-greeting");
  const taskId=line().id;
  go(view().layout.interactionPoints[line().stop.objectId][0]);
  t.mock.timers.tick(121_000);
  live.heartbeat(account,shift);
  const take=payload=>action("task.action",{taskId,phase:1,...payload});
  action("task.claim",{taskId,visual:true});
  assert.equal(line().challenge.conversation.part,"tone");
  assert.ok(!line().challenge.conversation.verifyIds);
  action("task.action",{taskId,phase:0,inputs:visualAnswer(line().challenge)});
  assert.equal(line().challenge.conversation.verifyIds,true);
  assert.throws(()=>take({deferOrder:true}),/Check IDs/);
  assert.ok(take({checkIds:true}).idsChecked);
  assert.ok(!line().challenge.conversation.verifyIds);
  assert.equal(view().bar.ids.filter(r=>r.partyId===party && r.allowed).length,2);
  assert.equal(db.prepare("SELECT count(*) n FROM bar_ids WHERE party_id=? AND checked_by=?").get(party,worker).n,2);
  const next=take({deferOrder:true});
  assert.equal(next.challenge.conversation.speaker.seat,2);
  assert.ok(take({phase:2,deferOrder:true}).deferredOrder);
  go(spot);
  action("task.claim",{taskId,visual:true});
  const c=line().challenge.conversation;
  assert.ok(!c.verifyIds);
  const wrong=c.menu.find(d=>d.id==="soda");
  const number=Number(view().parties.find(p=>p.id===party).tableLabel.slice(1));
  const result=take({courseLines:[1,2].map(seat=>({seat,inputs:[wrong.id,wrong.modifiers.length?0:-1,-1]})),tableNumber:number});
  assert.ok(result.completed);
  const bar=view().bar;
  assert.equal(bar.tickets.filter(t=>t.recipe.id==="island").length,2);
  const intended=c.menu.find(d=>d.id==="sunset");
  const bill=view().posChecks.find(check=>check.partyId===party);
  assert.ok(bill.lines.some(row=>row.label===intended.label));
  assert.ok(!bill.lines.some(row=>row.label===wrong.label));
});
