import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import test from "node:test";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {workStop,markWorkPoints} from "../dist/server/floor-work.js";
import {LiveService} from "../dist/server/live-service.js";
import {checkCents,tipRecipient} from "../dist/server/server-tips.js";
import {requestAtTable} from "../dist/server/checkin-requests.js";
import {guestFeedback} from "../dist/server/table-checkin.js";
import {getFurnitureEffects} from "../dist/server/layout-service.js";
import {mealDeadline} from "../dist/server/meal-delivery.js";
import {StaffPackets} from "../dist/server/staff-packets.js";
import {gunzipSync} from "node:zlib";

function floor(t){
  const content=loadContent(),db=createDatabase(":memory:",content);
  const live=new LiveService(db,content,1,1,false,true);
  t.after(()=>{live.stop();db.close()});
  const house=db.prepare("SELECT id,region_id FROM restaurants WHERE is_npc=1 AND build_width>0 ORDER BY id LIMIT 1").get();
  const shiftId=live.openShift(house.id,null).id;
  function hire(name,role){
    const {account}=signup(db,content,{username:"check_"+name,email:name+"@example.invalid",displayName:name,password:randomUUID()+"A0!"});
    db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
      .run(randomUUID(),account.characterId,house.id,house.region_id,role,Date.now());
    live.join(account,shiftId,{kind:"employee",roleId:role});
    return account;
  }
  const server=hire("Jane","server"),helper=hire("Pat","dishwasher"),manager=hire("Lee","manager");
  const partyId=live.createParty(shiftId,"npc",null,2);
  db.prepare("UPDATE parties SET satisfaction=75,state='dining',special_guest='regular',service_phase='cook-heat-control' WHERE id=?").run(partyId);
  const order=(npc=false)=> {
    const taskId=live.createTask(shiftId,"server-contextual-greeting",partyId,null,{});
    const steps=[helper,server].map(person=>({characterId:person.characterId,at:Date.now(),score:92}));
    if(npc)steps[1]={npc:true,npcId:"npc/crew",npcName:"Rae",at:Date.now(),score:92};
    db.prepare("UPDATE service_tasks SET state='completed',history_json=?,score_total=140,action_count=2,completed_at=? WHERE id=?")
      .run(JSON.stringify(steps),Date.now(),taskId);
  };
  const table=(person,frame=live.snapshot(shiftId))=>live.view(frame,person.characterId).parties.find(p=>p.id===partyId);
  const spot=workStop(live.snapshot(shiftId).layout,content,"",{},0,table(helper).tableObjectId);
  const place=(who,x=spot.x,y=spot.y+spot.reach-.2)=>db.prepare(
    "UPDATE shift_presences SET position_x=?,position_y=? WHERE service_shift_id=? AND character_id=?").run(x,y,shiftId,who.characterId);
  const send=(who,id=randomUUID())=>live.handleCommand(who,{id,type:"table.checkin",shiftId,payload:{partyId}});
  const satisfaction=()=>db.prepare("SELECT satisfaction FROM parties WHERE id=?").get(partyId).satisfaction;
  return {content,house,db,live,partyId,server,manager,helper,spot,table,order,place,send,satisfaction,shiftId};
}

