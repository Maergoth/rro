import assert from "node:assert/strict";
import test from "node:test";
import {mkdtempSync,rmSync} from "node:fs";
import {join} from "node:path";
import {tmpdir} from "node:os";
import {createDatabase} from "../dist/server/database.js";
import {loadContent} from "../dist/server/content.js";
import {signup} from "../dist/server/auth.js";
import {getCity,cityRestaurants,CITY_REVISION as revision} from "../dist/server/city-world.js";
import {cityCarGround,cityWater,streetParking,occupiedCurbs} from "../dist/server/city-ground.js";
import {cityPlayer,cityPresence,leaveCity} from "../dist/server/city-presence.js";
import {returnLocation} from "../dist/server/street-presence.js";
import {cityCourt,cityGuestParking} from "../dist/server/city-guest-parking.js";
import {requireSign} from "../dist/server/property-sign.js";
import {bodySize,vehicleAt,overlaps} from "../dist/server/vehicle-geometry.js";

const reg=loadContent(),regionId="us-gulf-coast",city=getCity(regionId);
const sku="stardust-finned-cruiser-00",otherSku="puddlejumper-city-car-00";
function world(t,file=false){
  const dir=file?mkdtempSync(join(tmpdir(),"city-presence-")):null;
  const path=dir?join(dir,"server.sqlite"):":memory:";
  const w={db:createDatabase(path,reg),time:10000000};
  t.after(()=>{
    if(w.db.isOpen)w.db.close();
    if(dir)rmSync(dir,{recursive:true,force:true,maxRetries:4});
  });
  const add=name=>signup(w.db,reg,{username:name+"cities",displayName:name,
    password:"CityWalk123",email:name+"@example.invalid"}).account.characterId;
  w.a=add("Fern");
  w.b=add("River");
  w.reopen=()=>{w.db.close();w.db=createDatabase(path,reg)};
  w.call=(id,data,session=id)=>cityPresence(w.db,id,session,{regionId,revision,action:"presence",...data},w.time);
  w.start=(id,data={},session=id)=>w.call(id,{action:"start",revision:undefined,...data},session);
  w.car=(id,model=sku)=>w.db.prepare("INSERT INTO personal_vehicles(character_id,sku,selected,paint_seed) VALUES(?,?,1,27)").run(id,model);
  w.tick=(ms=1000)=>w.time+=ms;
  w.board=(own,id=w.a)=>{
    w.tick(40000);
    w.call(id,exit(own));
    w.tick();
    w.call(id,driving(own));
  };
  return w;
}
function driving(car){
  return {...car,y:0,mode:"car",speed:0,paintSeed:17,damage:31};
}
function exit(car){
  const offset=bodySize(car.vehicle).width/2+.65;
  return {mode:"foot",x:car.x+Math.cos(car.yaw)*offset,y:0,z:car.z-Math.sin(car.yaw)*offset,yaw:car.yaw};
}
const park=car=>({...driving(car),action:"park",exit:exit(car)});

// Interpolate the public road. Ordinary signs are on the flat terrace,
// while country signs are on the verge well before the private drive.
function verge(city,[x,z]){
  const smooth=t=>t*t*(3-2*t),h=city.terrain.junctionCm;
  const u=Math.min(75,Math.max(0,x/160)),v=Math.min(56,Math.max(0,z/160));
  const ix=Math.min(74,Math.floor(u)),iz=Math.min(55,Math.floor(v));
  const i=ix+76*iz,s=smooth(u-ix),t=smooth(v-iz);
  return ((1-t)*(h[i]*(1-s)+h[i+1]*s)+t*(h[i+76]*(1-s)+h[i+77]*s))*.01;
}

