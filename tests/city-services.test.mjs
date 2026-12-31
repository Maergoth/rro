import assert from "node:assert/strict";
import test from "node:test";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {signup} from "../dist/server/auth.js";
import {train} from "../dist/server/training.js";
import {cityDealers,cityServices,cityDeck,cityFishing,cityPiers} from "../dist/server/city-services.js";
import {garage} from "../dist/server/supplier.js";
import {fishing,nearbyChests} from "../dist/server/fishing.js";
import {newFight,fightStep,tickMs} from "../dist/server/fishing-fight.js";
import {getCity} from "../dist/server/city-world.js";
import {districtUtilities} from "../dist/server/district-lots.js";
import {cityCarGround,cityWater,streetParking} from "../dist/server/city-ground.js";
import {cityPresence,cityPlayer,bringCityCar,leaveCity} from "../dist/server/city-presence.js";
import {LocalPlayers} from "../dist/server/local-players.js";
import {handles} from "../dist/server/forecourt.js";
import {ensureCityPresence,readCar,saveCar,saveReturn} from "../dist/server/city-presence-store.js";
import {healthCare} from "../dist/server/health-care.js";
import {ensureResidence,chooseStartingHome,housing,housingCheckout} from "../dist/server/housing.js";
import {DOCTOR_CENTS,spend} from "../dist/server/vitals.js";
import {energyShop} from "../dist/server/energy-shop.js";
import {pumpPrice} from "../dist/server/vehicle-energy.js";
import {servicePort,vehicleAt} from "../dist/server/vehicle-geometry.js";

const reg=loadContent(),regionId="us-pacific-northwest",city=getCity(regionId);
const gas="boardwalk-surf-wagon-00",ev="comet-electric-fastback-00";

test("automatic parking leaves the service-side curb open on a sloping street",()=>{
  for(const sign of [-1,1]){
    const network={nodes:[[40,85],[190,115]],edges:[[0,1,1,0]],water:[]};
    if(sign<0)network.nodes.reverse();
    const survey={network,venues:[],pads:[],facilities:[{x:115,z:125,entrance:[115,100]}]};
    const entrance={x:115,z:100};
    const near=streetParking(survey,{x:115,z:106},1);
    const far=streetParking(survey,{x:115,z:94},1);
    const distance=p=>Math.hypot(p.x-entrance.x,p.z-entrance.z);
    assert.ok(near.length>0 && near.every(p=>distance(p)>27));
    assert.ok(far.some(p=>distance(p)<16));
  }
});

function fixture(t,sku=gas){
  const db=createDatabase(":memory:",reg);
  ensureCityPresence(db);
  t.after(()=>db.close());
  const now=Date.now();
  function actor(username){
    const id=signup(db,reg,{username,password:"WalkByCar123",email:username+"@example.invalid",displayName:username}).account.characterId;
    db.prepare("UPDATE characters SET home_region_id=?,cash_cents=20000 WHERE id=?").run(regionId,id);
    return id;
  }
  const id=actor("Cardinal"),other=actor("Patron");
  db.prepare("INSERT INTO personal_vehicles(character_id,sku,selected) VALUES(?,?,1)").run(id,sku);
  const stop=cityServices(db,regionId),clinic=stop.find(s=>s.kind==="clinic"),relay=stop.find(s=>s.kind==="fuel");
  const call=(who,data,ms=0)=>cityPresence(db,who,who,{action:"presence",regionId,revision:city.revision,...data},now+ms);
  function arrive(who,s,x,z){
    saveReturn(db).run(who,regionId,city.revision,x,s.level,z,Math.PI);
    const {spawn}=call(who,{action:"start"});
    return call(who,spawn);
  }
  const cash=()=>db.prepare("SELECT cash_cents FROM characters WHERE id=?").get(id).cash_cents;
  return {db,now,id,other,clinic,relay,call,arrive,cash};
}

