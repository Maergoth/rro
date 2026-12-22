import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import test from "node:test";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {requests} from "../dist/server/drink-service.js";
import {workStop} from "../dist/server/floor-work.js";
import {foundRestaurant} from "../dist/server/layout-service.js";
import {recipeItem} from "../dist/server/menu-board.js";
import {setMenu} from "../dist/server/menu.js";
import {servedDrinks,servedMeals} from "../dist/server/service-pass.js";
import {trashCounts} from "../dist/server/trash-cans.js";
import {recordPartial} from "../dist/server/tray-discard.js";
import {ServiceAfterPrep} from "./serving.mjs";
import {visualAnswer} from "./visual-inputs.mjs";

const reg=loadContent(),delivery="server-delivery-seat-match",beverage="server-beverage-discovery";
function floor(t){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  t.mock.method(Math,"random",()=>0);
  const db=createDatabase(":memory:",reg),live=new ServiceAfterPrep(db,reg,1,1,false,true,true);
  t.after(()=>{live.stop();db.close()});
  const {account}=signup(db,reg,{username:"Runner",displayName:"Runner",email:"tray@test.invalid",password:randomUUID()});
  const worker=account.characterId;
  const house=foundRestaurant(db,reg,account,{name:"Tray Test",regionId:"us-mid-atlantic",finance:true}).id;
  setMenu(db,house,worker,{mains:["house"],drinks:["soda"],bulk:true,sides:["fries","salad"],starters:[],desserts:[]});
  const id=live.openShift(house,account).id;
  live.join(account,id,{kind:"employee",roleId:"server"});
  const view=()=>live.snapshot(id);
  const {layout,cleanup,parties}=view(),party=parties[0].id,table=parties[0].tableObjectId;
  db.prepare("UPDATE parties SET size=2,state='seated',special_guest='regular',traits_json='[]' WHERE id=?").run(party);
  db.prepare("UPDATE party_orders SET quantity=2,guest_voice=json_set(guest_voice,'$.side','fries','$.secondSide','salad') WHERE party_id=?").run(party);
  const send=(type,payload,key=randomUUID())=>live.handleCommand(account,{id:key,shiftId:id,type,payload});
  const row=task=>db.prepare("SELECT * FROM service_tasks WHERE id=?").get(task);
  const ctx=task=>JSON.parse(row(task).context_json);
  const at=stop=>{
    const p=layout.interactionPoints[stop.objectId]?.[0]??stop;
    db.prepare("UPDATE shift_presences SET position_x=?,position_y=? WHERE character_id=? AND service_shift_id=?")
      .run(p.x,p.y,worker,id);
  };
  const bin=cleanup.cans.find(b=>b.id==="prep");
  const carry=taskId=>{
    const stop=workStop(layout,reg,"tray",ctx(taskId),0,table);
    at(stop);
    if(!view().presences.find(p=>p.characterId===worker).traySize)
      send("floor.tray",{objectId:stop.objectId,operation:"take",size:"large"});
    const {challenge}=send("task.claim",{taskId,visual:true});
    send("task.action",{taskId,phase:0,inputs:visualAnswer(challenge)});
    assert.equal(row(taskId).phase_index,1);
  };
  const serve=(taskId,inputs,continueServing=true)=>{
    at(workStop(layout,reg,"",{},0,table));
    if(ctx(taskId).freePour)assert.ok(send("table.serve",{taskId,objectId:table}).openDrink);
    else send("task.claim",{taskId,visual:true});
    return send("task.action",{taskId,phase:1,inputs,continueServing});
  };
  const pour=()=>{
    at(workStop(layout,reg,"pour",{},0));
    const {taskId}=send("floor.pour",{drink:recipeItem("soda").id});
    const line=()=>view().tasks.find(r=>r.id===taskId);
    while(line()){
      const {challenge,phaseIndex}=line();
      t.mock.timers.tick(challenge.target);
      send("task.action",{taskId,phase:phaseIndex,inputs:visualAnswer(challenge)});
    }
    const tray=view().tasks.find(r=>r.context.pourId===taskId);
    carry(tray.id);
    return tray.id;
  };
  const discard=taskId=>{
    at(bin);
    return send("floor.discard",{taskId,canId:bin.id});
  };
  return {id,db,worker,live,party,ctx,row,view,send,at,carry,bin,discard,serve,pour};
}

