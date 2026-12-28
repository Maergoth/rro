import test from "node:test";
import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {LiveService} from "../dist/server/live-service.js";
import {workTime} from "../dist/server/coworkers.js";
import {panScale} from "../dist/server/pans.js";
import {visualChallenge} from "../dist/server/visual-tasks.js";
import {streetPresence} from "../dist/server/street-presence.js";
import {businessLots,location} from "../dist/server/district-lots.js";

function floor(t,roleId="manager"){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  const reg=loadContent(),db=createDatabase(":memory:",reg),live=LiveService.career(db,reg);
  t.after(()=>{live.stop();db.close()});
  const {account}=signup(db,reg,{username:"runner",displayName:"Rory",email:"runner@test.invalid",password:randomUUID()});
  const venue="rr-bellwether";
  db.prepare("UPDATE restaurants SET is_npc=0,npc_staff=1,owner_character_id=? WHERE id=?").run(account.characterId,venue);
  const {id}=live.openShift(venue,account);
  live.join(account,id,{kind:"employee",roleId});
  db.prepare("INSERT INTO protein_lots(restaurant_id,protein,thickness,portions,unit_cents) VALUES (?,'patty',0,30,125)").run(venue);
  t.mock.timers.tick(300000);
  live.advancePrep(Date.now());
  const snap=()=>live.view(live.snapshot(id),account.characterId);
  const [party]=snap().parties;
  db.prepare("UPDATE party_orders SET drink_id='soda',guest_voice=json_remove(guest_voice,'$.npcDrinks','$.plan.opening') WHERE party_id=?").run(party.id);
  const tick=(service=false)=>{
    t.mock.timers.tick(1000);
    if(service){
      live.heartbeat(account,id);
      live.tick();
    }else live.simulateNpc(id,Date.now()-1000);
    return snap();
  };
  return {db,live,id,account,party,tick,snap,venue};
}

