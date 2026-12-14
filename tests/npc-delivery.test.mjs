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
  db.prepare("UPDATE party_orders SET drink_id='soda' WHERE party_id=?").run(party.id);
  const tick=()=>{
    t.mock.timers.tick(1000);
    live.simulateNpc(id,Date.now()-1000);
    return snap();
  };
  return {db,live,id,account,party,tick,snap,venue};
}

test("live servers collect from the bar and pass, carry each order, serve at the table and leave",t=>{
  const {live,id,account,party,tick,db}=floor(t);
  let greeter;
  const visit=counter=>{
    let carrier,task,greeted=false,poured=false,loaded=false,arrived=0;
    const path=new Set();
    for(let i=0;i<190;i++){
      const state=tick();
      const entry=state.dutySlots.find(s=>s.npc?.roleId==="server" && s.npc.tableObjectId===party.tableObjectId);
      const guest=state.parties.find(p=>p.id===party.id);
      if(!entry){
        if(!task)continue;
        assert.ok(path.size>=3);
        assert.ok(arrived>=2);
        if(counter==="service-station"){
          assert.ok(greeted && poured);
          assert.equal(guest.drinksServed,true);
          assert.ok(guest.servedDrinkId);
          const pour=db.prepare("SELECT created_at,completed_at FROM service_tasks WHERE party_id=? AND activity_id='server-beverage-discovery'").get(party.id);
          assert.ok(pour.completed_at-pour.created_at>=19_000);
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
  db.prepare("UPDATE service_tasks SET state='expired' WHERE service_shift_id=?").run(id);
  const grill=db.prepare("UPDATE object_instances SET definition_id='plancha-commercial' WHERE restaurant_id=? AND definition_id='range' RETURNING id").get(venue);
  const job=live.createTask(id,"cook-heat-control",party.id,null,{menuId:"house",quantity:1,course:1});
  const read=()=>db.prepare("SELECT * FROM service_tasks WHERE id=?").get(job);
  for(let i=0;i<35 && read().state==="open";i++)tick();
  const row=read(),context=JSON.parse(row.context_json);
  assert.equal(context.burnerObjectId,grill.id);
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
