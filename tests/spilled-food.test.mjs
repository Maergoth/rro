import test from "node:test";
import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import {writeFileSync} from "node:fs";
import {signup} from "../dist/server/auth.js";
import {createDatabase} from "../dist/server/database.js";
import {loadContent} from "../dist/server/content.js";
import {foundRestaurant} from "../dist/server/layout-service.js";
import {setMenu} from "../dist/server/menu.js";
import {availableMains} from "../dist/server/protein-stock.js";
import {checkSpots} from "../dist/server/floor-visits.js";
import {near} from "../dist/server/floor-work.js";
import {walk} from "../dist/server/movement.js";
import {checkCents} from "../dist/server/server-tips.js";
import {requestAtTable} from "../dist/server/checkin-requests.js";
import {ServiceAfterPrep} from "./serving.mjs";
import {visualAnswer,pourTime} from "./visual-inputs.mjs";

const reg=loadContent(),heat="cook-heat-control",prep="cook-knife-prep",plate="chef-plate-inspection",serve="server-delivery-seat-match";
function floor(t,roleId="server"){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  t.mock.method(Math,"random",()=>0);
  const db=createDatabase(":memory:",reg),live=new ServiceAfterPrep(db,reg,1,1,false,true,true);
  t.after(()=>{live.stop();db.close()});
  const {account}=signup(db,reg,{username:"Runner",displayName:"Runner",email:"spill@test.invalid",password:randomUUID()});
  const worker=account.characterId;
  const house=foundRestaurant(db,reg,account,{name:"Spill Test",regionId:"us-mid-atlantic",finance:true}).id;
  setMenu(db,house,worker,{mains:["house"],drinks:["soda"],bulk:true,sides:["fries","salad"],starters:[],desserts:[]});
  const id=live.openShift(house,account).id;
  db.prepare("UPDATE protein_lots SET drawer_qty=MIN(4,portions) WHERE restaurant_id=? AND protein='patty'").run(house);
  live.join(account,id,{kind:"employee",roleId});
  const snapshot=()=>live.snapshot(id);
  const view=()=>live.view(snapshot(),worker);
  const party=snapshot().parties[0].id;
  db.prepare("UPDATE parties SET special_guest='regular',traits_json='[]' WHERE id=?").run(party);
  db.prepare(`UPDATE party_orders SET quantity=2,guest_voice=json_set(guest_voice,
    '$.plan.starter','','$.plan.refill','','$.side','fries','$.secondSide','salad') WHERE party_id=?`).run(party);
  const send=(type,payload)=>live.handleCommand(account,{id:randomUUID(),shiftId:id,type,payload});
  const row=task=>db.prepare("SELECT * FROM service_tasks WHERE id=?").get(task);
  const ctx=task=>JSON.parse(row(task).context_json);
  const task=name=>view().tasks.find(r=>r.partyId===party && r.activityId===name);
  const at=(ticket)=>{
    const map=view().layout;
    const stop=ticket.stop;
    const point=ticket.activityId===heat?checkSpots(snapshot(),reg.furnitureById).find(s=>s.kind==="kitchen"):
      map.cells.map(p=>({x:p.x+.5,y:p.y+.5})).find(p=>near({position_x:p.x,position_y:p.y},stop,map)&&live.canTraverse(house,p.x,p.y,p.x,p.y));
    assert.ok(point,"walkable place at "+stop.label);
    db.prepare("UPDATE shift_presences SET position_x=?,position_y=? WHERE character_id=? AND service_shift_id=?")
      .run(point.x,point.y,worker,id);
  };
  const claim=activity=>{
    const ticket=task(activity);
    assert.ok(ticket,activity);
    at(ticket);
    if(activity===serve && !view().presences.find(p=>p.characterId===worker).traySize)
      send("floor.tray",{objectId:ticket.stop.objectId,operation:"take",size:"large"});
    send("task.claim",{taskId:ticket.id,visual:true});
    return ticket.id;
  };
  function act(taskId,phase){
    const ticket=snapshot().tasks.find(r=>r.id===taskId);
    if(ticket.challenge.kind==="pour")t.mock.timers.tick(pourTime(ticket.challenge));
    const result=send("task.action",{taskId,phase,inputs:visualAnswer(ticket.challenge)});
    assert.equal(result.success,true);
    return result;
  }
  const play=(name,record=null)=>{
    const taskId=claim(name);
    for(let phase=0;phase<task(name).phaseCount;phase++){
      if(record)record("inspect",phase,visualAnswer(snapshot().tasks.find(r=>r.id===taskId).challenge));
      if(act(taskId,phase).completed)break;
    }
    return taskId;
  };
  const cook=(beforeSalad=null)=>{
    if(task(prep))play(prep);
    const pans=[];
    const layout=view().layout;
    const stand=definition=>{
      const station=layout.objects.find(o=>o.definitionId===definition);
      const p=layout.interactionPoints[station.id][0];
      db.prepare("UPDATE shift_presences SET position_x=?,position_y=? WHERE character_id=? AND service_shift_id=?")
        .run(p.x,p.y,worker,id);
      return station.id;
    };
    const salad=()=>{
      stand("prep");
      send("kitchen.side",{action:"prep",sideId:"salad",count:1,grams:[65,35,30,15],turns:2});
    };
    if(!beforeSalad)salad();
    const fries=send("kitchen.side",{action:"start",sideId:"fries",count:1,applianceId:stand("range"),position:1}).sidePan;
    for(const ticket of view().tasks.filter(r=>r.partyId===party && r.activityId===heat)){
      at(ticket);
      const payload={taskId:ticket.id,phase:0};
      const {challenge}=send("task.claim",{...payload,visual:true});
      const start=send("kitchen.start",{...payload,thicknessPct:0,handCut:false});
      if(challenge.recipe.sideCooking)send("kitchen.side",payload);
      send("kitchen.leave",payload);
      pans.push({payload,due:Date.now()+Math.ceil(challenge.target*start.panScale)});
    }
    assert.ok(pans.length);
    pans.push({due:fries.readyAt});
    for(const {due,payload} of pans.sort((a,b)=>a.due-b.due)){
      t.mock.timers.tick(due-Date.now());
      if(!payload){
        send("kitchen.side",{action:"finish",id:fries.id,applianceId:stand("range")});
        continue;
      }
      send("kitchen.focus",payload);
      assert.ok(send("kitchen.turn",{...payload,rotation:90}).completed);
    }
    if(beforeSalad){
      beforeSalad();
      salad();
    }
  };
  const carry=(record=null)=>{
    play(plate,record);
    if(record)record("pickup");
    const taskId=claim(serve);
    assert.equal(act(taskId,0).completed,false);
    if(record)record("carrying");
    return taskId;
  };
  const hit=(force=1)=>{
    const result={};
    live.onImpact(id,worker,{wet:true,force,fall:true},result);
    return result;
  };
  const slip=()=>{
    const {collision,crewPositions}=snapshot().layout;
    const map={...collision,people:crewPositions};
    for(let y=1.5;y<map.height-1;y++)for(let x=1.5;x<map.width-4;x++){
      if(!live.canTraverse(house,x,y,x,y) || walk(map,x,y,1,0,110).x<x+3)continue;
      db.prepare("UPDATE shift_presences SET position_x=?,position_y=? WHERE character_id=? AND service_shift_id=?").run(x,y,worker,id);
      db.prepare("INSERT INTO incidents(id,service_shift_id,incident_type,state,severity,position_x,position_y,cause_json,created_at) VALUES(?,?,'spill','active',2,?,?,?,?)")
        .run(randomUUID(),id,x+2,y,"{}",Date.now());
      t.mock.timers.tick(1000);
      const payload={seq:60,runs:[[1,0,60,true]]};
      const first=send("move",payload);
      assert.ok(first.impact.wet && first.impact.fall);
      assert.equal(first.dropped,"tray");
      assert.equal(send("move",payload).impact,undefined);
      t.mock.timers.tick(2200);
      return;
    }
    assert.fail("Expected a clear aisle");
  };
  const pass=()=>view().pass.filter(p=>p.partyId===party);
  const stock=()=>availableMains(db,house,id,true).get("house");
  const bill=()=>checkCents(db,party);
  // Start with an accepted food ticket. Rehearsal and untimed shortcuts are off.
  const wageStart=db.prepare("SELECT cash_cents FROM characters WHERE id=?").get(worker).cash_cents;
  const activity="host-busser-arrival-dialogue";
  const taskId=claim(activity);
  const seating=task(activity).challenge.seating;
  const seat=(escort,fields={})=>send("task.action",{taskId,phase:0,escort,...fields});
  seat("lead",{tableCode:seating.choices[0].code});
  at(task(activity));
  const {escort}=seat("seat");
  const arrivalMs=escort.sittingAt.at(-1)+100-Date.now();
  t.mock.timers.tick(arrivalMs);
  for(let i=0;i<seating.guests;i++)seat("menu",{inputs:[i,0,0,true]});
  db.prepare("UPDATE service_tasks SET state='expired' WHERE party_id=? AND state='open'").run(party);
  return {db,id,house,party,view,live,task,row,ctx,cook,carry,at,act,hit,slip,pass,stock,bill,claim,account,wageStart,arrivalMs,send};
}