for(const browsing of [false,true])test("unobserved NPC service after the final employee clocks out: "+
  (browsing?"return for the last party's drink order":"seat and greet while arrivals continue"),t=>{
  const {db,live,id,account,party,venue}=floor(t);
  // A greeting earns the table immediately, but the ticket stays open
  // while guests read. Isolate the return trip from unrelated arrivals.
  db.prepare("UPDATE parties SET traits_json=? WHERE id=?").run(JSON.stringify([browsing?"menu-curious":"quiet"]),party.id);
  if(browsing)db.prepare("UPDATE service_shifts SET seating_limit=0 WHERE id=?").run(id);
  live.leave(account,id);
  let frames=0;
  live.on("snapshot",()=>frames++);
  const ticket=db.prepare(`SELECT t.state,t.history_json,h.greeter_id FROM service_tasks t
    JOIN host_rotation h ON h.party_id=t.party_id
    WHERE t.party_id=? AND t.activity_id='server-contextual-greeting'`);
  let first,served;
  for(let i=0;i<180 && served?.state!=="completed";i++){
    t.mock.timers.tick(1000);
    live.tick();
    served=ticket.get(party.id);
    if(served?.greeter_id)first??=served;
  }
  const {region_id:regionId,cell,capacity}=db.prepare(`SELECT d.region_id,d.cell,r.capacity
    FROM district_sites d JOIN regions r ON r.id=d.region_id WHERE restaurant_id=?`).get(venue);
  const pin=location(businessLots(regionId,capacity)[cell]);
  streetPresence(db,account.characterId,{regionId,x:pin.x,z:pin.z,mode:"foot"});
  const window=live.streetDining(account.characterId,venue,Date.now());
  assert.ok(window.crew.some(w=>w.npc?.name));
  assert.ok(!window.presences?.length,"the former worker must not still be visible");
  assert.equal(frames,0);
  assert.match(first?.greeter_id??"",/^npc\//,"the host should seat the party and an NPC should greet them");
  assert.equal(first.state,browsing?"dining":"completed");
  assert.equal(served.state,"completed","the server should collect the order");
  assert.equal(served.greeter_id,first.greeter_id);
  const [hello,order]=JSON.parse(served.history_json);
  assert.ok(hello.npc && order.npc);
  if(browsing)assert.ok(order.at>hello.at,"the server should make a return visit");
});

test("an NPC host greets at the stand, walks the waiting party to its table, then seats it",t=>{
  const {db,live,id,account,venue,party,tick,snap}=floor(t);
  const ticket=snap().tasks.find(task=>task.partyId===party.id);
  const record=()=>db.prepare("SELECT state,history_json,completed_at FROM service_tasks WHERE id=?").get(ticket.id);
  let stand,leader,arrival,level;
  const positions=new Set();
  for(let i=0;i<65 && record().state==="open";i++){
    const state=tick();
    const slot=state.dutySlots.find(s=>s.npc?.activityId===ticket.activityId && s.npc.tableObjectId===party.tableObjectId);
    if(!slot)continue;
    const {npc}=slot;
    assert.equal(state.parties.find(p=>p.id===party.id).state,"waiting");
    assert.deepEqual(JSON.parse(record().history_json),[]);
    const {x,y}=state.layout.crewPositions.find(p=>p.id===slot.id);
    positions.add(x+","+y);
    if(!npc.leadingPartyId){
      assert.ok(state.tasks.some(task=>task.id===ticket.id));
      if(live.paths.at(id,slot.id,"host-stand"))stand??=Date.now();
      continue;
    }
    assert.equal(npc.leadingPartyId,party.id);
    assert.equal(state.tasks.some(task=>task.id===ticket.id),false);
    assert.equal(live.coworkers.leading(id,slot.id),true);
    if(!leader){
      const person=state.managerFloor.staff.find(p=>p.slot===slot.id);
      assert.ok(person.busy && person.leading && !person.carrying);
      assert.throws(()=>live.handleCommand(account,{id:randomUUID(),shiftId:id,type:"task.claim",
        payload:{taskId:ticket.id,visual:true}}),/already leading/);
      assert.throws(()=>live.coworkers.assign(id,venue,slot.id,"server"),/seat the party/);
    }
    assert.ok(stand && Date.now()-stand>=workTime(8000,npc.level));
    leader??=slot.id;
    level??=npc.level;
    assert.equal(slot.id,leader);
    if(npc.seatingAt){
      arrival??=Date.now();
      assert.equal(npc.seatingAt,arrival);
      assert.ok(live.paths.at(id,slot.id,party.tableObjectId));
    }
  }
  const result=record();
  assert.ok(leader && arrival && positions.size>1);
  assert.equal(result.state,"completed");
  assert.ok(result.completed_at-arrival>=workTime(14000,level));
  assert.ok(JSON.parse(result.history_json).every(row=>row.npc && row.at>=arrival));
  assert.equal(live.coworkers.carrying(id,ticket.id),false);
  assert.equal(snap().dutySlots.some(slot=>slot.npc?.leadingPartyId===party.id),false);
  assert.equal(snap().parties.find(p=>p.id===party.id).servicePhase,"server-contextual-greeting");
});

test("a clock-in uses the free host slot and cannot replace a coworker mid-escort",t=>{
  const {db,live,id,account,venue,party,tick,snap}=floor(t);
  const leader=state=>state.dutySlots.find(s=>s.npc?.leadingPartyId===party.id);
  let host;
  for(let i=0;i<30 && !host;i++)host=leader(tick());
  assert.ok(host);
  const join=worker=>live.join(worker,id,{kind:"employee",roleId:"host-busser"});
  join(account);
  assert.equal(leader(snap()).id,host.id);
  const {account:second}=signup(db,loadContent(),{username:"secondhost",displayName:"Alex",email:"secondhost@test.invalid",password:randomUUID()});
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) SELECT ?,?,id,region_id,'host-busser',? FROM restaurants WHERE id=?")
    .run(randomUUID(),second.characterId,Date.now(),venue);
  assert.throws(()=>join(second),/seating guests/);
  for(let i=0;i<40;i++)if(!leader(tick()))break;
  assert.equal(snap().parties.find(p=>p.id===party.id).servicePhase,"server-contextual-greeting");
  join(second);
  assert.equal(snap().dutySlots.find(s=>s.id===host.id).occupantCharacterId,second.characterId);
});