test("the diner still waiting speaks up only after the actual kitchen deadline",t=>{
  const {db,live,shiftId,partyId,helper,order,place,send}=floor(t);
  order();
  place(helper);
  const ticket={menuId:"house",course:1,quantity:1,orderedAt:Date.now()-125_000,targetSeconds:60};
  const task=live.createTask(shiftId,"cook-knife-prep",partyId,null,ticket);
  db.prepare("UPDATE service_tasks SET context_json=? WHERE id=?")
    .run(JSON.stringify({...ticket,seatPlan:{targets:[2]}}),task);
  const at=mealDeadline(ticket);
  assert.doesNotMatch(guestFeedback(db,shiftId,partyId,at).guestReply.text,/where's my food/i);
  const id=randomUUID(),reply=send(helper,id);
  assert.equal(reply.guestReply.seat,2);
  assert.equal(reply.guestReply.partyId,partyId);
  assert.match(reply.guestReply.text,/where's my food/i);
  assert.equal(reply.checkInRequest,undefined);
  assert.deepEqual(send(helper,id),reply);
});

test("the overdone plate speaks from its own seat and gets an actionable remedy",t=>{
  const {db,live,shiftId,partyId,helper,order,place,send}=floor(t);
  order();
  place(helper);
  const tray=live.createTask(shiftId,"server-delivery-seat-match",partyId,null,{menuId:"house",course:1,quantity:2});
  const delivery={menuId:"house",course:1,quantity:2,seatPlan:{targets:[2,1]},cookFinishes:["on-target","overdone"]};
  db.prepare("UPDATE service_tasks SET state='completed',completed_at=?,context_json=? WHERE id=?")
    .run(Date.now(),JSON.stringify(delivery),tray);
  db.prepare("UPDATE parties SET unbussed_covers=2 WHERE id=?").run(partyId);
  const look=guestFeedback(db,shiftId,partyId,Date.now());
  assert.equal(look.guestReply.seat,1);
  assert.equal(look.checkInRequest,undefined);
  const result=send(helper);
  assert.match(result.guestReply.text,/overcooked/);
  assert.equal(result.checkInRequest.seat,1);
  assert.ok(["credit","remake"].includes(result.checkInRequest.kind));
  assert.equal(db.prepare("SELECT COUNT(*) AS n FROM checkin_requests WHERE party_id=?").get(partyId).n,1);
});

test("one diner cannot receive a credit for the rest of the table",t=>{
  const {before,request}=complaint(t,1,10000);
  assert.equal(request.creditCents,Math.floor(before/2));
});

function complaint(t,preferred,extra=0){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,21)});
  const f=floor(t),{content,db,live,shiftId,partyId,helper,order,place,send}=f;
  order();
  place(helper);
  // Record an actual check-in before staging the delivery so the ordinary
  // random complaint roll cannot interfere with the forced outcomes below.
  assert.ok(send(helper).checkedIn);
  assert.equal(requestAtTable(db,shiftId,partyId,helper.characterId,0,preferred),undefined);
  const served=live.createTask(shiftId,"server-delivery-seat-match",partyId,null,
    {menuId:"house",course:1,quantity:1,orderSide:"Fries",seatPlan:{targets:[2]},modifierCents:extra});
  // Guest preferences randomize seats at ticket creation. Fix the delivered
  // seat after that step so this test always exercises the second diner.
  db.prepare(`UPDATE service_tasks SET state='completed',completed_at=?,
    context_json=json_set(context_json,'$.seatPlan.targets',json('[2]'),'$.modifierCents',?) WHERE id=?`)
    .run(Date.now(),extra,served);
  db.prepare("UPDATE parties SET unbussed_covers=2 WHERE id=?").run(partyId);
  const before=checkCents(db,partyId);
  const request=requestAtTable(db,shiftId,partyId,helper.characterId,0,preferred);
  assert.equal(request.seat,2);
  const layout=live.snapshot(shiftId).layout;
  markWorkPoints(layout,content);
  const [terminal,other]=layout.pos.terminalIds;
  const atPos=who=>{
    const p=layout.interactionPoints[terminal][0];
    place(who,p.x,p.y);
  };
  const resolve=(who=helper,objectId=terminal,id=randomUUID())=>
    live.handleCommand(who,{id,type:"table.resolve",shiftId,payload:{partyId,objectId}});
  return {...f,terminal,other,before,request,atPos,resolve};
}

test("a worker's private request never enters a colleague's packet, in either publication order",t=>{
  const {live,shiftId,helper,manager,server,partyId,request,atPos,resolve}=complaint(t,1);
  function publish(workers,active){
    const packets=new StaffPackets(),received=[];
    live.once("snapshot",(_,state)=>{
      for(const worker of workers){
        const {layout,...view}=live.view(state,worker.characterId);
        const wire=packets.encode(view,2*1024*1024);
        received.push(JSON.parse(gunzipSync(wire)).data);
      }
    });
    live.emitSnapshot(shiftId);
    assert.equal(received.length,workers.length);
    for(const [i,worker] of workers.entries()){
      const table=received[i].parties.find(row=>row.id===partyId);
      assert.deepEqual(table.checkInRequest,active && worker===helper?request:undefined);
      assert.equal(!!received[i].managerFloor,worker===manager);
    }
  }
  publish([helper,manager,server],true);
  publish([manager,helper,server],true);
  atPos(helper);
  resolve();
  publish([manager,server,helper],false);
});

