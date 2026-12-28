import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import {createServer} from "node:http";
import {once} from "node:events";
import WebSocket from "ws";
import {attachRealtime} from "../dist/server/realtime.js";
import test from "node:test";
import {signup,addCharacter} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {getFurnitureEffects} from "../dist/server/layout-service.js";
import {LiveService} from "../dist/server/live-service.js";
import {PREP_MS} from "../dist/server/shift-prep.js";
import {barOffice,barPurchase,barCleanup,barJobs,npcMix} from "../dist/server/bar-service.js";
import {iceJobs} from "../dist/server/bar-ice.js";
import {CrewPaths} from "../dist/server/crew-paths.js";
import {barRecipe,barIds,inventory,judgePour} from "../dist/server/bar-stock.js";
import {proteinStock} from "../dist/server/protein-stock.js";
import {catalog,softSlots} from "../dist/server/menu-board.js";
import {setMenu} from "../dist/server/menu.js";
import {checkCents,posAdjustment} from "../dist/server/pos-checks.js";
import {DEFAULT_BAR_SHARE_BP,lastPay,payBarCommission,shiftPayroll} from "../dist/server/payroll.js";
import {inspectCards,visualAnswer} from "./visual-inputs.mjs";
import {train} from "../dist/server/training.js";
import {seatParty,occupiedTables,partyTables} from "../dist/server/host-service.js";
import {serverSections} from "../dist/server/server-sections.js";
import {recordGreeting} from "../dist/server/host-rotation.js";
import {freeTables,hostFloorTables} from "../dist/server/floor-visits.js";
import {setTableBlock} from "../dist/server/table-blocks.js";

const reg=loadContent(),house="rr-harbor-light", beverage="server-beverage-discovery";
function ideal(recipe){
  const pours=recipe.ingredients.map(i=>({id:i.id,ms:Math.round(i.ml*1000/i.mlPerSec)}));
  return {pours,garnish:recipe.garnish,blendMs:recipe.blendMs,iceScoops:recipe.iceScoops,shakeStrokes:recipe.shakeStrokes};
}
function floor(t,trait,role="manager",size=2,partyId){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  const db=createDatabase(":memory:",reg),live=LiveService.career(db,reg);
  t.after(()=>{live.stop();db.close()});
  const {account,sessionToken}=signup(db,reg,{username:"Mixer",displayName:"Mixer",email:"bar@test.invalid",password:randomUUID()});
  const worker=account.characterId;
  train(db,reg,worker,{starter:true,points:1,skills:["server-timing-1"],strengths:Array(5).fill("luck")});
  db.prepare(`INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at)
    SELECT ?,?,id,region_id,?,? FROM restaurants WHERE id=?`).run(randomUUID(),worker,role,Date.now(),house);
  const shift=live.openShift(house,account).id;
  live.join(account,shift,{kind:"employee",roleId:role});
  const limit=db.prepare("UPDATE service_shifts SET seating_limit=? WHERE id=?");
  limit.run(0,shift);
  t.mock.timers.tick(PREP_MS);
  live.heartbeat(account,shift);
  live.advancePrep(Date.now());
  limit.run(8,shift);
  const party=live.createParty(shift,"npc",null,size,.1,partyId),effects=getFurnitureEffects(db,reg,house);
  const task=id=>db.prepare("SELECT * FROM service_tasks WHERE id=?").get(id);
  if(trait)db.prepare("UPDATE parties SET traits_json=? WHERE id=?").run(JSON.stringify([trait]),party);
  live.finishNpcWork(db.prepare("SELECT * FROM service_tasks WHERE party_id=? AND activity_id='host-busser-arrival-dialogue'").get(party),house,effects,5);
  const view=()=>live.view(live.snapshot(shift),worker);
  const {layout,parties}=view(), table=parties.find(p=>p.id===party).tableObjectId;
  const at=(id,employee=worker)=>{
    const p=layout.interactionPoints[id]?.[0]??id;
    assert.ok(Number.isFinite(p.x),String(id));
    db.prepare("UPDATE shift_presences SET position_x=?,position_y=? WHERE character_id=? AND service_shift_id=?").run(p.x,p.y,employee,shift);
  };
  const wellId=layout.objects.find(o=>o.definitionId==="bar-well").id;
  const objectId=layout.objects.find(o=>o.definitionId==="pos-terminal").id;
  const send=(type,payload,key=randomUUID())=>live.handleCommand(account,{id:key,shiftId:shift,type,payload});
  const order=(drinkId,seat=1)=>send("bar.order",{objectId,partyId:party,drinkId,seat,verified:true}).ticketId;
  const glass=id=>db.prepare("SELECT * FROM bar_glasses WHERE id=?").get(id);
  const mix=ticketId=>{
    at(wellId);
    send("bar.claim",{ticketId,wellId});
    const slot=[1,2,3,4,5,6,7,8].find(n=>!view().bar.ready.some(d=>d.wellId===wellId && d.slot===n));
    const input={...ideal(JSON.parse(glass(ticketId).recipe)),ticketId,wellId,destination:"pass",slot,ticketSlot:slot};
    t.mock.timers.tick(18_000);
    send("bar.keep",input);
    assert.equal(glass(ticketId).status,"ready");
    return glass(ticketId).tray;
  };
  const carry=taskId=>{
    if(!view().presences.find(p=>p.characterId===worker).traySize){
      const station=layout.objects.find(o=>o.definitionId==="pass").id;
      at(station);
      send("floor.tray",{objectId:station,operation:"take",size:"large"});
    }
    at(wellId+":pickup");
    const {challenge}=send("task.claim",{taskId,visual:true});
    send("task.action",{taskId,phase:0,inputs:visualAnswer(challenge)});
    assert.equal(task(taskId).phase_index,1);
  };
  const serve=(taskId,inputs)=>{
    at(table);
    const {challenge}=send("task.claim",{taskId,visual:true});
    return send("task.action",{taskId,phase:1,inputs:inputs??visualAnswer(challenge)});
  };
  const greet=()=>db.prepare("UPDATE service_tasks SET state='completed',completed_at=? WHERE party_id=? AND activity_id='server-contextual-greeting'").run(Date.now(),party);
  return {shift,db,live,party,worker,account,sessionToken,view,task,at,wellId,objectId,send,mix,order,glass,carry,serve,greet};
}

test("an open Berry cooler fills the matching seat ticket without a second charge",t=>{
  const {greet,at,order,wellId,objectId,send,view,serve,party,db,glass}=floor(t);
  greet();
  at(objectId);
  const ticket=order("berry",2),before=checkCents(db,party);
  at(wellId);
  const {ticketId}=send("bar.claim",{wellId,recipeId:"berry"});
  t.mock.timers.tick(18_000);
  const {carrying}=send("bar.keep",{ticketId,wellId,...ideal(barRecipe("berry")),destination:"carry"});
  const table=view().parties.find(p=>p.id===party).tableObjectId;
  at(table);
  send("table.serve",{taskId:carrying,objectId:table});
  const result=serve(carrying,[2]);
  assert.ok(result.completed && !result.ringIn);
  assert.equal(glass(ticket).status,"served");
  assert.equal(checkCents(db,party),before);
});

test("an open cocktail stays in hand after Keep tray and a refused ID, then can follow the server to another table",t=>{
  const {greet,at,view,wellId,send,task,party,db,shift,live,worker}=floor(t);
  greet();
  const other=live.createParty(shift,"npc",null,2,.1);
  live.finishNpcWork(db.prepare("SELECT * FROM service_tasks WHERE party_id=? AND activity_id='host-busser-arrival-dialogue'").get(other),
    house,getFurnitureEffects(db,reg,house),5);
  at(wellId);
  const recipe=barRecipe("lager");
  assert.ok(recipe.alcoholic);
  const {ticketId}=send("bar.claim",{wellId,recipeId:recipe.id});
  t.mock.timers.tick(18_000);
  const {carrying:taskId}=send("bar.keep",{ticketId,wellId,...ideal(recipe),destination:"carry"});
  const stock=view().bar.stock;
  const carried=()=>view().tasks.find(t=>t.id===taskId);
  assert.equal(carried().claimedByCharacterId,worker);
  assert.equal(carried().context.drinks[0].glass,recipe.glass);
  assert.equal(carried().context.drinks[0].color,recipe.color);
  const show=id=>{
    const objectId=view().parties.find(p=>p.id===id).tableObjectId;
    at(objectId);
    assert.equal(send("table.serve",{taskId,objectId}).partyId,id);
    assert.equal(carried().partyId,id);
    send("task.claim",{taskId,visual:true});
  };
  show(other); // Keep tray sends no action and must not commit the seat.
  show(party);
  const place=()=>send("task.action",{taskId,phase:1,inputs:[1]});
  assert.throws(place,/ID/);
  inspectCards(decision=>send("bar.id",{partyId:party,seat:1,...decision}));
  db.prepare("UPDATE bar_ids SET age=19 WHERE party_id=? AND seat=1").run(party);
  assert.throws(place,/ID/);
  assert.equal(task(taskId).state,"claimed");
  assert.equal(view().bar.orders.length,0);
  show(other);
  assert.throws(place,/ID/);
  assert.equal(carried().context.drinks[0].id,recipe.id);
  assert.deepEqual(view().bar.stock,stock);
  const bin=view().cleanup.cans[0];
  at(bin);
  assert.equal(send("floor.discard",{taskId,canId:bin.id}).discarded,1);
  assert.equal(task(taskId).state,"expired");
  assert.equal(view().bar.orders.length,0);
});

test("releasing an unticketed glass abandons the glass without a phantom order at the bar",t=>{
  const {at,view,wellId,send,task}=floor(t);
  at(wellId);
  const {ticketId}=send("bar.claim",{wellId,recipeId:"berry"});
  t.mock.timers.tick(18_000);
  const {carrying:taskId}=send("bar.keep",{ticketId,wellId,...ideal(barRecipe("berry")),destination:"carry"});
  assert.equal(send("task.release",{taskId}).released,true);
  assert.equal(task(taskId).state,"expired");
  assert.equal(view().bar.orders.length,0);
  assert.equal(view().bar.ready.length,0);
});

for(const fromPad of [false,true])test("A Berry cooler can go from "+(fromPad?"a pad":"the shaker")+" to hand to guest, then onto the check once",t=>{
  const {greet,at,view,wellId,objectId,send,task,serve,party,db,worker,glass}=floor(t);
  greet();
  at(wellId);
  const recipe=barRecipe("berry");
  const {ticketId}=send("bar.claim",{wellId,recipeId:recipe.id});
  t.mock.timers.tick(18_000);
  const mix={ticketId,wellId,...ideal(recipe)};
  const pickup={wellId,slot:4,preparedId:ticketId,destination:"carry"};
  if(fromPad)assert.equal(send("bar.keep",{...mix,destination:"pass",slot:4}).slot,4);
  const key=randomUUID();
  const take=()=>fromPad?send("bar.claim",pickup,key):send("bar.keep",{...mix,destination:"carry"},key);
  const {carrying}=take();
  assert.ok(carrying);
  assert.equal(take().carrying,carrying);
  assert.equal(task(carrying).claimed_by_character_id,worker);
  assert.equal(view().bar.ready.length,0);
  const stock=view().bar.stock;
  const before=checkCents(db,party);
  const table=view().parties.find(p=>p.id===party).tableObjectId;
  at(table);
  assert.equal(send("table.serve",{taskId:carrying,objectId:table}).openDrink,true);
  const served=serve(carrying,[2]);
  assert.ok(served.completed && served.ringIn);
  const pending=view().bar.orders.find(row=>row.partyId===party && row.pendingPriceCents);
  assert.equal(pending.seat,2);
  assert.equal(pending.status,"served");
  assert.equal(checkCents(db,party),before);
  const ring={partyId:party,seat:2,objectId,servedId:pending.id};
  at(objectId);
  assert.throws(()=>send("bar.order",{...ring,seat:1}),/seat/);
  const id=randomUUID();
  assert.equal(send("bar.order",ring,id).priceCents,pending.pendingPriceCents);
  assert.ok(send("bar.order",ring,id).rungIn);
  assert.throws(()=>send("bar.order",ring),/seat/);
  assert.equal(glass(pending.id).price,pending.pendingPriceCents);
  assert.equal(checkCents(db,party),before+pending.pendingPriceCents);
  assert.deepEqual(view().bar.stock,stock);
  assert.equal(view().bar.tickets.length,0);
});

function atManager(t){
  const f=floor(t,null,"bartender");
  const state=f.view(),manager=state.dutySlots.find(s=>s.roleId==="manager" && s.npc);
  const position=state.layout.crewPositions.find(p=>p.id===manager.id);
  f.at(position);
  const ask=id=>f.send("manager.stock",{slot:manager.id},id);
  const balance=()=>f.db.prepare("SELECT treasury_cents FROM restaurants WHERE id=?").get(house).treasury_cents;
  const empty=item=>f.db.prepare("UPDATE bar_stock SET loaded=0,reserve=0 WHERE restaurant_id=? AND item=?").run(house,item);
  inventory(f.db,house,Date.now());
  return {...f,position,ask,balance,empty};
}