test("all 13 surveyed cities have dry signs, a real street arrival, a legal first bay and a driveable coast road",t=>{
  const w=world(t);
  w.car(w.a);
  const regions=w.db.prepare("SELECT id FROM regions").all();
  assert.equal(regions.length,13);
  for(const {id} of regions){
    const c=getCity(id),{spawn,vehicle}=w.start(w.a,{regionId:id});
    assert.equal(vehicle.vehicle,sku);
    assert.equal(vehicle.paintSeed,27);
    assert.equal(vehicle.damage,0);
    const [x,z]=c.trip.access.path[0],[nx,nz]=c.trip.access.parkingNormal;
    assert.deepEqual([vehicle.x,vehicle.z],[x-nx*5.25,z-nz*5.25]);
    cityCarGround(c,vehicleAt(vehicle,sku),true);
    w.call(w.a,{regionId:id,...spawn});
    requireSign(w.db,w.a,w.a,id,c.trip.unit.lot,w.time);
    const {nodes,edges}=c.network;
    assert.ok(edges.length>1000&&edges.some(([i,j])=>nodes[i][0]!==nodes[j][0]&&nodes[i][1]!==nodes[j][1]));
    for(const lot of c.ordinary){
      const [sx,sz]=lot.sign;
      assert.ok(sx>=lot.x&&sx<=lot.x+lot.width&&sz>=lot.z&&sz<=lot.z+lot.depth,lot.id);
      assert.equal(cityWater(c,{x:sx,z:sz}),false,lot.id);
      const [ax,az]=lot.entrance;
      assert.ok(Math.abs(verge(c,[ax,az])-lot.padCm*.01)<=.064*Math.abs((lot.lateral?ax:az)-(lot.road-lot.facing*18))+.01,lot.id);
      assert.equal(cityWater(c,{x:ax,z:az}),false,lot.id);
    }
    for(const lot of [...c.lots,...c.belt.lots]){
      assert.equal(cityWater(c,{x:lot.sign[0],z:lot.sign[1]}),false,lot.id);
      assert.ok(Math.abs(verge(c,lot.sign)-lot.padCm*.01)<.60,lot.id);
    }
    const [[u,v],[endX,endZ]]=c.trip.route.slice(-2);
    const spur={x:(endX+u)/2,z:(endZ+v)/2,yaw:Math.atan2(endX-u,endZ-v)};
    assert.equal(cityWater(c,spur),false);
    assert.throws(()=>cityCarGround(c,vehicleAt(spur,sku),true),/driving lanes/);
    assert.equal(cityWater(c,{x:-641,z:0}),true);
    const outlet=c.belt.outlets[0];
    if(outlet){
      const m=(outlet.start+outlet.end)/2;
      const p={north:[m,-450],south:[m,9410],west:[-450,m],east:[12450,m]}[outlet.side];
      assert.equal(cityWater(c,{x:p[0],z:p[1]}),true,id);
    }
  }
});

test("a deed requires a live on-foot report from this login, city, revision, floor and sign",t=>{
  const w=world(t),unit=city.trip.unit;
  const sign=(session=w.a,site=unit)=>requireSign(w.db,w.a,session,site.region,site.lot,w.time);
  const {spawn,vehicle}=w.start(w.a);
  assert.equal(vehicle,null);
  assert.throws(()=>sign(),/For Sale/);
  w.call(w.a,spawn);
  sign();
  assert.throws(()=>sign(w.b),/For Sale/);
  assert.throws(()=>sign(w.a,city.lots[0]),/For Sale/);
  assert.throws(()=>sign(w.a,getCity("fr-idf").trip.unit),/For Sale/);
  assert.throws(()=>w.call(w.a,{...spawn,revision:"old"}),/layout changed/);
  assert.throws(()=>w.call(w.a,{...spawn,x:NaN}),/valid position/);
  assert.throws(()=>w.call(w.a,{...spawn,x:-642}),/land/);
  assert.throws(()=>w.call(w.a,{...spawn,x:spawn.x+150}),/position/);
  assert.throws(()=>w.call(w.a,{...spawn,mode:"car",vehicle:sku}),/selected car/);
  w.call(w.a,{...spawn,y:spawn.y+3.3});
  assert.throws(()=>sign(),/For Sale/);
  w.call(w.a,spawn);
  w.tick(8001);
  assert.throws(()=>sign(),/For Sale/);
  w.start(w.a,{},"next");
  assert.throws(()=>w.call(w.a,spawn),/Reopen/);
  w.call(w.a,spawn,"next");
  leaveCity(w.db,w.a,w.a);
  sign("next");
  leaveCity(w.db,w.a,"next");
  assert.equal(cityPlayer(w.db,w.a,w.time),undefined);
});