for(const manager of [false,true,"quality","spill"])test((typeof manager==="string"?"a pass recook for "+manager:manager?"a manager remake":"a partial return")+" clears only the old setting and can be served back to its original diner",t=>{
  const {db,id,party,view,live,task,row,ctx,cook,carry,at,act,bill,account,send,pass}=floor(t,manager==="quality"?"chef":"server");
  db.prepare("UPDATE parties SET size=2 WHERE id=?").run(party);
  db.prepare(`UPDATE party_orders SET guest_voice=json_set(guest_voice,
    '$.positions.main',1,'$.positions.second',0,'$.positions.side',1) WHERE party_id=?`).run(party);
  db.prepare("UPDATE guest_standards SET standards=0 WHERE party_id=?").run(party);
  live.advanceParty(party,"server-seat-order",{part:"main",menuId:"house",course:1,quantity:2});
  // The Godot drill replays only the employee-visible order and side stock.
  const replay=[];
  const record=manager!=="quality"?null:(stage,phase,answer)=>{
    const snap=view();
    const tasks=snap.tasks.filter(r=>r.partyId===party);
    const rail=snap.pass.filter(r=>r.partyId===party);
    if(stage==="inspect")assert.equal(tasks.find(t=>t.activityId===plate).challenge.kind,"inspect");
    if(stage==="pickup")assert.deepEqual(rail.map(r=>r.stage),["ready"]);
    replay.push({stage,phase,answer,tasks,pass:rail,serverTime:snap.serverTime,kitchen:{sideOrders:snap.kitchen.sideOrders}});
  };
  const hold=()=>{
    const ticket=task(plate);
    at(ticket);
    assert.equal(pass().length,1);
    assert.equal(pass()[0].stage,"plating");
    assert.equal(pass()[0].readyCount,2);
    assert.equal(task(serve),undefined);
    assert.throws(()=>send("task.claim",{taskId:ticket.id,visual:true}),/sides are not ready/);
    assert.equal(row(ticket.id).action_count,0);
    record("blocked");
  };
  cook(manager==="quality"?hold:null);
  const inspection=task(plate).id;
  const first=carry(record),original=ctx(first);
  assert.deepEqual(original.seatPlan.targets,[2,1]);
  const oldPlate=manager===true || manager==="spill"?1:2;
  const diner=original.seatPlan.targets[oldPlate-1]-1;
  const table=()=>view().parties.find(p=>p.id===party);
  const pieces=(number,location)=>db.prepare("SELECT COUNT(*) AS n FROM shift_dishware WHERE setting_id=? AND location=?")
    .get(first+"/"+number,location).n;
  if(!manager){
    // Just the second pan waited too long under the lamp.
    assert.equal(db.prepare(`UPDATE service_tasks SET completed_at=completed_at-7200000 WHERE party_id=?
      AND activity_id='cook-heat-control' AND state='completed' AND json_extract(context_json,'$.plate')=2`).run(party).changes,1);
  }
  at(task(serve));
  assert.equal(act(first,1).completed,true);
  const price=bill();
  if(typeof manager==="string"){
    const layout=view().layout;
    const objectId=layout.objects.find(o=>["pass","expo-pass-heated"].includes(o.definitionId)).id;
    const command=payload=>send("kitchen.recook",{objectId,...payload});
    assert.throws(()=>command({}),/Walk to the pass/);
    const p=layout.interactionPoints[objectId][0];
    db.prepare("UPDATE shift_presences SET position_x=?,position_y=? WHERE character_id=?").run(p.x,p.y,account.characterId);
    const choices=command({}).recookChoices.filter(r=>r.deliveryId===first);
    assert.equal(choices.length,2);
    const choice=choices.find(r=>r.plate===oldPlate);
    assert.equal(choice.seat,diner+1);
    const payload={...choice,reason:manager};
    assert.throws(()=>command({...payload,seat:3-choice.seat}),/already has a replacement/);
    assert.equal(command(payload).resolved,"recook");
    assert.throws(()=>command(payload),/already has a replacement/);
    assert.equal(bill(),price);
  }else if(manager){
    assert.equal(table().platesOnTable,2);
    assert.equal(pieces(oldPlate,"table"),2);
    assert.equal(requestAtTable(db,id,party,account.characterId,0,0)?.kind,"remake");
    const map=view().layout;
    const objectId=map.pos.terminalIds[0];
    const p=map.interactionPoints[objectId][0];
    db.prepare("UPDATE shift_presences SET position_x=?,position_y=? WHERE character_id=?").run(p.x,p.y,account.characterId);
    const resolve=()=>send("table.resolve",{partyId:party,objectId});
    assert.equal(resolve().resolved,"remake");
    assert.throws(resolve,/no longer open/);
  }
  assert.deepEqual(ctx(first).returnedIndices,[oldPlate]);
  assert.equal(pieces(oldPlate,"pit"),2);
  assert.equal(pieces(3-oldPlate,"table"),2);
  assert.equal(table().platesOnTable,1);
  assert.equal(table().servedMeals[diner],null);
  const other=table().servedMeals[1-diner];
  assert.ok(other);
  const score=()=>[inspection,first].map(k=>[row(k).action_count,row(k).score_total]);
  const recorded=score();
  assert.throws(()=>send("task.claim",{taskId:first,visual:true}),/Available task not found/);
  assert.throws(()=>send("task.action",{taskId:inspection,phase:2,inputs:[]}),/Available task not found/);
  assert.deepEqual(score(),recorded);
  assert.equal(pass().length,0);
  cook();
  assert.deepEqual(pass().map(p=>[p.stage,p.recook,p.readyCount,p.quantity]),[["plating",true,1,1]]);
  const replacement=carry(record),current=ctx(replacement);
  // The tray still needs the replacement's mesh data, never the original.
  assert.deepEqual(pass().map(p=>p.taskId),[replacement]);
  assert.deepEqual(score(),recorded);
  assert.deepEqual(current.replacing,[oldPlate]);
  assert.deepEqual(current.seatPlan.targets,[diner+1]);
  assert.equal(current.seatPlan.sides[0],original.seatPlan.sides[oldPlate-1]);
  assert.equal(current.originalOrderedAt??current.orderedAt,original.orderedAt);
  assert.equal(task(serve).stop.label,"the table");
  assert.equal(task(serve).context.requestSeat,undefined);
  assert.equal(task(serve).context.returnSeats,undefined);
  assert.deepEqual(task(serve).context.seatPlan.targets,[]);
  assert.equal(row(replacement).state,"claimed");
  assert.throws(()=>act(replacement,1),/Walk to the table/);
  at(task(serve));
  send("task.claim",{taskId:replacement,visual:true});
  assert.equal(act(replacement,1).completed,true);
  assert.equal(table().platesOnTable,2);
  assert.deepEqual(table().servedMeals[1-diner],other);
  assert.ok(table().servedMeals[diner]);
  assert.equal(bill(),price);
  assert.deepEqual(pass(),[]);
  if(record && process.env.RRO_PASS_REPLAY)writeFileSync(process.env.RRO_PASS_REPLAY,JSON.stringify(replay));
});