test("a bottle crash blocks the well until three water and three ice runs, with one debit and no duplicate buckets",t=>{
  const {greet,at,objectId,wellId,view,order,send,glass,db,shift,worker,live,account}=floor(t,"quiet","bartender");
  greet();at(objectId);
  const ticketId=order("peach-tea");
  at(wellId);
  const take=()=>send("bar.claim",{ticketId,wellId});
  const item=JSON.parse(glass(ticketId).recipe).ingredients[0].id;
  const crash={wellId,ticketId,item,index:0,other:1};
  assert.throws(()=>send("bar.break",crash),/Claim/);
  take();
  assert.throws(()=>send("bar.break",{...crash,other:0}),/collision/);
  assert.throws(()=>send("bar.break",{...crash,item:"rum"}),/collision/);
  const bottle=()=>view().bar.inventory.find(i=>i.id===item);
  const before=bottle(),key=randomUUID();
  assert.ok(send("bar.break",crash,key).broken);
  assert.ok(send("bar.break",crash,key).broken);
  assert.equal(bottle().available,Math.max(0,before.available-before.unitMl));
  assert.equal(glass(ticketId).status,"waiting");
  const machine=view().bar.machineId;
  const floorPlan=view().layout;
  assert.equal(machine,floorPlan.iceMachine.id);
  const pit=floorPlan.objects.find(o=>o.definitionId==="three-comp-sink")??floorPlan.objects.find(o=>o.definitionId.startsWith("dish-machine"));
  assert.notEqual(machine,pit.id);
  const work=(operation,loadId)=>send("bar.ice",{operation,wellId,objectId:machine,loadId});
  const ice=()=>view().bar.ice[wellId];
  assert.equal(ice().hotLeft,3);
  assert.throws(take,/Glass in Ice/);
  assert.throws(()=>work("hot"),/closer/);
  at(pit.id);
  assert.throws(()=>send("bar.ice",{operation:"hot",objectId:pit.id,wellId}),/working station/);
  assert.throws(()=>work("hot"),/closer/);
  assert.deepEqual(barJobs(db,shift,house,[wellId],Date.now(),false),[]);
  at(machine);
  assert.throws(()=>work("ice"),/needs/);
  const started=work("hot");
  assert.throws(()=>work("hot",started.loadId),/Still working/);
  work("cancel",started.loadId);
  assert.throws(()=>work("hot",started.loadId),/interrupted/);
  const step=op=>{
    const req=work(op);
    t.mock.timers.tick(req.durationMs);
    live.heartbeat(account,shift);
    return work(op,req.loadId);
  };
  const start=Date.now();
  for(let i=0;i<6;++i){
    const kind=i<3?"hot":"ice";
    at(machine);
    assert.equal(step(kind).carryingPail,kind);
    assert.equal(view().bar.pails[worker],kind);
    assert.throws(()=>work(kind),/already/);
    assert.throws(()=>work("pour"),/closer/);
    at(wellId);
    assert.equal(step("pour").poured,kind);
    assert.throws(()=>work("pour"),/before pouring/);
    assert.equal(ice().hotLeft,Math.max(0,2-i));
    assert.equal(ice().remaining,Math.max(0,(i-2)*12));
    assert.equal(!!ice().crackedAt,i<5);
    if(i<5)assert.throws(take,/Glass in Ice/);
  }
  assert.equal(Date.now()-start,255000);
  assert.equal(take().ticketId,ticketId);
});

test("NPC relief goes to both stations for every bucket and cannot replay a delivery",t=>{
  const {db,shift,view,wellId}=floor(t,"quiet","bartender");
  const {layout,bar}=view();
  let now=Date.now();
  db.prepare("INSERT INTO bar_ice(shift_id,well,remaining,cracked_at,hot_left,changed) VALUES(?,?,0,?,3,?)")
    .run(shift,wellId,now,now);
  const jobs=()=>iceJobs(db,shift,[wellId],layout,now,true);
  assert.equal(jobs().length,0);
  now+=90_000;
  const start=now;
  const paths=new CrewPaths();
  const crew={id:"relief",roleId:"bartender",slotIndex:0,staffing:"npc",npc:{activityId:"bartender-restock"}};
  for(let i=0;i<12;i++){
    const [next]=jobs();
    const job=next.barJob;
    assert.equal(job.pour,i%2===1);
    assert.equal(job.kind,i<6?"hot":"ice");
    assert.equal(job.target,job.pour?wellId:bar.machineId);
    if(i<2){
      crew.npc.applianceId=job.target;
      for(let step=0;step<200 && !paths.at(shift,crew.id,job.target);step++)
        paths.update(shift,layout,[crew],[],start+i*201000+step*1000);
      assert.ok(paths.at(shift,crew.id,job.target));
      const [position]=paths.get(shift);
      assert.ok(layout.interactionPoints[job.target].some(p=>p.x===position.x && p.y===position.y));
    }
    now+=job.ms;
    const finish=()=>npcMix(db,shift,house,"backup",3,job,now,()=>assert.fail("made a drink instead of a bucket"));
    const read=()=>db.prepare("SELECT * FROM bar_ice WHERE shift_id=? AND well=?").get(shift,wellId);
    finish();
    const row=read();
    finish();
    assert.deepEqual(read(),row);
    assert.equal(row.hot_left,Math.max(0,3-Math.floor((i+1)/2)));
    assert.equal(row.remaining,Math.max(0,12*Math.floor((i-5)/2)));
    assert.equal(!!row.cracked_at,i!==11);
  }
  assert.equal(now-start,255000);
  assert.equal(jobs().length,0);
});

test("bar ice is spent on a committed cold drink once, never on a hot drink",t=>{
  const {greet,at,objectId,wellId,view,order,mix}=floor(t,"quiet","bartender");
  greet();at(objectId);
  const a=order("mocha"),b=order("peach-tea",2);
  const count=()=>view().bar.ice[wellId].remaining;
  assert.equal(count(),36);
  mix(a);assert.equal(count(),36);
  mix(b);assert.equal(count(),35);
});

test("a human bartender can ask the nearby NPC manager to order every missing mixer once",t=>{
  const {ask,empty,db,balance,send,wellId,at}=atManager(t);
  empty("cola");empty("lime");
  const before=balance(),id=randomUUID(),reply=ask(id);
  assert.deepEqual(reply.ordered.sort(),["Cola","Lime"]);
  assert.match(reply.message,/minute/);
  const stock=()=>inventory(db,house,Date.now()).filter(p=>["cola","lime"].includes(p.id));
  assert.ok(stock().every(p=>p.incoming===p.unitMl*3));
  assert.deepEqual(ask(id).ordered.sort(),reply.ordered);
  assert.deepEqual(ask().waiting.sort(),reply.ordered);
  assert.equal(before-balance(),stock().reduce((sum,p)=>sum+3*p.cents,0));
  t.mock.timers.tick(59_999);
  assert.ok(stock().every(p=>p.reserve===0));
  t.mock.timers.tick(1);
  assert.ok(stock().every(p=>!p.incoming && p.reserve===p.unitMl*3));
  at(wellId);
  const start=()=>send("bar.restock",{item:"cola",wellId});
  const finish=loadId=>send("bar.restock",{item:"cola",wellId,loadId});
  const canceled=start();
  send("bar.restock",{item:"cola",wellId,loadId:canceled.loadId,cancel:true});
  assert.throws(()=>finish(canceled.loadId),/interrupted/);
  const {loadId,durationMs}=start();
  assert.equal(durationMs,20_000);
  t.mock.timers.tick(19_999);
  assert.throws(()=>finish(loadId),/Still restocking/);
  assert.equal(stock().find(p=>p.id==="cola").available,0);
  t.mock.timers.tick(1);
  assert.throws(()=>finish("unrelated"),/interrupted/);
  const restock=finish(loadId);
  assert.throws(()=>finish(loadId),/interrupted/);
  assert.deepEqual(restock.growth,{node:"bartender/stock",role:"bartender",amount:10,xp:10,rank:0,points:0,rankUp:false});
  assert.equal(stock().find(p=>p.id==="cola").available,2000);
});

test("manager buys missing kitchen supplies, respecting whole packs, rush fees and outstanding deliveries",t=>{
  const {ask,db,balance,worker}=atManager(t);
  const stock=()=>proteinStock(db,house,worker,true);
  const kitchen=stock();
  const cut=kitchen.catalog.find(p=>p.menuId && kitchen.wholeStock.some(w=>w.protein===p.protein && w.units)).protein;
  const veg=kitchen.pantry.find(p=>kitchen.prepTargets.ingredients[p.ingredient]?.target>0).ingredient;
  assert.equal(ask().kitchenOrder,null);
  db.prepare("DELETE FROM protein_lots WHERE restaurant_id=? AND protein=?").run(house,cut);
  assert.equal(ask().kitchenOrder,null,"a whole pack is still usable");
  const clear=()=>{
    db.prepare("DELETE FROM protein_lots WHERE restaurant_id=? AND protein=?").run(house,cut);
    db.prepare("DELETE FROM protein_whole_lots WHERE restaurant_id=? AND protein=?").run(house,cut);
    db.prepare("DELETE FROM ingredient_lots WHERE restaurant_id=? AND ingredient=?").run(house,veg);
  };
  clear();
  assert.ok(ask().kitchenOrder);
  const delivered=stock();
  assert.ok(delivered.prepTargets.proteins[cut].ready>=5 && delivered.prepTargets.ingredients[veg].ready>=5);
  assert.equal(ask().kitchenOrder,null);
  clear();
  const before=balance(),next=ask();
  assert.ok(next.kitchenOrder);
  const order=stock().pending.find(o=>o.id===next.kitchenOrder);
  assert.equal(order.shipping,"rush");
  assert.ok(order.shippingCents>0);
  assert.equal(ask().kitchenOrder,null);
  assert.equal(before-balance(),order.subtotalCents+order.shippingCents);
  t.mock.timers.tick(3_600_000);
  assert.ok(stock().prepTargets.proteins[cut].ready>=5);
});

test("a stock request needs a real manager in reach, a house budget and an NPC venue",t=>{
  const {ask,empty,db,balance,position,at,send,worker}=atManager(t);
  empty("cola");
  const before=balance();
  at({x:position.x+10,y:position.y});
  assert.throws(()=>ask(),/closer/);
  at(position);
  assert.throws(()=>send("manager.stock",{slot:"imaginary"}),/closer/);
  assert.equal(balance(),before);
  db.prepare("UPDATE restaurants SET treasury_cents=0 WHERE id=?").run(house);
  assert.ok(ask().short.includes("Cola"));
  assert.equal(balance(),0);
  db.prepare("UPDATE restaurants SET treasury_cents=?,is_npc=0,owner_character_id=? WHERE id=?").run(before,worker,house);
  assert.throws(()=>ask(),/owner|manager/);
  assert.equal(balance(),before);
});

test("a pair offers two separate bartender places, selectable by the host or joined by an NPC",t=>{
  const {db,live,shift,view}=floor(t);
  const state=live.snapshot(shift),layout=state.layout;
  const pair=layout.objects.find(o=>o.definitionId==="bar-pair").id;
  const stools=[pair,pair+"/2"],registry=reg.furnitureById;
  const floorTables=hostFloorTables(state,registry);
  const sections=serverSections(db,shift,state.dutySlots,layout,floorTables);
  for(const id of stools){
    const assigned=sections.byTable.get(id);
    assert.ok(assigned && !sections.servers.includes(assigned));
    assert.equal(state.dutySlots.find(s=>s.id===assigned.slot).npc.roleId,"bartender");
  }
  const open=()=>freeTables(db,shift,layout,registry).filter(t=>stools.includes(t.tableObjectId));
  const get=party=>JSON.parse(db.prepare("SELECT context_json FROM service_tasks WHERE party_id=? AND activity_id='host-busser-arrival-dialogue'").get(party).context_json).seating;
  const seat=(n)=>live.createParty(shift,"npc",null,n,.2);
  const assign=(id,places)=>{
    const choices=get(id);
    const match=choices.choices.find(c=>c.members.length===places.length && c.members.every(m=>places.includes(m.tableObjectId)));
    assert.ok(match,places.join("+"));
    seatParty(db,reg,shift,house,id,choices,[match.code,...places.map((_,i)=>i)]);
  };
  const depart=id=>db.prepare("UPDATE parties SET departed_at=? WHERE id=?").run(Date.now(),id);
  const first=seat(1);
  assign(first,[stools[1]]);
  assert.deepEqual(open().map(t=>t.tableObjectId),[pair]);
  const second=seat(1);
  assign(second,[pair]);
  assert.equal(open().length,0);
  assert.equal(view().parties.find(p=>p.id===first).tableObjectId,stools[1]);
  depart(first);depart(second);
  assert.equal(open().length,2);
  const joined=seat(2);
  assign(joined,stools);
  assert.deepEqual(new Set(partyTables(db,joined).map(t=>t.tableObjectId)),new Set(stools));
  assert.equal(occupiedTables(db,shift),3);
  depart(joined);
  for(const table of floorTables)if(!stools.includes(table.tableObjectId))
    setTableBlock(db,shift,floorTables,{tableObjectId:table.tableObjectId,blocked:true});
  const npc=seat(2);
  assert.equal(open().length,0);
  assert.equal(view().parties.find(p=>p.id===npc).tables.length,2);
  db.prepare("UPDATE service_shifts SET seating_limit=3 WHERE id=?").run(shift);
  assert.equal(seat(1),null);
});

