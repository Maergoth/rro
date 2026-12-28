import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import {mkdirSync,writeFileSync} from "node:fs";
import {join} from "node:path";
import test from "node:test";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {checkSpots} from "../dist/server/floor-visits.js";
import {getFurnitureEffects} from "../dist/server/layout-service.js";
import {LiveService} from "../dist/server/live-service.js";
import {PREP_MS} from "../dist/server/shift-prep.js";
import {tipRecipient} from "../dist/server/server-tips.js";
import {sectionBoard,saveSections} from "../dist/server/server-sections.js";
import {adultSeat} from "../dist/server/bar-service.js";
import {setMenu} from "../dist/server/menu.js";
import {TABLET_SKU} from "../dist/server/pos.js";
import {posHistory} from "../dist/server/pos-history.js";
import {inspectCards,visualAnswer,pourTime} from "./visual-inputs.mjs";

const reg=loadContent(), house="rr-harbor-light";
const welcome="server-contextual-greeting", arrival="host-busser-arrival-dialogue";
const crew={host:"host-busser",Jules:"server",Nico:"server",mix:"bartender",lead:"manager"};
function capture(name,data){
  const dir=process.env.RRO_FLOOR_CAPTURE;
  if(!dir)return;
  mkdirSync(dir,{recursive:true});
  writeFileSync(join(dir,name+".json"),JSON.stringify(data));
}

// Drive staff positioning, the clock and scenario setup directly. Floor actions
// use the same service command validation and employee views as network play.
function floor(t){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,22)});
  const db=createDatabase(":memory:",reg), live=LiveService.career(db,reg);
  t.after(()=>{live.stop();db.close()});
  const staff={};
  let shift;
  for(const [name,roleId] of Object.entries(crew)){
    const {account}=signup(db,reg,{username:name,displayName:name,email:name+"@test.invalid",password:randomUUID()});
    db.prepare(`INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at)
      SELECT ?,?,id,region_id,?,? FROM restaurants WHERE id=?`).run(randomUUID(),account.characterId,roleId,Date.now(),house);
    shift??=live.openShift(house,account).id;
    live.join(account,shift,{kind:"employee",roleId});
    staff[name]=account;
  }
  const {host,Jules,Nico,mix,lead}=staff;
  function tick(ms){
    t.mock.timers.tick(ms);
    for(const person of Object.values(staff))live.heartbeat(person,shift);
  }
  const limit=db.prepare("UPDATE service_shifts SET seating_limit=? WHERE id=?");
  limit.run(0,shift);
  tick(PREP_MS);
  live.advancePrep(Date.now());
  limit.run(8,shift);
  const view=(person=host)=>live.view(live.snapshot(shift),person.characterId);
  const {layout}=view();
  const object=kind=>layout.objects.find(o=>o.definitionId===kind).id;
  function go(person,where){
    const p=layout.interactionPoints[where]?.[0]??where;
    assert.ok(Number.isFinite(p.x),String(where));
    db.prepare("UPDATE shift_presences SET position_x=?,position_y=? WHERE character_id=? AND service_shift_id=?")
      .run(p.x,p.y,person.characterId,shift);
  }
  const send=(person,type,payload,id=randomUUID())=>live.handleCommand(person,{id,shiftId:shift,type,payload});
  const row=id=>db.prepare("SELECT * FROM service_tasks WHERE id=?").get(id);
  const job=(id,activity)=>view().tasks.find(t=>t.partyId===id && t.activityId===activity);
  const party=id=>view().parties.find(p=>p.id===id);
  const add=(size,id=randomUUID())=>live.createParty(shift,"npc",null,size,.1,id);
  const effects=getFurnitureEffects(db,reg,house);
  const finish=id=>live.finishNpcWork(row(id),house,effects,5);
  return {db,live,shift,host,Jules,Nico,mix,lead,go,tick,view,object,send,row,job,party,add,finish,effects};
}