test("all service addresses sit on reserved land along a street with clear access for the vehicle",t=>{
  const {db,id}=fixture(t);
  const regions=db.prepare("SELECT id FROM regions").all();
  assert.equal(regions.length,13);
  for(const {id:regionId} of regions){
    const city=getCity(regionId),places=cityServices(db,regionId);
    assert.equal(places.filter(s=>s.kind==="clinic").length,3);
    assert.equal(places.filter(s=>s.kind==="fuel").length,5);
    assert.equal(new Set(places.map(p=>[p.x,p.z].join())).size,8);
    const shops=cityDealers(db,regionId);
    assert.equal(shops.length,5);
    const capacity=Number(db.prepare("SELECT capacity FROM regions WHERE id=?").get(regionId).capacity);
    const directory=new Map(districtUtilities(db,regionId,capacity).sites.map(site=>[site.id,site.address]));
    for(const p of [...shops,...places,...cityPiers(city)])assert.equal(directory.get(p.id),p.address,regionId+" "+p.id);
    for(const p of shops){
      const pad=city.pads.find(s=>p.x>=s.x&&p.x<s.x+s.width&&p.z>=s.z&&p.z<s.z+s.depth);
      assert.ok(pad && pad.padCm===Math.round(p.level*100),regionId+" "+p.name+" reserved");
      assert.throws(()=>cityCarGround(city,vehicleAt({x:p.entrance[0],z:p.entrance[1],yaw:0},gas),true),/driving lanes/);
      for(const dx of [-24,0,24])for(const dz of [-6,0,26])
        assert.equal(cityWater(city,{x:p.x+dx,z:p.z+dz}),false);
      for(const side of [-1,1])for(let n=0;n<4;n++){
        const bay={x:p.x+18*side,z:p.z-3+3.5*n,yaw:-side*Math.PI*.5};
        cityCarGround(city,vehicleAt(bay,gas),true);
      }
    }
    for(const p of places){
      const pad=city.pads.find(s=>p.x>=s.x&&p.x<s.x+s.width&&p.z>=s.z&&p.z<s.z+s.depth);
      assert.ok(pad && pad.padCm===Math.round(p.level*100),regionId+" "+p.name+" reserved");
      assert.throws(()=>cityCarGround(city,vehicleAt({x:p.entrance[0],z:p.entrance[1],yaw:0},gas),true),/driving lanes/);
      for(const dx of [-14,0,14])for(const dz of [-4,0,24])
        assert.equal(cityWater(city,{x:p.x+dx,z:p.z+dz}),false);
      for(const side of [-1,1]){
        const bay={x:p.x+10.85*side,z:p.z+13.2,yaw:-side*Math.PI*.5};
        cityCarGround(city,vehicleAt(bay,gas),true);
        if(p.kind==="fuel")cityCarGround(city,vehicleAt({x:p.x+3.7*side,z:p.z,yaw:0},ev),true);
      }
    }
    // The first car at a new listing belongs on that street. A later
    // visit to a different address must not teleport it.
    const lot=city.ordinary.at(-1),[x,z]=lot.sign;
    saveReturn(db).run(id,regionId,city.revision,x,lot.padCm*.01,z,0);
    const {vehicle}=cityPresence(db,id,id,{regionId,action:"start",home:true});
    // The curb may run diagonally past a deep setback. Bound the
    // walk by that actual setback plus one car length at either end.
    const setback=Math.hypot(lot.entrance[0]-x,lot.entrance[1]-z);
    assert.ok(Math.hypot(vehicle.x-x,vehicle.z-z)<setback+12,regionId);
    cityCarGround(city,vehicleAt(vehicle,gas),true);
    saveReturn(db).run(id,regionId,city.revision,places[0].x,places[0].level,places[0].z,0);
    assert.deepEqual(cityPresence(db,id,id,{regionId,action:"start",home:true}).vehicle,vehicle);
  }
});

