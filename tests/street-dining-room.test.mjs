import test from "node:test";
import assert from "node:assert/strict";
import {once} from "node:events";
import {createDatabase} from "../dist/server/database.js";
import {createHttpServer} from "../dist/server/http-server.js";
import {loadContent} from "../dist/server/content.js";
import {LiveService} from "../dist/server/live-service.js";
import {signup} from "../dist/server/auth.js";
import {train} from "../dist/server/training.js";
import {buyStartingCar} from "../dist/server/starting-car.js";
import {commute} from "../dist/server/commute.js";
import {streetPresence} from "../dist/server/street-presence.js";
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

test("only nearby walkers see the bounded public floor without ticking or joining service",t=>{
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
  assert.equal(look({x:front.x+(front.x>40?-33:33)}),undefined);
  assert.equal(look({watch:true}),undefined);
  assert.equal(look({mode:"bike"}),undefined);
  const visible=look();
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
  for(const party of visible.parties)assert.ok(Object.keys(party).every(key=>["id","size","state","tableObjectId","servicePhase","platesOnTable","servedMeals","servedDrinks"].includes(key)));
  for(const key of [diner.id,...frame.parties.map(p=>p.id),...frame.dutySlots.map(s=>s.id)])
    assert.ok(!JSON.stringify(visible).includes(key));
  assert.deepEqual(look(),visible);
  assert.equal(live.streetDining(visitor.id,front.id,now+6000),undefined);
  assert.deepEqual(activity(),before);
  db.prepare("UPDATE service_shifts SET manual_close=1,door_locked=1 WHERE id=?").run(shift);
  assert.equal(look().accepting,false);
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