test("nearby players see actual outfits, the selected car or its driver, and no private profile or other city",t=>{
  const w=world(t);
  w.car(w.a);
  const {spawn,vehicle}=w.start(w.a);
  w.call(w.a,spawn);
  const peer=w.start(w.b);
  assert.equal(peer.parked[0].id,w.a);
  assert.equal(peer.players[0].name,"Fern");
  assert.ok(peer.players[0].look);
  for(const key of ["session","cash_cents","character_id","email","checkpoint"])assert.ok(!(key in peer.players[0]));
  assert.throws(()=>w.call(w.a,driving(vehicle)),/position/);
  w.tick(40000);
  assert.throws(()=>w.call(w.a,driving(vehicle)),/Walk up/);
  w.call(w.a,exit(vehicle));
  assert.throws(()=>w.call(w.a,{...driving(vehicle),vehicle:otherSku}),/selected car/);
  w.tick();
  w.call(w.a,driving(vehicle));
  const {players,parked}=w.call(w.b,exit(vehicle));
  assert.equal(parked.length,0);
  assert.equal(players.length,1);
  assert.equal(players[0].mode,"car");
  assert.equal(players[0].vehicle,sku);
  assert.equal(players[0].paintSeed,27);
  assert.equal(players[0].damage,0);
  w.tick(8001);
  assert.equal(w.call(w.b,exit(vehicle)).players.length,0);
  assert.equal(w.start(w.b,{regionId:"jp-kanto"}).parked.length,0);
});

test("two legal stops use distinct bays, reject body overlaps and lane edges, then save the exit and car together",t=>{
  const w=world(t,true);
  w.car(w.a);
  w.car(w.b,otherSku);
  const a=w.start(w.a).vehicle,b=w.start(w.b).vehicle;
  assert.ok(Math.abs(a.x-b.x)>3);
  w.board(a);
  assert.throws(()=>w.call(w.a,{...park(a),speed:3}),/Stop/);
  assert.throws(()=>w.call(w.a,{...park(a),exit:{...exit(a),x:100}}),/car door/);
  assert.throws(()=>w.call(w.a,park({...a,x:b.x,z:b.z})),/already parked/);
  w.tick(3000);
  const curb={...a,...streetParking(city,a,1)[0]};
  const lane={...curb,x:curb.x-.95*Math.cos(curb.yaw),z:curb.z+.95*Math.sin(curb.yaw)};
  assert.throws(()=>w.call(w.a,park({...curb,yaw:curb.yaw+Math.PI/2})),/driving lanes/);
  assert.throws(()=>w.call(w.a,park(lane)),/driving lanes/);
  assert.throws(()=>w.call(w.a,park({...lane,width:.1,length:.1})),/driving lanes/);
  assert.equal(cityPlayer(w.db,w.a,w.time).mode,"car");
  w.call(w.a,park(curb));
  assert.equal(cityPlayer(w.db,w.a,w.time).mode,"foot");
  const other=w.start(w.b);
  assert.equal(other.parked[0].x,curb.x);
  assert.equal(other.parked[0].z,curb.z);
  assert.equal(w.db.prepare("SELECT count(*) AS n FROM street_parking").get().n,0);
  w.reopen();
  assert.deepEqual(returnLocation(w.db,w.a),{kind:"city",regionId,siteId:""});
  const fresh=w.start(w.a);
  assert.equal(fresh.spawn.z,exit(curb).z);
  assert.equal(fresh.vehicle.z,curb.z);
  assert.equal(fresh.vehicle.paintSeed,27);
  w.db.exec("UPDATE city_parking SET revision='earlier';UPDATE city_returns SET revision='earlier'");
  assert.deepEqual(returnLocation(w.db,w.a),{});
  const reset=w.start(w.a);
  assert.equal(reset.vehicle.z,a.z);
  assert.notEqual(reset.spawn.z,fresh.spawn.z);
  assert.equal(reset.parked.length,0);
});