test("a comp belongs to the employee who checked in and updates the outstanding check once",t=>{
  const {db,live,shiftId,partyId,helper,manager,table,request,before,atPos,resolve,terminal,other}=complaint(t,1);
  assert.equal(request.kind,"credit");
  assert.equal(request.creditCents,Math.floor(before/2));
  const frame=live.snapshot(shiftId);
  assert.deepEqual(table(helper,frame).checkInRequest,request);
  assert.equal(table(manager,frame).checkInRequest,undefined);
  const pay=live.createTask(shiftId,"server-split-payment",partyId,null,{});
  const billed=()=>JSON.parse(db.prepare("SELECT context_json FROM service_tasks WHERE id=?").get(pay).context_json).checkCents;
  assert.equal(billed(),before);
  atPos(manager);
  assert.throws(()=>resolve(manager),e=>e.status===403);
  assert.throws(()=>resolve(),/terminal/);
  atPos(helper);
  assert.throws(()=>resolve(helper,other),/terminal/);
  const key=randomUUID(),done=resolve(helper,terminal,key);
  assert.equal(done.resolved,"credit");
  assert.deepEqual(resolve(helper,terminal,key),done);
  assert.throws(()=>resolve(),/no longer open/);
  assert.equal(checkCents(db,partyId),before-request.creditCents);
  assert.equal(billed(),before-request.creditCents);
  assert.equal(table(helper).checkInRequest,undefined);
});

test("a remake is a single free plate for the affected seat with a fresh kitchen deadline",t=>{
  const {db,live,house,content,partyId,helper,table,before,request,atPos,resolve}=complaint(t,0);
  assert.equal(request.kind,"remake");
  atPos(helper);
  t.mock.timers.tick(5_000);
  const orderedAt=Date.now();
  assert.equal(resolve().resolved,"remake");
  assert.throws(()=>resolve(),/no longer open/);
  assert.equal(table(helper).checkInRequest,undefined);
  const effects=getFurnitureEffects(db,content,house.id);
  const active=()=>db.prepare(`SELECT * FROM service_tasks WHERE party_id=? AND state='open'
    AND json_extract(context_json,'$.requestSeat') IS NOT NULL`).all(partyId);
  const stages=[];
  for(let n=0;n<4 && active().length;n++){
    const [row]=active(),c=JSON.parse(row.context_json);
    assert.equal(active().length,1);
    stages.push(c.reorderStage);
    assert.equal(c.requestSeat,2);
    assert.equal(c.quantity,1);
    assert.equal(c.recook,true);
    assert.equal(c.unitCents,0);
    assert.equal(c.orderedAt,orderedAt);
    assert.equal(row.due_at,mealDeadline(c));
    if(c.reorderStage==="cook")assert.equal(c.orderCents,0);
    t.mock.timers.tick(1000);
    live.finishNpcWork(row,house.id,effects,5);
  }
  assert.deepEqual(stages.slice(-3),["cook","inspect","deliver"]);
  assert.equal(active().length,0);
  assert.equal(checkCents(db,partyId),before);
});

test("the review penalizes an abandoned complaint once and closes its POS action",t=>{
  const {db,live,partyId,helper,satisfaction,atPos,resolve}=complaint(t,1);
  const before=satisfaction();
  live.finalizeReview(partyId);
  live.finalizeReview(partyId);
  assert.equal(satisfaction(),before-12);
  assert.equal(db.prepare("SELECT COUNT(*) AS n FROM review_evidence WHERE party_id=? AND delta=-12").get(partyId).n,1);
  atPos(helper);
  assert.throws(()=>resolve(),/no longer open/);
});

