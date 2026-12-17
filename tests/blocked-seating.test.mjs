import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import test from "node:test";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {checkSpots,freeTables} from "../dist/server/floor-visits.js";
import {partyTables} from "../dist/server/host-service.js";
import {foundRestaurant,getLayout} from "../dist/server/layout-service.js";
import {LiveService} from "../dist/server/live-service.js";
import {setMenu} from "../dist/server/menu.js";
import {orderProteins} from "../dist/server/protein-stock.js";
import {PREP_MS} from "../dist/server/shift-prep.js";
import {setTableBlock} from "../dist/server/table-blocks.js";

const reg=loadContent();
const arrival="host-busser-arrival-dialogue";
function fixture(t,walking=false,roleId="manager"){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  t.mock.method(Math,"random",()=>.8);
  const db=createDatabase(":memory:",reg),live=new LiveService(db,reg,1,1,false,true,walking);
  t.after(()=>{live.stop();db.close()});
  const {account}=signup(db,reg,{username:"FloorHost",displayName:"Floor Host",email:"tables@example.invalid",password:randomUUID()});
  const house=foundRestaurant(db,reg,account,{name:"Window Seats",regionId:"us-mid-atlantic",finance:true}).id;
  db.prepare("UPDATE restaurants SET npc_staff=1 WHERE id=?").run(house);
  setMenu(db,house,account.characterId,{mains:["house"],drinks:["soda"],bulk:false});
  const shift=live.openShift(house,account,1).id;
  live.join(account,shift,{kind:"employee",roleId});
  orderProteins(db,house,account.characterId,{requestId:randomUUID(),firstOrder:true,items:[{protein:"patty",portions:25}]});
  const cap=n=>db.prepare("UPDATE service_shifts SET seating_limit=? WHERE id=?").run(n,shift);
  cap(0);
  t.mock.timers.tick(PREP_MS);
  live.heartbeat(account,shift);
  live.tick();
  cap(8);
  const layout=getLayout(db,reg,house,false);
  const tables=freeTables(db,shift,layout,reg.furnitureById);
  const mark=(tableObjectId,blocked=true)=>setTableBlock(db,shift,tables,{tableObjectId,blocked});
  const add=size=>live.createParty(shift,"npc",null,size);
  const view=()=>live.view(live.snapshot(shift),account.characterId);
  const party=id=>view().parties.find(p=>p.id===id);
  const ticket=id=>db.prepare("SELECT * FROM service_tasks WHERE party_id=? AND activity_id=?").get(id,arrival);
  const finish=id=>live.finishNpcWork(ticket(id),house,layout.furnitureEffects,4);
  const send=(type,payload)=>live.handleCommand(account,{id:randomUUID(),type,shiftId:shift,payload});
  const go=spot=>db.prepare("UPDATE shift_presences SET position_x=?,position_y=? WHERE service_shift_id=? AND character_id=?")
    .run(spot.x,spot.y,shift,account.characterId);
  const tick=()=>{
    t.mock.timers.tick(1000);
    live.simulateNpc(shift,Date.now()-1000);
  };
  return {db,tables,mark,add,view,party,ticket,finish,send,go,tick,cap};
}

test("blocked singles don't hide usable joins, and the player can override that recommendation",t=>{
  const {tables,mark,add,party,view,send,ticket}=fixture(t);
  for(const table of tables)if(table.seats>=6)mark(table.tableObjectId);
  const id=add(6);
  assert.ok(party(id).tables.length>=2);
  assert.ok(party(id).tables.every(t=>t.seats<6));
  const taskId=ticket(id).id;
  send("task.claim",{taskId,visual:true});
  const {seating,sequence}=view().tasks.find(task=>task.id===taskId).challenge;
  const blocked=seating.choices.find(c=>c.members.length===1);
  assert.ok(blocked);
  assert.ok(send("task.action",{taskId,phase:0,inputs:[blocked.code,...sequence]}).completed);
  assert.equal(party(id).tableObjectId,blocked.object);
  assert.equal(party(id).tables,undefined);
});

test("blocking any member of a waiting group updates its proposal and order without moving other parties",t=>{
  const {db,add,mark,party,ticket,finish}=fixture(t);
  const id=add(7),other=add(2);
  const blocked=partyTables(db,id)[1].tableObjectId;
  const held=party(other).tableObjectId;
  mark(blocked);
  finish(id);
  const seated=party(id);
  assert.equal(seated.servicePhase,"server-contextual-greeting");
  assert.ok(seated.tables.every(t=>t.tableObjectId!==blocked && t.tableObjectId!==held));
  assert.equal(party(other).tableObjectId,held);
  assert.equal(JSON.parse(ticket(id).context_json).seating.table,seated.tableLabel);
  assert.equal(JSON.parse(db.prepare("SELECT guest_voice FROM party_orders WHERE party_id=?").get(id).guest_voice).table,seated.tableLabel);
});