test("late footsteps and an old exit cannot displace a return to the same street",t=>{
  const w=world(t),{spawn}=w.start(w.a,{journey:"first"});
  w.call(w.a,{...spawn,journey:"first"});
  w.tick();
  const next=w.start(w.a,{journey:"second"}).spawn;
  w.call(w.a,{...next,journey:"second"});
  w.call(w.a,{action:"leave",journey:"first"});
  assert.throws(()=>w.call(w.a,{...spawn,journey:"first"}),/Reopen/);
  assert.throws(()=>w.call(w.a,spawn),/Reopen/);
  w.call(w.a,{...next,journey:"second"});
  w.call(w.a,{action:"leave",journey:"second"});
  assert.throws(()=>w.call(w.a,{...next,journey:"second"}),/Reopen/);
});

test("walk checkpoints survive logout, stay in their region and never overwrite compact district returns",t=>{
  const w=world(t),{spawn}=w.start(w.a);
  w.call(w.a,spawn);
  w.tick();
  w.call(w.a,{...spawn,x:spawn.x+4,y:spawn.y+2});
  w.call(w.a,{action:"leave"});
  const elsewhere=w.start(w.a,{regionId:"jp-kanto"});
  assert.notEqual(elsewhere.spawn.x,spawn.x+4);
  const back=w.start(w.a);
  assert.equal(back.spawn.x,spawn.x+4);
  assert.equal(back.spawn.y,spawn.y+2);
  assert.equal(w.db.prepare("SELECT count(*) AS n FROM district_returns").get().n,0);
});

test("restaurant return uses the surveyed sidewalk only after this character leaves the matching shift",t=>{
  const w=world(t);
  const [main,other]=cityRestaurants(w.db,regionId);
  const restaurantId=other.restaurantId;
  const sign=w.start(w.a).spawn;
  w.call(w.a,sign);
  const initial={...sign,ground:false};
  assert.deepEqual(w.start(w.a,{restaurantId,x:1,y:2,z:3}).spawn,initial);
  w.db.prepare(`INSERT INTO service_shifts(id,restaurant_id,state,opened_at,closes_at)
    VALUES('evening',?,'open',?,?)`).run(restaurantId,w.time-90000,w.time+90000);
  w.db.prepare(`INSERT INTO shift_presences(service_shift_id,character_id,kind,joined_at,last_seen_at)
    VALUES('evening',?,'guest',?,?)`).run(w.a,w.time-60000,w.time-1000);
  assert.equal(returnLocation(w.db,w.a).kind,"restaurant");
  assert.equal(returnLocation(w.db,w.a).city,true);
  assert.deepEqual(w.start(w.a,{restaurantId}).spawn,initial);
  w.db.prepare("UPDATE shift_presences SET left_at=? WHERE service_shift_id='evening'").run(w.time);
  assert.equal(returnLocation(w.db,w.a).kind,"city");
  assert.deepEqual(w.start(w.b,{restaurantId}).spawn,sign);
  assert.deepEqual(w.start(w.a,{restaurantId:main.restaurantId}).spawn,initial);
  const doorstep=w.start(w.a,{restaurantId}).spawn;
  assert.deepEqual([doorstep.x,doorstep.z],other.access.path.at(-1));
  assert.equal(doorstep.ground,true);
  assert.equal(cityWater(city,doorstep),false);
  w.tick(120001);
  assert.deepEqual(w.start(w.a,{restaurantId}).spawn,initial);
  w.db.prepare("INSERT OR REPLACE INTO district_returns(character_id,kind,region_id) VALUES(?,'street',?)").run(w.a,regionId);
  assert.equal(returnLocation(w.db,w.a).kind,"street");
  w.call(w.a,initial);
  assert.equal(returnLocation(w.db,w.a).kind,"city");
  w.db.prepare("UPDATE district_returns SET kind='street' WHERE character_id=?").run(w.a);
  assert.equal(returnLocation(w.db,w.a).kind,"street");
});