test("active floor updates both maps, seats an override once and awards the first greeting in a race",t=>{
  const {db,live,shift,host,Jules,Nico,go,tick,view,object,send,job,party,add,finish}=floor(t);
  const team=sectionBoard(db,live.snapshot(shift),reg.furnitureById,true);
  const {tables,servers,version}=team.board;
  const loads=servers.map(s=>s.seats);
  assert.ok(new Set(tables.map(t=>t.seats)).size>1);
  assert.ok(Math.max(...loads)-Math.min(...loads)<=Math.max(...tables.map(t=>t.seats)),loads.join("/"));
  const target=tables.filter(t=>t.serverId!==Jules.characterId).sort((a,b)=>a.seats-b.seats)[0];
  const tableObjectId=target.tableObjectId;
  const map=(frame)=>frame.hostStand.floorTables.find(t=>t.tableObjectId===tableObjectId);
  go(host,object("host-stand"));
  send(host,"host.block",{tableObjectId,blocked:true});
  const first=add(2);
  finish(job(first,arrival).id);
  assert.ok(job(first,welcome));
  assert.notEqual(party(first).tableObjectId,tableObjectId);
  const id=add(2),taskId=job(id,arrival).id;
  send(host,"task.claim",{taskId,visual:true});
  const choice=view().tasks.find(t=>t.id===taskId).challenge.seating.choices.find(c=>c.object===tableObjectId);
  const escort=(escort,payload={})=>send(host,"task.action",{taskId,phase:0,escort,...payload});
  assert.ok(escort("lead",{tableCode:choice.code}).leading);
  const before=[view(host),view(Jules)];
  assert.ok(before.every(f=>map(f).serverId===target.serverId));
  const assignments=tables.map(t=>({tableObjectId:t.tableObjectId,serverId:t===target?Jules.characterId:t.serverId}));
  saveSections(db,team,{action:"assignSections",shiftId:shift,version,assignments});
  live.sectionsChanged(shift);
  const during=[view(host),view(Jules)];
  assert.ok(during.every(f=>map(f).serverId===Jules.characterId && map(f).blocked));
  go(host,checkSpots(view(),reg.furnitureById).find(s=>s.id===id));
  escort("seat");
  tick(5000);
  const give=seat=>escort("menu",{inputs:[seat,0,0,true]});
  give(0);
  assert.ok(give(1).completed);
  assert.throws(()=>give(1));
  assert.equal(party(id).tableObjectId,tableObjectId);
  const after=[view(host),view(Jules)];
  assert.ok(after.every(f=>map(f).partyId===id && map(f).serverId===Jules.characterId));
  const greeting=job(id,welcome);
  for(const actor of [Jules,Nico])go(actor,greeting.stop.objectId);
  const start=Date.now();
  tick(250);
  const claim=ms=>({id:randomUUID(),shiftId:shift,type:"task.claim",payload:{taskId:greeting.id,visual:true},
    issuedAt:start+ms,ageMs:250-ms});
  const [[later],[firstIn]]=live.resolveFrame(shift,[
    {account:Jules,commands:[claim(170)]},{account:Nico,commands:[claim(20)]}
  ]);
  assert.equal(later.error.status,409);
  assert.equal(firstIn.result.claimed,true);
  const inputs=visualAnswer(view(Nico).tasks.find(t=>t.id===greeting.id).challenge);
  assert.equal(new Set(inputs).size,2);
  const hello={taskId:greeting.id,phase:0,inputs}, key=randomUUID();
  const receipt=send(Nico,"task.action",hello,key);
  assert.deepEqual(send(Nico,"task.action",hello,key),receipt);
  assert.throws(()=>send(Jules,"task.action",hello));
  assert.equal(tipRecipient(db,id).workerId,Nico.characterId);
  const greeted=view(Jules);
  const cover=greeted.hostStand.tables.filter(r=>r.partyId===id);
  assert.equal(cover.length,1);
  assert.equal(cover[0].serverId,Jules.characterId);
  assert.equal(cover[0].greeterId,Nico.characterId);
  capture("seating",{tableObjectId,id,server:Jules.characterId,host:host.characterId,before,during,after,greeted,
    furniture:[...reg.furnitureById.values()]});
});