test("live seating requires an empty table, persists through training and clears on standing or disconnect",t=>{
  const {shift,db,live,account,send,view,at}=floor(t);
  const practice=body=>live.practice(account,{shiftId:shift,...body});
  const table=view().parties[0].tableObjectId;
  const spare=view().layout.objects.find(o=>o.definitionId.startsWith("table-") && o.id!==table && o.definitionId!=="table-lamp").id;
  const request={roleId:"cook",kind:"prep",requestId:randomUUID()};
  assert.throws(()=>practice(request),/Sit down/);
  at(table);
  assert.throws(()=>practice({sit:table}),/empty dining/);
  at({...view().layout.entrance});
  assert.throws(()=>practice({sit:spare}),/Walk up/);
  at(spare);
  db.prepare("INSERT INTO floor_tools VALUES(?,?,'mop')").run(shift,account.characterId);
  assert.throws(()=>practice({sit:spare}),/carrying/);
  db.prepare("DELETE FROM floor_tools WHERE worker=?").run(account.characterId);
  const seat=practice({sit:spare});
  assert.deepEqual(practice({sit:spare}),seat);
  assert.equal(view().trainingTables[0].tableObjectId,spare);
  assert.throws(()=>send("move",{x:1,y:0}),/Stand up/);
  assert.throws(()=>send("task.claim",{}),/Stand up/);
  assert.equal(practice(request).tableObjectId,spare);
  practice({leave:true});
  assert.deepEqual(view().trainingTables,[]);
  practice({sit:spare});
  live.leave(account,shift,false);
  assert.equal(db.prepare("SELECT count(*) n FROM training_tables").get().n,0);
});

test("eight ready drinks leave numbered rail slots in two selective trips",t=>{
  const {db,party,at,send,objectId,wellId,greet,view,order,mix,glass,serve}=floor(t,"quiet","manager",8);
  greet();
  at(objectId);
  const tickets=Array.from({length:8},(_,i)=>order(i%2?"peach-tea":"mocha",i+1));
  const bill=checkCents(db,party),trays=tickets.map(id=>mix(id));
  assert.equal(view().bar.ready.length,8);
  assert.equal(new Set(view().bar.ready.map(r=>r.slot)).size,8);
  const station=view().layout.objects.find(o=>o.definitionId==="service-station").id;
  at(station);
  send("floor.tray",{objectId:station,operation:"take",size:"small"});
  at(wellId+":pickup");
  assert.throws(()=>send("task.claim",{taskId:trays[0],drinkLoads:trays.slice(1,5),visual:true}),/large tray/);
  assert.equal(view().bar.ready.length,8);
  for(const group of [[1,3,5,7],[0,2,4,6]]){
    at(wellId+":pickup");
    const [taskId,...drinkLoads]=group.map(i=>trays[i]);
    const {challenge}=send("task.claim",{taskId,drinkLoads,visual:true});
    const receipt=send("task.action",{taskId,phase:0,inputs:visualAnswer(challenge)});
    const xp=group[0]===1?240:320;
    assert.deepEqual(receipt.growth,{node:"bartender/fundamentals",role:"bartender",amount:80,xp,
      rank:Math.floor(xp/100),points:Math.floor(xp/100),rankUp:true});
    assert.equal(view().bar.ready.length,group[0]===1?4:0);
    for(const i of group){
      serve(trays[i],[i+1]);
      assert.equal(glass(tickets[i]).status,"served");
    }
  }
  assert.equal(checkCents(db,party),bill);
});

for(const action of ["substitute","refund","shipment"])test("table remedy during an incoming bar shipment · "+action,t=>{
  const {db,party,shift,view,objectId,at,mix,carry,serve,send,greet,order,glass}=floor(t,"quiet");
  greet();
  at(objectId);
  const base=checkCents(db,party),ticketId=order("peach-tea",2),first=glass(ticketId);
  const original=checkCents(db,party);
  assert.ok(original>base);
  db.prepare("UPDATE bar_stock SET loaded=0,reserve=0,incoming=2000,arrives_at=? WHERE restaurant_id=? AND item='peach'")
    .run(Date.now()+20_000,house);
  const target=()=>view().bar.orders.find(row=>row.id===ticketId);
  assert.ok(target().shortage);
  const remedy=(action,drinkId)=>send("bar.resolve",{action,ticketId,partyId:party,original:"peach-tea",drinkId});
  assert.throws(()=>remedy("refund"),/Walk up/);
  at(view().parties.find(p=>p.id===party).tableObjectId);
  remedy("wait");
  assert.equal(target().waiting,true);
  assert.throws(()=>remedy("substitute","lager"),/nonalcoholic/);
  if(action==="shipment"){
    t.mock.timers.tick(20_001);
    assert.throws(()=>remedy("substitute","mocha"),/available now/);
    assert.equal(target().label,"Peach tea");
  }else{
    remedy(action,"mocha");
    assert.throws(()=>remedy(action,"mocha"),/changed/);
  }
  const now=glass(ticketId);
  assert.deepEqual([now.ordered_at,now.due_at,now.seat,now.price],[first.ordered_at,first.due_at,2,first.price]);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM bar_glasses WHERE source=?").get(first.source).n,1);
  if(action==="refund"){
    assert.equal(now.status,"void");
    assert.equal(target(),undefined);
    assert.equal(checkCents(db,party),base);
    assert.equal(db.prepare("SELECT state FROM service_tasks WHERE id=?").get(first.source).state,"completed");
  }else{
    if(action==="substitute"){
      assert.equal(JSON.parse(now.recipe).id,"mocha");
      const tray=mix(ticketId);
      carry(tray);
      serve(tray,[2]);
      assert.equal(glass(ticketId).status,"served");
    }
    assert.equal(checkCents(db,party),original);
  }
});

function settleBar({db,party,shift,live},paid=true,discount=0){
  if(discount)db.prepare("INSERT INTO pos_checks(party_id,discount_cents,percent) VALUES(?,?,20)").run(party,discount);
  if(paid){
    const id=live.createTask(shift,"server-split-payment",party,null,{});
    db.prepare("UPDATE service_tasks SET state='completed',completed_at=? WHERE id=?").run(Date.now(),id);
  }
  db.prepare("UPDATE parties SET state='departed',service_phase='departed',departed_at=? WHERE id=?").run(Date.now(),party);
  live.finalizeReview(party);
  payBarCommission(db,party); // A retried settlement cannot repeat a payment.
  return db.prepare("SELECT * FROM bar_commissions WHERE party_id=?").all(party);
}

test("bartenders split net paid well sales by glass, including NPC labor, without reducing wages or tips",t=>{
  const f=floor(t,"quiet","bartender");
  const {db,live,worker,party,shift,account,greet,at,objectId,wellId,order,mix,glass,carry,serve}=f;
  greet();
  at(objectId);
  const first=order("peach-tea"),second=order("mocha",2),a=mix(first);
  const job=barJobs(db,shift,house,[wellId],Date.now(),false).find(j=>j.barJob.id===second);
  npcMix(db,shift,house,"npc/bartender",3,job.barJob,Date.now()+15000,(p,c)=>live.barTray(shift,p,c));
  const b=glass(second).tray;
  carry(a);carry(b);serve(a,[1]);serve(b,[2]);
  const cash=()=>db.prepare("SELECT cash_cents FROM characters WHERE id=?").get(worker).cash_cents;
  const start=cash();
  const amount=glass(first).price+glass(second).price;
  const before=live.settlementPreview(shift).balance;
  const records=settleBar(f,true,Math.round(checkCents(db,party)*.2));
  assert.equal(records.length,2);
  const player=records.find(r=>r.mixer===worker),npc=records.find(r=>r.mixer==="npc/bartender");
  assert.equal(player.paid_at,null);
  assert.equal(player.share_bp,500);
  assert.equal(player.sales_cents,glass(first).price*.8);
  assert.equal(npc.sales_cents,glass(second).price*.8);
  assert.equal(player.amount_cents+npc.amount_cents,Math.round(amount*.04));
  const after=live.settlementPreview(shift).balance;
  assert.equal(after.wagesCents-before.wagesCents,player.amount_cents);
  assert.equal(after.npcWagesCents-before.npcWagesCents,npc.amount_cents);
  assert.equal(cash(),start);
  live.leave(account,shift);
  const receipt=lastPay(db,shift,worker);
  assert.equal(receipt.barShareBp,500);
  assert.equal(receipt.barSalesCents,player.sales_cents);
  assert.equal(receipt.barCommissionCents,player.amount_cents);
  assert.equal(cash()-start,receipt.wagesCents+receipt.tipCents+player.amount_cents-(receipt.familyContributionCents??0));
  assert.equal(shiftPayroll(db,shift,Date.now()).bar,player.amount_cents);
});

test("a pending pickup cannot increase the tip or commission on a settled receipt",t=>{
  const f=floor(t,"quiet","bartender");
  const {db,party,worker,greet,at,objectId,order,mix,carry,serve,send}=f;
  greet();recordGreeting(db,party,worker);
  at(objectId);
  const id=order("peach-tea"),paid=checkCents(db,party);
  const hold=order("mocha",2);
  assert.ok(checkCents(db,party)>paid);
  const ready=mix(id),pending=mix(hold);
  carry(ready);serve(ready,[1]);
  const [record]=settleBar(f);
  assert.equal(record.sales_cents,f.glass(id).price);
  assert.equal(db.prepare("SELECT check_cents FROM server_tips WHERE party_id=?").get(party).check_cents,paid);
  at(objectId);
  assert.throws(()=>send("table.receipt",{objectId,partyId:party,totalCents:paid,action:"discount",percent:10}),/closed/);
  assert.equal(f.task(pending).state,"open");
});

test("a mixer cannot earn commission by serving another character on their account",t=>{
  const f=floor(t,"quiet","bartender");
  const {db,party,account,greet,at,objectId,order,mix,carry,serve}=f;
  const sibling=addCharacter(db,reg,account,"Morgan");
  greet();at(objectId);
  const tray=mix(order("peach-tea"));
  carry(tray);serve(tray,[1]);
  db.prepare("UPDATE parties SET guest_character_id=? WHERE id=?").run(sibling.characterId,party);
  assert.ok(checkCents(db,party)>0);
  assert.deepEqual(settleBar(f),[]);
});

test("a check paid after the bartender clocks out credits the original bartender once",t=>{
  const f=floor(t,"quiet","bartender");
  const {db,live,shift,worker,account,greet,at,objectId,order,mix,glass,carry,serve}=f;
  greet();at(objectId);
  const id=order("peach-tea"),a=mix(id);
  carry(a);serve(a,[1]);
  live.leave(account,shift);
  const cash=()=>db.prepare("SELECT cash_cents FROM characters WHERE id=?").get(worker).cash_cents;
  const start=cash();
  const [sale]=settleBar(f);
  assert.equal(sale.sales_cents,glass(id).price);
  assert.ok(sale.paid_at);
  assert.equal(cash()-start,Math.round(glass(id).price*.05));
});

for(const reason of ["unpaid","comped","void","not delivered","manager relief"]){
  test("no bar commission for "+reason,t=>{
    const f=floor(t,"quiet",reason==="manager relief"?"manager":"bartender");
    const {db,party,greet,at,objectId,order,mix,carry,serve}=f;
    greet();at(objectId);
    const id=order("peach-tea"),a=mix(id);
    if(reason==="void")db.prepare("UPDATE bar_glasses SET status='void' WHERE id=?").run(id);
    else if(reason!=="not delivered"){carry(a);serve(a,[1])}
    if(reason==="comped")db.prepare("INSERT INTO checkin_requests VALUES(?,?,?,1,'Peach tea','credit',?,?)")
      .run(party,f.worker,a,checkCents(db,party),Date.now());
    assert.deepEqual(settleBar(f,reason!=="unpaid"),[]);
  });
}

test("the default NPC share leaves a contribution after restocking, even with the largest POS discount",t=>{
  const {db}=floor(t);
  const {menu,stock}=barOffice(db,house);
  let low=Infinity,profit=0;
  for(const drink of menu){
    const expense=barRecipe(drink.id).ingredients.reduce((sum,step)=>{
      const row=stock.find(item=>item.id===step.id);
      return sum+Math.ceil(step.ml*row.cents/row.unitMl);
    },0);
    const paid=Math.round(drink.priceCents*.8),net=paid-Math.round(paid*DEFAULT_BAR_SHARE_BP/10000)-expense;
    assert.ok(net>0,drink.id+" brings in "+net+" cents");
    low=Math.min(low,net);
    profit+=net;
  }
  t.diagnostic(menu.length+" recipes, "+low+" cents minimum, "+Math.round(profit/menu.length)+" cents mean after stock and share");
});