function deck(s,d,across=0){
  return {x:s.x+d*s.dx+across*s.dz,z:s.z+d*s.dz-across*s.dx,y:s.level,yaw:Math.atan2(-s.dx,-s.dz),mode:"foot"};
}

test("dealer sale needs this display and session, hands over a real car, and skips occupied spaces",t=>{
  const {db,id,now,other,arrive,call,cash}=fixture(t);
  db.prepare("UPDATE characters SET cash_cents=9000000 WHERE id=?").run(id);
  const store=cityDealers(db,regionId)[0];
  const transact=(action,body={},session=id)=>garage(db,reg,{characterId:id},
    {action,pickupRegion:regionId,pickupShop:store.id,city:true,...body},now,session);
  const {x,z,level:y}=store;
  saveCar(db).run(id,gas,regionId,city.revision,x-18,z+4,Math.PI*.5);
  db.prepare("INSERT INTO personal_vehicles(character_id,sku,selected) VALUES(?,?,1)").run(other,ev);
  saveCar(db).run(other,ev,regionId,city.revision,x-18,z-3,Math.PI*.5);
  const stock=transact("view");
  const first=reg.supplies.filter(p=>p.bay==="personal").sort((a,b)=>a.variants[0].priceCents-b.variants[0].priceCents)[0];
  const quote=stock.offers.find(o=>first.variants.some(v=>v.key===o.sku));
  const payment={...quote,revision:stock.revision,financing:"cash"};
  const before=cash();
  assert.throws(()=>transact("buy",payment),/person/);
  arrive(id,store,x,z);
  assert.throws(()=>transact("buy",payment),/display/);
  const foot={x:x+3.8,z:z-.68,y,mode:"foot",yaw:-Math.PI*.5};
  call(id,foot);
  assert.throws(()=>transact("buy",payment,"other"),/person/);
  assert.throws(()=>transact("buy",{...payment,revision:stock.revision-1}),/selection/);
  assert.equal(cash(),before);
  const bought=transact("buy",payment);
  assert.equal(cash(),before-quote.priceCents);
  assert.equal(bought.pickup.x,x+18);
  assert.equal(bought.energy.sku,quote.sku);
  assert.equal(readCar(db).get(id,quote.sku,regionId,city.revision).x,bought.pickup.x);
  assert.throws(()=>transact("buy",payment),/Already/);
  const back=transact("select",{sku:gas});
  assert.equal(back.energy.sku,gas);
  assert.equal(cash(),before-quote.priceCents);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM street_parking").get().n,0);
});

test("dealer lift rejects pedestrian, moving and replayed service requests without relocating the car",t=>{
  const {db,id,now,arrive,call,cash}=fixture(t);
  const store=cityDealers(db,regionId)[1];
  const x=store.x,z=store.z+18.5;
  db.prepare("INSERT INTO vehicle_contracts(character_id,sku,price,damage,last_impact) VALUES(?,?,?,?,?)")
    .run(id,gas,200000,10,now-5000);
  saveCar(db).run(id,gas,regionId,city.revision,x,z,Math.PI);
  arrive(id,store,x+1.7,z);
  const quote=garage(db,reg,{characterId:id},{action:"view"},now,id).items[0];
  const order=()=>garage(db,reg,{characterId:id},{action:"service",city:true,sku:gas,pickupRegion:regionId,
    pickupShop:store.id,repairCents:quote.repairCents,repairAt:quote.repairAt},now,id);
  const before=cash();
  assert.throws(order,/lift/);
  const driver={mode:"car",x,z,y:store.level,yaw:Math.PI,vehicle:gas};
  call(id,{...driver,speed:1});
  assert.throws(order,/lift/);
  call(id,{...driver,speed:0});
  assert.equal(order().items[0].damage,0);
  assert.throws(order,/quote/);
  assert.equal(cash(),before-quote.repairCents);
  assert.equal(readCar(db).get(id,gas,regionId,city.revision).z,z);
});

