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
import {servedDrinks} from "../dist/server/service-pass.js";
import {openingDrinks} from "../dist/server/meal-sequence.js";
import {allAdults,npcMix} from "../dist/server/bar-service.js";
import {visualChallenge,groupedChecks,judgeStep} from "../dist/server/visual-tasks.js";
import {refreshPayment,paymentContext,changeCheck,paidBarSales,openChecks,posAdjustment,creditRefusedOrder} from "../dist/server/pos-checks.js";
import {checkbackNeeds} from "../dist/server/checkback.js";
import {inspectCards,visualAnswer} from "./visual-inputs.mjs";

test("a joined table can order a mixed round, correct one entry and credit just the missing wine",t=>{
  const slots=["lime","soda","orange","lime","lime","lime","orange","lime","lime"];
  const board={variations:{lime:"peach-tea",soda:"red-wine",orange:"banana-shake"},prices:{lime:250,soda:875,orange:525}};
  const {db,house,party,worker,account,shift,view,live,go,spot,action,reg}=setup(t,true,{slots,board});
  const table=view().parties.find(p=>p.id===party);
  assert.match(table.tableLabel,/\+/);
  const task=()=>view().tasks.find(t=>t.partyId===party && t.activityId==="server-contextual-greeting");
  const taskId=task().id;
  go(view().layout.interactionPoints[task().stop.objectId][0]);
  t.mock.timers.tick(121_000);
  live.heartbeat(account,shift);
  const take=(phase,payload)=>action("task.action",{taskId,phase,...payload});
  action("task.claim",{taskId,visual:true});
  take(0,{inputs:visualAnswer(task().challenge)});
  const start=Date.now();
  const courseLines=[];
  for(const [i,slot] of slots.entries()){
    const c=task().challenge.conversation;
    assert.equal(c.speaker.seat,i+1);
    const wanted=c.menu.find(r=>r.id===slot);
    assert.ok(c.line.toLowerCase().includes(wanted.label.toLowerCase()),c.line);
    assert.equal(!!c.verifyIds,i===1);
    if(c.verifyIds){
      assert.throws(()=>take(i+1,{deferOrder:true}),/Check IDs/);
      const result=inspectCards(decision=>take(i+1,{checkIds:true,...decision}));
      assert.equal(result.idResult.seat,i+1);
    }
    const row=i?wanted:c.menu.find(r=>r.id==="orange");
    courseLines.push({seat:i+1,inputs:[row.id,row.modifiers.length?0:-1,-1]});
    take(i+1,{deferOrder:true});
    t.mock.timers.tick(1500);
  }
  go(spot);
  action("task.claim",{taskId,visual:true});
  const tableNumber=Number(table.tableLabel.split("+")[0].slice(1));
  assert.throws(()=>take(1,{tableNumber,courseLines:courseLines.slice(1)}),/seat/);
  assert.equal(db.prepare("SELECT count(*) n FROM bar_glasses WHERE party_id=?").get(party).n,0);
  const receipt=take(1,{tableNumber,courseLines:courseLines.reverse()});
  assert.equal(receipt.guestMistake?.seat,1);
  assert.ok(receipt.courseSent);
  const history=JSON.parse(db.prepare("SELECT history_json FROM service_tasks WHERE id=?").get(taskId).history_json)
    .map(row=>row.order).filter(Boolean);
  assert.deepEqual(history.map(l=>l.slot),slots);
  assert.equal(history[0].enteredSlot,"orange");
  assert.ok(history.every(l=>l.takenBy===worker && l.enteredBy===worker && l.orderedAt===start));
  const read=()=>view().posChecks.find(c=>c.partyId===party);
  const bill=read();
  assert.equal(bill.lines.length,slots.length);
  assert.equal(bill.totalCents-bill.coverCents,6*250+875+2*525);
  const printed={action:"print",partyId:party,totalCents:bill.totalCents};
  for(let i=0;i<2;i++)changeCheck(db,shift,worker,printed,Date.now());
  const rows=db.prepare("SELECT * FROM bar_glasses WHERE party_id=? ORDER BY seat").all(party);
  assert.equal(rows.length,slots.length);
  assert.equal(new Set(rows.map(row=>row.source)).size,3);
  assert.deepEqual(rows.map(r=>JSON.parse(r.recipe).id),slots.map(s=>board.variations[s]));
  assert.ok(rows.every(r=>r.price===board.prices[slots[r.seat-1]] && r.ordered_at===start));
  const well=view().layout.objects.find(o=>o.definitionId==="bar-well").id;
  const effects=getFurnitureEffects(db,reg,house);
  const hasFood=()=>db.prepare("SELECT count(*) n FROM service_tasks WHERE party_id=? AND activity_id='server-seat-order'").get(party).n;
  for(const {id,seat} of rows){
    if(seat===2)continue;
    npcMix(db,shift,house,"npc:bar",8,{id,well},Date.now(),(p,c)=>live.barTray(shift,p,c));
    const tray=db.prepare("SELECT t.* FROM bar_glasses b JOIN service_tasks t ON t.id=b.tray WHERE b.id=?").get(id);
    assert.ok(tray,"A glass should be ready for seat "+seat);
    live.finishNpcWork(tray,house,effects,5);
    assert.equal(hasFood(),0);
  }
  const served=()=>servedDrinks(db,shift,party).get(party).map(g=>g?.id??null);
  assert.deepEqual(served(),slots.map((s,i)=>i===1?null:board.variations[s]));
  const time=start+30*60_000;
  t.mock.timers.tick(time-Date.now());
  live.expireVisits(time,shift);
  live.expireVisits(time,shift);
  const adjusted=read();
  assert.equal(adjusted.totalCents,bill.totalCents-875);
  assert.equal(adjusted.printedAt,null);
  assert.deepEqual(adjusted.lines.filter(l=>l.refunded).map(l=>l.seat),[2]);
  const shares=paymentContext(db,party).checkSeatCents;
  assert.equal(shares[0]-shares[1],250);
  assert.equal(shares[2]-shares[1],525);
  assert.equal(shares.reduce((a,b)=>a+b),adjusted.totalCents);
  assert.equal(hasFood(),1);
  assert.equal(served()[1],null);
});