test("leaving stations vacant removes relief pay without cancelling wages for work done",t=>{
  const {db,house,view,arrivalMs}=floor(t);
  db.prepare("UPDATE restaurants SET npc_staff=0 WHERE id=?").run(house);
  t.mock.timers.tick(45*60000-arrivalMs);
  const {balance,rewardProgress}=view();
  assert.equal(balance.npcWagesCents,0);
  assert.equal(balance.wagesCents,1125);
  assert.equal(balance.wagesCents,rewardProgress.wagesCents);
});

test("a worker covering arrivals earns exactly the wages posted to the restaurant, once",t=>{
  const {db,id,house,view,live,account,wageStart,arrivalMs}=floor(t);
  const earned=db.prepare("SELECT cash_cents FROM characters WHERE id=?").get(account.characterId).cash_cents-wageStart;
  assert.equal(earned,0,"finishing an arrival only awards progress");
  assert.equal(view().rewardProgress.wagesCents,Math.round(1500*arrivalMs/3600000));
  t.mock.timers.tick(1800000-arrivalMs);
  live.join(account,id,{kind:"employee",roleId:"cook"});
  const cash=()=>db.prepare("SELECT cash_cents FROM characters WHERE id=?").get(account.characterId).cash_cents;
  assert.equal(cash(),wageStart,"role switches are not paydays");
  t.mock.timers.tick(1800000);
  const balance=view().balance;
  const wages=750+1700;
  assert.equal(balance.wagesCents,wages);
  assert.equal(balance.npcWagesCents,27000-wages,"each vacant duty uses its own hourly rate");
  assert.equal(view().rewardProgress.wagesCents,wages);
  live.closeShift(id);
  live.closeShift(id);
  assert.equal(cash(),wageStart+wages);
  const rows=db.prepare("SELECT category, amount_cents cost FROM ledger_entries WHERE reference_id=? AND category LIKE '%-wages' ORDER BY category").all(id);
  assert.deepEqual(rows.map(r=>[r.category,r.cost]),[["npc-wages",wages-27000],["staff-wages",-wages]]);
  assert.equal(db.prepare("SELECT treasury_cents FROM restaurants WHERE id=?").get(house).treasury_cents,balance.cashAfterCents);
});