test("regional display car is shared, can be returned only at its lot and leaves ownership untouched on disconnect",t=>{
  const {db,id,other,now,arrive,cash}=fixture(t);
  const shop=cityDealers(db,regionId)[0],{x,z,level:y}=shop;
  saveCar(db).run(id,gas,regionId,city.revision,x-18,z+4,Math.PI*.5);
  const before=cash();
  const stock=garage(db,reg,{characterId:id},{action:"view"},now,id);
  const first=reg.supplies.filter(p=>p.bay==="personal").sort((a,b)=>a.variants[0].priceCents-b.variants[0].priceCents)[0];
  const {sku}=stock.offers.find(o=>first.variants.some(v=>v.key===o.sku));
  const request={action:"trial",pickupShop:shop.id,sku,delivery:stock.revision,keyToken:"take1"};
  const call=(actor,data,ms=0,session=actor)=>cityPresence(db,actor,session,
    {action:"presence",regionId,revision:city.revision,...data},now+ms,reg);
  const foot={mode:"foot",x:x+3.8,z:z-.68,y,yaw:-Math.PI*.5};
  arrive(id,shop,x,z);
  assert.throws(()=>call(id,request),/display car/);
  call(id,foot);
  arrive(other,shop,foot.x,foot.z);
  assert.throws(()=>call(id,request,0,"other"),/Reopen/);
  assert.throws(()=>call(id,{...request,delivery:stock.revision-1}),/delivery/);
  const {display}=call(id,request);
  assert.deepEqual(call(id,request).display,display);
  assert.equal(display.vehicle,sku);
  assert.equal(display.trial.bay,0);
  const car={x:display.x,z:display.z,y,yaw:display.yaw,mode:"car",vehicle:sku,speed:0};
  const view=call(other,foot);
  assert.deepEqual(view.players.find(a=>a.id===id).display,{shop:shop.id,bay:0});
  assert.equal(view.parked.find(a=>a.id===id).x,x-18);
  assert.throws(()=>call(id,{...car,action:"park"}),/Return the display/);
  assert.throws(()=>call(id,{...car,odometer:{meters:1}}),/Return the display/);
  assert.throws(()=>call(id,{...car,vehicle:"other"}),/Return the display/);
  assert.throws(()=>call(id,{...car,action:"returnTrial",speed:1}),/Stop inside/);
  assert.throws(()=>call(id,{...car,action:"returnTrial",exit:foot}),/beside the door/);
  call(id,{...car,x:x-1,speed:6},1000);
  assert.throws(()=>call(other,request,1000),/test drive/);
  assert.throws(()=>call(id,{...car,x:x-18,action:"returnTrial"},2000),/original dealership/);
  const exit={x:car.x,y,z:car.z+1.65,yaw:0};
  const back={...car,action:"returnTrial",exit,keyToken:"back1"};
  call(id,back,3000);
  call(id,back,3000);
  assert.equal(call(other,foot,3000).players.find(a=>a.id===id).mode,"foot");
  call(id,request,3000);
  call(id,{...car,x:x-2,speed:3},4000);
  const resumed=call(id,{action:"start"},4100,"newSession");
  assert.equal(resumed.spawn.mode,"foot");
  assert.equal(resumed.spawn.x,exit.x);
  assert.equal(resumed.vehicle.vehicle,gas);
  assert.equal(resumed.vehicle.x,x-18);
  assert.equal(cash(),before);
  assert.equal(call(other,request,4300).display.vehicle,sku);
});

