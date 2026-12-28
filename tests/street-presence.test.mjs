import test from "node:test";
import assert from "node:assert/strict";
import {once} from "node:events";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {signup} from "../dist/server/auth.js";
import {leaveStreet,streetPresence,STREET_BLOCK,STREET_STALE_MS} from "../dist/server/street-presence.js";
import {width} from "../dist/server/district-lots.js";
import {commute} from "../dist/server/commute.js";
import {createHttpServer} from "../dist/server/http-server.js";
import {LiveService} from "../dist/server/live-service.js";

const reg=loadContent(),regionId="us-mid-atlantic";

function world(t){
  const db=createDatabase(":memory:",reg);
  t.after(()=>{if(db.isOpen)db.close()});
  const people={};
  for(const name of ["Avery","Blake","Casey","Devon","Ellis"]){
    const {account}=signup(db,reg,{username:name+"street",password:"StreetWalk123",email:name+"@test.invalid",displayName:name});
    people[name]=account.characterId;
  }
  const otherRegion=String(db.prepare("SELECT id FROM regions WHERE id<>? ORDER BY id LIMIT 1").get(regionId).id);
  let now=1_000_000;
  const report=(name,x,z,extra={})=>streetPresence(db,people[name],{action:"presence",regionId,x,z,yaw:0,mode:"foot",...extra},now);
  const seen=(result)=>result.players.map(p=>p.id).sort();
  return {db,people,otherRegion,report,seen,tick:ms=>{now+=ms},now:()=>now};
}

test("observers see the driver’s saved paint again after returning a dealer preview",t=>{
  const {db,people,report,tick}=world(t);
  const vehicle="puddlejumper-city-car-00";
  db.prepare("INSERT INTO personal_vehicles(character_id,sku,selected,paint_seed) VALUES(?,?,1,37)").run(people.Avery,vehicle);
  const observed=(extra={})=>{
    tick(250);
    report("Avery",20,20,{mode:"car",vehicle,paintSeed:12,...extra});
    return report("Blake",25,20).players.find(p=>p.id===people.Avery).paintSeed;
  };
  assert.equal(observed(),37);
  assert.equal(observed({previewPaint:99}),99);
  assert.equal(observed(),37);
  assert.equal(observed({previewPaint:70000}),37);
  assert.equal(observed({mode:"foot",vehicle:""}),undefined);
});

test("saved damage follows a car without denting the dealer preview or trusting client damage",t=>{
  const {db,people,report,tick}=world(t);
  const vehicle="puddlejumper-city-car-00";
  db.prepare("INSERT INTO personal_vehicles(character_id,sku,selected) VALUES(?,?,1)").run(people.Avery,vehicle);
  db.prepare("INSERT INTO vehicle_contracts(character_id,sku,price,damage) VALUES(?,?,50000,36)").run(people.Avery,vehicle);
  const seen=extra=>{
    tick(250);
    report("Avery",20,20,{mode:"car",vehicle,damage:99,...extra});
    return report("Blake",25,20).players.find(p=>p.id===people.Avery).damage;
  };
  assert.equal(seen(),36);
  assert.equal(seen({previewPaint:99}),undefined);
  assert.equal(seen(),36);
  assert.equal(seen({mode:"foot",vehicle:""}),undefined);
});

test("walking height follows public stairs, survives a disconnect and clears on the street",t=>{
  const {people,db,report,tick}=world(t);
  const height=()=>report("Blake",20,20).players.find(p=>p.id===people.Avery)?.y;
  const resume=()=>commute(db,people.Avery,{action:"start",regionId,resume:true}).resume;
  report("Avery",22,22,{outside:true,y:1.35});
  assert.equal(height(),1.35);
  tick(1000);
  report("Avery",22,22,{y:4.05});
  leaveStreet(db,people.Avery);
  assert.equal(resume().y,4.05);
  report("Avery",22,22);
  assert.equal(height(),undefined);
  leaveStreet(db,people.Avery);
  assert.equal(resume().y,undefined);
  report("Avery",22,22,{mode:"bike",vehicle:"bike",y:2});
  assert.equal(height(),undefined);
});

test("players see others in their block and the eight around it, never further",t=>{
  const {people,report,seen}=world(t);
  const at=n=>n*STREET_BLOCK+20; // the middle of block n
  report("Blake",at(3),at(2),{mode:"car",vehicle:"city-hatch-02",vx:8,vz:0,yaw:1.5});
  report("Casey",at(5),at(2));   // two blocks east of Avery
  report("Devon",at(3),at(3));   // diagonal neighbour
  report("Ellis",at(2),at(0));   // two blocks north
  const view=report("Avery",at(2),at(2));
  assert.deepEqual(seen(view),[people.Blake,people.Devon].sort());
  const blake=view.players.find(p=>p.id===people.Blake);
  assert.equal(blake.name,"Blake");
  assert.equal(blake.mode,"car");
  assert.equal(blake.vehicle,"city-hatch-02");
  assert.deepEqual([blake.x,blake.z,blake.yaw,blake.vx,blake.vz],[at(3),at(2),1.5,8,0]);
  assert.ok(blake.look && "creator" in blake.look && "accessories" in blake.look,"outfit for rendering");
  for(const key of ["accountId","username","email","cashCents"])assert.ok(!(key in blake),"no private "+key);
  assert.ok(!seen(report("Casey",at(5),at(2))).includes(people.Avery));
});

