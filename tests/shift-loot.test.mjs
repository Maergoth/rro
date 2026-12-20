import { visualAnswer } from "./visual-inputs.mjs";
import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { once } from "node:events";
import test from "node:test";
import { WebSocket } from "ws";
import { addCharacter, signup } from "../dist/server/auth.js";
import { loadContent } from "../dist/server/content.js";
import { createDatabase } from "../dist/server/database.js";
import { createHttpServer } from "../dist/server/http-server.js";
import {ServiceAfterPrep} from "./serving.mjs";
import { attachRealtime } from "../dist/server/realtime.js";
import { decideLoot, earnShiftLoot, rollShiftLoot } from "../dist/server/shift-loot.js";
import { changeHousing, housing } from "../dist/server/housing.js";
import { storageLimit } from "../dist/server/home-layout.js";

const reg=loadContent();

// Exercise the public routes and the same scoring code as a live shift.
// Advance the date explicitly so a one-hour shift and overtime settle in CI.
async function setup(t,rehearsal=false) {
  t.mock.timers.enable({apis:["Date"],now:Date.parse("2027-03-12T12:00:00Z")});
  const db=createDatabase(":memory:",reg), live=new ServiceAfterPrep(db,reg,1,1,rehearsal,true);
  const server=createHttpServer(db,reg,live), realtime=attachRealtime(server,db,live);
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  const url="http://127.0.0.1:"+server.address().port+"/v1/";
  t.after(async()=>{
    await realtime.close();
    await new Promise(done=>server.close(done));
    live.stop();
    db.close();
  });
  function player(name) {
    const {account,sessionToken}=signup(db,reg,{username:"loot_"+name,displayName:name,
      email:name+"@example.invalid",password:randomUUID()+"A3!"});
    const request=async(path,body,status=200)=>{
      const res=await fetch(url+path,{method:body?"POST":"GET",
        headers:{authorization:"Bearer "+sessionToken,"content-type":"application/json"},
        body:JSON.stringify(body)});
      const result=await res.json();
      assert.equal(res.status,status,path+" "+(result.error?.message??""));
      return result;
    };
    return {account,sessionToken,request,id:account.characterId,
      bootstrap:()=>request("bootstrap"),
      join:(id,roleId="server")=>request("shifts/"+id+"/join",{kind:"employee",roleId}),
      leave:id=>request("shifts/"+id+"/leave",{}),
      decide:(id,action,status)=>request("character/loot",{id,action},status)};
  }
  const owner=player("Alma"), worker=player("Leo");
  const house=db.prepare("SELECT id,region_id FROM restaurants WHERE is_npc=1 AND build_width>0 ORDER BY id LIMIT 1").get();
  db.prepare("UPDATE restaurants SET owner_character_id=?,is_npc=0 WHERE id=?").run(owner.id,house.id);
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,'server',?)")
    .run(randomUUID(),worker.id,house.id,house.region_id,Date.now());
  const open=async()=>(await owner.request("restaurants/"+house.id+"/shifts",{hours:1},201)).id;
  const shift=await open();
  const entry=(who,id=shift)=>db.prepare("SELECT * FROM shift_loot WHERE shift_id=? AND character_id=?").get(id,who.id);
  function score(who,activity="chef-plate-inspection",count=1,id=shift) {
    const taskId=live.createTask(id,activity,null,null,{});
    const task=live.view(live.snapshot(id),who.id).tasks.find(task=>task.id===taskId);
    const make=(type,payload)=>({type,payload:{taskId,...payload},id:randomUUID(),shiftId:id,ageMs:0});
    const batch=[make("task.claim",{visual:true}),...task.steps.slice(0,count).map(({challenge,actions},phase)=>
      make("task.action",{phase,action:actions[0],inputs:visualAnswer(challenge)}))];
    const replies=live.handleBatch(who.account,id,batch);
    assert.ok(replies[0].result?.claimed,JSON.stringify(replies));
    assert.ok(replies.slice(1).every(r=>r.result?.score>0 && r.result.success),JSON.stringify(replies));
    assert.deepEqual(live.handleBatch(who.account,id,batch),replies,"a retry reuses the same scoring receipts");
    return replies.at(-1).result;
  }
  return {db,live,url,owner,worker,open,shift,entry,score};
}