test("every region has a dry approach, a real over-water deck and a reachable, short-range rail",t=>{
  const {db}=fixture(t);
  for(const {id} of db.prepare("SELECT id FROM regions").all()){
    const coast=getCity(id),piers=cityPiers(coast);
    assert.equal(piers.length,3);
    for(const s of piers){
      const p=deck(s,31.4);
      for(const d of [-5,0,9,21])for(const side of [-12,0,12]){
        assert.ok(!cityWater(coast,deck(s,d,side)),id+" "+s.name+" dry access "+d+" "+side);
      }
      assert.ok(cityWater(coast,p),id+" open water");
      assert.equal(cityDeck(coast,p),s);
      assert.ok(cityFishing(coast,p).water);
      for(const off of [deck(s,30.9),deck(s,32.2),deck(s,31.4,3.1),{...p,yaw:p.yaw+Math.PI},{...p,y:p.y+1}]){
        assert.ok(!cityFishing(coast,off).water);
      }
      assert.equal(cityFishing(coast,deck(s,0,-4.6)).shop,s.pier===0);
    }
  }
});

test("a city angler buys a rod, lands a catch and walks to the other pier to dig once",t=>{
  const {db,id,now,arrive,call}=fixture(t);
  train(db,reg,id,{starter:true,points:1,strengths:["dexterity","dexterity","luck","stamina","intellect"],skills:["cook-fundamental-1"]});
  const sites=cityPiers(city),s=sites[0],shop=deck(s,0,-4.6);
  let ms=0,version=0;
  const move=(p,add=0)=>call(id,p,ms+=add);
  function act(action,body={}){
    const out=fishing(db,id,id,{action,regionId,version,...body},now+ms,()=>0);
    version=out.version;
    return out;
  }
  arrive(id,s,shop.x,shop.z);
  move(shop);
  const rod=act("view").catalog[0];
  act("buy",{item:rod.id,cents:rod.cents});
  move(deck(s,30),4000);
  assert.throws(()=>act("cast"),/railing/);
  const rail=deck(s,31.4);
  move(rail,200);
  const {cast}=act("cast"),state=newFight(cast),changes=[];
  let held=true;
  do{
    if(held?state.tension>=105:state.tension<55){held=!held;changes.push(state.frames);}
  }while(!fightStep(cast,state,held));
  const hookMs=cast.bite+180;
  move(rail,hookMs+state.frames*tickMs);
  const landed=act("finish",{token:cast.token,hookMs,frames:state.frames,changes});
  assert.ok(landed.result.value>0&&landed.map.pier!==s.pier);
  assert.deepEqual(nearbyChests(db,id,now+ms),[]);
  const target=sites[landed.map.pier];
  move(deck(s,0),4000);
  move(deck(target,0),5000);
  const chest=nearbyChests(db,id,now+ms)[0];
  assert.throws(()=>act("dig",{chest:chest.id}),/closer/);
  move({...deck(target,0),x:chest.x,z:chest.z},1500);
  assert.ok(act("dig",{chest:chest.id}).cashCents>landed.cashCents);
  assert.throws(()=>act("dig",{chest:chest.id}),/closer/);
});

test("the clinic needs a live visit on the public side of reception and charges once",t=>{
  const {db,id,clinic,now,arrive,call,cash}=fixture(t);
  const {x,z,level:y}=clinic;
  const pay=(session=id,ms=0)=>healthCare(db,reg,id,session,{action:"doctor",clinicId:clinic.id,regionId,x,z,priceCents:DOCTOR_CENTS},now+ms);
  spend(db,"",id,now,40,22);
  arrive(id,clinic,x,z-3.1);
  const pose={mode:"foot",x,z,y,yaw:Math.PI};
  for(const invalid of [{z:z-1.9},{y:y+4},{z:z+1},{yaw:0}]){
    call(id,{...pose,...invalid});
    assert.throws(()=>pay(),/reception/);
  }
  call(id,pose);
  assert.throws(()=>pay("different"),/clinic/);
  assert.throws(()=>pay(id,9000),/clinic/);
  const before=cash(),result=pay();
  assert.equal(result.vitals.physical,result.vitals.physicalMax);
  assert.equal(result.vitals.mental,result.vitals.mentalMax);
  assert.throws(()=>pay(),/full health/);
  assert.equal(cash(),before-DOCTOR_CENTS);
});

