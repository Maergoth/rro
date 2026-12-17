import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import {createServer} from "node:http";
import {once} from "node:events";
import WebSocket from "ws";
import {attachRealtime} from "../dist/server/realtime.js";
import test from "node:test";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {getFurnitureEffects} from "../dist/server/layout-service.js";
import {LiveService} from "../dist/server/live-service.js";
import {PREP_MS} from "../dist/server/shift-prep.js";
import {barOffice,barPurchase,barCleanup,barJobs} from "../dist/server/bar-service.js";
import {barRecipe,barIds,judgePour} from "../dist/server/bar-stock.js";
import {checkCents,posAdjustment} from "../dist/server/pos-checks.js";
import {visualAnswer} from "./visual-inputs.mjs";

const reg=loadContent(),house="rr-harbor-light", beverage="server-beverage-discovery";
function ideal(recipe){
  const pours=recipe.ingredients.map(i=>({id:i.id,ms:Math.round(i.ml*1000/i.mlPerSec)}));
  return {pours,garnish:recipe.garnish,blendMs:recipe.blendMs};
}
function floor(t){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  const db=createDatabase(":memory:",reg),live=LiveService.career(db,reg);
  t.after(()=>{live.stop();db.close()});
  const {account,sessionToken}=signup(db,reg,{username:"Mixer",displayName:"Mixer",email:"bar@test.invalid",password:randomUUID()});
  const worker=account.characterId;
  db.prepare(`INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at)
    SELECT ?,?,id,region_id,'manager',? FROM restaurants WHERE id=?`).run(randomUUID(),worker,Date.now(),house);
  const shift=live.openShift(house,account).id;
  live.join(account,shift,{kind:"employee",roleId:"manager"});
  const limit=db.prepare("UPDATE service_shifts SET seating_limit=? WHERE id=?");
  limit.run(0,shift);
  t.mock.timers.tick(PREP_MS);
  live.heartbeat(account,shift);
  live.advancePrep(Date.now());
  limit.run(8,shift);
  const party=live.createParty(shift,"npc",null,2,.1),effects=getFurnitureEffects(db,reg,house);
  const task=id=>db.prepare("SELECT * FROM service_tasks WHERE id=?").get(id);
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
    const input={...ideal(JSON.parse(glass(ticketId).recipe)),ticketId,wellId};
    t.mock.timers.tick(18_000);
    send("bar.keep",input);
    assert.equal(glass(ticketId).status,"ready");
    return glass(ticketId).tray;
  };
  const carry=taskId=>{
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
  }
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
  assert.throws(()=>send("bar.keep",{wellId,ticketId:a,...ideal(drinks[0].recipe)}),{status:409});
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
  cover("bar.keep",{ticketId:b,wellId,...ideal(JSON.parse(glass(b).recipe))});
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

test("A POS round requires an open check, enforces ID and cutoff, and retains price and deadline through a discarded tray",t=>{
  const {shift,party,db,greet,at,objectId,send,order,mix,carry,serve,view,glass}=floor(t);
  at(objectId);
  assert.throws(()=>order("lager"),{status:409});
  assert.equal(Number(greet().changes),1);
  assert.throws(()=>order("lager"),/ID/);
  send("bar.id",{objectId,partyId:party,seat:1});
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
  assert.ok(serve(tray,[1]).remake);
  assert.equal(glass(extra).status,"waiting");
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
  assert.throws(()=>send("bar.keep",{ticketId:first,wellId,...bad}),/reserved/);
  assert.deepEqual(view().bar.stock,before);
  send("bar.keep",{ticketId:first,wellId,...ideal(recipe)});
  mix(second);
  assert.equal(view().bar.stock.vanilla,0);
});

test("A delayed shipment does not block another guest's ready ingredients",t=>{
  const {db,shift,greet,at,objectId,order,wellId}=floor(t);
  greet();
  at(objectId);
  const held=order("vanilla-shake"),next=order("berry-shake",2);
  db.prepare("UPDATE bar_stock SET reserve=0,loaded=0,incoming=1000,arrives_at=? WHERE restaurant_id=? AND item='vanilla'")
    .run(Date.now()+60_000,house);
  const jobs=()=>barJobs(db,shift,house,[wellId],Date.now(),false);
  assert.equal(jobs()[0].barJob.id,next);
  t.mock.timers.tick(61_000);
  assert.equal(jobs()[0].barJob.id,held);
  assert.equal(jobs()[0].barJob.restock,"vanilla");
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
    const input=ideal(JSON.parse(glass(ticketId).recipe)),id=randomUUID();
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
test("The office orders finite bottles, charges once and can retire an extra without changing the main menu",t=>{
  const {db,at,wellId,send,greet,objectId,order}=floor(t);
  const office=()=>barOffice(db,house);
  const bottle=()=>office().stock.find(p=>p.id==="rum");
  const balance=()=>db.prepare("SELECT treasury_cents n FROM restaurants WHERE id=?").get(house).n;
  const price=bottle().cents,start=balance(),qty=bottle().unitMl;
  const restock=()=>send("bar.restock",{item:"rum",wellId});
  at(wellId);
  restock();
  assert.equal(bottle().available,2*qty);
  assert.throws(restock,/room/);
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
