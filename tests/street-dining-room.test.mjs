import test from "node:test";
import assert from "node:assert/strict";
import {once} from "node:events";
import {createHash} from "node:crypto";
import {createDatabase} from "../dist/server/database.js";
import {createHttpServer} from "../dist/server/http-server.js";
import {loadContent} from "../dist/server/content.js";
import {LiveService} from "../dist/server/live-service.js";
import {signup} from "../dist/server/auth.js";
import {train} from "../dist/server/training.js";
import {buyStartingCar} from "../dist/server/starting-car.js";
import {commute} from "../dist/server/commute.js";
import {streetPlayer,streetPresence} from "../dist/server/street-presence.js";
import {sharedRide} from "../dist/server/shared-ride.js";
import {collisionMap} from "../dist/server/movement.js";
import {markWorkPoints} from "../dist/server/floor-work.js";
import {foundRestaurant,getLayout,streetDiningRoom,streetEntrance,upsertWall} from "../dist/server/layout-service.js";

const reg=loadContent(),regionId="us-mid-atlantic";
const wire=value=>value===undefined?undefined:JSON.parse(JSON.stringify(value));
function setup(t){
  const db=createDatabase(":memory:",reg);
  const live=LiveService.career(db,reg);
  t.after(()=>{live.stop();db.close();});
  const player=name=>{
    const {account,sessionToken}=signup(db,reg,{username:name+"Dining",password:"TestingTrip123",email:name+"@test.invalid",displayName:name});
    const id=account.characterId;
    train(db,reg,id,{starter:true,points:1,strengths:["dexterity","dexterity","luck","stamina","intellect"],skills:["cook-fundamental-1"]});
    buyStartingCar(db,reg,id,{bike:true});
    db.prepare("UPDATE characters SET home_region_id=?,cash_cents=20000000 WHERE id=?").run(regionId,id);
    return {id,account,sessionToken};
  };
  const visitor=player("Morgan");
  const places=region=>commute(db,visitor.id,{action:"places",regionId:region}).places.filter(p=>p.kind==="restaurant");
  const activity=()=>Object.fromEntries(["sessions","service_shifts","shift_presences","dining_visits","parties",
    "service_tasks","home_visitors","district_returns","street_parking"].map(table=>[table,db.prepare("SELECT count(*) n FROM "+table).get().n]));
  return {db,live,player,visitor,places,activity};
}

const outside=(plan,w)=>w.edge==="north"&&w.y===0||w.edge==="south"&&w.y===plan.height-1||
  w.edge==="west"&&w.x===0||w.edge==="east"&&w.x===plan.width-1;
function matches(db,place,room){
  const play=getLayout(db,reg,place.id,false);
  markWorkPoints(play,reg);
  const face=room.layout;
  assert.equal(room.restaurant.id,place.id);
  assert.equal(place.buildWidth,play.width);
  assert.equal(place.buildHeight,play.height);
  assert.deepEqual({...place.entrance},{...play.entrance});
  assert.deepEqual(streetEntrance(db,place.id,play.height,play.width),play.entrance);
  assert.ok(play.walls.some(w=>outside(play,w)&&w.x+.5===play.entrance.x&&w.y+.5===play.entrance.y&&
    w.edge===play.entrance.edge&&["door","arch","service-door"].includes(w.openingType)));
  for(const key of ["restaurantId","entrance","width","height","floorTypes","cells","walls","objects","rooms","restroom",
    "janitorDock","walkIn","dumpster","lightSwitch","firstAid","switches","tableSlides","toolBays"])
    assert.deepEqual(wire(face[key]),wire(play[key]),place.id+" "+key);
  assert.ok(face.firstAid);
  assert.deepEqual(wire(face.collision),wire(collisionMap(play,reg)),place.id+" uses the service floor solids");
  assert.equal(room.lightLevel,db.prepare("SELECT light_level n FROM restaurants WHERE id=?").get(place.id).n);
  for(const field of ["ownerCharacterId","treasuryCents","debtCents","equipmentShop","openingChecklist","interactionPoints",
    "ratings","parkingOptions","pos","presences","workers","inventory","payments","orders","shift","credentials"]){
    assert.ok(!Object.hasOwn(room,field)&&!Object.hasOwn(face,field)&&!Object.hasOwn(room.restaurant,field),field);
  }
}