test("range follows the block grid rather than straight-line distance",t=>{
  const {people,report,seen}=world(t);
  const z=2*STREET_BLOCK+20;
  // 41 m apart but two blocks over: hidden.
  report("Blake",4*STREET_BLOCK,z);
  assert.deepEqual(seen(report("Avery",3*STREET_BLOCK-1,z)),[]);
  // 78 m apart in neighbouring blocks: shown.
  report("Blake",4*STREET_BLOCK-1,z);
  assert.deepEqual(seen(report("Avery",2*STREET_BLOCK+1,z)),[people.Blake]);
});

test("districts never mix, and a stale or departed player disappears",t=>{
  const {db,people,otherRegion,report,seen,tick}=world(t);
  report("Blake",100,100);
  streetPresence(db,people.Casey,{action:"presence",regionId:otherRegion,x:100,z:100,mode:"foot"},1_000_000);
  assert.deepEqual(seen(report("Avery",100,100)),[people.Blake]);
  tick(STREET_STALE_MS+1);
  assert.deepEqual(seen(report("Avery",100,100)),[],"Blake stopped reporting");
  report("Blake",100,100);
  assert.deepEqual(seen(report("Avery",100,100)),[people.Blake]);
  assert.deepEqual(streetPresence(db,people.Blake,{action:"presence",leave:true}).players,[]);
  assert.deepEqual(seen(report("Avery",100,100)),[],"leaving removes at once");
  report("Blake",100,100);
  leaveStreet(db,people.Blake);
  assert.deepEqual(seen(report("Avery",100,100)),[],"signing out removes at once");
});

test("watchers see the street without appearing on it",t=>{
  const {people,report,seen}=world(t);
  report("Avery",100,100);
  // Blake was walking, then took a passenger seat or went to a window.
  report("Blake",100,100);
  assert.deepEqual(seen(report("Blake",100,100,{watch:true})),[people.Avery]);
  assert.deepEqual(seen(report("Avery",100,100)),[],"a watcher is not shown");
});

test("an outfit is sent once per viewer and retired characters vanish",t=>{
  const {db,people,report,seen,tick}=world(t);
  report("Blake",100,100);
  const first=report("Avery",100,100).players[0];
  assert.ok(first.look);
  const again=report("Avery",100,100,{known:[people.Blake]}).players[0];
  assert.equal(again.id,people.Blake);
  assert.equal(again.name,"Blake");
  assert.ok(!("look" in again),"known players keep their outfit");
  // A deleted character's stale client may keep reporting. Once the cached
  // profile expires, the street stops showing them.
  db.prepare("UPDATE characters SET retired_period='2026-12' WHERE id=?").run(people.Blake);
  tick(61_000);
  report("Blake",100,100);
  assert.deepEqual(seen(report("Avery",100,100)),[]);
});

test("positions, modes and districts are validated; perimeter lanes are clamped",t=>{
  const {db,people,report}=world(t);
  report("Blake",-3,500);
  const edge=report("Avery",1,500).players[0];
  assert.equal(edge.x,0,"outer lane clamps to the district edge");
  for(const [x,z] of [[-25,10],[width+25,10],[Number.NaN,10],["10",10],[10,null]])
    assert.throws(()=>report("Avery",x,z),/Stay within this district/);
  assert.throws(()=>report("Avery",10,10,{mode:"teleport"}),/walking, driving or cycling/);
  assert.throws(()=>streetPresence(db,people.Avery,{action:"presence",regionId:"nowhere",x:1,z:1,mode:"foot"}),/Unknown district/);
  report("Blake",10,10,{vehicle:"../../etc/passwd"});
  assert.equal(report("Avery",10,10).players.find(p=>p.id===people.Blake).vehicle,"","odd vehicle names are dropped");
  report("Blake",10,10,{yaw:1e9,vx:1e9});
  const fast=report("Avery",10,10).players.find(p=>p.id===people.Blake);
  assert.ok(Math.abs(fast.yaw)<=4*Math.PI && fast.vx===60,"yaw and speed are bounded");
});

test("the commute route reports presence and signing out leaves the street",async t=>{
  const db=createDatabase(":memory:",reg);
  t.after(()=>{if(db.isOpen)db.close()});
  const tokens={};
  for(const name of ["Avery","Blake"]){
    tokens[name]=signup(db,reg,{username:name+"route",password:"StreetWalk123",email:name+"r@test.invalid",displayName:name}).sessionToken;
  }
  const server=createHttpServer(db,reg,new LiveService(db,reg,10,5));
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  t.after(()=>server.close());
  const base="http://127.0.0.1:"+server.address().port;
  const call=async(name,path,body)=>{
    const res=await fetch(base+path,{method:"POST",headers:{authorization:"Bearer "+tokens[name],"content-type":"application/json"},body:JSON.stringify(body)});
    return {status:res.status,body:await res.json()};
  };
  const walk=name=>call(name,"/v1/commute",{action:"presence",regionId,x:100,z:100,yaw:0,mode:"foot"});
  await walk("Blake");
  const seen=await walk("Avery");
  assert.equal(seen.status,200);
  assert.deepEqual(seen.body.players.map(p=>p.name),["Blake"]);
  assert.equal((await call("Blake","/v1/commute",{action:"presence",regionId,x:100,z:100,mode:"hover"})).status,400);
  assert.equal((await call("Blake","/v1/auth/logout",{})).status,200);
  assert.deepEqual((await walk("Avery")).body.players,[],"signing out leaves the street");
});
