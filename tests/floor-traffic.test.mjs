import assert from "node:assert/strict";
import test from "node:test";
import {randomUUID} from "node:crypto";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {LiveService} from "../dist/server/live-service.js";
import {walk,Movement} from "../dist/server/movement.js";
import {condition,spend} from "../dist/server/vitals.js";
import {PREP_MS} from "../dist/server/shift-prep.js";

const reg=loadContent();
function traffic(t){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,1,2,18)});
  const db=createDatabase(":memory:",reg),live=new LiveService(db,reg,1,1,false,true,true);
  t.after(()=>{live.stop();db.close()});
  const worker=username=>signup(db,reg,{username,displayName:username,email:username+"@test.invalid",password:randomUUID()}).account;
  const owner=worker("Server"),other=worker("Cook"),region="us-mid-atlantic";
  const house=db.prepare("SELECT id FROM restaurants WHERE is_npc=1 AND build_width>0 AND region_id=? ORDER BY id LIMIT 1").get(region).id;
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
    .run(randomUUID(),owner.characterId,house,region,"server",Date.now());
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
    .run(randomUUID(),other.characterId,house,region,"cook",Date.now());
  const id=live.openShift(house,owner).id;
  live.join(owner,id,{kind:"employee",roleId:"server"});
  live.join(other,id,{kind:"employee",roleId:"cook"});
  t.mock.timers.tick(PREP_MS);
  for(const a of [owner,other])live.heartbeat(a,id);
  live.tick();
  const view=()=>live.snapshot(id),layout=view().layout,map={...layout.collision,people:layout.crewPositions};
  const move=(seq,fast=true,dx=1)=>live.handleCommand(owner,{id:randomUUID(),shiftId:id,type:"move",payload:{seq,runs:[[dx,0,60,fast]]}});
  const vitals=()=>condition(db,id,owner.characterId,Date.now());
  const place=(who,x,y)=>db.prepare("UPDATE shift_presences SET position_x=?,position_y=? WHERE service_shift_id=? AND character_id=?")
    .run(x,y,id,who.characterId);
  for(let y=1.5;y<map.height-1;y++)for(let x=1.5;x<map.width-5;x++){
    if(walk(map,x,y,1,0,160).x<x+4.5)continue;
    if(map.boxes.some(([a,b,c,d])=>x>=a && x<=c && y>=b && y<=d))continue;
    place(owner,x,y);place(other,x+2.9,y);
    t.mock.timers.tick(1000);
    return {db,live,move,id,owner,other,view,vitals,x,y,place};
  }
  assert.fail("No clear aisle");
}

test("movement geometry survives ordinary steps and refreshes on rollbacks, table slides and departures",t=>{
  const {db,id,owner}=traffic(t);
  const house=db.prepare("SELECT restaurant_id FROM service_shifts WHERE id=?").get(id).restaurant_id;
  const worker=db.prepare("SELECT * FROM shift_presences WHERE service_shift_id=? AND character_id=?")
    .get(id,owner.characterId);
  const motion=new Movement(db,reg,true);
  let seq=0;
  const solids=()=>{
    const floors=new Map();
    t.mock.timers.tick(20);
    motion.apply(worker,house,{seq:++seq,runs:[[0,0,1]]},Date.now(),[],floors);
    return floors.get(house);
  };
  const before=solids();
  assert.equal(solids(),before);
  const table=db.prepare("SELECT id,grid_x x,grid_y y FROM object_instances WHERE restaurant_id=? AND definition_id LIKE 'table-%' LIMIT 1").get(house);
  db.exec("SAVEPOINT arrange");
  db.prepare("UPDATE object_instances SET grid_x=grid_x+1 WHERE id=?").run(table.id);
  const moved=solids();
  assert.notDeepEqual(moved.boxes,before.boxes);
  db.exec("ROLLBACK TO arrange; RELEASE arrange");
  assert.deepEqual(solids().boxes,before.boxes);
  db.prepare("INSERT INTO parties(id,service_shift_id,size,state,service_phase,created_at) VALUES('slid',?,2,'seated','eating',?)")
    .run(id,Date.now());
  db.prepare("INSERT INTO party_table_slides(party_id,object_id,x,y) VALUES('slid',?,?,?)").run(table.id,table.x+1,table.y);
  assert.deepEqual(solids().boxes,moved.boxes);
  db.prepare("UPDATE parties SET departed_at=? WHERE id='slid'").run(Date.now());
  assert.deepEqual(solids().boxes,before.boxes);
});