for(const delay of [60_000,60_001])test("hot, fountain and well drinks reach the same table on two trips at "+delay+" ms",t=>{
  const {db,host,lead,Jules,Nico,mix,go,tick,view,object,send,row,job,party,add,finish}=floor(t);
  const slots=["soda","orange","lime","lime"];
  const draft={mains:["house","special"],sides:["fries"],bulk:false,
    drinks:[...new Set(slots)],starters:[],desserts:[],variations:{orange:"espresso",lime:"peach-tea"},prices:{}};
  assert.throws(()=>setMenu(db,house,lead.characterId,{...draft,variations:{soda:"espresso",orange:"espresso"}}),/only once/);
  assert.throws(()=>setMenu(db,house,lead.characterId,{...draft,variations:{orange:"chicken-club"}}),/compatible/);
  const menu=setMenu(db,house,lead.characterId,draft);
  let id;
  do{id=randomUUID()}while(adultSeat(id,1));
  assert.equal(add(slots.length,id),id);
  // Fix preferences to guarantee an underage diner, a mixed request and a real
  // hot-drink recipe, independent of the NPC's random first choice.
  db.prepare(`UPDATE party_orders SET drink_id=?,offered_drinks_json=?,
    guest_voice=json_remove(json_set(guest_voice,'$.plan.opening',json(?),'$.board',json(?)),'$.npcChoice','$.npcDrinks')
    WHERE party_id=?`).run(slots[0],JSON.stringify(menu.drinks),JSON.stringify(slots),
      JSON.stringify({variations:menu.variations,prices:menu.prices}),id);
  finish(job(id,arrival).id);
  const table=party(id), taskId=job(id,welcome).id;
  const challenge=()=>view(Jules).tasks.find(t=>t.id===taskId).challenge;
  const take=(phase,data,key)=>send(Jules,"task.action",{taskId,phase,...data},key);
  go(Jules,job(id,welcome).stop.objectId);
  tick(121_000);
  send(Jules,"task.claim",{taskId,visual:true});
  take(0,{inputs:visualAnswer(challenge())});
  const lines=[];
  for(const [i,slot] of slots.entries()){
    const c=challenge().conversation;
    assert.equal(c.speaker.seat,i+1);
    const recipe=c.menu.find(r=>r.id===slot);
    assert.ok(c.line.toLowerCase().includes(recipe.label.toLowerCase()),c.line);
    lines.unshift({seat:i+1,inputs:[slot,recipe.modifiers.length?0:-1,-1]});
    take(i+1,{deferOrder:true});
    tick(1800);
  }
  const objectId=object("pos-terminal");
  go(Jules,objectId);
  send(Jules,"task.claim",{taskId,visual:true});
  const submit=(courseLines,key)=>take(1,{tableNumber:Number(table.tableLabel.slice(1)),courseLines},key);
  const glasses=()=>db.prepare("SELECT * FROM bar_glasses WHERE party_id=? ORDER BY seat").all(id);
  assert.throws(()=>submit(lines.slice(1)),/seat/);
  assert.equal(glasses().length,0);
  const wellId=object("bar-well");
  go(mix,wellId);
  const idle=view(mix);
  const key=randomUUID(), receipt=submit(lines,key);
  assert.ok(receipt.courseSent && !receipt.guestMistake,JSON.stringify(receipt));
  assert.deepEqual(submit(lines,key),receipt);
  assert.throws(()=>submit(lines));
  const bill=()=>view(Jules).posChecks.find(c=>c.partyId===id);
  assert.equal(bill().lines.length,4);
  const refused={objectId,partyId:id,drinkId:"lager",seat:1,verified:true};
  assert.throws(()=>send(Jules,"bar.order",refused),/ID/);
  assert.throws(()=>send(Jules,"bar.id",refused),/in person/);
  go(Jules,table.tableObjectId);
  const inspection=inspectCards(decision=>send(Jules,"bar.id",{...refused,...decision}));
  assert.equal(inspection.idResult.allowed,false);
  go(Jules,objectId);
  assert.throws(()=>send(Jules,"bar.order",refused),/21/);
  assert.equal(bill().lines.length,4);
  assert.deepEqual(glasses().map(r=>r.seat),[3,4]);
  const kitchen=view(host).tasks.filter(t=>t.activityId==="server-beverage-discovery" && t.partyId===id);
  assert.deepEqual(kitchen.map(t=>t.context.drinkId).sort(),["orange","soda"]);
  const queued=view(mix);
  assert.deepEqual(queued.bar.tickets.map(t=>t.seat).sort(),[3,4]);
  for(const {id:ticketId,recipe} of queued.bar.tickets){
    assert.equal(recipe.id,"peach-tea");
    send(mix,"bar.claim",{ticketId,wellId});
    const pours=recipe.ingredients.map(i=>({id:i.id,ms:Math.round(i.ml*1000/i.mlPerSec)}));
    tick(18000);
    const slot=queued.bar.tickets.findIndex(t=>t.id===ticketId)+1;
    send(mix,"bar.keep",{pours,garnish:recipe.garnish,blendMs:recipe.blendMs,iceScoops:recipe.iceScoops,shakeStrokes:recipe.shakeStrokes,ticketId,wellId,destination:"pass",slot,ticketSlot:slot});
  }
  const ready=view(mix);
  assert.equal(ready.bar.tickets.length,0);
  const barTray=glasses()[0].tray;
  assert.ok(glasses().every(g=>g.status==="ready" && g.tray===barTray));
  const station=object("service-station");
  go(Nico,station);
  const prepare=drink=>{
    const {taskId}=send(Nico,"floor.pour",{drink});
    const {challenge,actions}=view(Nico).tasks.find(r=>r.id===taskId).steps[0];
    if(drink==="espresso")assert.equal(challenge.brew.method,"coffee");
    const elapsedMs=pourTime(challenge);
    tick(elapsedMs);
    const pours=[{action:actions[0],inputs:visualAnswer(challenge),elapsedMs}];
    assert.ok(send(Nico,"task.action",{taskId,phase:0,pours}).completed);
    return view(Nico).tasks.find(r=>r.context.pourId===taskId).id;
  };
  const mug=prepare("espresso"),soda=prepare("soda");
  send(Nico,"floor.tray",{objectId:station,operation:"take",size:"small"});
  const load=(taskId,drinkLoads)=>{
    const {challenge}=send(Nico,"task.claim",{taskId,visual:true,drinkLoads});
    send(Nico,"task.action",{taskId,phase:0,inputs:visualAnswer(challenge)});
  };
  load(mug,[soda]);
  go(Jules,station);
  assert.throws(()=>send(Jules,"task.claim",{taskId:soda,visual:true}));
  const loaded=view(Nico);
  const other=add(2);
  finish(job(other,arrival).id);
  const wrong=party(other).tableObjectId;
  go(Nico,wrong);
  assert.ok(send(Nico,"table.serve",{taskId:mug,objectId:wrong}).keptOnTray);
  assert.equal(row(mug).state,"claimed");
  assert.equal(row(mug).phase_index,1);
  go(Nico,table.tableObjectId);
  const hand=(taskId,inputs)=>send(Nico,"task.action",{taskId,phase:1,inputs});
  const offer=taskId=>send(Nico,"table.serve",{taskId,objectId:table.tableObjectId});
  assert.equal(offer(mug).taskId,mug);
  const corrected=hand(mug,[3]);
  assert.ok(corrected.completed);
  assert.deepEqual(corrected.servingCorrection.seats,[2]);
  const firstAt=Date.now();
  tick(corrected.servingCorrection.seconds*1000);
  const oneLeft=view(Nico);
  assert.equal(offer(soda).taskId,soda);
  assert.ok(hand(soda,[1]).completed);
  assert.throws(()=>hand(soda,[1]));
  const empty=view(Nico);
  go(Nico,wellId+":pickup");
  load(barTray);
  const pickedUp=view(mix);
  assert.equal(pickedUp.bar.ready.length,0);
  tick(firstAt+delay-Date.now());
  go(Nico,table.tableObjectId);
  send(Nico,"task.claim",{taskId:barTray,visual:true});
  assert.ok(hand(barTray,[3,4]).completed);
  assert.throws(()=>hand(barTray,[3,4]));
  assert.equal(JSON.parse(row(barTray).context_json).splitDelayMs,delay>60_000?delay:undefined);
  assert.equal(tipRecipient(db,id).workerId,Jules.characterId);
  assert.deepEqual(party(id).servedDrinks.map(d=>d.id),["soda","espresso","peach-tea","peach-tea"]);
  go(Jules,objectId);
  assert.equal(bill().lines.length,4);
  if(delay===60_000)capture("drinks",{id,wellId,runner:Nico.characterId,bartender:mix.characterId,idle,queued,ready,pickedUp,loaded,oneLeft,empty});
});

