import assert from "node:assert/strict";
import {once} from "node:events";
import test from "node:test";
import {signup,authenticateSession} from "../dist/server/auth.js";
import {createDatabase} from "../dist/server/database.js";
import {loadContent} from "../dist/server/content.js";
import {LiveService} from "../dist/server/live-service.js";
import {createHttpServer} from "../dist/server/http-server.js";
import {train} from "../dist/server/training.js";
import {buyStartingCar} from "../dist/server/starting-car.js";
import {generatePlots} from "../dist/server/plots.js";
import {cityPlayer,cityPresence} from "../dist/server/city-presence.js";
import {streetPlayer} from "../dist/server/street-presence.js";
import {CITY_REVISION,getCity,cityLot,cityRestaurants} from "../dist/server/city-world.js";
import {streetDiningRoom} from "../dist/server/layout-service.js";

const registry=loadContent();
const regionId="us-gulf-coast";
test("every surveyed address resolves on the right map, including all populated restaurant cells",t=>{
  const db=createDatabase(":memory:",registry);
  t.after(()=>db.close());
  const all=new Set();
  const regions=db.prepare("SELECT id FROM regions ORDER BY id").all();
  assert.equal(regions.length,13);
  for(const {id} of regions){
    const project=getCity(id);
    const venues=cityRestaurants(db,id);
    assert.equal(venues.length,db.prepare("SELECT count(*) n FROM district_sites WHERE region_id=?").get(id).n);
    const names=new Set();
    for(const lot of [...project.ordinary,...project.lots,...project.belt.lots]){
      assert.equal(cityLot(id,lot.lot),lot);
      assert.ok(!all.has(lot.lot),lot.id);
      assert.ok(!names.has(lot.address),lot.address);
      names.add(lot.address);
      all.add(lot.lot);
    }
    assert.equal(project.lots.filter(p=>p.model==="manor").length,3);
    assert.equal(project.lots.filter(p=>p.model==="plot").length,3);
    assert.equal(project.trip.unit.model,"studio");
    assert.equal(project.trip.unit,cityLot(id,project.trip.unit.lot));
    assert.ok(project.trip.unit.tower?project.trip.unit.stories>=6:project.trip.unit.stories===4);
    const houses=project.ordinary.filter(p=>p.model==="house");
    const apartments=project.ordinary.filter(p=>p.model==="studio");
    assert.ok(houses.length>project.ordinary.length*.25,id+" is missing detached homes");
    assert.deepEqual(new Set(houses.map(p=>p.homePlan)),new Set(["terrace","cottage"]));
    assert.deepEqual(new Set(apartments.filter(p=>!p.tower).map(p=>p.stories)),new Set([2,3,4]));
    const towers=apartments.filter(p=>p.tower);
    assert.ok(towers.length>0,id+" has no towers");
    assert.ok(towers.every(p=>p.paved&&p.stories>=3&&p.stories<=20&&p.setback===4.5));
    assert.ok(towers.some(p=>p.stories>=8),id+" has no high-rise buildings");
    assert.ok(towers.some(p=>p.lateral&&p.stories<=7),id+" has no apartments on side streets");
    for(const home of project.ordinary){
      const along=home.lateral?-home.centerZ:home.centerX;
      const board=home.lateral?-home.sign[1]:home.sign[0];
      const inward=(along%40+40)%40<20?1:-1;
      const door=along+inward*.8+home.facing*.25;
      const path=door+(home.model==="studio"?home.facing*2.35:0);
      assert.ok(Math.abs(board-path)>=2.1,home.id+" sign blocks front path");
      const {x,z,width,depth,sign}=home;
      assert.ok(sign[0]>x&&sign[0]<x+width&&sign[1]>z&&sign[1]<z+depth,home.id+" sign outside deed");
      if(home.lateral)assert.ok((home.model==="house"||home.tower)&&!home.hasGarage);
      if(home.tower){
        const across=home.lateral?depth:width,along=home.lateral?width:depth;
        assert.ok(across>=12&&along>=12);
        const leading=home.lateral?home.centerX:home.centerZ;
        const edge=(home.lateral?x:z)+(home.facing>0?along:0);
        const setback=(edge-leading)*home.facing;
        assert.ok(setback>3.73&&setback-3.73+9<=along);
      }
      if(home.hasGarage){
        assert.ok(home.width>=21.1);
        assert.ok(Math.abs(home.sign[0]-(home.centerX+8*inward))>=3.1,home.id+" sign blocks driveway");
      }
    }
    for(const site of venues){
      const room=streetDiningRoom(db,registry,site.restaurantId);
      assert.equal(room.restaurant.name,site.name);
      assert.equal(room.restaurant.regionId,id);
      assert.ok(site.access.path.length>=2);
    }
  }
  assert.throws(()=>cityLot("jp-kanto",getCity(regionId).trip.unit.lot),/address/);
  assert.throws(()=>getCity("constructor"),/surveyed/);
});