test("walkers stop without injury, can back out and cannot push a standing employee",t=>{
  const {move,view,x,vitals}=traffic(t);
  const initial=vitals().physical;
  move(60,false);
  t.mock.timers.tick(1000);
  const r=move(120,false);
  assert.ok(r.x<=x+2.11 && r.x>x+1.98);
  assert.deepEqual(view().layout.impacts,[]);
  assert.equal(vitals().physical,initial);
  t.mock.timers.tick(1000);
  assert.ok(move(180,false,-1).x<r.x-1.8);
});

test("first-person inspections require a clear reach and never move the worker",t=>{
  const {live,id,owner,view,place}=traffic(t);
  const read=()=>live.view(view(),owner.characterId);
  const kitchen=read().checkSpots.find(s=>s.id==="kitchen");
  const check=()=>live.handleCommand(owner,{id:randomUUID(),type:"floor.check",shiftId:id,payload:{spotId:"kitchen"}});
  const position=()=>{
    const p=view().presences.find(p=>p.characterId===owner.characterId);
    return [p.x,p.y];
  };
  place(owner,1.5,1.5);
  assert.throws(check,/Move closer/);
  live.applyMovement(.25);
  assert.deepEqual(position(),[1.5,1.5]);
  assert.equal(read().walkingTo,"");
  assert.equal(read().checkResult,null);
  for(const type of ["kitchen.start","kitchen.focus","kitchen.turn","kitchen.portion","kitchen.prep"]){
    assert.throws(()=>live.handleCommand(owner,{id:randomUUID(),type,shiftId:id,payload:{}}),/Walk to/);
  }
  place(owner,kitchen.x,kitchen.y);
  assert.equal(check().checked,"kitchen");
  assert.equal(read().checkResult.spotId,"kitchen");
  assert.deepEqual(position(),[kitchen.x,kitchen.y]);
  const state=view();
  const dx=kitchen.markerX-kitchen.x,dy=kitchen.markerY-kitchen.y;
  const wall={x:Math.floor(kitchen.x),y:Math.floor(kitchen.y),openingType:"window",
    edge:Math.abs(dx)>Math.abs(dy)?(dx>0?"east":"west"):(dy>0?"south":"north")};
  state.layout.walls=[...state.layout.walls,wall];
  const worker={position_x:kitchen.x,position_y:kitchen.y,character_id:owner.characterId,service_shift_id:id};
  assert.throws(()=>live.rounds.go(state,worker,"kitchen"),/Move closer/);
  wall.openingType="service-door";
  assert.equal(live.rounds.go(state,worker,"kitchen").checked,"kitchen");
});

test("sprinting costs ten health per hour and standing does not heal",t=>{
  const {db,id,owner,other,place,x,y,move,vitals}=traffic(t);
  const initial=vitals().physical;
  place(other,x+4.4,y);
  const near=expected=>assert.ok(Math.abs(vitals().physical-expected)<1e-7,
    "expected "+expected+" health, saw "+vitals().physical);
  for(let i=1;i<=3600;i++){
    t.mock.timers.tick(1000);
    move(i*60,true,i%2?1:-1);
    if(i%600===0)near(initial-i*10/3600);
  }
  spend(db,id,owner.characterId,Date.now(),initial-14,0);
  near(4);
  t.mock.timers.tick(120000);
  near(4);
});

test("ordinary walking preserves both health balances without replaying damage",t=>{
  const {db,id,owner,other,place,x,y,move,vitals}=traffic(t);
  place(other,x+4.4,y);
  const injury=Date.now();
  spend(db,id,owner.characterId,injury,vitals().physical-1,20);
  for(let i=1;i<=300;i++){
    t.mock.timers.tick(1000);
    move(i*60,false,i%2?1:-1);
    if(i===150)assert.equal(vitals().physical,1);
  }
  assert.equal(vitals().physical,1);
  assert.equal(vitals().mental,80);
  assert.equal(vitals().at,injury);
});