test("a single diner needs a handoff, even when the order has no saved dialogue",t=>{
  const {db,id,party,view,live,task,row,ctx,at,act,claim}=floor(t);
  db.prepare("UPDATE parties SET size=1 WHERE id=?").run(party);
  db.prepare("UPDATE party_orders SET quantity=1, guest_voice=NULL WHERE party_id=?").run(party);
  live.createTask(id,serve,party,null,{menuId:"house",course:1,quantity:1},100);
  const tray=claim(serve);
  assert.deepEqual(task(serve).context.loadSeats,[1]);
  assert.equal(task(serve).stop.label,"the pass");
  assert.equal(act(tray,0).completed,false);
  assert.equal(task(serve).stop.label,"the table");
  assert.equal(task(serve).context.loadSeats,undefined);
  assert.deepEqual(task(serve).context.seatPlan.targets,[]);
  assert.deepEqual(ctx(tray).seatPlan.targets,[1]);
  assert.deepEqual(task(serve).challenge.sequence,[]);
  assert.throws(()=>act(tray,1),/Walk to the table/);
  assert.equal(view().parties.find(p=>p.id===party).platesOnTable,0);
  assert.equal(row(tray).state,"claimed");
  at(task(serve));
  assert.equal(act(tray,1).completed,true);
  assert.equal(view().parties.find(p=>p.id===party).platesOnTable,1);
});