test("a manager can assign bar relief and send a bartender back to a working well",t=>{
  const {db,send,view,wellId}=floor(t);
  const staff=()=>view().managerFloor.staff;
  const server=staff().find(p=>p.homeRoleId==="server");
  const bartender=staff().find(p=>p.homeRoleId==="bartender");
  const move=(p,roleId)=>send("manager.assign",{slot:p.slot,roleId});
  move(bartender,"server");
  move(server,"bartender");
  const cover=staff().find(p=>p.slot===server.slot);
  assert.equal(cover.roleId,"bartender");
  assert.equal(cover.level,Math.max(1,server.level-1));
  move(server,"server");
  move(bartender,"bartender");
  assert.equal(staff().find(p=>p.slot===bartender.slot).roleId,"bartender");
  db.prepare("UPDATE object_instances SET state='broken',wear=100 WHERE id=?").run(wellId);
  assert.throws(()=>move(server,"bartender"),/working bar/);
});
test("Every well recipe has a measurable pour and a timed finish",()=>{
  assert.ok(barIds.length>=14);
  for(const id of barIds){
    const recipe=barRecipe(id),input=ideal(recipe);
    assert.equal(judgePour(recipe,input,30_000).score,100,id);
    assert.throws(()=>judgePour(recipe,input,0),{status:409});
    if(recipe.blendMs)assert.throws(()=>judgePour(recipe,{...input,blendMs:0},30_000),{status:400});
    assert.throws(()=>judgePour(recipe,{...input,iceScoops:input.iceScoops?0:1},30_000),/ice/);
    if(recipe.shakeStrokes)assert.throws(()=>judgePour(recipe,{...input,shakeStrokes:recipe.shakeStrokes-1},30_000),/shaking/);
  }
});

test("every mixed recipe has products and a measured pour, with ordinary single-pours left to service",t=>{
  const db=createDatabase(":memory:",reg);
  t.after(()=>db.close());
  const stock=()=>inventory(db,house,Date.now());
  const ids=new Set(stock().map(s=>s.id));
  for(const item of catalog.filter(i=>i.kind==="drink")){
    const recipe=barRecipe(item.id);
    const alcohol=item.mix.some(s=>["Lager","Amber ale","Red wine","White wine","Sparkling wine","Rum","Vodka","Whiskey"].includes(s.label));
    if(!alcohol && item.mix.length===1){
      assert.equal(recipe,undefined,item.id);
      continue;
    }
    assert.equal(recipe.alcoholic,alcohol,item.id);
    assert.deepEqual(recipe.ingredients.map(i=>[i.label,i.ml]),item.mix.map(i=>[i.label,i.ml]));
    assert.ok(recipe.ingredients.every(i=>ids.has(i.id)),item.id);
  }
  // A pre-update bar is missing the new products. Preserve existing stock
  // exactly, even an empty bottle with a delivery already scheduled.
  db.prepare("DELETE FROM bar_stock WHERE restaurant_id=? AND item='soda'").run(house);
  db.prepare("UPDATE bar_stock SET loaded=0,reserve=0,incoming=1000,arrives_at=? WHERE restaurant_id=? AND item='lime'").run(Date.now()+60_000,house);
  assert.equal(stock().find(s=>s.id==="soda").available,2000);
  const lime=stock().find(s=>s.id==="lime");
  assert.deepEqual([lime.available,lime.reserve,lime.incoming],[0,0,1000]);
});

test("separate bar pickups share the first handoff clock for an opening round",t=>{
  const {db,live,party,shift,view,task,glass,mix,carry,serve}=floor(t,"quiet");
  db.prepare(`UPDATE party_orders SET drink_id='lime',guest_voice=json_set(guest_voice,'$.board.variations.lime','peach-tea') WHERE party_id=?`).run(party);
  const source=live.createTask(shift,beverage,party,null,{drinkId:"lime",openingRound:true,drinkSeats:[1,2]});
  const tickets=view().bar.tickets.filter(ticket=>glass(ticket.id).source===source).sort((a,b)=>a.seat-b.seat);
  const first=mix(tickets[0].id);
  carry(first);serve(first,[1]);
  const served=Date.now(),second=mix(tickets[1].id);
  carry(second);
  t.mock.timers.tick(served+60_001-Date.now());
  serve(second,[2]);
  assert.equal(JSON.parse(task(second).context_json).splitDelayMs,60_001);
  assert.equal(task(source).state,"completed");
});

test("an unticketed frozen cocktail debits once, pairs only with a verified order and delivers on the original check",t=>{
  const {db,wellId,view,send,party,at,objectId,order,greet,glass,carry,serve,worker}=floor(t,"quiet","bartender");
  greet();
  const recipe=barRecipe("island");
  const initial=checkCents(db,party),before=view().bar;
  assert.deepEqual([...before.menu,...before.offMenu].map(d=>d.id).sort(),[...barIds].sort());
  at(wellId);
  assert.throws(()=>send("bar.claim",{wellId,recipeId:"fake"}),/recipe/);
  const {ticketId}=send("bar.claim",{wellId,recipeId:recipe.id});
  assert.deepEqual(view().bar.preparing.map(j=>j.id),[ticketId]);
  assert.equal(view().bar.tickets.length,0);
  assert.throws(()=>send("bar.claim",{wellId,recipeId:recipe.id}),/already/);
  const mix={wellId,ticketId,slot:7,destination:"pass",...ideal(recipe)};
  assert.throws(()=>send("bar.keep",mix),/Finish the pour/);
  t.mock.timers.tick(18000);
  for(const patch of [{slot:0},{slot:7.5},{slot:9},{ticketSlot:7},{destination:"guest"},{destination:"carry"}]){
    assert.throws(()=>send("bar.keep",{...mix,...patch}),/numbered pad/);
  }
  assert.throws(()=>send("bar.keep",{...mix,pours:mix.pours.toReversed()}),/recipe in order/);
  assert.deepEqual(view().bar.stock,before.stock);
  const key=randomUUID(),success=send("bar.keep",mix,key);
  assert.equal(success.slot,7);
  assert.ok(!success.growth && success.openPour);
  assert.equal(send("bar.keep",mix,key).slot,7);
  assert.throws(()=>send("bar.keep",mix),{status:409});
  const staged=view().bar;
  assert.equal(staged.ready[0].seat,0);
  assert.equal(staged.orders.length,0);
  assert.equal(staged.ice[wellId].remaining,before.ice[wellId].remaining-2);
  for(const i of recipe.ingredients)assert.equal(staged.stock[i.id],before.stock[i.id]-i.ml);
  assert.equal(checkCents(db,party),initial);
  assert.equal(db.prepare("SELECT count(*) n FROM bar_glasses WHERE party_id=?").get(party).n,0);
  at(objectId);
  assert.throws(()=>order(recipe.id),/ID/);
  at(view().parties.find(p=>p.id===party).tableObjectId);
  inspectCards(decision=>send("bar.id",{partyId:party,seat:1,...decision}));
  at(objectId);
  db.prepare("UPDATE bar_ids SET age=25 WHERE party_id=? AND seat=1").run(party);
  db.prepare("UPDATE bar_stock SET loaded=0,reserve=0 WHERE restaurant_id=? AND item='rum'").run(house);
  const sale=order(recipe.id),other=order("peach-tea",2),original=glass(sale);
  assert.equal(view().bar.tickets.find(j=>j.id===sale).preparedId,ticketId);
  const pair={wellId,ticketId:sale,preparedId:ticketId,slot:7};
  at(wellId);
  assert.throws(()=>send("bar.claim",{...pair,ticketId:other}),/reserved pad/);
  assert.throws(()=>send("bar.claim",{...pair,slot:2}),/reserved pad/);
  assert.throws(()=>send("bar.keep",{...pair,destination:"discard"}),/guest/);
  db.prepare("UPDATE bar_ids SET age=19 WHERE party_id=? AND seat=1").run(party);
  assert.throws(()=>send("bar.claim",pair),/guest/);
  db.prepare("UPDATE bar_ids SET age=25 WHERE party_id=? AND seat=1").run(party);
  db.prepare("UPDATE bar_glasses SET recipe=json_set(recipe,'$.modifiers',json('[\"no ice\"]')) WHERE id=?").run(sale);
  assert.throws(()=>send("bar.claim",pair),/recipe/);
  db.prepare("UPDATE bar_glasses SET recipe=? WHERE id=?").run(original.recipe,sale);
  const charged=checkCents(db,party),stock=view().bar.stock;
  const matched=send("bar.claim",pair);
  assert.ok(matched.paired && !matched.growth);
  assert.throws(()=>send("bar.claim",pair),{status:409});
  assert.deepEqual(view().bar.stock,stock);
  assert.equal(view().bar.ice[wellId].remaining,staged.ice[wellId].remaining);
  assert.deepEqual(view().bar.ready.map(g=>[g.id,g.slot,g.seat]),[[sale,7,1]]);
  assert.equal(glass(sale).mixer,worker);
  assert.equal(glass(sale).ordered_at,original.ordered_at);
  assert.equal(glass(sale).price,original.price);
  carry(glass(sale).tray);
  serve(glass(sale).tray);
  assert.equal(glass(sale).status,"served");
  assert.equal(checkCents(db,party),charged);
});

test("preparations respect reserved bottles, releases, occupied pads, stock loss on discard and collisions",t=>{
  const {db,shift,at,send,view,wellId,order,greet,objectId}=floor(t);
  const recipe=barRecipe("peach-tea");
  const claim=()=>send("bar.claim",{wellId,recipeId:recipe.id}).ticketId;
  const stage=(ticketId,slot)=>send("bar.keep",{ticketId,wellId,slot,destination:"pass",...ideal(recipe)});
  greet();at(objectId);order(recipe.id);
  at(wellId);
  const stock=db.prepare("UPDATE bar_stock SET loaded=?,reserve=0 WHERE restaurant_id=? AND item='peach'");
  stock.run(45,house);
  assert.throws(claim,/reserved/);
  stock.run(450,house);
  send("bar.release",{ticketId:claim(),wellId});
  assert.equal(view().bar.preparing.length,0);
  claim();
  barCleanup(db,shift,Date.now()+120001);
  assert.equal(view().bar.preparing.length,0);
  const first=claim();
  t.mock.timers.tick(18000);
  stage(first,4);
  const second=claim();
  t.mock.timers.tick(18000);
  assert.throws(()=>stage(second,4),/occupied/);
  stage(second,6);
  const before=view().bar.stock;
  const discard={wellId,destination:"discard",preparedId:second,slot:6};
  assert.throws(()=>send("bar.keep",{...discard,slot:4}),/pad changed/);
  assert.ok(send("bar.keep",discard).discarded);
  assert.throws(()=>send("bar.keep",discard),/pad changed/);
  assert.deepEqual(view().bar.stock,before);
  assert.deepEqual(view().bar.ready.map(g=>g.slot),[4]);
  const ticketId=claim();
  const crash={ticketId,wellId,item:"peach",index:0,other:1};
  assert.ok(send("bar.break",crash).broken);
  assert.throws(()=>send("bar.break",crash),{status:409});
  assert.equal(view().bar.preparing.length,0);
  assert.ok(view().bar.ice[wellId].crackedAt);
});

test("the ticket must match its exact free pad, and carrying away reserves only the dragged glass",t=>{
  const {db,live,party,shift,at,send,view,task,wellId,worker,glass,serve}=floor(t,"quiet","bartender",3);
  db.prepare(`UPDATE party_orders SET drink_id='lime',guest_voice=json_set(guest_voice,'$.board.variations.lime','peach-tea') WHERE party_id=?`).run(party);
  live.createTask(shift,beverage,party,null,{drinkId:"lime"});
  const [one,two,three]=view().bar.tickets.filter(t=>t.recipe.id==="peach-tea");
  at(wellId);
  const pour=ticket=>{
    send("bar.claim",{ticketId:ticket.id,wellId});
    t.mock.timers.tick(18000);
    return {wellId,ticketId:ticket.id,...ideal(ticket.recipe)};
  };
  const first={...pour(one),destination:"pass",slot:7,ticketSlot:7};
  const before=view().bar.stock;
  assert.throws(()=>send("bar.keep",{...first,destination:undefined,slot:undefined,ticketSlot:undefined}),{status:400});
  for(const patch of [{slot:undefined,ticketSlot:undefined},{ticketSlot:2},{ticketSlot:9,slot:9},{slot:0,ticketSlot:0},{slot:2.5,ticketSlot:2.5}]){
    assert.throws(()=>send("bar.keep",{...first,...patch}),/same numbered pad/);
  }
  assert.deepEqual(view().bar.stock,before);
  assert.equal(send("bar.keep",first).slot,7);
  assert.equal(glass(one.id).slot,7);
  const second=pour(two);
  const stocked=view().bar.stock;
  assert.throws(()=>send("bar.keep",{...second,destination:"pass",slot:7,ticketSlot:7}),/occupied/);
  assert.deepEqual(view().bar.stock,stocked);
  assert.equal(glass(two.id).status,"mixing");
  const key=randomUUID(),payload={...second,destination:"carry"};
  const {carrying}=send("bar.keep",payload,key);
  assert.equal(send("bar.keep",payload,key).carrying,carrying);
  assert.notEqual(carrying,glass(one.id).tray);
  assert.equal(task(carrying).claimed_by_character_id,worker);
  assert.deepEqual(JSON.parse(task(carrying).context_json).trayPositions,[252*1024+540]);
  assert.equal(glass(two.id).status,"carried");
  assert.equal(glass(two.id).slot,null);
  assert.deepEqual(view().bar.ready.map(row=>row.slot),[7]);
  assert.throws(()=>send("task.claim",{taskId:carrying,visual:true}),{status:409});
  const third=pour(three),stock=view().bar.stock;
  assert.throws(()=>send("bar.keep",{...third,destination:"carry"}),/Finish the load/);
  assert.deepEqual(view().bar.stock,stock);
  assert.equal(glass(three.id).status,"mixing");
  send("bar.release",{ticketId:three.id,wellId});
  serve(carrying);
  assert.equal(glass(two.id).status,"served");
  assert.equal(glass(one.id).status,"ready");
});

