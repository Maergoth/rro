import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import test from "node:test";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {LiveService} from "../dist/server/live-service.js";
import {lightingComfort} from "../dist/server/room-lighting.js";
import {seatGuests} from "../dist/server/guest-standards.js";
import {PREP_MS} from "../dist/server/shift-prep.js";

const reg=loadContent();
function restaurant(t){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  const db=createDatabase(":memory:",reg),live=new LiveService(db,reg,1,1,false,true,true);
  t.after(()=>{live.stop();db.close()});
  const [house,other]=db.prepare(`SELECT id,region_id FROM restaurants WHERE is_npc=1 AND build_width>0
    AND region_id='us-mid-atlantic' ORDER BY id LIMIT 2`).all();
  function hire(name,at){
    const {account}=signup(db,reg,{username:name,displayName:name,email:name+"@example.invalid",password:randomUUID()});
    db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,'server',?)")
      .run(randomUUID(),account.characterId,at.id,at.region_id,Date.now());
    return account;
  }
  const staff=hire("Casey",house);
  const shiftId=live.openShift(house.id,staff).id;
  const {snapshot}=live.join(staff,shiftId,{kind:"employee",roleId:"server"});
  const frame=()=>live.snapshot(shiftId);
  const level=site=>db.prepare("SELECT light_level FROM restaurants WHERE id=?").get(site.id).light_level;
  const place=(distance,who=staff)=>{
    const {x,y,dx,dy}=snapshot.layout.lightSwitch;
    db.prepare("UPDATE shift_presences SET position_x=?,position_y=? WHERE service_shift_id=? AND character_id=?")
      .run(x+distance*dx,y+distance*dy,shiftId,who.characterId);
  };
  const send=(value,who=staff,id=randomUUID())=>live.handleCommand(who,{id,type:"lighting.set",shiftId,payload:{level:value}});
  function open(){
    t.mock.timers.tick(PREP_MS);
    live.heartbeat(staff,shiftId);
    live.tick();
    assert.equal(frame().shift.serviceMode,"open");
  }
  return {db,live,staff,shiftId,house,other,hire,snapshot,frame,level,place,send,open};
}

test("lighting affects satisfaction and ambience once when the host seats an NPC party",t=>{
  const {db,live,shiftId,place,send}=restaurant(t);
  place(1);
  send(0);
  // Admit just the two test parties, without the randomized opening queue.
  db.prepare("UPDATE service_shifts SET service_mode='open' WHERE id=?").run(shiftId);
  for(const change of [-2,2]){
    if(change>0)t.mock.timers.tick(8*3600_000);
    const id=live.createParty(shiftId,"npc",null,2);
    assert.ok(id);
    db.prepare("UPDATE parties SET satisfaction=75,special_guest='regular' WHERE id=?").run(id);
    seatGuests(db,id);
    live.advanceParty(id,"host-busser-arrival-dialogue");
    assert.equal(db.prepare("SELECT satisfaction FROM parties WHERE id=?").get(id).satisfaction,75+change);
    const evidence=db.prepare("SELECT delta FROM review_evidence WHERE party_id=? AND dimension='ambience'").all(id);
    assert.deepEqual(evidence.map(row=>row.delta),[change]);
  }
});

test("the switch faces into a reachable dining cell on a solid wall by the entrance",t=>{
  const {snapshot:{layout,shift}}=restaurant(t);
  assert.equal(shift.lightLevel,2);
  const {x,y,dx,dy}=layout.lightSwitch;
  assert.ok(Math.hypot(x-layout.entrance.x,y-layout.entrance.y)<=3);
  const edge={"0,1":"north","-1,0":"east","0,-1":"south","1,0":"west"}[[dx,dy].join(",")];
  assert.ok(edge);
  const inside=p=>p.x+.5===x+dx*.5 && p.y+.5===y+dy*.5;
  assert.ok(layout.walls.some(w=>inside(w) && w.edge===edge && w.openingType==="solid"));
  assert.ok(layout.cells.some(c=>inside(c) && c.walkable && c.roomTag==="dining"));
});

test("a server can change the room during prep and service, with one persistent level per restaurant",t=>{
  const {live,staff,shiftId,house,other,snapshot,frame,level,place,send,open}=restaurant(t);
  assert.equal(snapshot.shift.serviceMode,"prep");
  const broadcasts=[];
  live.on("snapshot",(id,state)=>{if(id===shiftId)broadcasts.push(state.shift.lightLevel)});
  place(3);
  const first=randomUUID();
  assert.equal(send(1,staff,first).lightLevel,1);
  assert.equal(broadcasts.at(-1),1);
  assert.equal(level(house),1);
  open();
  assert.equal(frame().shift.lightLevel,1);
  place(.5);
  send(2);
  assert.equal(broadcasts.at(-1),2);
  send(0);
  assert.equal(broadcasts.at(-1),0);
  send(1,staff,first);
  assert.equal(frame().shift.lightLevel,0,"retrying an earlier command cannot undo the latest change");
  assert.equal(level(house),0);
  assert.equal(level(other),2);
  live.closeShift(shiftId);
  const next=live.openShift(house.id,staff).id;
  assert.notEqual(next,shiftId);
  assert.equal(live.snapshot(next).shift.lightLevel,0);
});

test("the switch rejects malformed levels, out-of-reach staff, the reverse side and visiting guests",t=>{
  const {live,hire,shiftId,other,house,place,send,open,level,frame}=restaurant(t);
  place(.5);
  for(const invalid of [undefined,null,"1",false,-1,.5,3])assert.throws(()=>send(invalid),{status:400});
  for(const distance of [3.01,-.5]) {
    place(distance);
    assert.throws(()=>send(0),{status:409});
  }
  open();
  const guest=hire("Morgan",other);
  live.join(guest,shiftId,{kind:"guest",partySize:1});
  place(.5,guest);
  assert.throws(()=>send(1,guest),{status:403});
  assert.equal(level(house),2);
  assert.equal(frame().shift.lightLevel,2);
});

test("guests prefer bright mornings, softer dinner service and dim late evenings by the restaurant clock",()=>{
  for(const [time,best] of [["07:00",2],["16:59",2],["17:00",1],["18:59",1],["19:00",0],["22:30",0]]){
    const scores=[0,1,2].map(level=>lightingComfort(level,time));
    assert.equal(scores[2],0,"bright lighting is the neutral baseline");
    for(const level of [0,1,2])if(level!==best)assert.ok(scores[best]>scores[level],time);
  }
});