test("a fully blocked floor waits for a player who can lead and seat the party at a chosen table",t=>{
  const {tables,mark,add,party,ticket,tick,finish,view,go,send}=fixture(t,true);
  for(const table of tables)mark(table.tableObjectId);
  const id=add(2),taskId=ticket(id).id;
  for(let i=0;i<24;i++)tick();
  finish(id);
  assert.equal(party(id).state,"waiting");
  assert.equal(ticket(id).state,"open");
  const layout=view().layout;
  go(layout.interactionPoints[layout.objects.find(o=>o.definitionId==="host-stand").id][0]);
  send("task.claim",{taskId,visual:true});
  const {seating}=view().tasks.find(task=>task.id===taskId).challenge;
  const alternate=seating.choices[1];
  const act=(escort,payload={})=>send("task.action",{taskId,phase:0,escort,...payload});
  assert.ok(act("lead",{tableCode:alternate.code}).leading);
  go(checkSpots(view(),reg.furnitureById).find(s=>s.id===id));
  act("seat");
  t.mock.timers.tick(5000);
  act("menu",{inputs:[0,0,0,true]});
  assert.ok(act("menu",{inputs:[1,0,0,true]}).completed);
  assert.equal(party(id).tableObjectId,alternate.object);
  assert.equal(party(id).servicePhase,"server-contextual-greeting");
});

test("reopening one table lets an NPC seat exactly one waiting group",t=>{
  const {tables,mark,add,party,tick}=fixture(t);
  for(const table of tables)mark(table.tableObjectId);
  const first=add(2),second=add(2);
  const free=tables.find(t=>t.tableObjectId!==party(first).tableObjectId && t.tableObjectId!==party(second).tableObjectId);
  mark(free.tableObjectId,false);
  for(let i=0;i<40;i++)tick();
  const groups=[party(first),party(second)];
  assert.equal(groups.filter(p=>p.state==="waiting").length,1);
  assert.equal(groups.find(p=>p.state!=="waiting").tableObjectId,free.tableObjectId);
});

test("a player host can fill a completely marked room without duplicating labels or sharing seats",t=>{
  const {tables,mark,add,view,send,ticket}=fixture(t,false,"host-busser");
  for(const table of tables)mark(table.tableObjectId);
  const occupied=new Set();
  for(let i=0;i<tables.length && occupied.size<tables.length;i++){
    const id=add(i===0?7:1);
    assert.ok(id);
    const taskId=ticket(id).id;
    send("task.claim",{taskId,visual:true});
    const {seating,sequence}=view().tasks.find(task=>task.id===taskId).challenge;
    const choice=seating.choices[0];
    if(!i)assert.ok(choice.members.length>1);
    assert.ok(send("task.action",{taskId,phase:0,inputs:[choice.code,...sequence]}).completed);
    const snapshot=view();
    const party=snapshot.parties.find(p=>p.id===id);
    assert.equal(party.tableLabel,choice.members.map(t=>t.label).join("+"));
    for(const member of choice.members){
      const row=snapshot.hostStand.floorTables.find(t=>t.tableObjectId===member.tableObjectId);
      assert.ok(row.blocked && row.sat);
      assert.equal(row.partyId,id);
      assert.equal(row.label,member.label);
      assert.equal(occupied.has(row.tableObjectId),false);
      occupied.add(row.tableObjectId);
    }
    assert.equal(new Set(snapshot.hostStand.floorTables.map(t=>t.label)).size,tables.length);
    for(const slide of snapshot.layout.tableSlides){
      assert.ok(occupied.has(slide.id));
      assert.ok(snapshot.layout.collision.boxes.some(box=>box[0]===slide.x-.2 && box[1]===slide.y-.2));
    }
  }
  assert.equal(occupied.size,tables.length);
  assert.equal(add(1),null);
});

test("without a player host a newly reopened reservation can seat ahead of a blocked one",t=>{
  const {tables,mark,add,party,tick,view}=fixture(t);
  for(const table of tables)mark(table.tableObjectId);
  const first=add(2),second=add(2);
  const table=party(second).tableObjectId;
  for(let i=0;i<5;i++)tick();
  mark(table,false);
  for(let i=0;i<45;i++)tick();
  assert.equal(party(first).state,"waiting");
  assert.equal(party(second).tableObjectId,table);
  assert.notEqual(party(second).state,"waiting");
  const onlyOpen=view().hostStand.floorTables.filter(t=>!t.blocked);
  assert.equal(onlyOpen.length,1);
  assert.equal(onlyOpen[0].partyId,second);
  mark(party(first).tableObjectId,false);
  for(let i=0;i<45;i++)tick();
  assert.notEqual(party(first).state,"waiting");
});

test("a replacement join respects the remaining paced seating capacity",t=>{
  const {tables,mark,add,party,finish,cap}=fixture(t);
  cap(3);
  const id=add(6);
  add(2);
  add(2);
  for(const table of tables)if(table.seats>=6)mark(table.tableObjectId);
  finish(id);
  assert.equal(party(id).state,"waiting");
  cap(8);
  finish(id);
  assert.equal(party(id).servicePhase,"server-contextual-greeting");
  assert.ok(party(id).tables.every(table=>table.seats<6));
});

test("NPCs reroute before leading, while a block during an escort takes effect for future parties",t=>{
  const {mark,add,view,tick,party}=fixture(t,true);
  const id=add(2),first=party(id).tableObjectId;
  let rerouted;
  for(let i=0;i<100 && party(id).state==="waiting";i++){
    tick();
    const host=view().dutySlots.find(s=>s.npc?.activityId===arrival);
    if(!host)continue;
    if(!host.npc.leadingPartyId && party(id).tableObjectId===first)mark(first);
    if(!rerouted && host.npc.leadingPartyId===id){
      rerouted=party(id).tableObjectId;
      assert.notEqual(rerouted,first);
      mark(rerouted);
    }
  }
  assert.ok(rerouted);
  assert.equal(party(id).tableObjectId,rerouted);
  assert.equal(party(id).servicePhase,"server-contextual-greeting");
});