test("counter handoff serves only the ordering stool, even alongside a matching glass waiting on the pass",t=>{
  const {db,live,party,shift,at,send,view,task,wellId,glass,mix}=floor(t,"quiet","bartender");
  const pair=view().layout.objects.find(o=>o.definitionId==="bar-pair").id;
  db.prepare(`UPDATE party_orders SET drink_id='lime',guest_voice=json_set(guest_voice,'$.board.variations.lime','peach-tea') WHERE party_id=?`).run(party);
  const source=live.createTask(shift,beverage,party,null,{drinkId:"lime"});
  const [one,two]=view().bar.tickets.filter(t=>t.recipe.id==="peach-tea");
  const pass=mix(one.id);
  send("bar.claim",{wellId,ticketId:two.id});
  t.mock.timers.tick(18000);
  const payload={wellId,ticketId:two.id,...ideal(two.recipe),destination:"guest",seat:two.seat};
  assert.throws(()=>send("bar.keep",payload),/at this bar/);
  db.prepare("UPDATE party_tables SET object_id=? WHERE party_id=?").run(pair,party);
  assert.ok(view().bar.tickets.find(t=>t.id===two.id).counterWells.includes(wellId));
  assert.throws(()=>send("bar.keep",{...payload,seat:one.seat}),/ordering|ordered/);
  assert.equal(glass(two.id).status,"mixing");
  const key=randomUUID();
  const reply=send("bar.keep",payload,key);
  assert.equal(reply.growth.role,"bartender");
  assert.equal(glass(two.id).status,"served");
  assert.equal(glass(two.id).slot,null);
  assert.equal(task(reply.handoff).state,"completed");
  assert.equal(task(source).state,"open");
  assert.deepEqual(view().bar.ready.map(g=>g.id),[one.id]);
  assert.equal(view().bar.tickets.length,0);
  assert.deepEqual(JSON.parse(task(pass).context_json).drinkSeats,[one.seat]);
  assert.equal(send("bar.keep",payload,key).handoff,reply.handoff);
  assert.throws(()=>send("bar.keep",payload),{status:409});
});

test("nonalcoholic first round and refill route to the well, never the fountain, without an ID check",t=>{
  const {db,live,party,shift,at,send,view,task,wellId,glass,mix,carry,serve}=floor(t,"quiet");
  db.prepare(`UPDATE party_orders SET drink_id='lime',guest_voice=json_set(guest_voice,'$.board.variations.lime','peach-tea') WHERE party_id=?`).run(party);
  const round=live.createTask(shift,beverage,party,null,{drinkId:"lime"});
  const opening=view();
  assert.ok(!opening.tasks.some(row=>row.id===round));
  assert.ok(!opening.pourMenu.some(i=>barRecipe(i.id)));
  assert.equal(opening.bar.ids.filter(i=>i.partyId===party).length,0);
  assert.throws(()=>send("floor.pour",{drink:"peach-tea"}),/bar well/);
  const tickets=opening.bar.tickets.filter(ticket=>ticket.recipe.id==="peach-tea");
  assert.deepEqual(tickets.map(i=>i.seat),[1,2]);
  const first=tickets[0].id;
  at(wellId);
  send("bar.claim",{wellId,ticketId:first});
  send("bar.release",{ticketId:first});
  assert.equal(view().bar.stock.peach,opening.bar.stock.peach);
  const tray=mix(first);
  assert.equal(mix(tickets[1].id),tray);
  assert.equal(view().bar.stock.peach,opening.bar.stock.peach-90);
  carry(tray);
  serve(tray);
  assert.equal(task(round).state,"completed");
  const follow=live.createTask(shift,beverage,party,null,{drinkId:"lime",part:"refill",earlyRefill:true,refillSeat:1});
  const refill=view().bar.tickets.filter(i=>glass(i.id).source===follow);
  assert.equal(refill.length,1);
  assert.equal(refill[0].seat,2);
  const jobs=barJobs(db,shift,house,[wellId],Date.now(),false);
  assert.equal(jobs[0].barJob.id,refill[0].id);
  npcMix(db,shift,house,"npc/bartender",3,jobs[0].barJob,Date.now()+15000,
    (party,ctx)=>live.barTray(shift,party,ctx));
  assert.equal(glass(refill[0].id).status,"ready");
  const repeat=glass(refill[0].id).tray;
  carry(repeat);
  serve(repeat,[2]);
  assert.equal(task(follow).state,"completed");
});

test("a broken well returns mixed drinks and shakes to the service station, never liquor",t=>{
  const {db,worker,view,send,at,live,party,shift,task}=floor(t);
  setMenu(db,house,worker,{mains:["house"],drinks:["lime","orange","sunset","soda"],
    variations:{lime:"berry-shake",orange:"mocha",sunset:"ginger-mule",soda:"coffee"},bulk:false});
  assert.deepEqual(view().pourMenu.map(i=>i.id),["coffee"]);
  db.prepare("UPDATE object_instances SET state='broken',wear=100 WHERE restaurant_id=? AND definition_id='bar-well'").run(house);
  const fallback=view();
  assert.ok(!fallback.bar);
  assert.deepEqual(fallback.pourMenu.map(i=>i.id).sort(),["berry-shake","coffee","mocha","sunrise"]);
  db.prepare(`UPDATE party_orders SET guest_voice=json_set(guest_voice,'$.board.variations.lime','berry-shake') WHERE party_id=?`).run(party);
  const round=live.createTask(shift,beverage,party,null,{drinkId:"lime"});
  assert.ok(!JSON.parse(task(round).context_json).barRound);
  at(fallback.layout.objects.find(o=>o.definitionId==="service-station").id);
  assert.throws(()=>send("floor.pour",{drink:"ginger-mule"}),/bar well/);
  const pour=send("floor.pour",{drink:"berry-shake"});
  const ctx=JSON.parse(task(pour.taskId).context_json);
  assert.equal(ctx.roundId,round);
  assert.equal(ctx.roundSize,2);
  assert.equal(ctx.drinkLabel,"Strawberry shake");
});

test("a zero-proof POS order keeps its single seat, price and mug through a duplicate and a pass",t=>{
  const {db,party,at,objectId,send,greet,view,mix,carry,serve,glass,task}=floor(t);
  greet();
  at(objectId);
  const key=randomUUID(),submit=()=>send("bar.order",{objectId,partyId:party,seat:2,drinkId:"mocha",verified:false},key);
  const before=checkCents(db,party);
  const {ticketId}=submit();
  assert.equal(submit().ticketId,ticketId);
  const bill=before+glass(ticketId).price;
  assert.equal(checkCents(db,party),bill);
  assert.equal(view().bar.tickets.filter(t=>t.id===ticketId).length,1);
  const tray=mix(ticketId);
  const details=JSON.parse(task(tray).context_json).servingDetails;
  assert.equal(details.glass,"mug");
  assert.equal(details.temperature,"hot");
  carry(tray);
  assert.deepEqual(serve(tray,[1]).servingCorrection.seats,[2]);
  assert.equal(glass(ticketId).status,"served");
  assert.equal(checkCents(db,party),bill);
  assert.equal(glass(ticketId).seat,2);
});
test("different bar orders share one balance step and keep their own seats, prices and tickets",t=>{
  const {at,db,objectId,party,greet,order,mix,wellId,send,task,glass,serve,view}=floor(t);
  greet();
  at(objectId);
  const first=order("peach-tea"),second=order("mocha",2),bill=checkCents(db,party);
  const a=mix(first),b=mix(second);
  assert.notEqual(a,b);
  const claim=()=>send("task.claim",{taskId:a,drinkLoads:[b],visual:true});
  assert.throws(claim,/bar pickup/);
  at(wellId+":pickup");
  assert.throws(claim,/Take a tray/);
  const station=view().layout.objects.find(o=>o.definitionId==="service-station").id;
  at(station);
  send("floor.tray",{objectId:station,operation:"take",size:"small"});
  at(wellId+":pickup");
  assert.deepEqual(claim().challenge.parts.map(p=>p.drinkArt.id),["peach-tea","mocha"]);
  assert.throws(()=>send("task.claim",{taskId:b,visual:true}),{status:409});
  send("task.release",{taskId:a});
  assert.deepEqual([task(a).state,task(b).state],["open","open"]);
  assert.equal(view().bar.ready.length,2);
  const {challenge}=claim();
  assert.equal(challenge.parts[1].drinkArt.glass,"mug");
  send("task.action",{taskId:a,phase:0,inputs:visualAnswer(challenge)});
  assert.deepEqual([glass(first).status,glass(second).status],["carried","carried"]);
  assert.equal(view().bar.ready.length,0);
  assert.deepEqual([a,b].map(id=>JSON.parse(task(id).context_json).drinkRun),[a,a]);
  serve(b,[2]);
  assert.deepEqual([glass(first).status,glass(second).status],["carried","served"]);
  serve(a,[1]);
  assert.equal(glass(first).status,"served");
  assert.equal(checkCents(db,party),bill);
});

test("a runner can add a second drink, move between pickup counters and spill only unserved glasses",t=>{
  const {at,db,objectId,greet,order,mix,wellId,send,task,glass,carry,serve,view,live,worker,shift}=floor(t);
  setMenu(db,house,worker,{mains:["house"],drinks:["soda"],variations:{},bulk:false});
  greet();
  at(objectId);
  const first=order("peach-tea"),second=order("mocha",2);
  const a=mix(first),b=mix(second);
  const station=view().layout.objects.find(o=>o.definitionId==="service-station").id;
  at(station);
  const {taskId}=send("floor.pour",{drink:"soda"});
  for(let guard=0;task(taskId).state==="claimed" && guard<8;guard++){
    const step=view().tasks.find(row=>row.id===taskId);
    t.mock.timers.tick(4500);
    send("task.action",{taskId,phase:step.phaseIndex,inputs:visualAnswer(step.challenge)});
  }
  const c=view().tasks.find(row=>row.context.pourId===taskId).id;
  at(wellId+":pickup");
  assert.throws(()=>send("task.claim",{taskId:a,visual:true,drinkLoads:[c]}),/own counter/);
  carry(a);
  carry(b);
  at(station);
  assert.throws(()=>send("floor.pour",{drink:"soda"}),/carrying/);
  const {challenge}=send("task.claim",{taskId:c,visual:true});
  assert.equal(challenge.balance.weights.length,3);
  assert.deepEqual(challenge.parts.slice(1).map(part=>part.drinkArt.id).sort(),["mocha","peach-tea"]);
  const inputs=visualAnswer(challenge);
  send("task.action",{taskId:c,phase:0,inputs});
  assert.deepEqual([a,b,c].flatMap(id=>JSON.parse(task(id).context_json).trayPositions).sort(),[...inputs].sort());
  assert.deepEqual([a,b,c].map(id=>JSON.parse(task(id).context_json).drinkRun),[a,a,a]);
  serve(b,[2]);
  live.onImpact(shift,worker,{force:1,wet:true,fall:true},{});
  assert.deepEqual([glass(first).status,glass(second).status],["waiting","served"]);
  assert.deepEqual([task(a).state,task(b).state,task(c).state],["expired","completed","expired"]);
  assert.equal(task(taskId).state,"expired");
  assert.equal(db.prepare("SELECT attempts FROM bar_glasses WHERE id=?").get(first).attempts,1);
});

