import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import test from "node:test";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {foundRestaurant} from "../dist/server/layout-service.js";
import {ServiceAfterPrep} from "./serving.mjs";

const registry=loadContent();
function crew(t) {
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  const db=createDatabase(":memory:",registry);
  const live=new ServiceAfterPrep(db,registry,1,1,false,true);
  t.after(()=>{live.stop();db.close();});
  const sign=username=>signup(db,registry,{username,email:username+"@example.invalid",displayName:username,password:randomUUID()+"9A"}).account;
  const manager=sign("Marin"),helper=sign("LeeWest"),regionId="us-mid-atlantic";
  const house=foundRestaurant(db,registry,helper,{name:"Northside",regionId,finance:true});
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES (?,?,?,?,?,?)")
    .run(randomUUID(),manager.characterId,house.id,regionId,"manager",Date.now());
  const shiftId=live.openShift(house.id,helper).id;
  live.join(manager,shiftId,{kind:"employee",roleId:"manager"});
  live.join(helper,shiftId,{kind:"employee",roleId:"server"});
  const read=(who=helper)=>live.view(live.snapshot(shiftId),who.characterId);
  const [a,b]=read(manager).tasks.filter(x=>x.ownerRoleId==="host-busser");
  assert.ok(a && b);
  const send=(who,type,taskId,extra={},id=randomUUID())=>live.handleCommand(who,{id,type,shiftId,payload:{taskId,...extra}});
  const call=(task,extra,id)=>send(manager,"manager.call",task.id,extra,id);
  return {live,db,shiftId,manager,helper,read,a,b,send,call};
}

test("a manager can suggest exactly one visible ticket without reserving it, awarding XP or moving the deadline",t=>{
  const {db,manager,helper,read,a,b,send,call}=crew(t);
  const xp=()=>db.prepare("SELECT xp FROM characters WHERE id=?").get(manager.characterId).xp;
  const before=xp();
  assert.throws(()=>send(helper,"manager.call",a.id),/manager on duty/);
  assert.throws(()=>send(manager,"manager.call","unknown"),/no longer available/);
  const command=randomUUID();
  call(a,{},command);
  assert.deepEqual(read().support,{id:a.id,reason:"Manager requested cover"});
  const preview=read().tasks.find(t=>t.id===a.id);
  assert.equal(preview.state,"open");
  assert.equal(preview.dueAt,a.dueAt);
  assert.equal(preview.claimedByCharacterId,null);
  call(b);
  call(a,{},command);
  assert.equal(read().managerCallId,b.id);
  assert.throws(()=>call(a,{cancel:true}),/already ended/);
  call(b,{cancel:true});
  assert.equal(read().managerCallId,undefined);
  assert.equal(xp(),before);
  call(a);
  send(helper,"task.claim",a.id,{visual:true});
  assert.equal(read(manager).managerCallId,undefined);
  assert.throws(()=>call(a),/no longer available/);
  send(helper,"task.release",a.id);
  assert.equal(read().managerCallId,undefined);
});

test("requests expire, stop at clock out and never disclose a ticket outside the recipient's filtered view",t=>{
  const {live,manager,helper,read,shiftId,a,call}=crew(t);
  call(a);
  const masked=live.snapshot(shiftId);
  masked.tasks=masked.tasks.filter(task=>task.id!==a.id);
  const limited=live.view(masked,helper.characterId);
  assert.equal(limited.managerCallId,undefined);
  assert.notEqual(limited.support?.id,a.id);
  t.mock.timers.tick(19999);
  assert.equal(read().managerCallId,a.id);
  t.mock.timers.tick(1);
  assert.equal(read().managerCallId,undefined);
  call(a);
  live.leave(manager,shiftId);
  assert.equal(read().managerCallId,undefined);
});