test("dropping a loaded tray sends two actual plates to dish and refires once against the same deadline and seats",t=>{
  const {db,party,view,live,task,row,ctx,cook,carry,at,act,hit,slip,pass,stock,bill}=floor(t);
  live.advanceParty(party,"server-seat-order",{part:"main",menuId:"house",course:1,quantity:2});
  cook();
  assert.equal(view().kitchen.heldMains.length,2);
  assert.ok(pass()[0].plates.every(p=>p.inPan && p.holdingClock));
  const panCount=view().cleanup.pans??0,starts=pass()[0].plates.map(p=>p.readyAt);
  const tray=carry(),original=ctx(tray);
  assert.equal(view().kitchen.heldMains.length,0);
  assert.equal(view().cleanup.pans,panCount+3,"two main pans and one hot side reach the pit after plating");
  assert.deepEqual(pass()[0].plates.map(p=>p.readyAt),starts);
  assert.ok(pass()[0].plates.every(p=>!p.inPan && p.holdingClock));
  assert.deepEqual(original.seatPlan.sides,["Fries","Side salad"]);
  const free=stock(),before=view().cleanup,price=bill();
  for(const key of ["course-1","drink"])db.prepare("INSERT OR IGNORE INTO exposed_orders(party_id,course) VALUES(?,?)").run(party,key);
  hit(.69);
  assert.equal(row(tray).state,"claimed");
  assert.equal(stock(),free);
  slip();
  assert.equal(row(tray).state,"expired");
  assert.equal(ctx(tray).spilled,1);
  assert.deepEqual(pass(),[]);
  assert.equal(stock(),free-2);
  assert.equal(view().cleanup.dishes,before.dishes+2);
  assert.equal(view().cleanup.spills,before.spills+1);
  assert.equal(view().parties.find(p=>p.id===party).platesOnTable,0);
  assert.deepEqual(db.prepare("SELECT course FROM exposed_orders WHERE party_id=?").all(party).map(r=>r.course),["drink"]);
  cook();
  assert.equal(stock(),free-2);
  assert.equal(pass().length,1);
  const replacement=carry(),current=ctx(replacement);
  assert.notEqual(replacement,tray);
  assert.equal(current.recook,true);
  assert.deepEqual(current.seatPlan,original.seatPlan);
  assert.equal(current.orderedAt,original.orderedAt);
  assert.equal(row(replacement).due_at,row(tray).due_at);
  assert.deepEqual(current.replacing,[1,2]);
  at(task(serve));
  assert.equal(act(replacement,1).completed,true);
  assert.equal(bill(),price);
  assert.equal(view().parties.find(p=>p.id===party).platesOnTable,2);
  assert.deepEqual(pass(),[]);
});