test("A frozen round goes through the well and pickup rail, then advances the original ticket exactly once",t=>{
  const {shift,db,live,party,task,view,send,wellId,at,mix,carry,serve,glass}=floor(t);
  for(const seat of [1,2])db.prepare("INSERT OR REPLACE INTO bar_ids(party_id,seat,age,checked_by) VALUES(?,?,26,'house')").run(party,seat);
  db.prepare(`UPDATE party_orders SET drink_id='sunset',guest_voice=json_set(guest_voice,'$.board.variations.sunset','island') WHERE party_id=?`).run(party);
  const source=live.createTask(shift,beverage,party,null,{drinkId:"sunset",deliverGlass:true});
  const {bar,tasks}=view();
  assert.ok(!tasks.some(t=>t.id===source));
  const drinks=bar.tickets.filter(i=>i.recipe.id==="island");
  assert.equal(drinks.length,2);
  const [a,b]=drinks.map(t=>t.id);
  assert.throws(()=>send("bar.claim",{wellId,ticketId:a}),{status:409});
  at(wellId);
  send("bar.claim",{wellId,ticketId:a});
  assert.throws(()=>send("bar.claim",{wellId,ticketId:b}),{status:409});
  assert.throws(()=>send("bar.keep",{wellId,ticketId:a,destination:"pass",slot:1,ticketSlot:1,...ideal(drinks[0].recipe)}),{status:409});
  send("bar.release",{ticketId:a});
  assert.deepEqual(view().bar.stock,bar.stock);
  const tray=mix(a);
  assert.equal(mix(b),tray);
  assert.equal(view().bar.ready.length,2);
  for(const item of drinks[0].recipe.ingredients)
    assert.equal(view().bar.stock[item.id],bar.stock[item.id]-item.ml*2);
  assert.equal(task(source).state,"open");
  carry(tray);
  assert.equal(view().bar.ready.length,0);
  assert.equal(glass(a).status,"carried");
  serve(tray);
  assert.equal(glass(b).status,"served");
  assert.equal(task(source).state,"completed");
  assert.equal(posAdjustment(db,shift),0);
});
test("Another server can finish a partially delivered round after the runner leaves",t=>{
  const {shift,db,live,party,task,view,send,wellId,mix,carry,glass,account,at}=floor(t);
  const replacement=signup(db,reg,{username:"Runner",displayName:"Runner",email:"runner@test.invalid",password:randomUUID()}).account;
  db.prepare(`INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at)
    SELECT ?,?,id,region_id,'server',? FROM restaurants WHERE id=?`).run(randomUUID(),replacement.characterId,Date.now(),house);
  live.join(replacement,shift,{kind:"employee",roleId:"server"});
  const table=view().parties.find(p=>p.id===party).tableObjectId;
  db.prepare(`UPDATE party_orders SET drink_id='sunset',guest_voice=json_set(guest_voice,'$.board.variations.sunset','berry-shake') WHERE party_id=?`).run(party);
  const source=live.createTask(shift,beverage,party,null,{drinkId:"sunset",deliverGlass:true});
  const [a,b]=view().bar.tickets.sort((a,b)=>a.seat-b.seat).map(t=>t.id);
  const initial=checkCents(db,party);
  const tray=mix(a);
  assert.equal(mix(b),tray);
  carry(tray);
  at(table);
  send("task.claim",{taskId:tray,visual:true});
  send("task.action",{taskId:tray,phase:1,inputs:[1,0],continueServing:true});
  live.leave(account,shift,false);
  assert.equal(glass(a).status,"served");
  assert.equal(glass(b).status,"waiting");
  assert.equal(task(source).state,"open");
  const cover=(type,payload)=>live.handleCommand(replacement,{type,id:randomUUID(),shiftId:shift,payload});
  at(wellId,replacement.characterId);
  cover("bar.claim",{ticketId:b,wellId});
  t.mock.timers.tick(18_000);
  cover("bar.keep",{ticketId:b,wellId,destination:"pass",slot:2,ticketSlot:2,...ideal(JSON.parse(glass(b).recipe))});
  const taskId=glass(b).tray;
  for(const [phase,where] of [wellId+":pickup",table].entries()){
    at(where,replacement.characterId);
    const {challenge}=cover("task.claim",{taskId,visual:true});
    cover("task.action",{taskId,phase,inputs:phase?[2]:visualAnswer(challenge)});
  }
  assert.equal(glass(b).status,"served");
  assert.equal(task(source).state,"completed");
  // This synthetic NPC check has no POS entry, so the original round
  // posts on completion. Neither tray should create an extra charge.
  assert.equal(checkCents(db,party),initial+JSON.parse(task(source).context_json).orderCents);
});

for(const [seed,flaw] of [[0,"expired"],[15,"portrait"],[18,"valid"],[9999,"underage"]]){
  test("tableside ID inspection handles "+flaw+" documents, corrections and duplicate responses",t=>{
    const {db,greet,at,objectId,send,view,order,party}=floor(t,"quiet","manager",2,"inspection-"+seed);
    greet();
    const table=view().parties.find(p=>p.id===party).tableObjectId;
    const ask=(data={},key)=>send("bar.id",{partyId:party,seat:1,...data},key);
    const mood=()=>db.prepare("SELECT satisfaction FROM parties WHERE id=?").get(party).satisfaction;
    const start=mood();
    at(table);
    const card=ask().idCard;
    assert.deepEqual(ask().idCard,card);
    assert.equal(card.today,"2027-04-16");
    assert.equal(card.expires<card.today,flaw==="expired");
    assert.equal(card.photoKey!==party+"/0",flaw==="portrait");
    assert.equal(card.born>"2006-04-16",flaw==="underage");
    const wrong={idNumber:card.number,idDecision:flaw==="valid"?"refuse":"accept"};
    at(objectId);
    assert.throws(()=>ask(wrong),/in person/);
    assert.throws(()=>order("lager"),/ID/);
    at(table);
    const correction=ask(wrong);
    assert.equal(correction.idResult.correct,false);
    assert.deepEqual(ask(wrong).idCard,card);
    assert.equal(mood(),start-3);
    assert.equal(view().bar.ids.length,0);
    const key=randomUUID(),right={idNumber:card.number,idDecision:flaw==="valid"?"accept":"refuse"};
    const answer=ask(right,key);
    assert.deepEqual(ask(right,key),answer);
    assert.equal(answer.idResult.correct,true);
    assert.throws(()=>ask(right),{status:409});
    if(flaw==="expired" || flaw==="portrait"){
      assert.equal(answer.idResult.allowed,false);
      assert.notEqual(answer.idCard.number,card.number);
      assert.equal(view().bar.ids.length,0);
      assert.equal(inspectCards(ask).idResult.allowed,true);
    }else assert.equal(answer.idsChecked,true);
    assert.equal(mood(),start-3);
    assert.equal(view().bar.ids[0].allowed,flaw!=="underage");
    assert.equal(db.prepare("SELECT count(*) n FROM bar_id_presentations WHERE party_id=?").get(party).n,0);
    at(objectId);
    if(flaw==="underage"){
      assert.throws(()=>order("lager"),/21/);
      assert.ok(order("peach-tea"));
    }else assert.ok(order("lager"));
  });
}

test("A POS round requires an open check, enforces ID and cutoff, and retains price and deadline through a discarded tray",t=>{
  const {shift,party,db,greet,at,objectId,send,order,mix,carry,serve,view,glass}=floor(t);
  at(objectId);
  assert.throws(()=>order("lager"),{status:409});
  assert.equal(Number(greet().changes),1);
  assert.throws(()=>order("lager"),/ID/);
  at(view().parties.find(p=>p.id===party).tableObjectId);
  inspectCards(decision=>send("bar.id",{partyId:party,seat:1,...decision}));
  at(objectId);
  db.prepare("UPDATE bar_ids SET age=19 WHERE party_id=? AND seat=1").run(party);
  assert.throws(()=>order("lager"),/21/);
  db.prepare("UPDATE bar_ids SET age=25 WHERE party_id=? AND seat=1").run(party);
  const start=checkCents(db,party);
  const id=order("lager"),original=glass(id);
  assert.throws(()=>order("lager"),/Deliver/);
  assert.equal(checkCents(db,party),start+original.price);
  const tray=mix(id);
  carry(tray);
  const bin=view().cleanup.cans[0];
  at(bin);
  send("floor.discard",{taskId:tray,canId:bin.id});
  assert.equal(glass(id).status,"waiting");
  assert.equal(glass(id).ordered_at,original.ordered_at);
  const again=mix(id);
  carry(again);
  serve(again);
  assert.equal(glass(id).status,"served");
  assert.equal(checkCents(db,party),start+original.price);
  at(objectId);
  const wine=order("white-wine");
  const second=mix(wine);
  carry(second);
  serve(second);
  at(objectId);
  assert.throws(()=>order("ginger-mule"),/Two drinks/);
  assert.ok(order("vanilla-shake"));
});

test("An expired, unmade add-on is removed from the bill and only that diner refuses",t=>{
  const {party,db,greet,live,at,objectId,order,glass,shift}=floor(t);
  greet();
  at(objectId);
  const start=checkCents(db,party);
  const extra=order("berry-shake",2);
  assert.ok(checkCents(db,party)>start);
  live.expireVisits(Date.now()+30*60_000,shift);
  assert.equal(glass(extra).status,"void");
  assert.equal(checkCents(db,party),start);
  assert.deepEqual(db.prepare("SELECT seat FROM order_refusals WHERE party_id=?").all(party).map(r=>r.seat),[2]);
});

test("An incorrect guest never receives the bar drink or a second charge",t=>{
  const {db,party,at,objectId,greet,order,mix,glass,carry,serve}=floor(t);
  greet();
  at(objectId);
  const extra=order("berry-shake",2),bill=checkCents(db,party);
  const tray=mix(extra);
  carry(tray);
  assert.deepEqual(serve(tray,[1]).servingCorrection.seats,[2]);
  assert.equal(glass(extra).status,"served");
  assert.equal(checkCents(db,party),bill);
});

test("Overpour cannot take the last reserved measure from another guest",t=>{
  const {db,greet,at,objectId,order,wellId,send,view,glass,mix}=floor(t);
  greet();
  at(objectId);
  const first=order("vanilla-shake"),second=order("vanilla-shake",2);
  const recipe=JSON.parse(glass(first).recipe),index=recipe.ingredients.findIndex(i=>i.id==="vanilla");
  const {ml,mlPerSec}=recipe.ingredients[index];
  db.prepare("UPDATE bar_stock SET reserve=0,loaded=? WHERE restaurant_id=? AND item='vanilla'").run(ml*2,house);
  assert.equal(view().bar.spare.vanilla,0);
  at(wellId);
  send("bar.claim",{ticketId:first,wellId});
  t.mock.timers.tick(18_000);
  const bad=ideal(recipe);
  bad.pours[index].ms+=Math.round(1000/mlPerSec);
  const before=view().bar.stock;
  assert.throws(()=>send("bar.keep",{ticketId:first,wellId,destination:"pass",slot:3,ticketSlot:3,...bad}),/reserved/);
  assert.deepEqual(view().bar.stock,before);
  send("bar.keep",{ticketId:first,wellId,destination:"pass",slot:3,ticketSlot:3,...ideal(recipe)});
  mix(second);
  assert.equal(view().bar.stock.vanilla,0);
});

test("the office lists just the unmade drinks and nets reserves and incoming stock before ordering",t=>{
  const {db,shift,wellId,objectId,greet,at,order,send,mix,glass}=floor(t);
  greet();
  at(objectId);
  const first=order("peach-tea"),other=order("peach-tea",2);
  const recipe=JSON.parse(glass(first).recipe);
  const need=()=>barOffice(db,house,shift).stock.find(row=>row.id==="peach").demand;
  assert.equal(need(),undefined);
  db.prepare("UPDATE bar_stock SET loaded=10,reserve=0 WHERE restaurant_id=? AND item='peach'").run(house);
  assert.deepEqual(need(),{count:2,ml:90,shortMl:90,units:1,labels:[recipe.label]});
  const buy=()=>barPurchase(db,house,{action:"barStock",item:"peach",count:1},Date.now());
  buy();
  assert.throws(buy,/on the way/);
  assert.equal(need().units,0);
  assert.equal(need().shortMl,90,"the 10 ml remainder cannot cover a single serving");
  t.mock.timers.tick(60_000);
  assert.equal(need().shortMl,0);
  assert.equal(need().count,2);
  at(wellId);
  const {loadId}=send("bar.restock",{wellId,item:"peach"});
  t.mock.timers.tick(20_000);
  send("bar.restock",{wellId,item:"peach",loadId});
  assert.equal(need(),undefined);
  mix(first);
  db.prepare("UPDATE bar_stock SET loaded=0 WHERE restaurant_id=? AND item='peach'").run(house);
  assert.equal(need().count,1,"no second charge for the drink on the rail");
  db.prepare("UPDATE bar_glasses SET status='void' WHERE id=?").run(other);
  assert.equal(need(),undefined);
});

test("an active pour at another well protects the last serving while a coworker is walking",t=>{
  const {db,live,shift,wellId,objectId,greet,at,order,send,glass}=floor(t);
  greet();
  at(objectId);
  const first=order("peach-tea"),second=order("peach-tea",2);
  const jobs=()=>barJobs(db,shift,house,["second"],Date.now(),false);
  const stale=jobs()[0].barJob;
  assert.equal(stale.id,first);
  db.prepare("UPDATE bar_stock SET loaded=45,reserve=0,incoming=1000,arrives_at=? WHERE restaurant_id=? AND item='peach'")
    .run(Date.now()+60_000,house);
  at(wellId);
  send("bar.claim",{ticketId:second,wellId});
  assert.equal(jobs().length,0);
  npcMix(db,shift,house,"npc/bartender",3,stale,Date.now(),(p,c)=>live.barTray(shift,p,c));
  assert.equal(glass(first).status,"waiting");
  assert.equal(glass(second).status,"mixing");
  send("bar.release",{ticketId:second,wellId});
  assert.equal(jobs()[0].barJob.id,first);
});

test("A delayed shipment does not block another guest's ready ingredients",t=>{
  const {db,shift,greet,at,objectId,order,wellId}=floor(t);
  greet();
  at(objectId);
  const held=order("vanilla-shake"),next=order("berry-shake",2);
  db.prepare("UPDATE bar_stock SET reserve=0,loaded=0,incoming=2000,arrives_at=? WHERE restaurant_id=? AND item='vanilla'")
    .run(Date.now()+60_000,house);
  const jobs=()=>barJobs(db,shift,house,[wellId],Date.now(),false);
  assert.equal(jobs()[0].barJob.id,next);
  t.mock.timers.tick(61_000);
  assert.equal(jobs()[0].barJob.id,held);
  assert.equal(jobs()[0].barJob.restock,"vanilla");
  assert.equal(jobs()[0].barJob.ms,20_000);
});