for(const sku of [gas,ev])test("a parked "+sku+" can fill under observation, with exactly one receipt",t=>{
  const {db,id,other,relay,now,call,arrive,cash}=fixture(t,sku);
  const lane=1,connector=sku===ev?"electric":"gas",meters=1900;
  const car={x:relay.x+3.7,z:relay.z,yaw:0};
  const {px,pz,side,fx,fz}=servicePort(car,sku,relay,lane,sku===ev);
  const pos={mode:"foot",x:px+side*.9,z:pz,y:relay.level,yaw:0};
  db.prepare("INSERT INTO vehicle_energy VALUES(?,?,?,?)").run(id,sku,0,meters);
  saveCar(db).run(id,sku,regionId,city.revision,car.x,car.z,car.yaw);
  arrive(id,relay,pos.x,pos.z);
  const request=(action,body={},ms=0)=>energyShop(db,id,id,{action,regionId,sku,stationId:relay.id,x:pos.x,z:pos.z,
    connector,lane,revision:0,meters,...body},now+ms);
  assert.throws(()=>request("nozzle",{lane:-1}),/lane/);
  assert.throws(()=>request("snack",{snackId:"oat-bar"}),/station/);
  const before=cash(),{lease,energy}=request("nozzle");
  const visible=data=>data.players.find(row=>row.id===id).forecourt;
  const standing={x:relay.x-2,z:relay.z,mode:"foot",y:relay.level,yaw:0};
  const shared=visible(arrive(other,relay,standing.x,standing.z));
  assert.equal(shared.handle.electric,sku===ev);
  assert.equal(shared.handle.connected,false);
  assert.equal(shared.handle.lease,undefined);
  assert.equal(shared.session,undefined);
  pos.x=fx+side*-.66;
  pos.z=fz;
  call(id,{...pos,connected:true,trigger:true},100);
  request("pump",{lease},100);
  assert.equal(visible(call(other,standing,130)).handle.pumping,true);
  const addMeters=300,priceCents=pumpPrice(connector,energy.capacity,energy.rangeMeters,addMeters);
  const order={lease,addMeters,priceCents};
  assert.throws(()=>request("fill",order,110),/reading/);
  assert.throws(()=>request("fill",{...order,priceCents:1},1100),/price/);
  assert.equal(request("fill",order,1100).energy.meters,meters-addMeters);
  assert.throws(()=>request("fill",order,1101),/reading/);
  request("return-handle",{lease},1102);
  assert.equal(visible(call(other,standing,1150)),undefined);
  assert.equal(cash(),before-priceCents);
});