const reset="host-busser-reset-sequence";
for(const winner of ["host","npc"])test("only the "+winner+" can turn the table and move its last stack",t=>{
  const {db,live,shift,host,go,tick,view,send,row,job,party,add,finish,object}=floor(t);
  const id=add(2);
  finish(job(id,arrival).id);
  const table=party(id).tableObjectId;
  // Jump to the paid check with one finished setting left on the table.
  // Let the ordinary payment finalizer decide what the reset requires.
  db.prepare("UPDATE service_tasks SET state='expired' WHERE party_id=? AND state='open'").run(id);
  db.prepare("UPDATE parties SET unbussed_covers=1,special_guest='regular' WHERE id=?").run(id);
  db.prepare("UPDATE party_orders SET guest_voice=json_remove(guest_voice,'$.plan.dessert','$.plan.refill','$.plan.after') WHERE party_id=?").run(id);
  live.advanceParty(id,"server-dessert-check-read");
  finish(job(id,"server-split-payment").id);
  const taskId=job(id,reset).id;
  const next=()=>{
    tick(1000);
    live.simulateNpc(shift,Date.now()-1000);
    return live.snapshot(shift);
  };
  let worker;
  for(let i=0;i<15 && !worker;i++)worker=next().dutySlots.find(s=>s.npc?.activityId===reset);
  assert.ok(worker,"NPC busser started the reset");
  go(host,table);
  const claim=()=>send(host,"task.claim",{taskId,visual:true});
  const release=()=>db.prepare("SELECT departed_at FROM parties WHERE id=?").get(id).departed_at;
  const reward=()=>db.prepare("SELECT count(*) n FROM restaurant_reviews WHERE party_id=?").get(id).n;
  if(winner==="host"){
    const {challenge}=claim();
    const sweep=(inputs,key)=>send(host,"task.action",{taskId,phase:0,inputs},key);
    assert.equal(challenge.turnover.covers,1);
    assert.throws(()=>sweep(challenge.sequence.slice(1)),{status:400});
    assert.equal(release(),null);
    assert.equal(row(taskId).state,"claimed");
    for(let i=0;i<5;i++)assert.equal(next().dutySlots.some(s=>s.npc?.activityId===reset),false);
    const key=randomUUID();
    const answer=sweep(challenge.sequence,key);
    assert.ok(answer.completed);
    assert.deepEqual(sweep(challenge.sequence,key),answer);
    assert.throws(()=>sweep(challenge.sequence));
    const held=view().busTubs;
    assert.equal(held.length,1);
    assert.equal(held[0].workerId,host.characterId);
    assert.throws(()=>send(host,"floor.unload",{}),/dish pit/);
    go(host,object("dish-machine-high-temp"));
    assert.equal(send(host,"floor.unload",{}).pieces,held[0].pieces);
    assert.throws(()=>send(host,"floor.unload",{}));
  }else{
    for(let i=0;i<100 && !release();i++)next();
    assert.equal(row(taskId).state,"completed");
    assert.throws(claim);
  }
  const departed=release();
  assert.ok(departed);
  for(let i=0;i<4;i++)next();
  assert.equal(release(),departed);
  assert.equal(reward(),1);
  assert.equal(row(taskId).action_count,1);
  assert.ok(!view().hostStand.floorTables.find(r=>r.tableObjectId===table).held);
});

