import assert from "node:assert/strict";
import test from "node:test";
import {randomUUID} from "node:crypto";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {LiveService} from "../dist/server/live-service.js";
import {walk} from "../dist/server/movement.js";
import {condition} from "../dist/server/vitals.js";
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

test("walkers stop without injury, can back out and cannot push a standing employee",t=>{
  const {move,view,x,vitals}=traffic(t);
  move(60,false);
  t.mock.timers.tick(1000);
  const r=move(120,false);
  assert.ok(r.x<=x+2.11 && r.x>x+1.98);
  assert.deepEqual(view().layout.impacts,[]);
  assert.equal(vitals().physical,100);
  t.mock.timers.tick(1000);
  assert.ok(move(180,false,-1).x<r.x-1.8);
});

test("a running collision spills one carried drink, even for a friend. Replay cannot double charge, spill or hurt",t=>{
  const {db,live,move,id,owner,other,view,vitals,x,y}=traffic(t);
  const party=view().parties[0]?.id??live.createParty(id,"npc",null,1);
  assert.ok(party);
  db.prepare("UPDATE parties SET special_guest='friend' WHERE id=?").run(party);
  db.prepare("INSERT INTO exposed_orders(party_id,course) VALUES(?,'drink')").run(party);
  const task=live.createTask(id,"server-delivery-seat-match",party,null,{drinkOnly:true,drinkCarried:true,drinkId:"soda"});
  db.prepare("UPDATE service_tasks SET state='claimed',claimed_by_character_id=? WHERE id=?").run(owner.characterId,task);
  const hit=move(60);
  assert.equal(hit.impact.with,other.characterId);
  assert.equal(hit.impact.fall,true);
  assert.ok(hit.x>x+2 && hit.x<x+2.16);
  assert.equal(view().layout.impacts[0].id,owner.characterId);
  const injured=vitals();
  assert.ok(injured.physical<88);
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

test("running across an actual puddle can cause a fall without a bystander or another spill",t=>{
  const {move,id,db,other,place,x,y}=traffic(t);
  place(other,x+4.4,y);
  db.prepare("INSERT INTO incidents(id,service_shift_id,incident_type,state,severity,position_x,position_y,cause_json,created_at) VALUES(?,?,'spill','active',2,?,?,?,?)")
    .run(randomUUID(),id,x+2,y,"{}",Date.now());
  const hit=move(60);
  assert.equal(hit.impact.with,"floor");
  assert.equal(hit.impact.wet,true);
  assert.equal(hit.impact.fall,true);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM incidents WHERE service_shift_id=?").get(id).n,1);
});