test("Bring car uses the active login, skips a pedestrian, updates Maps once and survives a reconnect",t=>{
  const {db,id,other,now,clinic,cash}=fixture(t);
  const admin=new LocalPlayers(db,null),before=cash();
  const who=admin.list().find(p=>p.id===id);
  const order={action:"bring-car",accountId:who.accountId,id};
  const session=String(db.prepare("SELECT id FROM sessions WHERE character_id=?").get(id).id);
  const send=(actor,data,sessionId=actor===id?session:actor)=>cityPresence(db,actor,sessionId,
    {action:"presence",regionId,revision:city.revision,...data},Date.now());
  assert.throws(()=>admin.action(order),/enter the world/);
  const site=city.ordinary.find(p=>p.model==="house"&&streetParking(city,{x:p.sign[0],z:p.sign[1]},1,35,true).length>2);
  const [x,z]=site.sign,point={x,z,y:site.padCm*.01,yaw:0,mode:"foot"};
  const first=streetParking(city,point,1,35,true)[0];
  for(const [actor,at] of [[id,point],[other,first]]){
    saveReturn(db).run(actor,regionId,city.revision,at.x,point.y,at.z,0);
    const {spawn}=send(actor,{action:"start"});
    send(actor,spawn);
  }
  const watcher={...point,...first};
  saveCar(db).run(id,gas,regionId,city.revision,clinic.x,clinic.z,0);
  assert.throws(()=>admin.action({...order,accountId:admin.list().find(p=>p.id===other).accountId}),/Account/);
  assert.throws(()=>bringCityCar(db,other,Date.now()),/no car/);
  assert.throws(()=>bringCityCar(db,id,now+30000),/current location/);
  handles.set(db,new Map([[id,{at:Date.now()}]]));
  assert.throws(()=>admin.action(order),/nozzle/);
  handles.delete(db);
  const reply=admin.action({...order,x:clinic.x,z:clinic.z,amount:9999});
  assert.match(reply.message,/parked .*No charge/);
  const parked={...readCar(db).get(id,gas,regionId,city.revision)};
  assert.ok(Math.hypot(parked.x-x,parked.z-z)<35);
  assert.ok(Math.hypot(parked.x-first.x,parked.z-first.z)>3);
  cityCarGround(city,vehicleAt(parked,gas),true);
  assert.throws(()=>admin.action(order),/already parked/);
  const delivery=send(id,point).carDelivery;
  assert.deepEqual(delivery,{...parked,token:delivery.token,vehicle:gas});
  assert.ok(delivery.token);
  assert.deepEqual(send(id,{...point,carDeliveryAck:"old"}).carDelivery,delivery);
  const nearby=send(other,watcher);
  assert.equal(nearby.carDelivery,undefined);
  assert.equal(nearby.parked.filter(p=>p.id===id&&p.x===parked.x&&p.z===parked.z).length,1);
  assert.equal(send(id,{...point,carDeliveryAck:delivery.token}).carDelivery,undefined);
  const back=send(id,{action:"start"});
  assert.equal(back.vehicle.x,parked.x);
  assert.equal(back.vehicle.z,parked.z);
  assert.equal(back.spawn.x,x);
  assert.equal(back.spawn.z,z);
  assert.equal(cash(),before);
});

for(const kind of ["house","studio"])test("home tow validates the address and price, parking at a "+kind+" without moving the walker",t=>{
  const {db,id,now,arrive,clinic,cash}=fixture(t);
  const site=city.ordinary.find(p=>p.model===kind&&(kind==="studio"||!p.lateral&&p.width>=21.1&&p.hasGarage!==false));
  assert.ok(site);
  if(kind==="studio"){
    train(db,reg,id,{starter:true,points:1,strengths:["dexterity","dexterity","luck","stamina","intellect"],skills:["cook-fundamental-1"]});
    db.prepare("UPDATE characters SET cash_cents=20000000 WHERE id=?").run(id);
    const offer=housing(db,id,regionId,undefined,undefined,site.shape,site.lot);
    chooseStartingHome(db,id,{regionId,action:"visit",area:site.area,parcel:offer.streetParcel},now);
    const send=data=>cityPresence(db,id,id,{regionId,revision:city.revision,...data},now);
    const {spawn}=send({action:"start"});
    send({action:"presence",...spawn});
    housingCheckout(db,id,id,{regionId,action:"rent",listingId:kind,area:site.area,version:offer.version,
      expectedCents:-offer.listings[0].rentCents,parcel:offer.streetParcel,move:true,apartmentFloor:1},now);
    leaveCity(db,id);
    saveCar(db).run(id,gas,regionId,city.revision,clinic.x+6,clinic.z,0);
  }else ensureResidence(db,id,now,regionId,site.area,site);
  arrive(id,clinic,clinic.x,clinic.z);
  const service=body=>energyShop(db,id,id,{action:"tow",regionId,city:true,sku:gas,revision:0,meters:0,
    priceCents:750,destination:"home",homeLot:site.lot,...body},now);
  const before=cash(),saved=()=>({...readCar(db).get(id,gas,regionId,city.revision)}),initial=saved();
  assert.throws(()=>service({destination:"custom"}),/destination/);
  assert.throws(()=>service({homeLot:site.lot+1}),/current home/);
  assert.throws(()=>service({priceCents:1}),/price/);
  assert.deepEqual(saved(),initial);
  assert.equal(cash(),before);
  const delivery=service({});
  assert.equal(cash(),before-750);
  assert.ok(delivery.stationName.endsWith(site.address));
  assert.deepEqual(saved(),delivery.cityParking);
  cityCarGround(city,vehicleAt(saved(),gas),true);
  if(kind==="house")assert.match(delivery.stationName,/garage/);
  else assert.ok(Math.hypot(saved().x-site.sign[0],saved().z-site.sign[1])<=110);
  assert.equal(cityPlayer(db,id,now).x,clinic.x);
  assert.throws(()=>service({revision:delivery.energy.revision}),/already parked/);
  assert.equal(cash(),before-750);
});