test("an abandoned burner cannot earn more progress when last call has passed",t=>{
  const {db,live,shift,lead,go,tick,view,send,row,object}=floor(t);
  setMenu(db,house,lead.characterId,{mains:["house"],drinks:["soda"],bulk:false,variations:{}});
  db.prepare(`INSERT INTO protein_lots(restaurant_id,protein,thickness,hand_cut,portions,unit_cents,expires_at,drawer_qty)
    VALUES(?,'patty',0,0,1,125,?,1)`).run(house,Date.now()+900000);
  const taskId=live.createTask(shift,"cook-heat-control",null,null,{menuId:"house"});
  const applianceId=object("range");
  go(lead,applianceId);
  send(lead,"task.claim",{taskId,visual:true});
  const action={taskId,phase:0,thicknessPct:0,handCut:false,applianceId,position:1};
  assert.ok(send(lead,"kitchen.start",action).panActive);
  send(lead,"kitchen.leave",action);
  const before=row(taskId);
  assert.equal(before.state,"claimed");
  db.prepare("UPDATE service_shifts SET closes_at=? WHERE id=?").run(Date.now()+400,shift);
  tick(500);
  live.advanceClosing(shift);
  assert.notEqual(view().shift.state,"open");
  assert.equal(row(taskId).state,"expired");
  assert.throws(()=>send(lead,"kitchen.turn",{...action,rotation:90}));
  tick(15000);
  live.simulateNpc(shift,Date.now()-1000);
  assert.equal(row(taskId).score_total,before.score_total);
  assert.equal(row(taskId).action_count,before.action_count);
  assert.equal(view().kitchen.burners.length,0);
});