test("Only a carried tray at the selected can can be discarded. Remake the untouched plate at its original seat without restarting its wait",t=>{
  const {db,live,id,party,ctx,row,send,at,carry,bin,serve,view}=floor(t);
  const orderedAt=Date.now()-75_000,originalOrderedAt=orderedAt-30_000;
  const taskId=live.createTask(id,delivery,party,null,{menuId:"house",quantity:2,course:1,part:"main",
    dinnerTray:1,dinnerTrays:1,originalOrderedAt,orderedAt,targetSeconds:300});
  const args={taskId,canId:bin.id};
  at(bin);
  assert.throws(()=>send("floor.discard",args),{status:409});
  carry(taskId);
  const {targets}=ctx(taskId).seatPlan;
  assert.equal(serve(taskId,[targets[0],0]).served,1);
  assert.throws(()=>send("floor.discard",args),{status:409});
  at(bin);
  assert.throws(()=>send("floor.discard",{...args,canId:"bogus"}),{status:409});
  db.prepare("INSERT INTO exposed_orders(party_id,course,soil) VALUES(?,'course-1-1',92)").run(party);
  const key=randomUUID(),result=send("floor.discard",args,key);
  assert.equal(result.discarded,1);
  assert.deepEqual(send("floor.discard",args,key),result);
  assert.throws(()=>send("floor.discard",args),{status:409});
  assert.equal(row(taskId).state,"expired");
  assert.equal(row(taskId).claimed_by_character_id,null);
  assert.deepEqual(trashCounts(db,id),{sink:0,prep:1,pass:0});
  assert.ok(view().tasks.some(t=>t.context.cleanup==="trash" && t.context.canId==="prep"));
  const count=where=>db.prepare("SELECT COUNT(*) n FROM shift_dishware WHERE shift_id=? AND location=?").get(id,where).n;
  assert.equal(count("table"),2);
  assert.equal(count("pit"),1);
  assert.ok(servedMeals(db,id).get(party)[targets[0]-1]);
  assert.equal(db.prepare("SELECT served_soil FROM parties WHERE id=?").get(party).served_soil,92);
  const remake=view().tasks.find(t=>t.partyId===party && t.context.recook);
  assert.ok(remake);
  const c=ctx(remake.id);
  assert.equal(c.orderedAt,orderedAt);
  assert.equal(c.originalOrderedAt,originalOrderedAt);
  assert.equal(c.targetSeconds,300);
  assert.deepEqual(c.replacing,[2]);
  assert.deepEqual(c.returnSeats,[targets[1]]);
  assert.deepEqual(recordPartial(db,row(taskId),Date.now()),{served:1,plates:[2],glasses:[]});
  assert.equal(count("table"),2);
});

test("A discarded partial pour keeps its original request, then delivers only missing glasses",t=>{
  const {id,db,live,party,ctx,row,pour,serve,discard}=floor(t);
  const drinkOrderedAt=Date.now()-120_000;
  const request=live.createTask(id,beverage,party,null,{part:"drink",drinkId:"soda",drinkOrderedAt});
  const tray=pour();
  assert.equal(serve(tray,[2,0]).served,1);
  assert.equal(discard(tray).discarded,1);
  assert.equal(row(request).state,"open");
  assert.equal(ctx(request).drinkOrderedAt,drinkOrderedAt);
  assert.deepEqual(ctx(request).drinkSeats,[1]);
  assert.equal(requests(db,id).find(r=>r.row.id===request).count,1);
  const [missing,first]=servedDrinks(db,id).get(party);
  assert.equal(missing,null);
  assert.ok(first);
  const refill=pour();
  assert.equal(ctx(refill).drinkTray,1);
  assert.equal(serve(refill,[1],false).completed,true);
  assert.equal(row(request).state,"completed");
  const [second,unchanged]=servedDrinks(db,id).get(party);
  assert.ok(second.servedAt>first.servedAt);
  assert.deepEqual(unchanged,first);
});

test("Discarding an unassigned pour frees the worker without inventing an order",t=>{
  const {id,db,ctx,row,pour,discard}=floor(t);
  const tray=pour(),source=ctx(tray).pourId;
  assert.equal(discard(tray).discarded,1);
  assert.equal(row(source).state,"expired");
  assert.equal(requests(db,id).length,0);
  assert.equal(trashCounts(db,id).prep,1);
  assert.equal(row(pour()).state,"claimed");
});

test("A discarded refill stays on its original seat and does not charge the party again",t=>{
  const {id,db,live,party,ctx,carry,discard}=floor(t);
  const drinkOrderedAt=Date.now()-150_000;
  live.advanceParty(party,beverage,{deliverGlass:true,drinkId:"soda",part:"refill",refillSeat:1,drinkOrderedAt});
  const tray=live.snapshot(id).tasks.find(t=>t.context.drinkOnly);
  carry(tray.id);
  assert.equal(discard(tray.id).discarded,1);
  const open=requests(db,id);
  assert.equal(open.length,1);
  const replacement=ctx(open[0].row.id);
  assert.equal(replacement.orderCents,0);
  assert.equal(replacement.refillSeat,1);
  assert.equal(replacement.drinkOrderedAt,drinkOrderedAt);
  assert.deepEqual(replacement.drinkSeats,[2]);
});

test("Discarding only a deferred glass reopens its original drink request and finishes the meal without a second entree",t=>{
  const {id,db,worker,party,live,ctx,carry,discard,pour,serve,row,view}=floor(t);
  const drinkOrderedAt=Date.now()-130_000;
  const request=live.createTask(id,beverage,party,null,{drinkId:"soda",drinkOrderedAt});
  db.prepare("INSERT INTO drink_orders VALUES(?,?,?,?,0)").run(party,id,worker,"drink-forgiveness");
  db.prepare("UPDATE service_tasks SET state='deferred' WHERE id=?").run(request);
  const tray=live.createTask(id,delivery,party,null,{menuId:"house",quantity:1,course:1,part:"main"});
  carry(tray);
  const [plate,glass]=ctx(tray).seatPlan.targets;
  assert.equal(serve(tray,[plate,0]).served,1);
  assert.equal(discard(tray).discarded,1);
  assert.equal(row(request).state,"open");
  assert.deepEqual(ctx(request).drinkSeats,[glass]);
  assert.equal(ctx(request).drinkOrderedAt,drinkOrderedAt);
  assert.equal(requests(db,id).length,1);
  const refill=pour();
  assert.equal(serve(refill,[glass],false).completed,true);
  assert.equal(db.prepare("SELECT served FROM drink_orders WHERE party_id=?").get(party).served,1);
  assert.equal(view().tasks.filter(t=>t.partyId===party && t.context.recook).length,0);
  assert.ok(servedMeals(db,id).get(party)[plate-1]);
  assert.ok(servedDrinks(db,id).get(party)[glass-1]);
});