test("only the deed holder can arrive at the manor and park inside the garage",t=>{
  const w=world(t),site=city.lots.find(l=>l.model==="manor");
  w.car(w.a);
  const {vehicle}=w.start(w.a);
  w.board(vehicle);
  w.tick(450000);
  const bay={...vehicle,x:site.centerX+(site.centerX%40<20?-2:2),z:site.centerZ-site.facing*5,yaw:0};
  assert.throws(()=>w.call(w.a,park(bay)),/own garage/);
  w.db.prepare(`INSERT INTO player_housing(character_id,region_id,listing_id,tenure,layout_json)
    VALUES(?,?,'manor','own','{}')`).run(w.a,regionId);
  w.db.prepare(`INSERT INTO residential_sites(character_id,region_id,area,lot,site_id)
    VALUES(?,?,?,?,?)`).run(w.a,regionId,site.area,site.lot,site.id);
  assert.throws(()=>w.call(w.a,park({...bay,yaw:Math.PI/2})),/garage walls/);
  w.call(w.a,park(bay));
  assert.equal(w.start(w.a).vehicle.x,bay.x);
  const arrival=w.start(w.a,{home:true}).spawn;
  w.call(w.a,arrival);
  requireSign(w.db,w.a,w.a,regionId,site.lot,w.time);
  const stranger=w.start(w.b,{home:true,lot:site.lot}).spawn;
  w.call(w.b,stranger);
  assert.throws(()=>requireSign(w.db,w.b,w.b,regionId,site.lot,w.time),/For Sale/);
});

test("a departed driver does not reserve a vacated bay or overlap its new occupant on disconnect",t=>{
  const w=world(t);
  w.car(w.a);
  w.car(w.b);
  const car=w.start(w.a).vehicle;
  w.board(car);
  w.tick(3000);
  const [x,z]=city.trip.access.driveway;
  w.call(w.a,driving({...car,x,z}));
  const second=w.start(w.b).vehicle;
  assert.equal(second.x,car.x);
  assert.equal(second.z,car.z);
  leaveCity(w.db,w.a);
  const first=w.start(w.a).vehicle;
  assert.notEqual(first.x,second.x);
});