test("Two employees on real sockets can recover a dropped pour and a lost bar tray once",async t=>{
  const {db,live,shift,greet,at,objectId,order,wellId,sessionToken,glass,party,task,carry}=floor(t);
  const other=signup(db,reg,{username:"Tender",displayName:"Tender",email:"bartender@test.invalid",password:randomUUID()});
  db.prepare(`INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at)
    SELECT ?,?,id,region_id,'bartender',? FROM restaurants WHERE id=?`).run(randomUUID(),other.account.characterId,Date.now(),house);
  live.join(other.account,shift,{kind:"employee",roleId:"bartender"});
  greet();
  at(objectId);
  const ticketId=order("vanilla-shake"),bill=checkCents(db,party);
  at(wellId);
  at(wellId,other.account.characterId);
  const server=createServer(),channel=attachRealtime(server,db,live);
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  async function connect(token){
    const socket=new WebSocket("ws://127.0.0.1:"+server.address().port+"/v1/realtime");
    await once(socket,"open");
    function request(packet,expected){
      return new Promise((resolve,reject)=>{
        const timer=setTimeout(()=>{socket.off("message",receive);reject(Error("Missing "+expected))},5000);
        function receive(raw){
          const msg=JSON.parse(raw);
          if(msg.type!==expected && msg.type!=="error")return;
          clearTimeout(timer);
          socket.off("message",receive);
          resolve(msg);
        }
        socket.on("message",receive);
        socket.send(JSON.stringify(packet));
      });
    }
    const auth=await request({type:"auth",token},"ready");
    assert.equal(auth.type,"ready");
    const packet=await request({type:"subscribe",shiftId:shift,compact:true,liveLayout:true},"snapshot");
    assert.ok(packet.data.bar.tickets.some(ticket=>ticket.id===ticketId));
    return {
      command:(type,data={},id=randomUUID())=>request({type:"command",command:{type,shiftId:shift,id,payload:{wellId,ticketId,...data}}},"command.ack"),
      close:async()=>{
        socket.close();
        await once(socket,"close");
        // The peer may not yet have processed its end of the close handshake.
        const leaving=db.prepare("SELECT left_at FROM shift_presences WHERE service_shift_id=? AND character_id=?");
        const who=auth.account.characterId;
        for(let n=0;n<100 && !leaving.get(shift,who)?.left_at;n++)await new Promise(resolve=>setTimeout(resolve,10));
        assert.ok(leaving.get(shift,who)?.left_at);
      }
    };
  }
  try{
    const manager=await connect(sessionToken),bartender=await connect(other.sessionToken);
    assert.equal((await bartender.command("bar.claim")).type,"command.ack");
    assert.equal((await manager.command("bar.claim")).type,"error");
    await bartender.close();
    assert.equal(glass(ticketId).status,"waiting");
    assert.equal((await manager.command("bar.claim")).type,"command.ack");
    t.mock.timers.tick(18_000);
    const input={...ideal(JSON.parse(glass(ticketId).recipe)),destination:"pass",slot:6,ticketSlot:6},id=randomUUID();
    const kept=await manager.command("bar.keep",input,id);
    assert.equal(kept.type,"command.ack",JSON.stringify(kept));
    const tray=glass(ticketId).tray;
    assert.equal((await manager.command("bar.keep",input,id)).type,"command.ack");
    assert.equal(glass(ticketId).tray,tray);
    carry(tray);
    await manager.close();
    assert.equal(task(tray).state,"expired");
    assert.equal(glass(ticketId).status,"waiting");
    assert.equal(glass(ticketId).attempts,1);
    assert.equal(checkCents(db,party),bill);
  }finally{
    await channel.close();
    await new Promise(resolve=>server.close(resolve));
  }
});

for(const lowStock of [false,true])test("NPC pitcher measures each serving across wells"+(lowStock?" after a stock change":""),t=>{
  const {db,live,party,shift,view,wellId,glass,carry,serve,task}=floor(t);
  db.prepare(`UPDATE party_orders SET drink_id='lime',guest_voice=json_set(guest_voice,'$.board.variations.lime','peach-tea') WHERE party_id=?`).run(party);
  const source=live.createTask(shift,beverage,party,null,{drinkId:"lime"});
  const jobs=barJobs(db,shift,house,[wellId,"second"],Date.now(),false);
  assert.equal(jobs.length,1,"the second well cannot duplicate a ticket");
  const job=jobs[0].barJob;
  assert.equal(job.batch.length,2);
  const [a,b]=job.batch;
  const stock=()=>view().bar.stock.peach;
  if(lowStock)db.prepare("UPDATE bar_stock SET loaded=45 WHERE restaurant_id=? AND item='peach'").run(house);
  const before=stock();
  const complete=()=>npcMix(db,shift,house,"npc/bartender",3,job,Date.now()+job.ms,(p,c)=>live.barTray(shift,p,c));
  complete();
  complete();
  assert.equal(stock(),before-(lowStock?45:90));
  assert.equal(glass(a).status,"ready");
  assert.equal(glass(b).status,lowStock?"waiting":"ready");
  if(!lowStock){
      assert.equal(glass(b).tray,glass(a).tray);
      assert.deepEqual(new Set(JSON.parse(task(glass(a).tray).context_json).barGlasses),new Set([a,b]));
    }
  const id=glass(a).tray;
  carry(id);
  barCleanup(db,shift,Date.now(),()=>false);
  assert.equal(glass(a).status,"carried","player owns this glass");
  serve(id);
  assert.equal(task(source).state,lowStock?"open":"completed");
});

function loadedRunner(t){
  const f=floor(t);
  const {live,shift,greet,at,objectId,wellId,order,mix,task,glass,send}=f;
  greet();
  at(objectId);
  const ids=[order("peach-tea"),order("mocha",2)];
  const tasks=ids.map(id=>task(mix(id)));
  const crew=live.coworkers;
  const runner=crew.roster(shift,house,live.crewSlots(shift)).find(p=>p.roleId==="server");
  const walk=()=>crew.plan(shift,runner,tasks,Date.now(),()=>3000,()=>true);
  walk();
  walk();
  t.mock.timers.tick(6000);
  walk();
  const tray=crew.display(shift,runner).tray;
  assert.equal(tray.ctx.drinks.length,2);
  assert.equal(tray.ctx.npcGlasses,2);
  at(wellId+":pickup");
  for(const id of ids){
    assert.equal(glass(id).status,"carried");
    const taskId=glass(id).tray;
    assert.equal(crew.carrying(shift,taskId),true);
    assert.throws(()=>send("task.claim",{taskId,visual:true}),{status:409});
  }
  return {...f,ids,tasks,runner,tray,crew};
}

test("a runner delivers separate bar tickets on one trip and frees both pickup slots",t=>{
  const {db,live,shift,crew,ids,glass,task,view}=loadedRunner(t);
  assert.equal(view().bar.ready.length,0);
  live.paths.at=()=>true;
  for(let i=0;i<15 && glass(ids[0]).status==="carried";i++){
    t.mock.timers.tick(1000);
    barCleanup(db,shift,Date.now(),id=>crew.carrying(shift,id));
    live.simulateNpc(shift,Date.now()-1000);
  }
  for(const id of ids){
    assert.equal(glass(id).status,"served");
    assert.equal(task(glass(id).tray).state,"completed");
    assert.equal(crew.carrying(shift,glass(id).tray),false);
  }
  assert.equal(glass(ids[0]).served_at,glass(ids[1]).served_at);
});

test("losing a runner requeues only live glasses, preserving order and charge",t=>{
  const {db,shift,crew,ids,glass,party,tasks,tray,task}=loadedRunner(t);
  const before=checkCents(db,party);
  const cleanup=()=>barCleanup(db,shift,Date.now(),id=>crew.carrying(shift,id));
  cleanup();
  assert.equal(glass(ids[0]).status,"carried");
  crew.takeOver(shift,tray.id);
  db.prepare("UPDATE service_tasks SET state='expired' WHERE id=?").run(tasks[1].id);
  cleanup();
  cleanup();
  assert.equal(task(tasks[0].id).state,"expired");
  assert.equal(glass(ids[0]).status,"waiting");
  assert.equal(glass(ids[0]).attempts,1);
  assert.equal(glass(ids[1]).status,"void");
  assert.equal(checkCents(db,party),before-glass(ids[1]).price);
});

test("A staffed well prepares a real order and a coworker collects it before delivery",t=>{
  const {db,live,shift,greet,at,objectId,order,glass}=floor(t);
  greet();
  at(objectId);
  const id=order("chocolate-shake");
  const seen=new Set();
  for(let i=0;i<180;i++){
    t.mock.timers.tick(1000);
    live.snapshot(shift);
    live.simulateNpc(shift,Date.now()-1000);
    const g=glass(id);
    seen.add(g.status);
    if(g.status==="served")break;
  }
  assert.deepEqual([...seen],["waiting","ready","carried","served"]);
  assert.equal(db.prepare("SELECT state FROM service_tasks WHERE id=?").get(glass(id).tray).state,"completed");
});
test("old overfilled wells return paid stock to the rack and carry a partial pack into one order",t=>{
  const {db}=floor(t);
  const read=()=>inventory(db,house,Date.now()).find(p=>p.id==="lager");
  const balance=()=>db.prepare("SELECT treasury_cents n FROM restaurants WHERE id=?").get(house).n;
  const buy=()=>barPurchase(db,house,{action:"barStock",item:"lager",count:1},Date.now());
  db.prepare("UPDATE bar_stock SET loaded=9500,reserve=1000 WHERE restaurant_id=? AND item='lager'").run(house);
  const old=read(),start=balance();
  assert.deepEqual([old.available,old.reserve,old.creditMl,old.creditCents,old.cents],[2000,8000,500,310,1240]);
  assert.deepEqual(read(),old,"reading again must not issue the credit twice");
  buy();
  assert.equal(balance(),start-930);
  assert.throws(buy,/way/);
  assert.deepEqual([read().incoming,read().creditMl],[2000,undefined]);
  t.mock.timers.tick(60_000);
  assert.equal(read().reserve,10000);
  buy();
  assert.equal(balance(),start-930-1240);
});

test("NPC and manual swaps recheck the pack at completion and never waste a recent replacement",t=>{
  const {db,shift,wellId,send,greet,at,objectId,order}=floor(t);
  const peach=()=>inventory(db,house,Date.now()).find(p=>p.id==="peach");
  const set=ml=>db.prepare("UPDATE bar_stock SET loaded=? WHERE restaurant_id=? AND item='peach'").run(ml,house);
  greet();at(objectId);
  order("peach-tea");
  set(10);
  const job=barJobs(db,shift,house,[wellId],Date.now(),false)[0].barJob;
  assert.deepEqual([job.restock,job.ms],["peach",20_000]);
  const finish=()=>npcMix(db,shift,house,"npc/bartender",3,job,Date.now(),assert.fail);
  at(wellId);
  const {loadId}=send("bar.restock",{wellId,item:"peach"});
  t.mock.timers.tick(job.ms);
  finish();
  assert.deepEqual([peach().available,peach().reserve],[2000,2000]);
  set(1955);
  finish();
  assert.throws(()=>send("bar.restock",{wellId,item:"peach",loadId}),/replaced/);
  assert.deepEqual([peach().available,peach().reserve],[1955,2000]);
  const next=send("bar.restock",{wellId,item:"peach"});
  set(1910);
  t.mock.timers.tick(20_000);
  const done=send("bar.restock",{wellId,item:"peach",loadId:next.loadId});
  assert.deepEqual([done.discardedMl,peach().available,peach().reserve],[1910,2000,0]);
});

test("The office orders finite bottles, charges once and can retire an extra without changing the main menu",t=>{
  const {db,at,wellId,send,greet,objectId,order}=floor(t);
  const office=()=>barOffice(db,house);
  const bottle=()=>office().stock.find(p=>p.id==="rum");
  const balance=()=>db.prepare("SELECT treasury_cents n FROM restaurants WHERE id=?").get(house).n;
  const price=bottle().cents,start=balance(),qty=bottle().unitMl;
  const restock=()=>send("bar.restock",{item:"rum",wellId});
  at(wellId);
  assert.ok(office().stock.every(p=>p.unitMl===2000&&p.capacity===2000&&p.available===2000&&p.reserve===4000));
  assert.equal(price,Math.round(1840*2000/750));
  assert.throws(restock,/already full/);
  db.prepare("UPDATE bar_stock SET loaded=1000 WHERE restaurant_id=? AND item='rum'").run(house);
  const {loadId,discardMl,durationMs}=restock();
  assert.deepEqual([discardMl,durationMs,bottle().available,bottle().reserve],[1000,20_000,1000,4000]);
  t.mock.timers.tick(20_000);
  const {discardedMl,discardedCents}=send("bar.restock",{item:"rum",wellId,loadId});
  assert.deepEqual([discardedMl,discardedCents,bottle().available,bottle().reserve],[1000,Math.round(price/2),2000,2000]);
  assert.equal(balance(),start,"paid inventory was consumed, not charged again");
  assert.throws(restock,/already full/);
  assert.throws(()=>send("bar.restock",{item:"rum",wellId,loadId}),/interrupted/);
  const purchase=()=>barPurchase(db,house,{action:"barStock",item:"rum",count:3},Date.now());
  purchase();
  assert.equal(balance(),start-3*price);
  assert.throws(purchase,/way/);
  assert.equal(bottle().reserve,qty);
  t.mock.timers.tick(60000);
  assert.equal(bottle().reserve,4*qty);
  const retired=office().menu.find(i=>!i.primary);
  barPurchase(db,house,{action:"barPrice",item:retired.id,enabled:false,priceCents:850},Date.now());
  greet();
  at(objectId);
  assert.throws(()=>order(retired.id),/off the menu/);
});

