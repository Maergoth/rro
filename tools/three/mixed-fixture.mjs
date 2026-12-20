import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import {signup,authenticateSession} from "../../dist/server/auth.js";
import {RoomTraffic} from "../../dist/server/room-traffic.js";
import {getFurnitureEffects} from "../../dist/server/layout-service.js";
import {diningTables} from "../../dist/server/floor-visits.js";
import {homeVisit} from "../../dist/server/home-visits.js";
import {PREP_MS} from "../../dist/server/shift-prep.js";
import {train} from "../../dist/server/training.js";
import {buyStartingCar} from "../../dist/server/starting-car.js";

// Shared by the virtual-clock profile, paced socket soak and worker trials.
// Expects a new disposable world. Credentials only cross to local test clients.
export function prepareMixed(db,reg,live,advancePrep,largeLast=false){
  const regionId="us-mid-atlantic",rooms=new Map(),homes=[],cars=[];
  function user(n){
    const name="Bench"+n;
    return signup(db,reg,{username:name,displayName:name,email:name+"@example.invalid",password:randomUUID()});
  }
  const venues=db.prepare("SELECT id FROM restaurants WHERE is_npc AND region_id=? ORDER BY build_width DESC,id LIMIT 10").all(regionId);
  assert.equal(venues.length,10);
  if(largeLast)venues.reverse();
  let people=0;
  for(const {id} of venues){
    const room={id,viewers:[],traffic:new RoomTraffic()};
    for(let i=0;i<6;i++){
      const {account,sessionToken}=user(people++);
      const roleId=i===0?"manager":db.prepare("SELECT role_id FROM duty_slots WHERE service_shift_id=? AND staffing='npc' ORDER BY role_id='server' DESC,slot_index,role_id LIMIT 1").get(room.shift)?.role_id;
      assert.ok(roleId,"No vacant slot at "+id);
      db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES (?,?,?,?,?,?)")
        .run(randomUUID(),account.characterId,id,regionId,roleId,Date.now());
      if(!room.shift)room.shift=live.openShift(id,account).id;
      live.join(account,room.shift,{kind:"employee",roleId});
      room.viewers.push({account,sessionToken,roleId,compact:true,liveLayout:true});
    }
    db.prepare("UPDATE service_shifts SET seating_limit=0 WHERE id=?").run(room.shift);
    rooms.set(room.shift,room);
  }
  if(advancePrep)advancePrep(PREP_MS);
  else db.prepare("UPDATE service_shifts SET opened_at=opened_at-?").run(PREP_MS);
  const heartbeat=()=>{for(const [shift,room] of rooms)for(const viewer of room.viewers)live.heartbeat(viewer.account,shift);};
  heartbeat();
  live.advancePrep(Date.now());
  db.prepare("UPDATE service_shifts SET seating_limit=8").run();
  const host=db.prepare("SELECT * FROM service_tasks WHERE party_id=? AND activity_id='host-busser-arrival-dialogue'");
  for(const [shift,room] of rooms){
    const initial=live.snapshot(shift);
    for(const socket of room.viewers)room.traffic.join(socket,initial,socket.account.characterId,true);
    const tables=diningTables(initial.layout,reg.furnitureById);
    room.seats=tables.reduce((s,t)=>s+t.seats,0);
    const effects=getFurnitureEffects(db,reg,room.id);
    room.guests=0;
    for(const table of tables){
      const count=Math.max(1,Math.round(table.seats*.78));
      const party=live.createParty(shift,"npc",null,count,.1);
      if(party){
        live.finishNpcWork(host.get(party),room.id,effects,5);
        room.guests+=count;
      }
      if(room.guests>=room.seats*.55)break;
    }
  }
  for(;people<100;people++){
    const {account,sessionToken}=user(people),id=account.characterId;
    const {sessionId}=authenticateSession(db,sessionToken);
    train(db,reg,id,{starter:true,points:1,strengths:["dexterity","dexterity","luck","stamina","intellect"],skills:["cook-fundamental-1"]});
    buyStartingCar(db,reg,id,{bike:true});
    db.prepare("UPDATE characters SET home_region_id=? WHERE id=?").run(regionId,id);
    if(people<80){
      const {version,visitId}=homeVisit(db,id,sessionId,{action:"enter",ownerId:id});
      homes.push({id,sessionId,sessionToken,body:{action:"sync",ownerId:id,version,visitId,x:2,y:3,yaw:0}});
    }else cars.push({id,sessionToken});
  }
  const sample=[...rooms.values()];
  console.log(JSON.stringify({people,venues:rooms.size,seats:sample.map(r=>r.seats),guests:sample.map(r=>r.guests),homes:homes.length,drivers:cars.length}));
  return {regionId,rooms,homes,cars,heartbeat,user};
}