test("all official restaurants expose an exterior window, their real street entrance, switches and first aid without starting service",t=>{
  const {db,places,activity}=setup(t);
  const seen=new Set();
  for(const {id:region} of db.prepare("SELECT DISTINCT region_id AS id FROM restaurants WHERE is_npc=1").all()){
    // GPS must locate a venue before a single guest or worker instantiates it.
    const stops=places(region);
    const before=activity();
    for(const place of stops){
      const room=streetDiningRoom(db,reg,place.id);
      assert.ok(room.restaurant.isNpc);
      assert.ok(room.layout.walls.some(w=>w.openingType==="window"&&outside(room.layout,w)),place.id+" needs street windows");
      assert.ok(room.layout.lightSwitch);
      matches(db,place,room);
      seen.add(place.id);
    }
    assert.deepEqual(activity(),before);
  }
  const official=db.prepare("SELECT id FROM restaurants WHERE is_npc=1 AND status='active'").all();
  assert.ok(official.length);
  assert.deepEqual(seen,new Set(official.map(p=>p.id)));
});

test("a passenger sees the live dining room only from the current driver's ride position",async t=>{
  const {db,live,player,visitor,places}=setup(t);
  const driver=player("Taylor"),diner=player("Lee"),[front,other]=places(regionId);
  const vehicle="boardwalk-surf-wagon-00";
  db.prepare("INSERT INTO personal_vehicles (character_id,sku,selected) VALUES(?,?,1)").run(driver.id,vehicle);
  const session=who=>db.prepare("SELECT id FROM sessions WHERE character_id=?").get(who.id).id;
  const now=Date.now();
  const pose={x:front.x,z:front.z,yaw:0,speed:0,steer:0};
  const far={...pose,x:pose.x+(pose.x>200?-180:180)};
  const watch={action:"presence",mode:"car",watch:true,passenger:true,regionId,frontRoom:front.id};
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,'server',?)")
    .run("diner-job",diner.id,other.id,regionId,now);
  const shift=live.visitNpc(front.id,diner.account).id;
  if(!db.prepare("SELECT 1 FROM parties WHERE service_shift_id=?").get(shift))live.createParty(shift,"npc",null,2);
  live.snapshot(shift);
  const server=createHttpServer(db,reg,live);
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  t.after(()=>server.close());
  const report=async(patch={})=>{
    const res=await fetch("http://127.0.0.1:"+server.address().port+"/v1/commute",{
      method:"POST",headers:{authorization:"Bearer "+visitor.sessionToken,"content-type":"application/json"},
      body:JSON.stringify({...watch,...pose,...patch})});
    assert.equal(res.status,200);
    return (await res.json()).frontRoom;
  };
  assert.equal(await report(),undefined,"claiming a passenger seat is insufficient");
  streetPresence(db,visitor.id,{...pose,regionId,mode:"foot"},now,session(visitor));
  streetPresence(db,driver.id,{...pose,regionId,mode:"car",stopped:true,vehicle},now,session(driver));
  const ride=(who,operation,data,at=now)=>sharedRide(db,who.id,session(who),{regionId,operation,...data},at);
  const {request}=ride(visitor,"request",{driverId:driver.id});
  const {token}=ride(driver,"accept",{request,pose});
  const visible=await report(far);
  assert.ok(visible.crew.length&&visible.parties.length);
  assert.deepEqual(visible,wire(live.streetDining(driver.id,front.id,now,session(driver))));
  assert.equal(streetPlayer(db,visitor.id,Date.now()),undefined,"the passenger remains invisible");
  assert.equal(live.streetDining(visitor.id,front.id,Date.now(),"unrelated"),undefined);
  ride(driver,"sync",{token,pose:far});
  assert.equal(await report(),undefined,"an old view of the curb must follow the car");
  assert.equal(await report({watch:false,passenger:false}),undefined,"a rider cannot override the car with a walking report");
  ride(driver,"sync",{token,pose});
  assert.deepEqual(await report(),visible);
  const parked=now+12000;
  for(const at of [now+6000,parked])for(const who of [driver,visitor])ride(who,"sync",{token},at);
  streetPresence(db,visitor.id,{...watch,...pose},parked,session(visitor));
  assert.deepEqual(wire(live.streetDining(visitor.id,front.id,parked,session(visitor))),visible,"a stopped car need not repeat its pose");
  streetPresence(db,visitor.id,{...watch,...pose},parked+11000,session(visitor));
  assert.equal(live.streetDining(visitor.id,front.id,parked+11000,session(visitor)),undefined,"a fresh report cannot extend an expired ride");
});

