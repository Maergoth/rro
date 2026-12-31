import assert from "node:assert/strict";
import test from "node:test";
import {createDatabase} from "../dist/server/database.js";
import {loadContent} from "../dist/server/content.js";
import {signup} from "../dist/server/auth.js";
import {getCity} from "../dist/server/city-world.js";
import {cityPresence,cityPlayer,leaveCity,cityDrivers,bringCityCar} from "../dist/server/city-presence.js";
import {inSharedRide,sharedRide,rideNotice} from "../dist/server/shared-ride.js";
import {bodySize} from "../dist/server/vehicle-geometry.js";
import {readCar} from "../dist/server/city-presence-store.js";

const reg=loadContent(),regionId="us-gulf-coast",city=getCity(regionId),revision=city.revision;
const sku="stardust-finned-cruiser-00";
const drive=(p,speed=0)=>({...p,y:0,vehicle:sku,mode:"car",speed});
function door(p,side=1){
  const dx=(bodySize(sku).width/2+.65)*side;
  return {x:p.x+dx*Math.cos(p.yaw),z:p.z-dx*Math.sin(p.yaw),y:0,yaw:p.yaw,mode:"foot"};
}
function setup(t,flood=false){
  const db=createDatabase(":memory:",reg);
  t.after(()=>db.close());
  const who=name=>signup(db,reg,{username:name+"Crew",email:name+"@example.invalid",displayName:name,password:"Together123"}).account.characterId;
  const a=who("Fern"),b=who("River"),c=who("Ocean");
  const session=id=>db.prepare("SELECT id FROM sessions WHERE character_id=?").get(id).id;
  const w={a,b,c,db,session,now:Date.now()};
  const call=(id,data)=>cityPresence(db,id,session(id),{regionId,revision,action:"presence",...data},w.now,reg);
  const start=id=>call(id,{action:"start"});
  const own=(id,sku)=>db.prepare("INSERT INTO personal_vehicles(character_id,sku,selected,paint_seed) VALUES(?,?,1,27)").run(id,sku);
  own(a,sku);
  own(b,"puddlejumper-city-car-00");
  const original=start(a).vehicle,other=start(b).vehicle;
  start(c);
  let car=original;
  if(flood){
    const [p,q]=city.trip.route.slice(-2),dx=Math.sign(q[0]-p[0]),dz=Math.sign(q[1]-p[1]);
    const d=40-bodySize(sku).length/2-.08;
    car={...original,x:q[0]+dx*d,z:q[1]+dz*d,yaw:Math.atan2(-dx,-dz)};
  }
  w.now+=60000;
  call(a,door(original));
  call(a,drive(original));
  if(flood){
    w.now+=1700000;
    call(a,drive(car));
  }
  call(b,door(car,-1));
  call(c,door(car));
  const request=()=>call(b,{...door(car,-1),ride:{operation:"request",driverId:a}}).ride.request;
  const answer=(request,operation="accept")=>call(a,{...drive(car),ride:{operation,request}});
  const accept=()=>answer(request());
  const rider=()=>call(b,{mode:"passenger"});
  const state=id=>cityPlayer(db,id,w.now);
  const saved=(id,sku)=>readCar(db).get(id,sku,regionId,revision);
  return Object.assign(w,{original,other,car,call,start,state,request,answer,accept,rider,saved});
}

test("regional pickup needs a nearby stopped car and explicit renewed consent from its driver",t=>{
  const w=setup(t),{db,a,b,c,car,call,session}=w;
  call(a,drive(car,5));
  assert.throws(w.request,/stopped/);
  call(a,drive(car));
  const request=w.request();
  assert.equal(rideNotice(db,a,session(a),w.now),undefined);
  assert.throws(()=>sharedRide(db,a,session(a),{operation:"accept",regionId,request},w.now),/ended/);
  assert.equal(call(a,drive(car)).ride.name,"River");
  assert.throws(()=>call(c,{...door(car),ride:{operation:"accept",request}}));
  assert.throws(()=>call(c,{...door(car),ride:{operation:"request",driverId:a}}),/reserved/);
  w.answer(request,"decline");
  assert.match(call(b,door(car,-1)).ride.error,/declined/);
  const moved=w.request();
  call(a,drive(car,5));
  assert.throws(()=>w.answer(moved),/ended/);
  call(b,door(car,-1));
  const fresh=w.request();
  call(b,{...door(car,-1),z:car.z+9});
  assert.throws(()=>w.answer(fresh),/ended/);
  assert.equal(inSharedRide(db,a,w.now),false);
});