test("a player can take over at the stand and release the escort at a different table",t=>{
  const {db,live,id,account,party,tick,snap}=floor(t);
  const ticket=snap().tasks.find(task=>task.partyId===party.id);
  const leader=state=>state.dutySlots.find(s=>s.npc?.leadingPartyId===party.id);
  const send=(type,payload={})=>live.handleCommand(account,{id:randomUUID(),shiftId:id,type,
    payload:{taskId:ticket.id,...payload}});
  const host=tick().dutySlots.find(s=>s.npc?.activityId===ticket.activityId);
  assert.ok(host && live.paths.at(id,host.id,"host-stand"));
  assert.equal(live.coworkers.leading(id,host.id),false);
  const {layout}=snap();
  const stand=layout.interactionPoints[layout.objects.find(o=>o.definitionId==="host-stand").id][0];
  db.prepare("UPDATE shift_presences SET position_x=?,position_y=? WHERE character_id=?").run(stand.x,stand.y,account.characterId);
  const {challenge}=send("task.claim",{visual:true});
  const choice=challenge.seating.choices.find(c=>c.object!==party.tableObjectId);
  send("task.action",{phase:0,escort:"lead",tableCode:choice.code});
  for(let i=0;i<35;i++){
    const state=tick();
    assert.equal(leader(state),undefined);
    assert.equal(state.tasks.find(task=>task.id===ticket.id).claimedByCharacterId,account.characterId);
  }
  send("task.release");
  const resumed=leader(tick());
  assert.equal(resumed.npc.tableObjectId,choice.object);
  let arrived=false;
  for(let i=0;i<50;i++){
    const state=tick();
    if(!leader(state))break;
    arrived||=live.paths.at(id,resumed.id,choice.object);
  }
  assert.ok(arrived);
  const row=db.prepare("SELECT state,context_json FROM service_tasks WHERE id=?").get(ticket.id);
  assert.equal(row.state,"completed");
  assert.equal(JSON.parse(row.context_json).escort.table,choice.table);
});