test("nearby street travelers see the bounded public floor without ticking or joining service",t=>{
  const {db,live,player,visitor,places,activity}=setup(t);
  const diner=player("Dani"),venues=places(regionId);
  const [front,other]=venues;
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,'server',?)")
    .run("diner-job",diner.id,other.id,regionId,Date.now());
  const now=Date.now();
  const look=(patch={})=>{
    streetPresence(db,visitor.id,{regionId,x:front.x,z:front.z,mode:"foot",...patch},now);
    return live.streetDining(visitor.id,front.id,now);
  };
  assert.equal(live.streetDining(visitor.id,front.id,now),undefined);
  assert.deepEqual(look().crew,[]);
  assert.equal(look().canDine,false);
  assert.equal(activity().service_shifts,0);
  const shift=live.visitNpc(front.id,diner.account).id;
  live.join(diner.account,shift,{kind:"guest",partySize:1});
  const frame=live.snapshot(shift),before=activity();
  live.snapshot=()=>assert.fail("Walking past a window must never simulate a shift");
  const step=front.x>130?-1:1;
  assert.equal(look({x:front.x+129*step}),undefined);
  assert.equal(look({watch:true}),undefined);
  const visible=look();
  for(const mode of ["foot","bike","car"])assert.deepEqual(look({mode,x:front.x+96*step}),visible);
  assert.ok(visible.serving&&!visible.canDine);
  assert.equal(visible.crew.length,frame.layout.crewPositions.length);
  assert.ok(visible.crew.some(worker=>worker.npc?.name));
  assert.equal(visible.parties.reduce((n,p)=>n+p.size,0),frame.parties.reduce((n,p)=>n+p.size,0));
  assert.equal(visible.lightLevel,frame.shift.lightLevel);
  for(const worker of visible.crew){
    assert.ok(frame.layout.crewPositions.some(p=>p.x===worker.x&&p.y===worker.y));
    assert.deepEqual(Object.keys(worker).filter(key=>key!=="npc").sort(),["id","roleId","slotIndex","x","y"]);
    if(worker.npc)assert.ok(Object.keys(worker.npc).every(key=>["name","level","roleId","activityId","tableObjectId"].includes(key)));
  }
  for(const party of visible.parties){
    assert.ok(Object.keys(party).every(key=>["id","size","state","tableObjectId","tables","servicePhase","platesOnTable","servedMeals","servedDrinks","guestSeats","kind"].includes(key)));
    const liveParty=frame.parties.find(p=>"front-"+createHash("sha256").update(p.id).digest("hex").slice(0,14)===party.id);
    assert.equal(liveParty.size,party.size);
    assert.deepEqual(party.tables,liveParty.tables?.map(({tableObjectId,seats})=>({tableObjectId,seats})));
  }
  const patron=visible.parties.find(p=>p.kind==="player");
  assert.equal(patron.guestSeats.length,1);
  const seat=visible.presences.find(p=>p.characterId===patron.guestSeats[0].characterId);
  assert.equal(seat.name,"");
  assert.equal(seat.kind,"guest");
  const real=frame.presences.find(p=>p.characterId===diner.id);
  for(const key of ["creator","accessories","outfit","hairStyle","skinTone","primaryColor","secondaryColor","x","y"])assert.deepEqual(seat[key],real[key]);
  for(const key of [diner.id,diner.account.accountId,"Dani",...frame.parties.map(p=>p.id),...frame.dutySlots.map(s=>s.id)])
    assert.ok(!JSON.stringify(visible).includes(key));
  assert.deepEqual(look(),visible);
  assert.equal(live.streetDining(visitor.id,front.id,now+6000),undefined);
  assert.deepEqual(activity(),before);
  db.prepare("UPDATE service_shifts SET manual_close=1,door_locked=1 WHERE id=?").run(shift);
  assert.equal(look().accepting,false);
});

