// Run after compiling the server. Uses disposable accounts and a private database.
// Advance game time manually. Measures work per simulated second, not WAN latency.
import {mock} from "node:test";
import {strict as assert} from "node:assert";
import {randomUUID} from "node:crypto";
import {mkdirSync} from "node:fs";
import {loadContent} from "../../dist/server/content.js";
import {createDatabase} from "../../dist/server/database.js";
import {LiveService} from "../../dist/server/live-service.js";
import {signup,authenticateSession} from "../../dist/server/auth.js";
import {snapshotPacket,snapshotBytes} from "../../dist/server/realtime.js";
import {RoomTraffic} from "../../dist/server/room-traffic.js";
import {capacity} from "../../dist/server/capacity.js";
import {serverTiming} from "../../dist/server/server-timing.js";
import {getFurnitureEffects} from "../../dist/server/layout-service.js";
import {diningTables} from "../../dist/server/floor-visits.js";
import {homeVisit} from "../../dist/server/home-visits.js";
import {commute} from "../../dist/server/commute.js";
import {PREP_MS} from "../../dist/server/shift-prep.js";
import {train} from "../../dist/server/training.js";
import {buyStartingCar} from "../../dist/server/starting-car.js";

const ticks=Number(process.argv[2]??30);
assert.ok(Number.isSafeInteger(ticks)&&ticks>0&&ticks<=1800);
mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
const reg=loadContent(),db=createDatabase(":memory:",reg),live=LiveService.career(db,reg);
const regionId="us-mid-atlantic";
const rooms=new Map(),homes=[],cars=[],stats={};
function user(n){
  const name="Bench"+n;
  return signup(db,reg,{username:name,displayName:name,email:name+"@example.invalid",password:randomUUID()});
}
function add(key,value){
  (stats[key]??=[]).push(value);
}
function summarize(a){
  a.sort((x,y)=>x-y);
  const at=p=>+a[Math.ceil(a.length*p)-1].toFixed(2);
  return {avg:+(a.reduce((s,v)=>s+v,0)/a.length).toFixed(2),median:at(.5),p95:at(.95),max:at(1)};
}
try{
  const venues=db.prepare("SELECT id FROM restaurants WHERE is_npc AND region_id=? ORDER BY build_width DESC,id LIMIT 10").all(regionId);
  assert.equal(venues.length,10);
  let people=0;
  for(const {id} of venues){
    const room={id,viewers:[],traffic:new RoomTraffic()};
    for(let i=0;i<6;i++){
      const {account}=user(people++);
      const roleId=i===0?"manager":db.prepare("SELECT role_id FROM duty_slots WHERE service_shift_id=? AND staffing='npc' ORDER BY role_id='server' DESC,slot_index,role_id LIMIT 1").get(room.shift)?.role_id;
      assert.ok(roleId,"No vacant slot at "+id);
      db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES (?,?,?,?,?,?)")
        .run(randomUUID(),account.characterId,id,regionId,roleId,Date.now());
      if(!room.shift)room.shift=live.openShift(id,account).id;
      live.join(account,room.shift,{kind:"employee",roleId});
      room.viewers.push({account,compact:true,liveLayout:true});
    }
    db.prepare("UPDATE service_shifts SET seating_limit=0 WHERE id=?").run(room.shift);
    rooms.set(room.shift,room);
  }
  mock.timers.tick(PREP_MS);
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
  let raw,packed,cost,deliveries;
  live.on("error",err=>{throw err;});
  live.on("snapshot",(shift,snapshot)=>{
    const floors=new Map();
    const room=rooms.get(shift);
    room.traffic.refresh(snapshot);
    for(const socket of room.viewers){
      const state=room.traffic.project(socket,live.view(snapshot,socket.account.characterId),true);
      const bytes=serverTiming.encode(snapshotPacket(socket,state,floors));
      const start=performance.now();
      const compressed=snapshotBytes(bytes);
      cost+=performance.now()-start;
      raw+=Buffer.byteLength(bytes);
      packed+=Buffer.byteLength(compressed);
      deliveries++;
    }
  });
  mkdirSync("run/diagnostics",{recursive:true});
  serverTiming.enable("run/diagnostics/mixed-hitches.jsonl");
  for(let i=-1;i<ticks;i++){
    mock.timers.tick(1000);
    if(i%30===0)heartbeat();
    raw=packed=cost=deliveries=0;
    const start=performance.now();
    live.tick();
    const tick=performance.now()-start;
    assert.equal(deliveries,60);
    let http=0;
    for(const {id,sessionId,sessionToken,body} of homes){
      for(let j=0;j<5;j++){
        authenticateSession(db,sessionToken);
        body.yaw+=.03;
        http+=Buffer.byteLength(JSON.stringify(homeVisit(db,id,sessionId,body)));
      }
    }
    // Four drivers cross a 160 m streaming boundary each second at ~72 mph.
    for(let j=0;j<4;j++){
      const {id,sessionToken}=cars[(i+1)%5*4+j];
      authenticateSession(db,sessionToken);
      http+=Buffer.byteLength(JSON.stringify(commute(db,id,{action:"chunks",regionId,x:100+(i+1)%4*160,z:100+160*j})));
    }
    if(i<0){capacity.sample(db,1);continue;}
    add("tickBeforeCompressionMs",tick-cost);
    add("gzipMs",cost);
    add("tickWithGzipMs",tick);
    add("httpMs",performance.now()-start-tick);
    add("rawBytesPerSecond",raw);
    add("compressedBytesPerSecond",packed);
    add("httpBytesPerSecond",http);
    add("residentMiB",process.memoryUsage().rss/1048576);
  }
  console.log(JSON.stringify(Object.fromEntries(Object.entries(stats).map(([k,a])=>[k,summarize(a)])),null,2));
  console.log(JSON.stringify(capacity.sample(db,1).tick));
} finally {live.stop();db.close();mock.timers.reset();}