test("live servers collect from the bar and pass, carry each order, serve at the table and leave",t=>{
  const {live,id,account,party,tick,db}=floor(t);
  db.prepare(`UPDATE parties SET traits_json='["menu-curious"]' WHERE id=?`).run(party.id);
  db.prepare("UPDATE service_shifts SET seating_limit=0 WHERE id=?").run(id);
  let greeter;
  let menuPause;
  const visit=counter=>{
    let carrier,task,greeted=false,poured=false,loaded=false,arrived=0;
    const path=new Set();
    for(let i=0;i<310;i++){
      const state=tick(true);
      if(!menuPause)menuPause=db.prepare("SELECT * FROM service_tasks WHERE party_id=? AND activity_id='server-contextual-greeting' AND state='dining'").get(party.id);
      const entry=state.dutySlots.find(s=>s.npc?.roleId==="server" && s.npc.tableObjectId===party.tableObjectId);
      const guest=state.parties.find(p=>p.id===party.id);
      if(!entry){
        if(!task)continue;
        assert.ok(path.size>=3);
        assert.ok(arrived>=2);
        if(counter==="service-station"){
          assert.ok(greeted && poured);
          assert.equal(menuPause.phase_index,1);
          assert.equal(menuPause.action_count,1);
          const [hello,order]=JSON.parse(db.prepare("SELECT history_json FROM service_tasks WHERE id=?").get(menuPause.id).history_json);
          assert.ok(hello.npc && order.npc);
          assert.ok(hello.at<menuPause.created_at && order.at>=menuPause.created_at);
          assert.equal(guest.drinksServed,true);
          assert.ok(guest.servedDrinkId);
          const pour=db.prepare("SELECT created_at,completed_at FROM service_tasks WHERE party_id=? AND activity_id='server-beverage-discovery'").get(party.id);
          assert.ok(pour.completed_at-pour.created_at>=19_000);
          const first=db.prepare("SELECT state,created_at FROM service_tasks WHERE party_id=? AND activity_id='server-seat-order' ORDER BY created_at LIMIT 1").get(party.id);
          assert.equal(first.created_at,db.prepare("SELECT completed_at FROM service_tasks WHERE id=?").get(task).completed_at);
          assert.notEqual(first.state,"dining","menu browsing already ran after seating");
        }
        // After the staged starter the same server can stay to take the
        // pending order. They must leave after that conversation, too.
        for(let j=0;j<55;j++){
          const actor=tick().dutySlots.find(s=>s.id===carrier).npc;
          if(j>=13 && actor.tableObjectId!==party.tableObjectId)break;
          if(actor.tableObjectId===party.tableObjectId)assert.equal(actor.activityId,"server-seat-order");
        }
        assert.equal(live.paths.at(id,carrier,party.tableObjectId),false);
        return;
      }
      const {npc}=entry;
      if(counter==="service-station")assert.equal(guest.drinksServed,false);
      if(npc.activityId==="server-contextual-greeting"){
        greeter=entry.id;
        greeted||=live.paths.at(id,entry.id,party.tableObjectId);
      }
      if(npc.activityId==="server-beverage-discovery"){
        assert.equal(entry.id,greeter);
        poured||=live.paths.at(id,entry.id,counter);
      }
      if(npc.pickup){
        assert.equal(npc.pickup,counter);
        assert.equal(npc.tray,undefined);
        loaded||=live.paths.at(id,entry.id,counter);
      }
      if(!npc.tray)continue;
      assert.ok(loaded);
      if(!task){
        carrier=entry.id;
        task=npc.tray.id;
        if(counter==="service-station")assert.equal(carrier,greeter);
        assert.throws(()=>live.handleCommand(account,{id:randomUUID(),shiftId:id,type:"task.claim",
          payload:{taskId:task,visual:true}}),/already carrying/);
      }
      assert.equal(entry.id,carrier);
      assert.equal(task,npc.tray.id);
      assert.equal(npc.tray.ctx.seatPlan,undefined);
      assert.equal(state.tasks.some(t=>t.id===task),false);
      assert.equal(state.pass.some(r=>r.taskId===task),false);
      if(counter==="service-station")assert.equal(npc.tray.ctx.npcGlasses,party.size);
      else assert.equal(npc.tray.meal.extra,"garden");
      const position=state.layout.crewPositions.find(p=>p.id===entry.id);
      path.add(position.x+","+position.y);
      if(live.paths.at(id,entry.id,party.tableObjectId))arrived++;
    }
    assert.fail("Order did not make it from "+counter+" to the table.");
  };
  visit("service-station");
  // Stage a finished starter without waiting for the next guest decision.
  live.createTask(id,"server-delivery-seat-match",party.id,null,{part:"starter",extra:"garden",quantity:1,course:1});
  visit("pass");
});

test("a player returning mid-carry takes the free slot, leaving one runner and one delivery",t=>{
  const {db,live,id,account,party,tick,snap,venue}=floor(t);
  db.prepare("UPDATE service_tasks SET state='expired' WHERE service_shift_id=?").run(id);
  live.advanceParty(party.id,"server-beverage-discovery",{deliverGlass:true,drinkId:"soda",part:"drink"});
  let carrier;
  for(let i=0;i<25 && !carrier;i++)carrier=tick().dutySlots.find(s=>s.npc?.tray);
  assert.ok(carrier);
  const ticket=carrier.npc.tray.id;
  const actor=()=>snap().dutySlots.find(s=>s.id===carrier.id).npc;
  assert.throws(()=>live.coworkers.assign(id,venue,carrier.id,"cook"),/tray/);
  assert.ok(snap().managerFloor.staff.find(p=>p.slot===carrier.id).carrying);
  live.join(account,id,{kind:"employee",roleId:"server"});
  assert.equal(actor().tray.id,ticket);
  assert.equal(tick().dutySlots.find(s=>s.id===carrier.id).npc.tray.id,ticket);
  for(let i=0;i<35 && actor()?.tray;i++)tick();
  assert.equal(snap().parties.find(p=>p.id===party.id).drinksServed,true);
  assert.equal(db.prepare("SELECT count(*) AS n FROM review_evidence WHERE source_task_id=?").get(ticket).n,1);
});