test("any nearby teammate except the drink-order recipient can check in once, even after helping earlier",t=>{
  const {db,live,partyId,server,manager,helper,table,order,place,send,satisfaction,shiftId}=floor(t);
  for(const person of [server,helper,manager])place(person);
  assert.equal(table(helper).canCheckIn,false);
  assert.throws(()=>send(helper),/greet/);
  order();
  const frame=live.snapshot(shiftId);
  assert.equal(table(helper,frame).canCheckIn,true);
  assert.equal(table(manager,frame).canCheckIn,true);
  assert.equal(table(server,frame).canCheckIn,false);
  assert.equal(frame.parties.find(p=>p.id===partyId).canCheckIn,undefined);
  assert.throws(()=>send(server),/teammate/);
  // Compare two otherwise identical visits using the real review path.
  const review=()=>{
    live.finalizeReview(partyId);
    return db.prepare("SELECT rating,json_extract(dimensions_json,'$.service') AS service FROM restaurant_reviews WHERE party_id=?").get(partyId);
  };
  db.exec("SAVEPOINT without_checkin");
  const baseline=review();
  db.exec("ROLLBACK TO without_checkin; RELEASE without_checkin");
  const click=randomUUID();
  const receipt=send(helper,click);
  assert.equal(receipt.checkedIn,true);
  assert.deepEqual(send(helper,click),receipt);
  assert.throws(()=>send(manager),/already/);
  assert.equal(satisfaction(),80);
  assert.equal(table(manager).canCheckIn,false);
  assert.equal(table(manager).checkedIn,true);
  assert.equal(tipRecipient(db,partyId).workerId,server.characterId);
  const evidence=db.prepare("SELECT dimension,delta FROM review_evidence WHERE party_id=?").all(partyId);
  assert.equal(evidence.length,1);
  assert.equal(evidence[0].dimension,"service");
  assert.equal(evidence[0].delta,5);
  const positive=review();
  assert.equal(Math.round(100*(positive.service-baseline.service)),50);
  assert.equal(Math.round(100*(positive.rating-baseline.rating)),10);
});

test("check-ins need an active meal and a clear line to the table",t=>{
  const {db,house,partyId,manager,spot,order,place,send,satisfaction}=floor(t);
  order();
  place(manager,spot.x,spot.y+spot.reach+.1);
  assert.throws(()=>send(manager),/closer/);
  place(manager);
  db.prepare(`INSERT INTO wall_edges(id,restaurant_id,grid_x,grid_y,edge,wall_style_id,updated_at)
    VALUES('divider',?,?,?,'south','painted-plaster',0)`).run(house.id,Math.floor(spot.x),Math.floor(spot.y));
  assert.throws(()=>send(manager),/closer/);
  db.prepare("DELETE FROM wall_edges WHERE id='divider'").run();
  db.prepare("UPDATE parties SET service_phase='host-busser-reset-sequence' WHERE id=?").run(partyId);
  assert.throws(()=>send(manager),/no longer dining/);
  assert.equal(satisfaction(),75);
});

test("an NPC can take the drink order and a human can check in at the far end of a joined table",t=>{
  const {content,db,live,shiftId,partyId,spot,order,manager,server,table,place,send,satisfaction}=floor(t);
  order(true);
  assert.equal(table(manager).canCheckIn,true);
  assert.equal(table(server).canCheckIn,true);
  const layout=live.snapshot(shiftId).layout;
  const second=layout.objects.find(o=>o.definitionId.startsWith("table-") && Math.hypot(o.x-spot.x,o.y-spot.y)>6);
  db.prepare("INSERT INTO party_group_tables(party_id,ordinal,object_id,table_label,seats) VALUES(?,1,?,'T2',2)").run(partyId,second.id);
  const other=workStop(layout,content,"",{},0,second.id);
  place(manager,other.x,other.y+other.reach-.2);
  db.prepare("UPDATE shift_presences SET kind='guest' WHERE character_id=?").run(manager.characterId);
  assert.throws(()=>send(manager),/Staff only/);
  db.prepare("UPDATE shift_presences SET kind='employee' WHERE character_id=?").run(manager.characterId);
  assert.equal(send(manager).checkedIn,true);
  place(server);
  assert.throws(()=>send(server),/already/);
  assert.equal(satisfaction(),80);
});

test("ordinary rounds never award a check-in or prevent a later one",t=>{
  const {live,shiftId,partyId,order,manager,table,place,send,satisfaction}=floor(t);
  order();
  const view=live.view(live.snapshot(shiftId),manager.characterId);
  const anchor=view.checkSpots.find(s=>s.id===partyId);
  place(manager,anchor.x,anchor.y);
  const taskId=live.createTask(shiftId,"cook-heat-control",null,null,{});
  live.handleCommand(manager,{id:randomUUID(),type:"task.claim",shiftId,payload:{taskId,visual:true}});
  for(const type of ["floor.check","manager.visit","floor.check"]){
    live.handleCommand(manager,{id:randomUUID(),type,shiftId,payload:{partyId,spotId:partyId}});
    assert.equal(satisfaction(),74);
    assert.equal(table(manager).canCheckIn,true);
  }
  assert.equal(send(manager).checkedIn,true);
  assert.equal(satisfaction(),79);
  assert.equal(live.snapshot(shiftId).tasks.find(t=>t.id===taskId).claimedByCharacterId,manager.characterId);
});