test("a companion may request wine only within their own age and spending limits",()=>{
  const menu={drinks:["soda","lime","orange"],variations:{soda:"red-wine",orange:"banana-shake",lime:"peach-tea"},
    drinkChoices:[{id:"soda",weight:20,cents:600},{id:"lime",weight:3,cents:100},{id:"orange",weight:6,cents:700}]};
  const draw=id=>openingDrinks(id,menu,"lime",4,650,seat=>seat!==2);
  const rounds=Array.from({length:50},(_,i)=>draw("p"+i));
  assert.deepEqual(draw("p0"),rounds[0]);
  assert.ok(rounds.every(([a,b,...others])=>a==="lime" && b==="lime" && !others.includes("orange")));
  assert.ok(rounds.some(slots=>slots.includes("soda")));
});
test("a fountain refill stays at its original seat with the temperature from the frozen board",t=>{
  const slots=["lime","soda"],board={variations:{soda:"black-tea",lime:"berry-shake"},prices:{lime:475,soda:135}};
  const {db,house,party,shift,live,view,reg}=setup(t,false,{slots,board});
  const effects=getFurnitureEffects(db,reg,house);
  const open=activity=>db.prepare("SELECT * FROM service_tasks WHERE party_id=? AND activity_id=? AND state='open' ORDER BY rowid").all(party,activity);
  const finish=row=>live.finishNpcWork(row,house,effects,6);
  const state=row=>JSON.parse(row.context_json);
  const bar=()=>db.prepare("SELECT * FROM bar_glasses WHERE party_id=?").all(party);
  const pour="server-beverage-discovery",delivery="server-delivery-seat-match";
  t.mock.timers.tick(121_000);
  finish(open("server-contextual-greeting")[0]);
  const requests=open(pour);
  assert.equal(requests.length,2);
  const tea=requests.find(r=>!state(r).barRound);
  assert.deepEqual(state(tea).drinkSeats,[2]);
  assert.equal(state(tea).orderCents,135);
  assert.equal(bar().length,1);
  assert.equal(bar()[0].seat,1);
  finish(tea);
  const tray=open(delivery)[0];
  assert.equal(state(tray).drinkTray,1);
  assert.deepEqual(state(tray).seatPlan.targets,[2]);
  finish(tray);
  const glasses=()=>servedDrinks(db,shift,party).get(party);
  assert.equal(glasses()[0],null);
  assert.equal(glasses()[1].id,"black-tea");
  assert.equal(open("server-seat-order").length,0);
  const well=view().layout.objects.find(o=>o.definitionId==="bar-well").id;
  npcMix(db,shift,house,"npc:bar",8,{id:bar()[0].id,well},Date.now(),(p,c)=>live.barTray(shift,p,c));
  finish(open(delivery)[0]);
  assert.equal(glasses()[0].id,"berry-shake");
  assert.equal(open("server-seat-order").length,1);
  const first=glasses()[1];
  t.mock.timers.tick(first.emptyAt-Date.now()+1);
  db.prepare("UPDATE parties SET service_phase='cook-heat-control' WHERE id=?").run(party);
  db.prepare("UPDATE party_orders SET guest_voice=json_set(guest_voice,'$.plan.refillSeats',json('[1]')) WHERE party_id=?").run(party);
  const result=live.checkDrinks(shift,party,Date.now());
  const ticket=open("server-seat-order").find(t=>t.id===result.taskId);
  const line=visualChallenge(ticket,state(ticket));
  assert.equal(line.conversation.speaker.seat,2);
  assert.equal(line.conversation.ids[line.target],"soda");
  finish(ticket);
  const next=state(open(pour)[0]);
  assert.equal(next.servingDetails.id,"black-tea");
  assert.equal(next.servingDetails.temperature,first.temperature);
  assert.equal(next.refillSeat,1);
  assert.equal(next.orderCents,135);
  assert.equal(bar().length,1);
});