test("Legendary home rewards require quality and personal work, survive rejoin and cannot generate cash",async t=>{
  const {db,worker,owner,shift}=await setup(t);
  const id=worker.id;
  db.prepare("INSERT OR IGNORE INTO style_profiles(character_id,role_id) VALUES(?,'server')").run(id);
  const work=(score=100,auto=false)=>earnShiftLoot(db,shift,id,"server","server",score,auto);
  const pay=hours=>{
    db.prepare("UPDATE shift_work SET worked_ms=? WHERE shift_id=? AND character_id=?").run(hours*3600000,shift,id);
    rollShiftLoot(db,reg,shift,id);
    return housing(db,id);
  };
  work(30);
  work(30);
  work(30);
  pay(1);
  assert.equal((await worker.bootstrap()).furnitureRewards.hours,0);
  for(let i=0;i<10;i++)work(100,true);
  pay(3);
  assert.equal((await worker.bootstrap()).furnitureRewards.hours,1,"automated completions cannot earn hours");
  for(let i=0;i<6;i++)work();
  const cash=housing(db,id).cashCents;
  assert.equal(pay(2).inventory.length,0);
  const first=pay(3);
  assert.equal(first.cashCents,cash);
  assert.equal(first.inventory[0].definitionId,"coronet-range");
  assert.equal(pay(3).version,first.version);
  const received=(await worker.bootstrap()).furnitureRewards;
  assert.equal(received.shiftId,shift);
  assert.deepEqual(received.recent,["Coronet grand range"]);
  assert.equal((await owner.bootstrap()).furnitureRewards.hours,0);
  assert.throws(()=>changeHousing(db,id,{action:"sell-item",version:first.version,regionId:first.regionId,
    itemId:first.inventory[0].id}),/Legendary/);
  for(let i=0;i<33;i++)work();
  const all=pay(12);
  assert.deepEqual(all.inventory.map(o=>o.definitionId),["coronet-range","solar-shower","crown-toilet","aurora-bath"]);
  assert.equal(pay(14).version,all.version);
  assert.equal((await worker.bootstrap()).furnitureRewards.next,null);
});

test("a full home banks the shift prize and fills the next slot just once",async t=>{
  const {db,worker,shift}=await setup(t);
  const id=worker.id;
  db.prepare("INSERT OR IGNORE INTO style_profiles(character_id,role_id) VALUES(?,'server')").run(id);
  const packed=Array.from({length:storageLimit},(_,i)=>({id:"p"+i,definitionId:"chair"}));
  db.prepare("INSERT OR IGNORE INTO player_housing(character_id) VALUES(?)").run(id);
  db.prepare("UPDATE player_housing SET storage_json=? WHERE character_id=?").run(JSON.stringify(packed),id);
  for(let i=0;i<9;i++)earnShiftLoot(db,shift,id,"cook","cook",80);
  db.prepare("UPDATE shift_work SET worked_ms=10800000 WHERE shift_id=? AND character_id=?").run(shift,id);
  rollShiftLoot(db,reg,shift,id);
  const before=housing(db,id);
  assert.equal((await worker.bootstrap()).furnitureRewards.pending,1);
  const sale={action:"sell-item",version:before.version,regionId:before.regionId,itemId:"p0"};
  changeHousing(db,id,sale);
  assert.throws(()=>changeHousing(db,id,sale),/changed/);
  rollShiftLoot(db,reg,shift,id);
  const after=housing(db,id);
  assert.equal(after.inventory.length,storageLimit);
  assert.equal(after.inventory.at(-1).definitionId,"coronet-range");
  assert.equal((await worker.bootstrap()).furnitureRewards.pending,0);
});