test("a cold starter goes back to plating without heating or billing a second course",t=>{
  const {db,party,view,live,task,ctx,carry,at,act,hit,pass,stock}=floor(t);
  db.prepare(`UPDATE party_orders SET guest_voice=json_set(guest_voice,'$.plan.starter','garden') WHERE party_id=?`).run(party);
  live.advanceParty(party,"server-seat-order",{part:"starter",item:"garden"});
  const original=ctx(carry()),before=view().cleanup.dishes,free=stock();
  assert.equal(pass()[0].plates[0].readyAt,Date.now());
  assert.equal(pass()[0].plates[0].lamp.fadeMs,12_000_000);
  hit();
  assert.equal(task(heat),undefined);
  assert.equal(task(prep),undefined);
  assert.equal(view().cleanup.dishes,before+1);
  assert.equal(pass().length,1);
  assert.equal(pass()[0].extra,"garden");
  const tray=carry(),current=ctx(tray);
  assert.equal(current.extra,"garden");
  assert.equal(current.orderedAt,original.orderedAt);
  assert.deepEqual(current.seatPlan,original.seatPlan);
  t.mock.timers.tick(600_000);
  at(task(serve));
  act(tray,1);
  assert.equal(ctx(tray).lampLoss,5);
  assert.equal(task("server-seat-order").context.part,"main");
  assert.equal(stock(),free);
  assert.equal(db.prepare("SELECT SUM(json_extract(context_json,'$.orderCents')) AS n FROM service_tasks WHERE party_id=? AND state='completed'")
    .get(party).n,original.orderCents);
  assert.deepEqual(pass(),[]);
});

test("no cut available after a fall never steals another guest's order or strands the table",t=>{
  const {db,house,party,live,task,cook,carry,hit,pass,stock}=floor(t);
  live.advanceParty(party,"server-seat-order",{part:"main",menuId:"house",course:1,quantity:2});
  cook();
  carry();
  // Simulate a sold-out line with only other guests' reservations left.
  const remain=stock();
  db.prepare("UPDATE protein_lots SET portions=portions-?,drawer_qty=0 WHERE restaurant_id=? AND protein='patty'").run(remain,house);
  assert.equal(stock(),0);
  assert.equal(hit().unavailablePlates,2);
  assert.equal(stock(),0);
  assert.equal(task(heat),undefined);
  assert.equal(task(prep),undefined);
  assert.equal(task(serve),undefined);
  assert.deepEqual(pass(),[]);
  assert.equal(db.prepare("SELECT service_phase FROM parties WHERE id=?").get(party).service_phase,"server-two-bite-check");
});