test("custom garage follows the saved half-metre grid, its facing, owner and opening on both sides of town",t=>{
  for(const side of [-1,1]){
    const w=world(t),site=city.ordinary.find(l=>l.model==="plot"&&l.width>=35&&l.facing===side);
    const layout={buildSite:true,width:site.width*2,height:site.depth*2,garage:{x:12,y:36}};
    const install=(id)=>{
      w.db.prepare(`INSERT INTO player_housing(character_id,region_id,listing_id,tenure,layout_json)
        VALUES(?,?,'plot','own',?)`).run(id,regionId,JSON.stringify(layout));
      w.db.prepare(`INSERT INTO residential_sites(character_id,region_id,area,lot,site_id)
        VALUES(?,?,?,?,?)`).run(id,regionId,site.area,site.lot,site.id);
    };
    w.car(w.a);
    const {vehicle}=w.start(w.a);
    install(w.b);
    w.board(vehicle);
    w.tick(450000);
    const old={...vehicle,x:site.centerX+(site.centerX%40<20?3:-3)-6*side,z:site.centerZ+5*side,yaw:0};
    const bay={...vehicle,x:site.centerX+(8-site.width*.5)*side,z:site.centerZ+(14.5-site.depth*.5)*side,yaw:0};
    assert.throws(()=>w.call(w.a,park(bay)),/own garage/);
    w.call(w.a,park(old));
    w.board(old);
    w.tick(450000);
    w.db.prepare("DELETE FROM player_housing WHERE character_id=?").run(w.b);
    install(w.a);
    assert.throws(()=>w.call(w.a,park({...bay,yaw:Math.PI/2})),/garage walls/);
    assert.throws(()=>w.call(w.a,park({...bay,x:bay.x+.8})),/garage walls/);
    assert.throws(()=>w.call(w.a,park({...bay,z:bay.z-side})),/garage walls/);
    w.call(w.a,park(bay));
    assert.equal(w.start(w.a).vehicle.x,bay.x);
    w.db.prepare("DELETE FROM player_housing WHERE character_id=?").run(w.a);
    install(w.b);
    assert.notEqual(w.start(w.a).vehicle.x,bay.x);
  }
});

test("automatic curb parking leaves restaurant driveway throats and crosswalks clear",t=>{
  const w=world(t);
  let tested=0;
  for(const {id} of w.db.prepare("SELECT id FROM regions").all()){
    const c=getCity(id);
    for(const {access} of c.venues){
      const [x,z]=access.path.at(-1);
      const [u,v]=access.path[0],[a,b]=access.driveway;
      const cut={x:(u+a)/2,z:(v+b)/2,width:5.6,length:Math.hypot(a-u,b-v),yaw:Math.atan2(a-u,b-v)};
      for(const spot of streetParking(c,{x,z},1,42)){
        assert.ok(!overlaps(vehicleAt(spot,otherSku),cut),id+" blocked entrance");
        tested++;
      }
    }
  }
  assert.ok(tested>650);
  const road={network:{nodes:[[0,0],[80,0]],edges:[[0,1,1,0,0]],water:[]},facilities:[],venues:[],pads:[]};
  const spaces=streetParking(road,{x:40,z:6},1);
  assert.ok(spaces.length&&spaces.every(s=>Math.abs(s.x-40)>=4.8));
});

test("new diners park around a live driver and can use the bay they just left",t=>{
  const w=world(t);
  w.car(w.a);
  const own=w.start(w.a).vehicle;
  const venue=cityRestaurants(w.db,regionId).find(v=>v.venue.cell===city.trip.venue.cell);
  const moved={...own,...cityCourt(venue)[0]};
  w.board(own);
  w.tick();
  w.call(w.a,driving(moved));
  w.db.prepare(`INSERT INTO service_shifts(id,restaurant_id,state,opened_at,closes_at)
    VALUES('rush',?,'open',?,?)`).run(venue.restaurantId,w.time-90000,w.time+90000);
  const add=w.db.prepare(`INSERT INTO parties(id,service_shift_id,party_kind,size,state,service_phase,created_at)
    VALUES(?,'rush','npc',3,'dining','eating',?)`);
  for(let i=0;i<40;i++)add.run("arriving"+i,w.time+i);
  w.tick();
  const stops=cityGuestParking(w.db,regionId,venue.restaurantId,moved,w.time);
  assert.ok(stops.some(p=>p.x===own.x&&p.z===own.z));
  assert.ok(!stops.some(p=>overlaps(vehicleAt(p,p.vehicle),vehicleAt(moved,sku))));
});