test("a blocked tray returns to its original station and stays unserved until collected again",t=>{
  const {db,live,id,party,tick,snap}=floor(t);
  db.prepare("UPDATE service_tasks SET state='expired' WHERE service_shift_id=?").run(id);
  live.advanceParty(party.id,"server-beverage-discovery",{deliverGlass:true,drinkId:"soda",part:"drink"});
  // Block every approach, without preventing the actor getting back to the bar.
  const at=live.paths.at.bind(live.paths);
  live.paths.at=(shift,slot,stop)=>stop!==party.tableObjectId && at(shift,slot,stop);
  let ticket,returning;
  for(let i=0;i<90;i++){
    const state=tick();
    const runner=state.dutySlots.find(s=>s.npc?.tray);
    if(runner)ticket=runner.npc.tray.id;
    if(runner?.npc.returnTo){
      assert.equal(runner.npc.returnTo,"service-station");
      returning||=at(id,runner.id,"service-station");
    }
    assert.equal(state.parties.find(p=>p.id===party.id).drinksServed,false);
    if(ticket && !runner)break;
  }
  assert.ok(returning);
  assert.ok(snap().tasks.some(row=>row.id===ticket && row.state==="open"));
  live.paths.at=at;
  for(let i=0;i<55;i++)tick();
  assert.equal(snap().parties.find(p=>p.id===party.id).drinksServed,true);
});

test("the prep cook walks to the board, spends time on each cut, then goes to fire the pan",t=>{
  const {db,live,id,party,tick}=floor(t);
  db.prepare("UPDATE service_tasks SET state='expired' WHERE service_shift_id=?").run(id);
  const start=Date.now();
  const job=live.createTask(id,"cook-knife-prep",party.id,null,{menuId:"house",quantity:1,course:1,prepNeeds:[1,2]});
  let prep,heat,level;
  for(let i=0;i<85 && !heat;i++){
    const state=tick();
    for(const worker of state.dutySlots){
      if(worker.npc?.activityId==="cook-knife-prep" && live.paths.at(id,worker.id,"prep")){
        prep??=Date.now();level??=worker.npc.level;
      }
      if(worker.npc?.activityId==="cook-heat-control" && live.paths.at(id,worker.id,worker.npc.applianceId))heat=Date.now();
    }
  }
  const row=db.prepare("SELECT completed_at FROM service_tasks WHERE id=?").get(job);
  assert.ok(prep>start);
  assert.ok(row.completed_at-prep>=workTime(36_000,level));
  assert.ok(heat>row.completed_at);
});

test("a cook tends the actual griddle and cannot turn a burger from the prep board",t=>{
  const {db,live,id,party,venue,tick,snap}=floor(t);
  // Isolate hot work. The walk-in round trip has its own regression.
  db.prepare("UPDATE protein_lots SET drawer_qty=4 WHERE restaurant_id=? AND protein='patty'").run(venue);
  db.prepare("UPDATE service_tasks SET state='expired' WHERE service_shift_id=?").run(id);
  const grill=db.prepare("UPDATE object_instances SET definition_id='plancha-commercial' WHERE restaurant_id=? AND definition_id='range' RETURNING id").get(venue);
  const job=live.createTask(id,"cook-heat-control",party.id,null,{menuId:"house",quantity:1,course:1});
  const read=()=>db.prepare("SELECT * FROM service_tasks WHERE id=?").get(job);
  for(let i=0;i<35 && read().state==="open";i++)tick();
  const row=read(),context=JSON.parse(row.context_json);
  assert.equal(context.burnerObjectId,grill.id);
  const state=snap(),slot=state.kitchen.burners.find(p=>p.taskId===job);
  assert.equal(slot.applianceId,grill.id);
  assert.equal(state.kitchen.appliances.find(a=>a.id===grill.id).count,2);
  const visible=state.tasks.find(t=>t.id===job);
  assert.equal(visible.context.panArt.action,"grill");
  assert.equal(visible.context.panArt.heat,0);
  assert.equal(visible.context.panAt,undefined);
  assert.equal(visible.challenge,undefined);
  const worker=()=>snap().dutySlots.find(s=>s.id===context.npcSlot);
  const step=visualChallenge(row,context);
  assert.ok(live.paths.at(id,context.npcSlot,grill.id));
  const start=Date.now(),at=live.paths.at.bind(live.paths);
  t.mock.timers.tick(Math.ceil(step.target*panScale(step))+1500);
  live.paths.at=(shift,slot,stop)=>stop!==grill.id && at(shift,slot,stop);
  tick();
  assert.equal(worker().npc.applianceId,grill.id);
  assert.equal(worker().npc.activityId,"cook-heat-control");
  assert.equal(read().action_count,0);
  assert.equal(JSON.parse(read().context_json).panAt,start);
  live.paths.at=at;
  tick();
  assert.equal(read().action_count,1);
});