test("two authenticated city players see the sale, the live shift and a newly built restaurant through HTTP",async t=>{
  const db=createDatabase(":memory:",registry),live=LiveService.career(db,registry);
  const server=createHttpServer(db,registry,live);
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  t.after(()=>{server.close();server.closeAllConnections();live.stop();db.close();});
  const origin="http://127.0.0.1:"+server.address().port+"/v1/";
  function participant(name){
    const {account,sessionToken}=signup(db,registry,{username:name,password:"TestingTrip123",email:name+"@test.invalid",displayName:name});
    const id=account.characterId;
    train(db,registry,id,{starter:true,points:1,strengths:["dexterity","dexterity","luck","stamina","intellect"],skills:["cook-fundamental-1"]});
    buyStartingCar(db,registry,id,{bike:true});
    db.prepare("UPDATE characters SET cash_cents=200000000,home_region_id=? WHERE id=?").run(regionId,id);
    const call=async(path,body,status=200)=>{
      const res=await fetch(origin+path,{method:body?"POST":"GET",
        headers:{authorization:"Bearer "+sessionToken,"content-type":"application/json"},body:JSON.stringify(body)});
      const result=await res.json();
      assert.equal(res.status,status,path+" "+(result.error?.message??res.status));
      return result;
    };
    return {id,call,session:authenticateSession(db,sessionToken).sessionId};
  }
  const a=participant("CityObserver"),b=participant("CityHost");
  const compact={regionId,action:"presence",x:8,z:8,y:0,yaw:0,mode:"foot"};
  await a.call("commute",compact);
  assert.ok(streetPlayer(db,a.id,Date.now()));
  const start={action:"start",regionId};
  const first=await a.call("city",start);
  assert.equal(streetPlayer(db,a.id,Date.now()),undefined);
  const {trip,revision,project}=first;
  assert.equal(revision,CITY_REVISION);
  assert.equal(trip.restaurantId,trip.room.restaurant.id);
  assert.deepEqual(project.ordinary.find(l=>l.lot===trip.unit.lot),trip.unit);
  const report={...first.spawn,action:"presence",regionId,revision,mode:"foot",frontRoom:trip.restaurantId};
  await a.call("city",{...report,revision:"old"},409);
  const second=await b.call("city",start);
  assert.deepEqual(second.trip,trip);
  const initial=await a.call("city",report);
  assert.deepEqual(initial.frontRoom.parties,[]);
  const seen={...report,homesRevision:first.homesRevision};
  assert.equal((await a.call("city",seen)).homes,undefined);
  assert.equal((await b.call("city",report)).players[0].id,a.id);
  const query="housing?regionId="+regionId+"&lot="+trip.unit.lot+"&shape=single";
  const offer=await a.call(query);
  const order={action:"buy",listingId:"studio",regionId,area:"city",parcel:offer.streetParcel,
    expectedCents:-offer.listings[0].priceCents,move:true,version:offer.version,apartmentFloor:1};
  await a.call("housing",order);
  await b.call("housing",order,409);
  const occupied=await a.call("city",seen);
  assert.notEqual(occupied.homesRevision,seen.homesRevision);
  assert.equal(occupied.homes[0].mine,true);
  assert.equal((await a.call("city",{...report,homesRevision:occupied.homesRevision})).homes,undefined);
  const other=(await b.call("city",{...report,homesRevision:occupied.homesRevision})).homes[0];
  assert.equal(other.accessible,false);
  assert.ok(!other.layout&&!other.furniture);
  assert.equal((await a.call("city",report)).homes[0].mine,true);
  const employment=first.walks.find(p=>p.restaurantId!==trip.restaurantId);
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,'server',?)")
    .run("city-job",b.id,employment.restaurantId,regionId,Date.now());
  const {id:shift}=await b.call("restaurants/"+trip.restaurantId+"/visit",{partySize:1},201);
  if(!db.prepare("SELECT 1 FROM parties WHERE service_shift_id=?").get(shift))live.createParty(shift,"npc",null,2);
  live.snapshot(shift);
  const outside=await a.call("city",report);
  assert.equal(outside.frontRoom.shiftId,shift);
  assert.ok(outside.frontRoom.parties.length>0);
  const far=first.walks.find(w=>Math.hypot(w.access.path.at(-1)[0]-report.x,w.access.path.at(-1)[1]-report.z)>200);
  assert.equal((await a.call("city",{...report,frontRoom:far.restaurantId})).frontRoom,undefined);
  const site=first.commercial[0];
  const buy={name:"Coast Table",regionId,site:site.cell,ownerOptIn:true,plotId:generatePlots(a.id).find(p=>p.structure==="Furnished").id,finance:true};
  await a.call("restaurants",buy,409);
  // Advance the approach clock in this disposable server without waiting
  // for a real-time 10 km trip. The sale still goes through the real sign.
  const now=Date.now();
  cityPresence(db,a.id,a.session,start,now-1700000);
  const at={...report,x:site.sign[0],z:site.sign[1],y:0};
  await a.call("city",at);
  const bought=await a.call("restaurants",buy,201);
  const update=await b.call("city",report);
  assert.ok(!update.commercial.some(p=>p.cell===site.cell));
  assert.equal(update.walks.find(w=>w.restaurantId===bought.id).name,buy.name);
  await a.call("city",{action:"leave",regionId,revision});
  const fresh=await a.call("city",{...start,restaurantId:bought.id,homesRevision:occupied.homesRevision});
  assert.equal(fresh.trip.room.restaurant.name,buy.name);
  const [endX,endZ]=fresh.trip.access.path.at(-1);
  assert.deepEqual([endX+3,endZ],site.sign,"the old sale sign was beside the approach, clear of the new restaurant");
  assert.equal(fresh.homes[0].address,trip.unit.address);
  assert.equal(fresh.homes[0].mine,true);
  await a.call("city",{...report,...fresh.spawn});
  assert.ok(cityPlayer(db,a.id));
  await a.call("commute",{...compact,watch:true});
  assert.ok(cityPlayer(db,a.id),"a window view must not displace a walker");
  await a.call("commute",compact);
  assert.equal(cityPlayer(db,a.id),undefined);
  await a.call("city",{...report,...fresh.spawn},409);
});