test("an owner covering another job earns that job’s offers and XP like any employee",async t=>{
  const {db,owner,worker,shift,entry,score}=await setup(t);
  await owner.join(shift,"dishwasher");
  await worker.join(shift,"server");
  assert.equal(score(worker).completed,false);
  assert.equal(score(owner,"manager-lineup-deployment",3).completed,true);
  assert.ok(db.prepare("SELECT xp FROM role_progress WHERE character_id=? AND role_id='manager'").get(owner.id).xp>0);
  assert.equal(entry(worker).state,"earned");
  assert.equal((await worker.bootstrap()).loot,null);
  await worker.leave(shift);
  const first=(await worker.bootstrap()).loot;
  assert.equal(first.roleId,"chef","cover drops use the duty performed");
  assert.equal(first.shiftId,shift);
  assert.ok(first.item.allowedRoleIds.includes(first.roleId));
  assert.equal((await owner.bootstrap()).loot,null);
  await owner.decide(first.id,"buy",409);
  await worker.join(shift,"cook");
  score(worker,"server-seat-order");
  await worker.leave(shift);
  assert.deepEqual((await worker.bootstrap()).loot,first,"switching roles cannot reroll a shift");
  await owner.leave(shift);
  const {loot,inventory}=await owner.bootstrap();
  assert.equal(loot.roleId,"manager");
  assert.notEqual(loot.id,first.id);
  const pass=await owner.decide(loot.id,"pass");
  assert.deepEqual(pass.inventory,inventory);
  assert.deepEqual(await owner.decide(loot.id,"pass"),pass);
  await owner.decide(loot.id,"buy",409);
  await owner.join(shift,"chef");
  score(owner);
  await owner.leave(shift);
  assert.equal((await owner.bootstrap()).loot,null);
  assert.equal(entry(owner).state,"passed");
  assert.deepEqual((await worker.bootstrap()).loot,first);
});

test("an offer is private to the selected worker and charges the account exactly once at its quoted price",async t=>{
  const {db,worker,shift,score,entry}=await setup(t);
  const sibling=addCharacter(db,reg,worker.account,"Ellis");
  await worker.join(shift);
  score(worker);
  await worker.leave(shift);
  const {loot}=await worker.bootstrap();
  await worker.request("characters/select",{id:sibling.characterId});
  assert.equal((await worker.bootstrap()).loot,null);
  await worker.decide(loot.id,"buy",409);
  await worker.decide(loot.id,"pass",409);
  await worker.request("characters/select",{id:worker.id});
  const balance=amount=>db.prepare("UPDATE characters SET cash_cents=? WHERE id=?").run(amount,worker.id);
  balance(loot.priceCents-1);
  await worker.decide(loot.id,"buy",409);
  const short=await worker.bootstrap();
  assert.deepEqual(short.loot,loot);
  assert.equal(short.inventory.cashCents,loot.priceCents-1);
  assert.deepEqual(short.inventory.ownedItems,[]);
  balance(loot.priceCents+1234);
  // An error after the inventory write must undo both the item and debit.
  db.exec(`CREATE TEMP TRIGGER block_redemption BEFORE UPDATE OF state ON shift_loot
    WHEN NEW.state='bought' BEGIN SELECT RAISE(ABORT,'simulated write error'); END;`);
  assert.throws(()=>decideLoot(db,reg,worker.account,{id:loot.id,action:"buy"}),/simulated write error/);
  db.exec("DROP TRIGGER block_redemption");
  assert.equal(entry(worker).state,"open");
  const restored=await worker.request("character/inventory");
  assert.equal(restored.cashCents,loot.priceCents+1234);
  assert.deepEqual(restored.ownedItems,[]);
  const buy=()=>worker.request("character/loot",{id:loot.id,action:"buy",priceCents:1,itemId:"not-the-offer",quantity:9});
  const [first,retry]=await Promise.all([buy(),buy()]);
  assert.deepEqual(first,retry);
  assert.equal(first.cashCents,1234);
  assert.deepEqual(first.inventory.ownedItems.map(i=>[i.itemId,i.quantity]),[[loot.item.id,1]]);
  assert.deepEqual(first.inventory.loadouts,[]);
  const events=db.prepare("SELECT * FROM character_inventory_events WHERE character_id=? AND action='purchase'").all(worker.id);
  assert.equal(events.length,1);
  assert.equal(events[0].cash_delta_cents,-loot.priceCents);
  assert.equal(JSON.parse(events[0].metadata_json).source,"shift");
  assert.equal(entry(worker).state,"bought");
  await worker.decide(loot.id,"pass",409);
  assert.equal((await worker.bootstrap()).loot,null);
  await worker.request("characters/select",{id:sibling.characterId});
  const siblingState=await worker.request("character/inventory");
  assert.equal(siblingState.cashCents,first.cashCents);
  assert.deepEqual(siblingState.ownedItems,[]);
});