test("a running collision spills one carried drink, even for a friend. Replay cannot double charge, spill or hurt",t=>{
  const {db,live,move,id,owner,other,view,vitals,x,y}=traffic(t);
  const party=view().parties[0]?.id??live.createParty(id,"npc",null,1);
  assert.ok(party);
  db.prepare("UPDATE parties SET special_guest='friend' WHERE id=?").run(party);
  db.prepare("INSERT INTO exposed_orders(party_id,course) VALUES(?,'drink')").run(party);
  const task=live.createTask(id,"server-delivery-seat-match",party,null,{drinkOnly:true,drinkCarried:true,drinkId:"soda"});
  db.prepare("UPDATE service_tasks SET state='claimed',claimed_by_character_id=? WHERE id=?").run(owner.characterId,task);
  const beforeHit=vitals();
  const hit=move(60);
  assert.equal(hit.impact.with,other.characterId);
  assert.equal(hit.impact.fall,true);
  assert.equal(hit.dropped,"drink");
  assert.ok(hit.x>x+2 && hit.x<x+2.16);
  assert.deepEqual(live.view(view(),other.characterId).layout.impacts,[{id:owner.characterId,
    fall:true,until:hit.impact.until,x:hit.x,y:hit.y,wet:false,dropped:"drink"}]);
  const injured=vitals();
  assert.ok(injured.physical<beforeHit.physical-12);
  assert.equal(injured.mental,beforeHit.mental-3);
  assert.equal(move(60).impact,undefined);
  assert.deepEqual(vitals(),injured);
  const spills=db.prepare("SELECT position_x x,position_y y FROM incidents WHERE service_shift_id=? AND incident_type='spill'").all(id);
  assert.equal(spills.length,1);
  assert.equal(spills[0].x,hit.x);
  assert.equal(spills[0].y,y);
  assert.equal(db.prepare("SELECT state FROM service_tasks WHERE id=?").get(task).state,"expired");
  const replacements=db.prepare("SELECT context_json FROM service_tasks WHERE json_extract(context_json,'$.spilledFrom')=?").all(task);
  assert.equal(replacements.length,1);
  const glass=JSON.parse(replacements[0].context_json);
  assert.equal(glass.drinkId,"soda");
  assert.equal(glass.orderCents,0);
  assert.equal(db.prepare("SELECT 1 FROM exposed_orders WHERE party_id=?").get(party),undefined);
  t.mock.timers.tick(1000);
  assert.equal(move(120,false,-1).x,hit.x);
  t.mock.timers.tick(1400);
  assert.ok(move(180,false,-1).x<hit.x-1.8);
  assert.deepEqual(view().layout.impacts,[]);
});

test("nearby staff hear a short stumble even if its movement lock ends between snapshots",t=>{
  const {live,move,view,id,owner,other,place,x,y}=traffic(t);
  place(other,x+2.18,y);
  const hit=move(60);
  assert.equal(hit.impact.fall,false);
  t.mock.timers.tick(1050);
  assert.equal(live.motion.recent(id,owner.characterId,Date.now()),undefined);
  assert.deepEqual(live.view(view(),other.characterId).layout.impacts,[{id:owner.characterId,
    fall:false,until:hit.impact.until,x:hit.x,y:hit.y,wet:false}]);
  t.mock.timers.tick(1000);
  assert.deepEqual(view().layout.impacts,[]);
});

test("a spill upstairs belongs to its cleanup task and cannot trip a worker directly downstairs",t=>{
  const {move,id,live,db,owner,other,place,view,x,y}=traffic(t);
  place(other,x+2,y);
  db.prepare("UPDATE shift_presences SET elevation=3 WHERE service_shift_id=? AND character_id=?").run(id,other.characterId);
  const ticket=live.createTask(id,"server-delivery-seat-match",null,null,{drinkOnly:true,drinkCarried:true,drinkId:"soda"});
  db.prepare("UPDATE service_tasks SET state='claimed',claimed_by_character_id=? WHERE id=?").run(other.characterId,ticket);
  live.maybeCreateIncident(id,null,ticket,"Spilled drink",15);
  const puddle=view().incidents.find(i=>i.cause.taskId===ticket);
  assert.equal(puddle.elevation,3);
  const cleanup=db.prepare("SELECT context_json FROM service_tasks WHERE incident_id=?").get(puddle.id);
  assert.deepEqual(JSON.parse(cleanup.context_json).worldPosition,{x:x+2,y,elevation:3});
  place(other,x+4.4,y);
  const result=move(60);
  assert.ok(result.x>x+2 && !result.impact?.wet);
});

test("running across an actual puddle can cause a fall without a bystander or another spill",t=>{
  const {move,id,db,other,place,x,y}=traffic(t);
  place(other,x+4.4,y);
  db.prepare("INSERT INTO incidents(id,service_shift_id,incident_type,state,severity,position_x,position_y,cause_json,created_at) VALUES(?,?,'spill','active',2,?,?,?,?)")
    .run(randomUUID(),id,x+2,y,"{}",Date.now());
  const hit=move(60);
  assert.equal(hit.impact.with,"floor");
  assert.equal(hit.impact.wet,true);
  assert.equal(hit.dropped,undefined);
  assert.equal(hit.impact.fall,true);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM incidents WHERE service_shift_id=?").get(id).n,1);
});