function setup(t,primary=false,round){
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
  const size=round?.slots.length??2;
  let id;
  do{id=randomUUID();}while(primary && !allAdults(id,size));
  const party=live.createParty(shift,"npc",null,size,.1,id);
  assert.ok(party);
  if(round){
    const {slots,board}=round;
    db.prepare(`UPDATE party_orders SET drink_id=?,offered_drinks_json=?,
      guest_voice=json_remove(json_set(guest_voice,'$.plan.opening',json(?),'$.board',json(?),
        '$.plan.refill','soda','$.plan.refillSeats',json('[0,1]')),'$.npcChoice','$.npcDrinks')
      WHERE party_id=?`).run(slots[0],JSON.stringify(Object.keys(board.variations)),JSON.stringify(slots),JSON.stringify(board),party);
  }else if(primary){
    assert.ok(allAdults(party,2));
    db.prepare(`UPDATE party_orders SET drink_id='sunset',offered_drinks_json='["soda","sunset"]',
      guest_voice=json_set(json_remove(guest_voice,'$.npcDrinks'),'$.plan.opening',json('["sunset","sunset"]'),
        '$.board.variations.sunset','island','$.board.variations.soda','soda')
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
  return {db,house,party,worker,account,shift,view,live,go,spot,objectId,action,reg};
}

function correction(t){
  const ctx=setup(t);
  const {db,live,shift,party,objectId,action}=ctx;
  const other=live.createParty(shift,"npc",null,2);
  assert.ok(other);
  live.createTask(shift,"server-contextual-greeting",other,null,{});
  db.prepare("UPDATE parties SET state='dining',service_phase='server-two-bite-check' WHERE id IN (?,?)").run(party,other);
  db.prepare("UPDATE service_tasks SET state='completed',completed_at=?,history_json='[]' WHERE party_id IN (?,?) AND activity_id='server-contextual-greeting'")
    .run(Date.now(),party,other);
  const read=id=>openChecks(db,shift).find(c=>c.partyId===id);
  const move=(from,to,seat,item=read(from).lines[0])=>({objectId,action:"move",partyId:from,totalCents:read(from).totalCents,
    lineId:item.lineId,revision:item.revision,toPartyId:to,toTotalCents:read(to).totalCents,seat});
  const submit=request=>action("table.receipt",request);
  const payment=id=>live.createTask(shift,"server-split-payment",id,null,paymentContext(db,id));
  return {...ctx,other,read,move,submit,payment};
}

test("one item follows a seat correction and a table transfer without replay, double billing or changing the kitchen",t=>{
  const {db,live,party,other,shift,read,move,submit,objectId,payment}=correction(t);
  const task=live.createTask(shift,"server-seat-order",party,null,{part:"main"});
  const order={posEntry:true,seat:1,quantity:1,totalCents:550,unitCents:550,label:"Salmon",modifier:"No onions"};
  const history=JSON.stringify([{order}]);
  db.prepare("UPDATE service_tasks SET state='completed',history_json=? WHERE id=?").run(history,task);
  const amount=()=>read(party).totalCents+read(other).totalCents;
  const total=amount(),before=read(party).seatCents;
  const a=payment(party),b=payment(other);
  for(const id of [party,other])submit({objectId,action:"print",partyId:id,totalCents:read(id).totalCents});
  const same=move(party,party,2);
  assert.throws(()=>submit({...same,seat:3}),/seat/);
  assert.throws(()=>submit({...same,lineId:"made-up"}),/changed/);
  submit(same);
  assert.equal(read(party).printedAt,null);
  assert.deepEqual(read(party).seatCents,[before[0]-550,before[1]+550]);
  assert.throws(()=>submit(same),/changed/);
  const cross=move(party,other,1);
  assert.throws(()=>submit({...cross,toTotalCents:1}),/updated/);
  assert.throws(()=>submit({...cross,toPartyId:"another-shift"}),/closed/);
  submit(cross);
  assert.equal(amount(),total);
  assert.deepEqual(read(party).lines,[]);
  assert.equal(read(other).printedAt,null);
  assert.equal(read(other).lines[0].modifier,"No onions");
  assert.equal(read(other).lines[0].seat,1);
  assert.equal(read(other).lines[0].revision,2);
  assert.equal(db.prepare("SELECT history_json FROM service_tasks WHERE id=?").get(task).history_json,history);
  assert.throws(()=>submit(cross),/updated/);
  for(const [id,p] of [[a,party],[b,other]]){
    const payment=JSON.parse(db.prepare("SELECT context_json FROM service_tasks WHERE id=?").get(id).context_json);
    assert.equal(payment.checkCents,read(p).totalCents);
    assert.deepEqual(payment.checkSeatCents??null,paymentContext(db,p).checkSeatCents);
  }
  const reverse=move(other,party,1);
  db.prepare("UPDATE service_tasks SET state='claimed' WHERE id=?").run(a);
  assert.throws(()=>submit(reverse),/payment/);
  db.prepare("UPDATE service_tasks SET state='completed' WHERE id=?").run(a);
  assert.throws(()=>submit(reverse),/closed/);
  assert.equal(read(other).lines.length,1);
  db.prepare("UPDATE parties SET departed_at=? WHERE id IN (?,?)").run(Date.now(),party,other);
  assert.equal(posAdjustment(db,shift),550);
});

test("a refused meal credits the moved charge once, even after its original party leaves",t=>{
  const {db,live,party,other,shift,read,move,submit}=correction(t);
  const source=live.createTask(shift,"server-seat-order",party,null,{part:"main"});
  db.prepare("UPDATE service_tasks SET state='completed',history_json=? WHERE id=?")
    .run(JSON.stringify([{order:{posEntry:true,seat:1,quantity:1,totalCents:550,unitCents:550,label:"Salmon"}}]),source);
  const otherTotal=read(other).totalCents;
  submit(move(party,other,2));
  const context=JSON.parse(db.prepare("SELECT context_json FROM service_tasks WHERE id=?").get(source).context_json);
  for(let i=0;i<2;i++)creditRefusedOrder(db,party,context,false,[1]);
  assert.ok(JSON.parse(db.prepare("SELECT history_json FROM service_tasks WHERE id=?").get(source).history_json)[0].order.refunded);
  assert.equal(read(party).creditCents,0);
  db.prepare("UPDATE parties SET departed_at=? WHERE id=?").run(Date.now(),party);
  assert.equal(read(other).creditCents,550);
  assert.equal(read(other).totalCents,otherTotal);
  assert.equal(read(other).lines[0].refunded,true);
});

test("a transferred bar glass pays commission on just the receiving check and keeps its service ticket",t=>{
  const {db,party,other,shift,read,move,submit,view,action,objectId,payment}=correction(t);
  const item=view().bar.menu.find(r=>!r.alcoholic && r.frozen);
  const {ticketId}=action("bar.order",{objectId,partyId:party,seat:2,drinkId:item.id,verified:false});
  const before=read(other).totalCents;
  submit(move(party,other,1));
  assert.equal(read(other).totalCents,before+item.priceCents);
  assert.equal(read(other).lines[0].modifier,"Seat 1");
  db.prepare("UPDATE bar_glasses SET mixer='npc/test',bartender=1,status='served' WHERE id=?").run(ticketId);
  assert.equal(db.prepare("SELECT party_id FROM bar_glasses WHERE id=?").get(ticketId).party_id,party);
  for(const p of [party,other])db.prepare("UPDATE service_tasks SET state='completed' WHERE id=?").run(payment(p));
  assert.deepEqual(paidBarSales(db,party),[]);
  assert.deepEqual(paidBarSales(db,other),[{worker:"npc/test",sales:item.priceCents}]);
  db.prepare("UPDATE parties SET departed_at=? WHERE id IN (?,?)").run(Date.now(),party,other);
  assert.equal(posAdjustment(db,shift),item.priceCents);
});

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
  assert.equal(view().posHistory,undefined);
  assert.equal(db.prepare("SELECT ordered_at FROM bar_glasses WHERE id=?").get(ticketId).ordered_at,placed);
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
  stock.run(ingredient.ml,2000,house,ingredient.id);
  assert.equal(available(),true);
  send(2);
});

test("seat splits put the extra glass on the right check and preserve every cent after a discount",t=>{
  const {db,party,shift,view,live,objectId,action}=setup(t);
  db.prepare("UPDATE service_tasks SET state='completed',context_json=json_set(context_json,'$.splitAfter',json('[1]')),completed_at=? WHERE party_id=? AND activity_id='server-contextual-greeting'")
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
  assert.ok(plans.every(p=>p.checks));
  for(const plan of plans)assert.deepEqual(plan.checks,check().requestedChecks);
  assert.deepEqual(plans.find(p=>p.checks).checks,
    ctx.checkSeatCents.map((cents,i)=>({from:i+1,to:i+1,cents})));
  assert.deepEqual(groupedChecks(2000,4,[2],[300,1300,200,200]),
    [{from:1,to:2,cents:1600},{from:3,to:4,cents:400}]);
  // No withdrawn glass should survive as an individual seat charge.
  db.prepare("UPDATE bar_glasses SET status='void' WHERE id=?").run(ticketId);
  refreshPayment(db,party);
  assert.equal(payment().checkSeatCents,undefined);
  assert.deepEqual(payment().splitAfter,[1]);
  assert.deepEqual(check().requestedChecks,groupedChecks(check().totalCents,2,[1]));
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
  const start=take({checkIds:true});
  assert.equal(start.idCard.seat,1);
  assert.equal(start.idsChecked,undefined);
  assert.throws(()=>take({deferOrder:true}),/Check IDs/);
  assert.throws(()=>take({checkIds:true,idNumber:"stale",idDecision:"accept"}),/current card/);
  assert.ok(inspectCards(decision=>take({checkIds:true,...decision})).idsChecked);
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
