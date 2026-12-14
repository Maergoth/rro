import test from "node:test";
import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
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
import {ServiceAfterPrep} from "./serving.mjs";
import {visualAnswer} from "./visual-inputs.mjs";

const reg=loadContent(),heat="cook-heat-control",prep="cook-knife-prep",plate="chef-plate-inspection",serve="server-delivery-seat-match";
function floor(t){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  t.mock.method(Math,"random",()=>0);
  const db=createDatabase(":memory:",reg),live=new ServiceAfterPrep(db,reg,1,1,false,true,true);
  t.after(()=>{live.stop();db.close()});
  const {account}=signup(db,reg,{username:"Runner",displayName:"Runner",email:"spill@test.invalid",password:randomUUID()});
  const worker=account.characterId;
  const house=foundRestaurant(db,reg,account,{name:"Spill Test",regionId:"us-mid-atlantic",finance:true}).id;
  setMenu(db,house,worker,{mains:["house"],drinks:["soda"],bulk:true,sides:["fries","salad"],starters:[],desserts:[]});
  const id=live.openShift(house,account).id;
  live.join(account,id,{kind:"employee",roleId:"server"});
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
    send("task.claim",{taskId:ticket.id,visual:true});
    return ticket.id;
  };
  function act(taskId,phase){
    const ticket=snapshot().tasks.find(r=>r.id===taskId);
    if(ticket.challenge.kind==="pour")t.mock.timers.tick(ticket.challenge.target);
    const result=send("task.action",{taskId,phase,inputs:visualAnswer(ticket.challenge)});
    assert.equal(result.success,true);
    return result;
  }
  const play=name=>{
    const taskId=claim(name);
    for(let phase=0;phase<task(name).phaseCount;phase++)if(act(taskId,phase).completed)break;
    return taskId;
  };
  const cook=()=>{
    if(task(prep))play(prep);
    const pans=[];
    for(const ticket of view().tasks.filter(r=>r.partyId===party && r.activityId===heat)){
      at(ticket);
      const payload={taskId:ticket.id,phase:0};
      const {challenge}=send("task.claim",{...payload,visual:true});
      const start=send("kitchen.start",payload);
      send("kitchen.leave",payload);
      pans.push({payload,due:Date.now()+Math.ceil(challenge.target*start.panScale)});
    }
    assert.ok(pans.length);
    for(const {due,payload} of pans.sort((a,b)=>a.due-b.due)){
      t.mock.timers.tick(due-Date.now());
      send("kitchen.focus",payload);
      assert.ok(send("kitchen.turn",{...payload,rotation:90}).completed);
    }
  };
  const carry=()=>{
    play(plate);
    const taskId=claim(serve);
    assert.equal(act(taskId,0).completed,false);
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
  return {db,id,house,party,view,live,task,row,ctx,cook,carry,at,act,hit,slip,pass,stock,bill,claim,account,wageStart,arrivalMs};
}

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
  const tray=carry(),original=ctx(tray);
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
  at(task(serve));
  act(tray,1);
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
  db.prepare("UPDATE protein_lots SET portions=portions-? WHERE restaurant_id=? AND protein='patty'").run(remain,house);
  assert.equal(stock(),0);
  assert.equal(hit().unavailablePlates,2);
  assert.equal(stock(),0);
  assert.equal(task(heat),undefined);
  assert.equal(task(prep),undefined);
  assert.equal(task(serve),undefined);
  assert.deepEqual(pass(),[]);
  assert.equal(db.prepare("SELECT service_phase FROM parties WHERE id=?").get(party).service_phase,"server-two-bite-check");
});