for(const gun of [false,true])test("Direct hand carry from "+(gun?"soda gun":"fountain")+" skips the counter and debits once",t=>{
  const {at,send,view,task,worker,party,shift,live,greet,serve}=floor(t);
  greet();
  const venue=view(),stationId=venue.layout.objects.find(o=>o.definitionId===(gun?"bar-well":"service-station")).id;
  const line=venue.softDrinks.findIndex(d=>d.id!=="water"),choice=venue.softDrinks[line];
  const item=choice.id==="sparkling"?"sparkling-water":choice.id;
  const stock=()=>view().bar.stock[item],before=stock();
  at(stationId);
  const {taskId}=send("floor.pour",{stationId,drink:choice.id,line});
  const ms=choice.ml*choice.msPerMl,key=randomUUID();
  t.mock.timers.tick(ms+1000);
  const keep=()=>send("task.action",{taskId,phase:0,destination:"carry",iceScoops:0,pours:[{inputs:[0,ms],elapsedMs:ms}]},key);
  const {carrying}=keep();
  assert.ok(carrying);
  assert.equal(keep().carrying,carrying);
  assert.equal(task(carrying).claimed_by_character_id,worker);
  assert.equal(stock(),before-(gun?choice.ml:0));
  assert.equal(view().bar.ready.length,0);
  const held=()=>view().tasks.find(t=>t.id===carrying).context.drinks;
  const [cup]=held();
  assert.equal(cup.id,choice.id);
  if(gun){
    assert.equal(cup.glass,"tall");
    assert.equal(cup.color,choice.color);
    assert.equal(cup.iceScoops,0);
  }
  const objectId=view().parties.find(p=>p.id===party).tableObjectId;
  at(objectId);
  const offer=()=>send("table.serve",{taskId:carrying,objectId});
  assert.ok(offer().keptOnTray);
  const order=live.createTask(shift,beverage,party,null,{part:"refill",refillSeat:0,drinkId:cup.slot,board:JSON.parse(task(carrying).context_json).board});
  assert.equal(offer().partyId,party);
  assert.deepEqual(held(),[cup]);
  assert.ok(serve(carrying,[1]).completed);
  assert.equal(task(order).state,"completed");
  assert.equal(stock(),before-(gun?choice.ml:0));
});

test("a single hand pickup leaves a multi-guest soft drink round available for a tray",t=>{
  const {at,send,view,task,party,shift,live,greet}=floor(t);
  greet();
  const venue=view(),stationId=venue.layout.objects.find(o=>o.definitionId==="service-station").id;
  const line=venue.softDrinks.findIndex(d=>d.id!=="water"),choice=venue.softDrinks[line];
  const order=live.createTask(shift,beverage,party,null,{drinkId:choice.id});
  const pour=()=>send("floor.pour",{stationId,drink:choice.id,line}).taskId;
  const ctx=id=>JSON.parse(task(id).context_json);
  const ms=choice.ml*choice.msPerMl;
  at(stationId);
  const taskId=pour();
  assert.equal(ctx(taskId).roundId,order);
  t.mock.timers.tick(ms+1000);
  const {carrying}=send("task.action",{taskId,phase:0,destination:"carry",pours:[{inputs:[0,ms],elapsedMs:ms}]});
  assert.equal(ctx(carrying).drinkTray,1);
  assert.equal(ctx(carrying).roundId,undefined);
  const objectId=venue.parties.find(p=>p.id===party).tableObjectId;
  at(objectId);
  assert.ok(send("table.serve",{taskId:carrying,objectId}).keptOnTray);
  const bin=view().cleanup.cans[0];
  at(bin);
  send("floor.discard",{taskId:carrying,canId:bin.id});
  at(stationId);
  assert.equal(ctx(pour()).roundSize,2);
});

for(const gun of [false,true])test("Physical "+(gun?"soda gun":"fountain")+" validates tap, time, position and open pours without an order",t=>{
  const {at,wellId,send,view,carry}=floor(t);
  const venue=view();
  const unit=venue.layout.objects.find(o=>o.definitionId===(gun?"bar-well":"service-station"));
  assert.ok(venue.softDrinks.length>=4);
  assert.ok([4,10].includes(unit.softDrinkCapacity));
  const line=venue.softDrinks.findIndex(d=>d.id!=="water"),choice=venue.softDrinks[line],stationId=unit.id;
  const item=choice.id==="sparkling"?"sparkling-water":choice.id;
  const stock=()=>view().bar.stock[item],initial=stock(),ml=gun?choice.ml:0;
  const open=(extra={})=>send("floor.pour",{stationId,drink:choice.id,line,...extra});
  at(gun?venue.layout.objects.find(o=>o.definitionId==="service-station").id:wellId);
  assert.throws(()=>open(),{status:409});
  at(stationId);
  assert.throws(()=>open({line:3}),{status:409});
  assert.throws(()=>open({line:unit.softDrinkCapacity}),{status:409});
  const mix=()=>{
    const {taskId,tapStarted}=open();
    assert.equal(tapStarted,true);
    const ticket=view().tasks.find(job=>job.id===taskId);
    assert.equal(ticket.steps.length,1);
    const step=ticket.steps[0],ms=choice.ml*choice.msPerMl;
    const keep=tapSlot=>send("task.action",{taskId,phase:0,tapSlot,iceScoops:0,pours:[{inputs:[0,ms],action:step.actions[0],elapsedMs:ms}]});
    assert.throws(()=>keep(3),/elapsed time/);
    t.mock.timers.tick(ms+100);
    return keep;
  };
  const first=mix();
  assert.ok(first(3).completed);
  assert.equal(stock(),initial-ml);
  const ready=()=>view().tasks.filter(job=>job.context.dispenserId===stationId && job.context.drinkOnly);
  assert.equal(ready().length,1);
  assert.equal(ready()[0].context.dispensedSlot,3);
  assert.equal(ready()[0].context.drinkLabel,choice.label);
  assert.ok(!ready()[0].partyId);
  const next=mix();
  assert.throws(()=>next(3),/empty spot/);
  assert.throws(()=>next(0),/empty spot/);
  assert.equal(stock(),initial-ml);
  assert.ok(next(6).completed);
  assert.equal(stock(),initial-2*ml);
  if(gun){
    const staged=view().bar.ready.filter(r=>r.wellId===wellId);
    assert.deepEqual(staged.map(r=>r.slot).sort(),[3,6]);
    assert.ok(staged.every(r=>r.drinkId===choice.id && r.color===choice.color && r.iceScoops===0));
    carry(ready()[0].id);
    assert.equal(view().bar.ready.length,1);
    assert.equal(stock(),initial-2*ml);
  }
});

const lines=[...softSlots.keys()];
for(let offset=0;offset<lines.length;offset+=4)test("Bar gun meters installed products "+(offset+1)+"–"+(offset+4)+" including time aimed off the glass",t=>{
  const {db,worker,at,wellId,view,send}=floor(t);
  setMenu(db,house,worker,{mains:["house"],drinks:lines.slice(offset,offset+4),variations:{},bulk:false});
  at(wellId);
  const menu=view().softDrinks;
  assert.deepEqual(menu.map(c=>c.slot),lines.slice(offset,offset+4));
  for(const [line,choice] of menu.entries()){
    const {taskId}=send("floor.pour",{stationId:wellId,drink:choice.id,line});
    const item=choice.id==="sparkling"?"sparkling-water":choice.id,expected={...view().bar.stock};
    const aimed=choice.msPerMl*choice.ml,elapsedMs=aimed+choice.msPerMl*50;
    const ice=view().bar.ice[wellId].remaining;
    const payload={taskId,phase:0,tapSlot:line+1,iceScoops:1,pours:[{inputs:[0,aimed],elapsedMs}]};
    const key=randomUUID();
    t.mock.timers.tick(6500);
    const receipt=send("task.action",payload,key);
    assert.equal(receipt.dispensedMl,choice.ml+50);
    assert.equal(receipt.missedMl,50);
    assert.equal(send("task.action",payload,key).dispensedMl,choice.ml+50);
    assert.equal(view().bar.ice[wellId].remaining,ice-1);
    assert.throws(()=>send("task.action",payload),/Start pouring/);
    if(item!=="water")expected[item]-=choice.ml+50;
    assert.deepEqual(view().bar.stock,expected);
  }
});

test("Bar gun rejects invalid streams and conflicting stock without taking the last glass or the pad",t=>{
  const {db,worker,at,wellId,view,send,task}=floor(t);
  const setRecipe=soda=>setMenu(db,house,worker,{mains:["house"],drinks:["soda"],variations:{soda},bulk:false});
  setRecipe("cola");
  at(wellId);
  const {taskId}=send("floor.pour",{stationId:wellId,drink:"cola",line:0});
  const act=payload=>send("task.action",{taskId,phase:0,tapSlot:1,iceScoops:1,...payload});
  const keep=(elapsedMs=1600,onTarget=1500)=>act({pours:[{inputs:[0,onTarget],elapsedMs}]});
  setRecipe("lemonade");
  t.mock.timers.tick(7000);
  assert.throws(()=>act({inputs:[0,1500]}),/measured pour/);
  assert.throws(()=>keep(5001),/measured pour/);
  assert.throws(()=>keep(200,0),/measured pour/);
  assert.throws(()=>keep(100),/duration/);
  assert.equal(view().bar.stock.cola,2000);
  const load=ml=>db.prepare("UPDATE bar_stock SET loaded=? WHERE restaurant_id=? AND item='cola'").run(ml,house);
  load(310);
  assert.throws(()=>keep(),/Restock Cola/);
  assert.equal(view().bar.stock.cola,310);
  load(330);
  const reservation=send("bar.claim",{wellId,recipeId:"cherry-cola"}).ticketId;
  assert.throws(()=>keep(),/reserved/);
  assert.equal(view().bar.stock.cola,330);
  send("bar.release",{wellId,ticketId:reservation});
  load(0);
  assert.throws(()=>keep(),/Restock Cola/);
  assert.equal(task(taskId).state,"claimed");
  assert.equal(view().bar.ready.length,0);
  const loadId=send("bar.restock",{item:"cola",wellId}).loadId;
  t.mock.timers.tick(20000);
  send("bar.restock",{item:"cola",wellId,loadId});
  assert.equal(keep().dispensedMl,320);
  const bar=view().bar;
  assert.deepEqual([bar.stock.cola,bar.stock.lemonade,bar.stock.soda,bar.ready.length],[1680,2000,2000,1]);
});

test("Bar gun replaces one supply charge on a completed round and preserves the other guest's costs",t=>{
  const {db,worker,live,party,shift,at,wellId,view,send,task,carry}=floor(t,"quiet");
  setMenu(db,house,worker,{mains:["house"],drinks:["soda"],variations:{soda:"cola"},bulk:false});
  db.prepare(`UPDATE party_orders SET drink_id='soda',guest_voice=json_set(
    json_remove(guest_voice,'$.npcChoice','$.npcDrinks','$.plan.opening'),'$.board.variations.soda','cola') WHERE party_id=?`).run(party);
  const order=live.createTask(shift,beverage,party,null,{drinkId:"soda",openingRound:true,drinkSeats:[1,2]});
  const ticket=()=>JSON.parse(task(order).context_json);
  const before=ticket();
  assert.ok(before.menuSupplyCents>0);
  at(wellId);
  const {taskId}=send("floor.pour",{stationId:wellId,drink:"cola",line:0});
  t.mock.timers.tick(1500);
  send("task.action",{taskId,phase:0,tapSlot:1,iceScoops:0,pours:[{inputs:[0,1500],elapsedMs:1500}]});
  assert.equal(view().bar.stock.cola,1700);
  const tray=view().tasks.find(job=>job.context.pourId===taskId);
  assert.equal(tray.context.drinkTray,2);
  carry(tray.id);
  const objectId=view().parties.find(p=>p.id===party).tableObjectId;
  at(objectId);
  assert.ok(send("table.serve",{taskId:tray.id,objectId}).openDrink);
  send("task.action",{taskId:tray.id,phase:1,inputs:[1,2]});
  assert.equal(task(order).state,"completed");
  assert.equal(ticket().menuSupplyCents,before.menuSupplyCents/2);
  assert.equal(ticket().orderCents,before.orderCents);
  assert.equal(view().bar.stock.cola,1700);
});