test("a pending invitation survives a cold cockpit frame, without granting a stale seat",t=>{
  const w=setup(t),{a,b,car,call,db}=w;
  const request=w.request();
  w.now+=9000;
  assert.equal(w.state(a),undefined);
  assert.deepEqual(call(b,door(car,-1)).ride,{request,waiting:true});
  assert.equal(inSharedRide(db,b,w.now),false);
  assert.equal(call(a,drive(car)).ride.request,request);
  assert.equal(w.answer(request).ride.driver,true);
  assert.equal(w.rider().ride.driver,false);
});

test("waiting for a cold cockpit still respects distance, expiry and explicit departure",t=>{
  const w=setup(t),{a,b,car,call,db}=w;
  const walked=w.request();
  w.now+=9000;
  assert.match(call(b,{...door(car,-1),z:car.z+9}).ride.error,/no longer/);
  assert.throws(()=>w.answer(walked),/ended/);
  call(b,door(car,-1));
  call(a,drive(car));
  const expired=w.request();
  w.now+=20000;
  assert.match(call(b,door(car,-1)).ride.error,/expired/);
  assert.throws(()=>w.answer(expired),/ended/);
  call(a,drive(car));
  w.request();
  leaveCity(db,a);
  assert.match(call(b,door(car,-1)).ride.error,/cancelled/);
  assert.equal(inSharedRide(db,b,w.now),false);
});

test("a passenger shares the driver's footprint and damage, cannot drive, and exits at a clear door",t=>{
  const w=setup(t),{db,a,b,c,call,car}=w;
  assert.equal(w.accept().ride.driver,true);
  assert.equal(w.rider().ride.driver,false);
  assert.equal(w.state(b).mode,"passenger");
  for(const id of [a,b])assert.throws(()=>bringCityCar(db,id,w.now),/on foot/);
  const seen=call(c,door(car));
  assert.deepEqual(seen.players.map(p=>p.id),[a]);
  assert.deepEqual([...cityDrivers(db,regionId,w.now).keys()],[a]);
  assert.throws(()=>call(b,drive(car)),/driver/);
  assert.throws(()=>call(b,{...drive(car),action:"park",exit:door(car)}),/driver/);
  const moved={...car,x:car.x+Math.cos(car.yaw)*3.5,z:car.z-Math.sin(car.yaw)*3.5};
  call(a,drive(moved,5));
  call(b,{mode:"foot",x:1234,y:99,z:4321});
  assert.equal(w.state(b).x,moved.x);
  assert.throws(()=>call(b,{mode:"passenger",ride:{operation:"leave"}}),/stop/);
  const collision={...drive(moved,12),action:"incident",incidentId:"crash"};
  assert.throws(()=>call(b,collision),/driver/);
  const {repair}=call(a,collision);
  assert.ok(repair.damage>0);
  assert.equal(w.rider().players.find(p=>p.id===a).damage,repair.damage);
  assert.equal(w.state(b).damage,repair.damage);
  const off=call(b,{mode:"passenger",ride:{operation:"leave"}}).rideExit;
  assert.equal(off.reason,"left");
  assert.equal(w.state(b).mode,"foot");
  assert.equal(w.state(a).mode,"car");
  assert.equal(inSharedRide(db,a,w.now),false);
  assert.equal(w.saved(b,w.other.vehicle).x,w.other.x);
});