test("diners occupy real public bays and curb space, stay put across views and release spaces on departure",t=>{
  const w=world(t);
  w.car(w.a);
  const own=w.start(w.a).vehicle;
  const venue=cityRestaurants(w.db,regionId).find(v=>v.venue.cell===city.trip.venue.cell);
  const [x,z]=venue.access.path.at(-1);
  const seen=(p={x,z})=>cityGuestParking(w.db,regionId,venue.restaurantId,p,w.time);
  w.db.prepare(`INSERT INTO service_shifts(id,restaurant_id,state,opened_at,closes_at)
    VALUES('lunch',?,'open',?,?)`).run(venue.restaurantId,w.time-90000,w.time+90000);
  const add=w.db.prepare(`INSERT INTO parties(id,service_shift_id,party_kind,size,state,service_phase,created_at,guest_character_id)
    VALUES(?,'lunch',?,3,?,'eating',?,?)`);
  add.run("player","player","dining",w.time,w.a);
  add.run("walked","npc","walked-out",w.time,null);
  w.tick();
  assert.deepEqual(seen(),[]);
  for(let i=0;i<24;i++)add.run("diner"+i,"npc","dining",w.time+i,null);
  w.tick();
  const first=seen();
  assert.deepEqual(first,seen({x:x+10,z:z+3}));
  assert.deepEqual(first,cityGuestParking(w.db,regionId,undefined,{x,z},w.time));
  assert.deepEqual(seen({x:x+250,z}),[]);
  assert.ok(first.length>5 && first.length<=24);
  const bays=cityCourt(venue);
  assert.equal(first.filter(p=>bays.some(b=>b.x===p.x&&b.z===p.z)).length,5);
  const curb=streetParking(city,{x,z},1,65,true,occupiedCurbs(w.db,city));
  const pad=city.pads[venue.venue.cell],street=pad.entrance[1];
  for(const p of first.filter(p=>!bays.some(b=>b.x===p.x&&b.z===p.z))){
    const towards=(pad.z+pad.depth/2-street)*Math.cos(p.yaw)>0;
    assert.ok(!towards||Math.abs(p.z-street)>25||p.x<pad.x-3||p.x>pad.x+pad.width+3,"guest blocked occupied restaurant");
  }
  assert.equal(first.filter(p=>curb.some(b=>p.x===b.x&&p.z===b.z&&p.yaw===b.yaw)).length,first.length-5);
  const occupying=[vehicleAt(own,own.vehicle)];
  for(const p of first){
    assert.ok(p.id.endsWith("/park")&&p.paintSeed>0);
    const body=vehicleAt(p,p.vehicle);
    cityCarGround(city,body,true);
    assert.ok(!occupying.some(other=>overlaps(body,other)));
    occupying.push(body);
  }
  w.board(own);
  const taken=first[0];
  w.tick(5000);
  assert.throws(()=>w.call(w.a,park({...own,x:taken.x,z:taken.z,yaw:taken.yaw})),/already parked/);
  w.db.prepare("UPDATE parties SET departed_at=? WHERE id='diner0'").run(w.time);
  w.tick();
  const after=seen();
  for(const p of first){
    const stayed=after.find(q=>q.id===p.id);
    if(stayed)assert.deepEqual(stayed,p);
  }
  w.db.prepare("UPDATE parties SET departed_at=? WHERE service_shift_id='lunch'").run(w.time);
  w.tick();
  assert.deepEqual(seen(),[]);
  w.call(w.a,park({...own,x:taken.x,z:taken.z,yaw:taken.yaw}));
});