test("a street observer and a seated player see the same joined tables, settings and customer cars",t=>{
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,21)});
  const {db,live,player,visitor,places,activity}=setup(t);
  const diner=player("Leslie"),[front,other]=places(regionId);
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,'server',?)")
    .run("diner-job",diner.id,other.id,regionId,Date.now());
  const shift=live.visitNpc(front.id,diner.account).id;
  live.join(diner.account,shift,{kind:"guest",partySize:1});
  const id=live.createParty(shift,"npc",null,4,0,"party_window-test");
  const tables=getLayout(db,reg,front.id,false).objects.filter(p=>p.definitionId==="table-two").slice(0,2);
  assert.equal(tables.length,2);
  db.prepare("UPDATE parties SET unbussed_covers=4,table_label='A+B',state='dining' WHERE id=?").run(id);
  db.prepare("DELETE FROM party_group_tables WHERE party_id=?").run(id);
  db.prepare("UPDATE party_tables SET object_id=? WHERE party_id=?").run(tables[0].id,id);
  for(const [index,table] of tables.entries())
    db.prepare("INSERT INTO party_group_tables(party_id,ordinal,object_id,table_label,seats) VALUES(?,?,?,?,2)")
      .run(id,index,table.id,index?"B":"A");
  const finish=context=>{
    const task=live.createTask(shift,"server-delivery-seat-match",id,null,context,50);
    db.prepare("UPDATE service_tasks SET state='completed',completed_at=? WHERE id=?").run(Date.now(),task);
  };
  const {guest_voice}=db.prepare("SELECT guest_voice FROM party_orders WHERE party_id=?").get(id);
  for(const [index] of JSON.parse(guest_voice).trays.entries())finish({part:"main",course:1,tomato:false,dinnerTray:index+1});
  finish({drinkOnly:true,drinkId:"soda",drinkSeats:[1,3]});
  for(let i=0;i<12;i++)live.createParty(shift,"npc",null,2,0,"party_window-"+i);
  // Joining can cache the first parking view before these parties arrive.
  // Compare both observers on the next 1.5 second parking refresh.
  t.mock.timers.tick(1501);
  const frame=live.snapshot(shift),inside=frame.parties.find(p=>p.id===id),now=frame.serverTime;
  const before=activity();
  const outside=streetPresence(db,visitor.id,{regionId,x:front.x,z:front.z,mode:"foot",parkingCheck:true},now);
  const street=live.streetDining(visitor.id,front.id,now);
  const view=street.parties.find(p=>p.id==="front-"+createHash("sha256").update(id).digest("hex").slice(0,14));
  assert.deepEqual(view.tables,inside.tables.map(({tableObjectId,seats})=>({tableObjectId,seats})));
  assert.equal(view.platesOnTable,4);
  assert.deepEqual(view.servedMeals,inside.servedMeals);
  assert.deepEqual(view.servedDrinks.map(Boolean),[true,false,true,false]);
  assert.deepEqual(view.servedDrinks,inside.servedDrinks);
  assert.ok(outside.guestParking.length);
  assert.deepEqual(outside.guestParking,frame.restaurant.guestParking);
  assert.deepEqual(activity(),before);
});

test("a public preview tracks a custom entrance, light level and live furnishings without joining a session",async t=>{
  const {db,live,player,visitor,places,activity}=setup(t);
  const owner=player("Lou");
  const id=foundRestaurant(db,reg,owner.account,{name:"Corner Lantern",regionId,finance:true}).id;
  const door=places(regionId).find(place=>place.id===id).entrance;
  const change=(x,y,edge,openingType)=>upsertWall(db,reg,owner.account,id,{x,y,edge,openingType,wallStyleId:"painted-plaster"});
  const initial=streetDiningRoom(db,reg,id);
  change(5,initial.layout.height-1,"south","door");
  change(Math.floor(door.x),Math.floor(door.y),door.edge,"window");
  const place=places(regionId).find(p=>p.id===id);
  assert.deepEqual({...place.entrance},{x:5.5,y:place.buildHeight-.5,edge:"south"});
  db.prepare("UPDATE restaurants SET light_level=1 WHERE id=?").run(id);
  const server=createHttpServer(db,reg,live);
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  const request=async(who=visitor.sessionToken,restaurant=id,status=200,encoding="gzip")=>{
    const res=await fetch("http://127.0.0.1:"+server.address().port+"/v1/restaurants/"+restaurant+"/front-room",{
      headers:{authorization:"Bearer "+who,"accept-encoding":encoding}});
    assert.equal(res.status,status);
    if(status===200&&encoding==="gzip")assert.equal(res.headers.get("content-encoding"),"gzip");
    return res.json();
  };
  try{
    const before=activity();
    await request("invalid",id,401);
    await request(visitor.sessionToken,"missing",404);
    const room=await request();
    assert.equal(room.restaurant.isNpc,false);
    assert.equal(room.lightLevel,1);
    assert.equal(JSON.stringify(room).includes(owner.id),false);
    assert.deepEqual(room,await request(owner.sessionToken,id,200,"identity"));
    matches(db,place,room);
    assert.deepEqual(activity(),before);
    const shift=live.openShift(id,owner.account).id;
    const prior=activity();
    const preview=await request();
    assert.deepEqual(activity(),prior);
    const work=live.snapshot(shift).layout;
    assert.deepEqual(preview.layout.lightSwitch,work.lightSwitch);
    assert.deepEqual(preview.layout.firstAid,work.firstAid);
    assert.deepEqual(preview.layout.objects,wire(work.objects));
    assert.equal(JSON.stringify(preview).includes(shift),false);
  }finally{server.close();}
});
