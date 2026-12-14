import assert from "node:assert/strict";
import test from "node:test";
import {randomUUID} from "node:crypto";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {foundRestaurant} from "../dist/server/layout-service.js";
import {workStop} from "../dist/server/floor-work.js";
import {ServiceAfterPrep} from "./serving.mjs";
import {visualAnswer} from "./visual-inputs.mjs";

test("Only the sole carrier can serve the prepared glass. Releasing it returns the drink to the station",t=>{
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,2,3,16)});
  const reg=loadContent(),db=createDatabase(":memory:",reg),live=new ServiceAfterPrep(db,reg,10,5,false,true,true);
  t.after(()=>{live.stop();db.close()});
  const hire=username=>signup(db,reg,{username,email:username+"@example.invalid",displayName:username,password:randomUUID()}).account;
  const left=hire("Left"),right=hire("Right"),regionId="us-mid-atlantic";
  const house=foundRestaurant(db,reg,left,{name:"Steady Hands",regionId,finance:true}).id;
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
    .run(randomUUID(),right.characterId,house,regionId,"server",Date.now());
  const id=live.openShift(house,left).id;
  for(const person of [left,right])live.join(person,id,{kind:"employee",roleId:"server"});
  const read=()=>live.snapshot(id),data=read();
  const send=(person,type,payload,key=randomUUID())=>live.handleCommand(person,{id:key,type,shiftId:id,payload});
  const place=(a,p)=>db.prepare("UPDATE shift_presences SET position_x=?,position_y=? WHERE service_shift_id=? AND character_id=?")
    .run(p.x,p.y,id,a.characterId);
  for(const party of data.parties){
    live.advanceParty(party.id,"server-beverage-discovery",{deliverGlass:true,drinkId:"soda",part:"drink"});
  }
  const [a,b]=read().tasks.filter(t=>t.context.drinkOnly);
  assert.ok(a && b);
  const waiting=()=>read().tasks.find(t=>t.id===a.id);
  const tableId=data.parties.find(p=>p.id===a.partyId).tableObjectId;
  const pickup=workStop(data.layout,reg,"tray",a.context,0,tableId);
  const serve=workStop(data.layout,reg,"tray",{...a.context,drinkCarried:true},0,tableId);
  assert.equal(pickup.label,"the drinks station");
  assert.equal(serve.label,"the table");
  const request={taskId:a.id},claim={...request,visual:true};
  place(left,serve);
  assert.throws(()=>send(left,"task.claim",claim),/Pick up/);
  assert.throws(()=>send(left,"floor.pickup",request),/drinks station/);
  place(left,pickup);place(right,pickup);
  const key=randomUUID();
  const result=send(left,"floor.pickup",request,key);
  assert.deepEqual(result,{taskId:a.id,drinkCarried:true});
  assert.deepEqual(send(left,"floor.pickup",request,key),result);
  assert.equal(waiting().claimedByCharacterId,left.characterId);
  assert.equal(waiting().context.drinkCarried,true);
  assert.equal(waiting().challenge,undefined);
  assert.throws(()=>send(right,"floor.pickup",request),/coworker/);
  assert.throws(()=>send(left,"floor.pickup",{taskId:b.id}),/current tray/);
  assert.throws(()=>send(left,"task.claim",claim),/the table/);
  assert.throws(()=>send(left,"task.action",{taskId:a.id,phase:0,inputs:[1]}),/table/);
  send(left,"task.release",request);
  assert.equal(waiting().context.drinkCarried,undefined);
  assert.equal(waiting().state,"open");
  send(right,"floor.pickup",request);
  place(right,serve);
  const {challenge}=send(right,"task.claim",claim);
  assert.ok(challenge.recipe.serving);
  const action=send(right,"task.action",{...request,phase:0,inputs:visualAnswer(waiting().challenge)});
  assert.equal(action.completed,true);
  assert.equal(waiting(),undefined);
  assert.throws(()=>send(left,"floor.pickup",request),{status:404});
  // A clean replacement must never inherit a discarded drink's food risk.
  send(left,"floor.pickup",{taskId:b.id});
  db.prepare("INSERT INTO exposed_orders(party_id,course) VALUES(?, 'drink'),(?, 'course-1')").run(b.partyId,b.partyId);
  live.onImpact(id,left.characterId,{force:1,fall:true},{});
  const remakes=read().tasks.filter(t=>t.context.spilledFrom===b.id);
  assert.equal(remakes.length,1);
  assert.equal(remakes[0].context.orderCents,0);
  assert.equal(remakes[0].context.drinkId,b.context.drinkId);
  assert.deepEqual(db.prepare("SELECT course FROM exposed_orders WHERE party_id=?").all(b.partyId).map(r=>r.course),["course-1"]);
});