test("only a moving driver loses mental health once per pedestrian, with reactions visible nearby",t=>{
  const w=world(t,true);
  w.car(w.a);
  const car=w.start(w.a).vehicle;
  w.start(w.b);
  w.board(car);
  w.tick(40000);
  w.call(w.b,{...exit(car),x:car.x+8});
  const dx=-Math.sin(car.yaw),dz=-Math.cos(car.yaw);
  const event={walker:"porch/visit",seq:1,dx,dz,x:car.x+dx*2,z:car.z+dz*2,speed:9};
  const read=()=>w.db.prepare("SELECT body,focus FROM character_vitals WHERE character_id=?").get(w.a);
  const before=read();
  const drive={...driving(car),x:car.x+dx,z:car.z+dz,speed:9,streetEvents:[event]};
  w.tick(200);
  assert.equal(w.call(w.a,drive).streetAck[0].cost,7);
  assert.equal(read().focus,(before?.focus??100)-7);
  assert.equal(read().body,before?.body??100);
  const again=w.call(w.a,drive);
  assert.equal(again.streetAck[0].cost,7);
  const other=w.call(w.b,{...exit(car),x:car.x+8,streetEvents:[event]});
  assert.equal(other.streetAck[0].cost,0);
  assert.equal(other.players.find(p=>p.id===w.a).streetEvents.length,1);
  w.tick(250);
  const more=w.call(w.a,{...drive,x:car.x+dx*2,z:car.z+dz*2,streetEvents:[
    {...event,seq:2},{...event,seq:3,x:car.x+50,walker:"distant"},{...event,seq:4,speed:99,walker:"fast"}]});
  assert.deepEqual(more.streetAck.map(a=>a.cost),[0,0,0]);
  assert.equal(read().focus,(before?.focus??100)-7);
  w.tick(3200);
  const viewer={...exit(car),x:car.x+8};
  const wave={...event,seq:2,x:viewer.x-1,z:viewer.z,speed:0};
  assert.equal(w.call(w.b,{...viewer,streetEvents:[wave]}).players.find(p=>p.id===w.a).streetEvents,undefined);
  assert.equal(w.call(w.a,{...drive,streetEvents:[]}).players.find(p=>p.id===w.b).streetEvents[0].speed,0);
  w.reopen();
  assert.equal(read().focus,(before?.focus??100)-7);
});

test("regional impacts and verified open water recover the driver and owned car exactly once",t=>{
  const w=world(t,true);
  w.car(w.a);
  const car=w.start(w.a).vehicle;
  const incident=(pose,speed,flood,incidentId)=>cityPresence(w.db,w.a,w.a,{
    ...driving(pose),action:"incident",regionId,revision,speed,flood,incidentId
  },w.time,reg);
  assert.throws(()=>incident(car,12,true,"a"),/driver/);
  w.board(car);
  assert.throws(()=>incident(car,12,true,"b"),/bank/);
  const dent=incident(car,9,false,"c");
  assert.ok(dent.repair.damage>0&&dent.repair.damage<100);
  assert.deepEqual(incident(car,9,false,"c").repair,dent.repair);
  assert.equal(cityPlayer(w.db,w.a,w.time).mode,"car");
  w.tick(550000);
  const [a,b]=city.trip.route.slice(-2),dx=Math.sign(b[0]-a[0]),dz=Math.sign(b[1]-a[1]);
  const d=40-bodySize(sku).length/2-.08;
  const edge={...car,x:b[0]+dx*d,z:b[1]+dz*d,yaw:Math.atan2(-dx,-dz)};
  w.call(w.a,{...driving(edge),speed:12});
  assert.throws(()=>incident(edge,3,true,"d"),/bank/);
  assert.throws(()=>incident(edge,-9,true,"e"),/bank/);
  const tow=incident(edge,12,true,"f");
  assert.equal(tow.repair.damage,100);
  const {parking,spawn}=tow.recovery;
  assert.equal(cityPlayer(w.db,w.a,w.time).mode,"foot");
  cityCarGround(city,vehicleAt(parking,sku),true);
  assert.equal(cityWater(city,spawn),false);
  assert.deepEqual(incident(edge,12,true,"f").recovery,tow.recovery);
  w.reopen();
  const resumed=w.start(w.a);
  assert.equal(resumed.vehicle.x,parking.x);
  assert.equal(resumed.vehicle.z,parking.z);
  assert.equal(resumed.vehicle.damage,100);
  assert.equal(resumed.spawn.x,spawn.x);
  assert.equal(resumed.spawn.z,spawn.z);
});
