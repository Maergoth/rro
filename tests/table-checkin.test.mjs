import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import test from "node:test";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {workStop} from "../dist/server/floor-work.js";
import {LiveService} from "../dist/server/live-service.js";
import {tipRecipient} from "../dist/server/server-tips.js";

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
  for(const type of ["floor.check","manager.visit","floor.check"]){
    live.handleCommand(manager,{id:randomUUID(),type,shiftId,payload:{partyId,spotId:partyId}});
    assert.equal(satisfaction(),74);
    assert.equal(table(manager).canCheckIn,true);
  }
  assert.equal(send(manager).checkedIn,true);
  assert.equal(satisfaction(),79);
});