test("tow updates the current city parking row, never the compact parking table",t=>{
  const {db,id,now,arrive,clinic,cash}=fixture(t);
  arrive(id,clinic,clinic.x,clinic.z);
  const service=body=>energyShop(db,id,id,{action:"tow",regionId,city:true,sku:gas,revision:0,meters:0,...body},now);
  const before=cash();
  assert.throws(()=>service({priceCents:1}),/price/);
  assert.equal(cash(),before);
  const result=service({priceCents:750});
  assert.deepEqual({...readCar(db).get(id,gas,regionId,city.revision)},result.cityParking);
  assert.equal(db.prepare("SELECT COUNT(*) AS n FROM street_parking WHERE character_id=?").get(id).n,0);
  assert.equal(cash(),before-750);
});

for(const front of ["default","lateral"])test("a family home's outlet requires the car and driver together on the actual plot ("+front+")",t=>{
  const {db,id,now,call,cash}=fixture(t,ev);
  const site=front==="lateral"?city.ordinary.find(p=>p.model==="house"&&p.lateral&&p.depth<=14):undefined;
  if(front==="lateral")assert.ok(site);
  ensureResidence(db,id,now,regionId,site?.area,site);
  const {lot}=db.prepare("SELECT lot FROM residential_sites WHERE character_id=?").get(id);
  const house=city.ordinary.find(p=>p.lot===lot);
  const [x,z]=house.sign,y=house.padCm*.01;
  const request=(action,session=id)=>energyShop(db,id,session,{action,city:true,regionId,sku:ev,revision:0,meters:4500},now);
  const {spawn}=call(id,{action:"start",home:true});
  call(id,spawn);
  assert.equal(request("view").energy.canCharge,false);
  // On narrow plots the sign can be less than two metres from a side
  // boundary. Park toward the middle of the frontage, on either axis.
  const dx=house.lateral?-house.facing:0,dz=house.lateral?0:-house.facing;
  const near={mode:"foot",x:x+dx,y,z:z+dz,yaw:0};
  const park=(px,pz)=>saveCar(db).run(id,ev,regionId,city.revision,px,pz,house.lateral?Math.PI/2:0);
  call(id,near);
  const outside={...near,x:x-2*dx,z:z-2*dz};
  park(outside.x,outside.z);
  assert.equal(request("view").energy.canCharge,false,"a nearby car off the plot cannot charge");
  park(near.x,near.z);
  call(id,outside);
  assert.equal(request("view").energy.canCharge,false,"a nearby driver off the plot cannot charge");
  park(near.x+(house.lateral?0:2*Math.sign(house.centerX-x)),
    near.z+(house.lateral?2*Math.sign(house.centerZ-z):0));
  call(id,{...near,y:y+3});
  assert.throws(()=>request("charge"),/home/);
  call(id,near);
  assert.throws(()=>request("charge","wrong"),/home/);
  assert.equal(request("view").energy.canCharge,true);
  const before=cash(),response=request("charge");
  assert.equal(response.energy.percent,100);
  assert.equal(cash(),before-240);
});