for(const device of ["tablet","terminal"])test(device+" sends the corrected, mixed dinner to the line exactly once",t=>{
  const {live,shift,db,lead,Jules,go,view,send,add,finish,job,party,object}=floor(t);
  const tablet=device==="tablet";
  if(tablet)db.prepare("INSERT OR IGNORE INTO restaurant_supplies(restaurant_id,sku) VALUES(?,?)").run(house,TABLET_SKU);
  setMenu(db,house,lead.characterId,{mains:["house","special"],drinks:["soda"],sides:["fries"],starters:[],desserts:[],
    bulk:false,variations:{},prices:{}});
  const id=add(2);
  const requests=[{menuId:"special",places:[{index:1,side:"fries"}]},{menuId:"house",places:[{index:0,side:"fries"}]}];
  db.prepare(`UPDATE party_orders SET guest_voice=json_remove(json_set(guest_voice,'$.trays',json(?)),'$.npcChoice','$.plan.rounds'),
    offered_json='["house","special"]' WHERE party_id=?`).run(JSON.stringify(requests),id);
  finish(job(id,arrival).id);
  const first=live.createTask(shift,"server-seat-order",id,null,{part:"main",quantity:1});
  const ticket=key=>view(Jules).tasks.find(t=>t.id===key);
  const kitchen=()=>view(lead).tasks.filter(t=>t.partyId===id && t.ownerRoleId==="cook");
  const tableNumber=Number(party(id).tableLabel.slice(1));
  go(Jules,party(id).tableObjectId);
  const claim=taskId=>send(Jules,"task.claim",{taskId,visual:true});
  claim(first);
  let key=first;
  const lines=[];
  for(const [i,{menuId}] of requests.entries()){
    const step=ticket(key);
    const c=step.challenge.conversation;
    assert.equal(c.speaker.seat,2-i);
    const main=c.menu.find(m=>m.id===menuId),fries=c.menu.find(m=>m.id==="fries");
    const answer=visualAnswer(step.challenge);
    const modifier=answer[1]>=0?main.modifiers.indexOf(c.modifiers[answer[1]]):0;
    lines.push({seat:c.speaker.seat,inputs:[menuId,main.modifiers.length?Math.max(0,modifier):-1,-1,"fries",fries.modifiers.length?0:-1]});
    if(tablet && c.courseLast)break;
    const next=send(Jules,"task.action",{taskId:key,phase:step.phaseIndex,deferOrder:true});
    key=next.nextTaskId??key;
  }
  if(!tablet){
    key=first;
    go(Jules,object("pos-terminal"));
  }
  send(Jules,"task.release",{taskId:key});
  assert.equal(kitchen().length,0);
  claim(key);
  const phase=ticket(key).phaseIndex;
  const submit=(courseLines,nonce)=>send(Jules,"task.action",{taskId:key,phase,tableNumber,courseLines},nonce);
  assert.throws(()=>submit([lines[0],lines[0]]),/seat/);
  assert.equal(kitchen().length,0);
  assert.equal(posHistory(db,shift).length,0);
  const nonce=randomUUID();
  const result=submit(lines,nonce);
  assert.ok(result.courseSent && !result.guestMistake,JSON.stringify(result));
  assert.deepEqual(submit(lines,nonce),result);
  assert.throws(()=>submit(lines));
  assert.deepEqual(posHistory(db,shift).map(l=>l.seat).sort(),[1,2]);
  assert.deepEqual(kitchen().map(j=>j.context.menuId).sort(),["house","special"]);
});