test("an NPC's butter stage carries the sear without exposing readings and onions use their own heat",t=>{
  const {db,live,id,party,venue,tick,snap}=floor(t);
  db.prepare("INSERT INTO protein_lots(restaurant_id,protein,thickness,portions,unit_cents,drawer_qty) VALUES(?,'medallion',0,1,300,1)").run(venue);
  db.prepare("UPDATE service_tasks SET state='expired' WHERE service_shift_id=?").run(id);
  const job=live.createTask(id,"cook-heat-control",party.id,null,{menuId:"tasting",quantity:1,course:1,standardCut:true});
  const read=()=>db.prepare("SELECT * FROM service_tasks WHERE id=?").get(job);
  for(let i=0;i<35 && read().state==="open";i++)tick();
  const challenge=()=>visualChallenge(read(),JSON.parse(read().context_json));
  const finish=()=>{
    const step=challenge();
    t.mock.timers.tick(Math.ceil(step.target*panScale(step)));
    for(let i=0;i<8 && read().phase_index===step.recipe.phase;i++)tick();
  };
  assert.equal(challenge().recipe.action,"grill");
  finish();
  const baste=challenge();
  assert.equal(baste.recipe.action,"baste");
  assert.equal(baste.startTempF,JSON.parse(read().history_json)[0].temperatureF);
  assert.ok(baste.startTempF>100);
  const visible=snap().tasks.find(t=>t.id===job);
  assert.equal(visible.context.grillCarry,undefined);
  assert.equal(visible.context.panArt.searedLevel,baste.recipe.searedLevel);
  assert.equal(visible.challenge,undefined);
  finish();
  assert.equal(challenge().recipe.action,"onion");
  assert.equal(challenge().startTempF,undefined);
  assert.equal(JSON.parse(read().context_json).grillCarry,undefined);
});

test("a manager backs up an unattended plate without taking a fresh ticket or becoming its server",t=>{
  const {db,live,id,account,party,tick,snap,venue}=floor(t,"server");
  const {account:second}=signup(db,loadContent(),{username:"staff",displayName:"Staff",email:"staff@test.invalid",password:randomUUID()});
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) SELECT ?,?,id,region_id,'server',? FROM restaurants WHERE id=?")
    .run(randomUUID(),second.characterId,Date.now(),venue);
  live.join(second,id,{kind:"employee",roleId:"server"});
  db.prepare("UPDATE service_tasks SET state='expired' WHERE service_shift_id=?").run(id);
  const job=live.createTask(id,"server-delivery-seat-match",party.id,null,{part:"starter",extra:"garden",quantity:1,course:1});
  const manager=()=>snap().dutySlots.find(s=>s.roleId==="manager").npc;
  for(let i=0;i<24;i++)tick();
  assert.equal(manager().activityId,null);
  tick();
  assert.equal(manager().pickup,"pass");
  assert.ok(snap().tasks.some(t=>t.id===job && t.state==="open"));
  let carried=false;
  for(let i=0;i<40;i++){
    const state=tick();
    carried||=state.dutySlots.some(s=>s.npc?.roleId==="manager" && s.npc.tray?.id===job);
  }
  assert.ok(carried);
  assert.equal(db.prepare("SELECT state FROM service_tasks WHERE id=?").get(job).state,"completed");
  assert.equal(snap().dutySlots.find(s=>s.occupantCharacterId===account.characterId).roleId,"server");
});