test("socket loss defers the roll through cleanup, then settlement delivers it to an offline worker", {timeout:10000},async t=>{
  const {db,live,url,owner,worker,shift,score,entry}=await setup(t);
  await owner.join(shift,"dishwasher");
  await worker.join(shift);
  const socket=new WebSocket(url.replace("http:","ws:")+"realtime");
  await once(socket,"open");
  async function send(message) {
    const reply=once(socket,"message");
    socket.send(JSON.stringify(message));
    return JSON.parse(String((await reply)[0]));
  }
  assert.equal((await send({type:"auth",token:worker.sessionToken})).type,"ready");
  assert.equal((await send({type:"subscribe",shiftId:shift})).type,"snapshot");
  score(worker);
  const released=once(live,"snapshot");
  socket.close();
  await released;
  assert.equal(entry(worker).state,"earned");
  assert.equal((await worker.bootstrap()).loot,null);
  t.mock.timers.tick(3600100);
  live.heartbeat(owner.account,shift);
  live.tick();
  const state=()=>db.prepare("SELECT state FROM service_shifts WHERE id=?").get(shift).state;
  assert.equal(state(),"closing");
  assert.equal(entry(worker).state,"earned");
  await owner.leave(shift);
  t.mock.timers.tick(181000);
  live.tick();
  assert.equal(state(),"closed");
  const {loot}=await worker.bootstrap();
  assert.equal(loot.shiftId,shift);
  assert.equal(loot.roleId,"chef");
  assert.equal(entry(owner),undefined,"opening a house and waiting on duty cannot earn an offer");
  live.tick();
  assert.deepEqual((await worker.bootstrap()).loot,loot);
});

test("another earned offer replaces a pending one and starting over prevents redemption",async t=>{
  const {live,worker,shift,open,score,entry}=await setup(t);
  await worker.join(shift);
  score(worker);
  await worker.leave(shift);
  const first=(await worker.bootstrap()).loot;
  live.closeShift(shift);
  const next=await open();
  assert.notEqual(next,shift);
  await worker.join(next);
  await worker.leave(next);
  assert.deepEqual((await worker.bootstrap()).loot,first,"an idle shift cannot replace an offer");
  await worker.join(next);
  score(worker,"server-seat-order",1,next);
  await worker.leave(next);
  const replacement=(await worker.bootstrap()).loot;
  assert.equal(replacement.shiftId,next);
  assert.equal(entry(worker).state,"expired");
  await worker.decide(first.id,"buy",409);
  await worker.request("career/reset",{generation:1,confirm:"START OVER"});
  assert.equal(entry(worker,next).state,"expired");
  live.closeShift(next);
  assert.equal((await worker.bootstrap()).loot,null);
  await worker.decide(replacement.id,"buy",409);
});

test("a new career cannot inherit an unrolled step after a disconnected worker starts over",async t=>{
  const {live,worker,shift,entry,score}=await setup(t);
  await worker.join(shift);
  score(worker);
  live.leave(worker.account,shift,false);
  assert.equal(entry(worker).state,"earned");
  await worker.request("career/reset",{generation:1,confirm:"START OVER"});
  live.closeShift(shift);
  assert.equal(entry(worker).state,"expired");
  assert.equal((await worker.bootstrap()).loot,null);
});

test("claiming and abandoning a pan and guest visits never produce offers",async t=>{
  const {live,worker,shift,entry}=await setup(t);
  await worker.join(shift,"cook");
  const taskId=live.createTask(shift,"cook-heat-control",null,null,{});
  const command=(type,payload)=>live.handleCommand(worker.account,{id:randomUUID(),type,shiftId:shift,payload:{taskId,...payload}});
  assert.equal(command("task.claim",{visual:true}).claimed,true);
  assert.equal(command("kitchen.start",{phase:0}).panActive,true);
  await worker.leave(shift);
  assert.equal(entry(worker),undefined);
  await worker.request("shifts/"+shift+"/join",{kind:"guest",partySize:1});
  await worker.leave(shift);
  assert.equal((await worker.bootstrap()).loot,null);
});

test("even a full successful rehearsal ticket earns no persistent offer",async t=>{
  const {worker,shift,entry,score}=await setup(t,true);
  await worker.join(shift);
  assert.equal(score(worker,"chef-plate-inspection",3).completed,true);
  await worker.leave(shift);
  assert.equal(entry(worker),undefined);
  assert.equal((await worker.bootstrap()).loot,null);
});