test("driver parking sets two distinct return points and replays a lost passenger drop-off",t=>{
  const w=setup(t),{a,b,car,call}=w;
  w.accept();
  call(a,{...drive(car),action:"park",exit:door(car)});
  const landing=w.rider().rideExit;
  assert.equal(landing.reason,"parked");
  assert.deepEqual(w.rider().rideExit,landing);
  assert.ok(Math.hypot(landing.x-w.state(a).x,landing.z-w.state(a).z)>.7);
  assert.equal(call(b,{...landing,mode:"foot",rideAck:landing.at}).rideExit,undefined);
  assert.equal(w.start(b).spawn.x,landing.x);
  assert.equal(w.start(a).vehicle.x,car.x);
});

test("driver disconnect restores pickup and legal saved parking while a passenger disconnect leaves the car under control",t=>{
  const w=setup(t),{db,a,b,car,call}=w;
  w.accept();
  call(a,drive({...car,x:car.x+2},4));
  leaveCity(db,a);
  assert.equal(w.rider().rideExit.reason,"disconnected");
  assert.equal(w.state(b).x,door(car,-1).x);
  assert.equal(w.start(a).vehicle.x,car.x);
  w.now+=60000;
  call(a,door(car));
  call(a,drive(car));
  w.start(b);
  call(b,door(car,-1));
  w.accept();
  leaveCity(db,b);
  assert.equal(call(a,drive(car)).ride,undefined);
  assert.equal(w.state(a).mode,"car");
  assert.equal(w.start(b).vehicle.x,w.other.x);
});

test("a silent driver's last packet cannot keep the passenger trapped in the car",t=>{
  const w=setup(t);
  w.accept();
  w.now+=8500;
  assert.equal(w.rider().rideExit.reason,"disconnected");
  assert.equal(w.state(w.b).mode,"foot");
  assert.equal(inSharedRide(w.db,w.a,w.now),false);
});

test("a cold first passenger draw keeps only the accepted seat until its lease expires",t=>{
  const w=setup(t),{db,a,b,car,call}=w;
  w.accept();
  w.now+=9000;
  assert.equal(w.state(b),undefined);
  assert.equal(call(a,drive(car)).ride.driver,true);
  assert.equal(w.state(b),undefined);
  assert.equal(w.rider().ride.driver,false);
  w.now+=9999;
  assert.equal(call(a,drive(car)).ride.driver,true);
  w.now+=1;
  assert.equal(call(a,drive(car)).ride,undefined);
  assert.equal(w.rider().rideExit.reason,"disconnected");
  assert.equal(inSharedRide(db,b,w.now),false);
});

test("parking and flooding during the passenger's first frame use the actual drop-off",t=>{
  for(const flood of [false,true]){
    const w=setup(t,flood),{a,car,call}=w;
    w.accept();
    w.now+=9000;
    call(a,flood?{...drive(car,12),action:"incident",incidentId:"cold",flood:true}:
      {...drive(car),action:"park",exit:door(car)});
    assert.equal(w.rider().rideExit.reason,flood?"flooded":"parked");
  }
});

test("an open-water tow places both occupants at Relay without charging or relocating the rider's own car",t=>{
  const w=setup(t,true),{a,b,car,call}=w;
  w.accept();
  const incident={...drive(car,12),action:"incident",incidentId:"flood",flood:true};
  const first=call(a,incident);
  assert.equal(first.repair.damage,100);
  assert.deepEqual(call(a,incident).recovery,first.recovery);
  const landing=w.rider().rideExit;
  assert.equal(landing.reason,"flooded");
  assert.ok(Math.abs(landing.z-first.recovery.spawn.z)<2);
  assert.equal(w.state(b).mode,"foot");
  assert.equal(w.start(a).vehicle.x,first.recovery.parking.x);
  const passenger=w.start(b);
  assert.equal(passenger.vehicle.damage,0);
  assert.equal(passenger.vehicle.x,w.other.x);
  assert.equal(passenger.spawn.z,landing.z);
});
