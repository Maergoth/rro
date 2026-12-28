import test from "node:test";
import assert from "node:assert/strict";
import {once} from "node:events";
import {inflateSync} from "node:zlib";
import {mkdtempSync,rmSync} from "node:fs";
import {join} from "node:path";
import {tmpdir} from "node:os";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {createHttpServer} from "../dist/server/http-server.js";
import {LiveService} from "../dist/server/live-service.js";
import {signup} from "../dist/server/auth.js";
import {buyStartingCar} from "../dist/server/starting-car.js";
import {train} from "../dist/server/training.js";
import {cityResidences,changeHousing,ensureResidence,housing,housingCheckout,housingParcels,housingSummary} from "../dist/server/housing.js";
import {atSign} from "./property-walk.mjs";
import {exterior} from "../dist/server/exterior.js";
import {foundRestaurant} from "../dist/server/layout-service.js";
import {commute,towHome} from "../dist/server/commute.js";
import {businessAddress} from "../dist/server/city-world.js";
import {publicBay,checkedBay,towDueCars,curbOffset,guestParking,windowParking} from "../dist/server/street-parking.js";
import {rideNotice,sharedRide} from "../dist/server/shared-ride.js";
import {streetPresence,leaveStreet,returnLocation} from "../dist/server/street-presence.js";
import {garage} from "../dist/server/supplier.js";
import {personalCosts} from "../dist/server/personal-upkeep.js";
import {homeVisit,currentPresence,visitDirectory} from "../dist/server/home-visits.js";
import {manageCrew} from "../dist/server/crew.js";
import {meetCrew} from "./meet-crew.mjs";
import {location,businessLots,dealerLots,fishingSites,clinicSites,fuelSites,areaAt,width,depth,chunkSize,streetAddress,parcelLots,streetFront,naturalWater,openWater} from "../dist/server/district-lots.js";
import {coastlines,samples} from "../dist/server/district-water.js";
import {addressPoint} from "../dist/server/market-sites.js";

const reg=loadContent(),regionId="us-mid-atlantic";
function start(t,disk=false){
  const dir=disk&&mkdtempSync(join(tmpdir(),"rro-commute-"));
  const file=disk?join(dir,"world.sqlite"):":memory:";
  let db=createDatabase(file,reg);
  t.after(()=>{if(db.isOpen)db.close();if(dir)rmSync(dir,{recursive:true,force:true})});
  const tokens=[];
  const accounts=["Rory","Jules"].map(name=>{
    const {account,sessionToken}=signup(db,reg,{username:name+"travel",password:"TestingTrip123",email:name+"@test.invalid",displayName:name});
    tokens.push(sessionToken);
    const id=account.characterId;
    train(db,reg,id,{starter:true,points:1,strengths:["dexterity","dexterity","luck","stamina","intellect"],skills:["cook-fundamental-1"]});
    buyStartingCar(db,reg,id,{bike:true});
    db.prepare("UPDATE characters SET home_region_id=?,cash_cents=20000000 WHERE id=?").run(regionId,id);
    return account;
  });
  const id=accounts[0].characterId,other=accounts[1].characterId;
  return {db,id,other,tokens,account:accounts[0],reopen(){db.close();db=createDatabase(file,reg);return db},
    act:(action,params={})=>changeHousing(db,id,{action,version:housing(db,id).version,regionId,listingId:"studio",...params}),
    travel:(params={})=>commute(db,id,{action:"start",regionId,...params})};
}

test("the free starter phone enables GPS and free driving still works without a device",t=>{
  const {db,id,travel}=start(t);
  const route=()=>travel({destinationId:"car-shop"}).destination.id;
  assert.equal(db.prepare("SELECT phone FROM households WHERE character_id=?").get(id).phone,5);
  assert.equal(route(),"car-shop");
  db.prepare("UPDATE households SET phone=0 WHERE character_id=?").run(id);
  assert.ok(travel().origin);
  assert.throws(route,{status:403});
  db.prepare("INSERT INTO character_inventory VALUES(?, 'host-seating-tablet',1,?,?)").run(id,Date.now(),Date.now());
  assert.equal(route(),"car-shop");
});

test("street addresses are stable, unique and numbered by facing sidewalk",()=>{
  const count=width*depth/400;
  assert.equal(new Set(Array.from({length:count},(_,n)=>streetAddress(n))).size,count);
  assert.equal(streetAddress(width/20).split(" ").slice(1).join(" "),streetAddress(width/10).split(" ").slice(1).join(" "));
  assert.equal(Math.abs(parseInt(streetAddress(width/20),10)-parseInt(streetAddress(width/10),10)),1);
});

test("surveyed lots use real street labels while older deeds retain their number and road",t=>{
  const {db,act,travel,id,reopen}=start(t,true);
  const area="city",shape="single";
  const page=housingParcels(db,regionId,area,shape);
  const occupied=new Set();
  for(const lot of page.vacant){
    const p=location(lot);
    assert.ok(streetFront(regionId,lot));
    assert.ok(!naturalWater(regionId,p.x,p.z));
    const address=streetAddress(lot,regionId);
    assert.ok(!occupied.has(address),address);
    occupied.add(address);
  }
  const lot=page.vacant.find(n=>streetAddress(n,regionId)!==streetAddress(n));
  const p=location(lot);
  const [offset,name]=page.frontLabels[(p.z+p.facing*10)/40*(page.cols/2+1)+Math.floor(p.x/40)];
  const address=(parseInt(streetAddress(lot),10)+offset)+" "+name;
  const buy=n=>act("buy",{area,parcel:{lot:n,shape},expectedCents:-page.listings[0].priceCents});
  const blocked=Array.from({length:page.rows*page.cols},(_,n)=>n).find(n=>{
    const point=location(n);
    return areaAt(point.x,point.z)===area&&!streetFront(regionId,n);
  });
  assert.throws(()=>buy(blocked),/no longer available/);
  assert.equal(buy(lot).home.parcel.address,address);
  assert.equal(travel().origin.address,address);
  // Reopen an old database from before the nullable deed field existed.
  db.exec("ALTER TABLE residential_sites DROP COLUMN address");
  const disk=reopen();
  assert.equal(housing(disk,id).home.address,streetAddress(lot));
  assert.equal(commute(disk,id,{action:"start",regionId}).origin.address,streetAddress(lot));
});

test("street sales partition dry frontages without altering normal scenery or listing occupied ground",t=>{
  const {db,id,act}=start(t);
  const {capacity}=db.prepare("SELECT capacity FROM regions WHERE id=?").get(regionId);
  const dealers=dealerLots(db,regionId,capacity);
  const piers=fishingSites(db,regionId,capacity).flatMap(n=>parcelLots(n,"block"));
  const business=businessLots(regionId,capacity);
  const stations=[...fuelSites(db,regionId,capacity),...clinicSites(db,regionId,capacity)].flatMap(s=>parcelLots(s.firstLot,"block"));
  const reserved=new Set([...dealers,...piers,...stations,...business.flatMap(lot=>parcelLots(lot,"block"))]);
  for(const site of commute(db,id,{action:"atlas",regionId}).places){
    const p=site.kind==="parking"?site:site.parkingLot;
    if(p)reserved.add(Math.floor(p.x/20)+Math.floor(p.z/20)*(width/20));
  }
  const shore=inflateSync(Buffer.from(coastlines[regionId],"base64"));
  const clock=Date.UTC(2026,4,26,16);
  const stream=({x,z},shopHomes)=>commute(db,id,{action:"chunks",regionId,x,z,shopHomes},clock);
  const point={x:245,z:250};
  const sign=stream(point,true).chunks.flatMap(c=>c.sales).find(([,shape])=>shape==="block");
  const [lot,shape]=sign;
  const price=housing(db,id,regionId,undefined,undefined,shape,lot);
  act("buy",{area:price.area,parcel:{lot,shape},expectedCents:-price.listings[0].priceCents});
  for(const n of parcelLots(lot,shape))reserved.add(n);
  const shapes=new Set();
  let homes=0;
  for(const center of [point,location(dealers[0]),location(piers[0]),location(stations[0]),location(business[0]),{x:width,z:depth}]){
    const normal=stream(center);
    assert.deepEqual(stream(center,"true"),normal);
    const shopping=stream(center,true);
    assert.deepEqual(shopping.frontages,normal.frontages);
    assert.deepEqual(shopping.chunks.map(({sales,...rest})=>rest),normal.chunks);
    const covered=new Set();
    for(const chunk of shopping.chunks){
      const buildings=new Map(chunk.buildings.map(p=>[Number(p.id.slice(4)),p.listingId]));
      for(const [anchor,shape,kind] of chunk.sales){
        if(kind==="plot")shapes.add(shape);
        else{
          homes++;
          assert.equal(shape,"single");
          assert.equal(buildings.get(anchor),kind);
        }
        const entry=location(anchor);
        for(const cell of parcelLots(anchor,shape)){
          const p=location(cell);
          assert.deepEqual([Math.floor(p.x/chunkSize),Math.floor(p.z/chunkSize)],[chunk.x,chunk.z]);
          assert.ok(!covered.has(cell)&&!reserved.has(cell)&&streetFront(regionId,cell));
          assert.equal(areaAt(p.x,p.z),areaAt(entry.x,entry.z));
          assert.equal(buildings.has(cell),kind!=="plot");
          assert.ok(!naturalWater(regionId,p.x,p.z));
          // Inspect every shoreline sample within the buildable footprint,
          // including narrow inlets too small to mark a whole block as water.
          const x=Math.floor(p.x/40)*samples,z=Math.floor(p.z/40)*samples,pad=Math.round(6*samples/40);
          for(let i=pad;i<samples-pad;i++)for(let j=pad;j<samples-pad;j++){
            const index=x+i+(z+j)*width/40*samples;
            assert.equal(shore[index>>3]&(1<<(index%8)),0);
          }
          covered.add(cell);
        }
      }
      for(let x=chunk.x*chunkSize;x<Math.min(width,(chunk.x+1)*chunkSize);x+=20){
        for(let z=chunk.z*chunkSize;z<Math.min(depth,(chunk.z+1)*chunkSize);z+=20){
          const cell=x/20+z/20*(width/20);
          if(reserved.has(cell)||!streetFront(regionId,cell))continue;
          assert.equal(covered.has(cell),!buildings.has(cell)||!!buildings.get(cell));
        }
      }
    }
  }
  assert.deepEqual([...shapes].sort(),["block","corner","deep","single","wide"]);
  assert.ok(homes>0);
});

test("daily city listings leave permanent neighbours, apartments retain their address and park at the curb",t=>{
  const {db,id,other,travel,act}=start(t);
  db.prepare("UPDATE characters SET cash_cents=90000000 WHERE id=?").run(id);
  const now=Date.now(),center={x:width/2,z:depth/2};
  const stocks=Array.from({length:4},(_,i)=>commute(db,id,{action:"chunks",regionId,...center,shopHomes:true},now+i*86400000).chunks);
  const listings=stocks.map(chunks=>chunks.flatMap(c=>c.sales).filter(([, ,kind])=>kind!=="plot"));
  const all=listings.flat().map(([n])=>n);
  assert.equal(all.length,new Set(all).size);
  for(const day of listings)assert.ok(day.length>0&&day.length<all.length*.5);
  const [lot,shape,listingId]=listings[0][0];
  const address=location(lot);
  const before=stocks[0].flatMap(c=>c.buildings).find(p=>p.id==="lot-"+lot);
  assert.ok(before.apartmentStories>=3&&!before.hasGarage);
  const off=listings[1][0][0];
  assert.throws(()=>housing(db,id,regionId,undefined,undefined,"single",off),{status:409});
  assert.throws(()=>act("buy",{area:"city",listingId,parcel:{lot:off,shape}}),{status:409});
  const offer=housing(db,id,regionId,undefined,undefined,shape,lot).listings.find(o=>o.id===listingId);
  assert.match(offer.name,/apartment/);
  const {home}=act("buy",{area:"city",listingId,parcel:{lot,shape},expectedCents:-offer.priceCents});
  const {origin}=travel({originId:home.siteId});
  assert.equal(origin.apartmentStories,before.stories);
  assert.deepEqual([origin.x,origin.z,origin.hasGarage],[address.x,address.z,false]);
  const yard=exterior(db,id,"home",home.siteId);
  assert.ok(before.apartmentFloor>=1&&before.apartmentFloor<before.apartmentStories);
  for(const view of [origin,home,yard,housingSummary(db,id)]){
    assert.equal(view.apartmentFloor,before.apartmentFloor);
    assert.equal(view.apartmentStories,before.apartmentStories);
  }
  assert.throws(()=>act("save",{expandLot:true,expectedCents:0}),/shared/);
  assert.throws(()=>exterior(db,id,"home",home.siteId,{version:0,exterior:yard.exterior}),/shared/);
  const side=structuredClone(home.layout);
  const wall=side.walls.find(w=>w.edge==="west"&&w.x===0);
  wall.openingType="door";
  assert.throws(()=>act("save",{layout:side}),/one door/);
  assert.equal(yard.hasGarage,false);
  assert.throws(()=>exterior(db,id,"home",home.siteId,{version:0,exterior:{...yard.exterior,garageSide:"left"}}),/no garage/);
  assert.throws(()=>travel({action:"park",vehicle:"bike",kind:"garage",x:origin.x,z:origin.z,placeId:home.siteId}),/curb/);
  const {parking}=towHome(db,id,regionId,"bike");
  assert.equal(parking.kind,"street");
  assert.deepEqual(travel().parking,parking);
  assert.equal(Math.abs(+(parking.z-origin.z).toFixed(1)),7.2);
  db.prepare("UPDATE street_parking SET garage_id=?,x=1,z=1 WHERE character_id=?").run(home.siteId,id);
  assert.deepEqual(travel().parking,parking);
  // Old street-level saves may contain extra exits. Restore sightlines on
  // the higher floor without accepting the old entrance as a walk-in door.
  db.prepare("UPDATE player_housing SET layout_json=? WHERE character_id=?").run(JSON.stringify(side),id);
  const restored=housing(db,id).home;
  assert.equal(restored.layout.walls.find(w=>w.edge==="west"&&w.y===wall.y).openingType,"window");
  const session=who=>String(db.prepare("SELECT id FROM sessions WHERE character_id=?").get(who).id);
  homeVisit(db,id,session(id),{action:"grant",ownerId:id,code:visitDirectory(db,other).code,access:"key"});
  const visit=door=>homeVisit(db,other,session(other),{action:"enter",ownerId:id,door});
  assert.throws(()=>visit([3,wall.y]),/front door/);
  const guest=visit([2,Math.floor(side.width/2)]).data.home;
  assert.equal(guest.apartmentFloor,home.apartmentFloor);
  assert.equal(guest.apartmentStories,home.apartmentStories);
});

test("on-site tours match the eventual deed and frontage without granting or reserving a home",t=>{
  const {db,id,other,travel,act}=start(t);
  db.prepare("UPDATE characters SET cash_cents=900000000 WHERE id=?").run(id);
  assert.equal(housing(db,id,regionId,"studio").tourSite,undefined);
  for(const [area,shape,listingId] of [["city","single","loft"],["suburb","wide","gallery"],["country","block","plot"]]){
    const lot=housingParcels(db,regionId,area,shape).vacant[0];
    const tour=(who,model=listingId)=>housing(db,who,regionId,model,undefined,shape,lot);
    const original=housing(db,id);
    assert.throws(()=>tour(id,"unknown-model"),{status:404});
    const {tourSite:site,home:sample}=tour(id);
    assert.equal(site.id,"tour-"+lot);
    assert.deepEqual([site.kind,site.tour,site.mine,site.residential,site.accessible,site.ownerId],
      ["home",true,false,true,true,""]);
    assert.ok(!site.canBuild&&!sample.siteId&&sample.tenure==="preview");
    assert.equal(sample.apartmentFloor,site.apartmentFloor);
    assert.equal(sample.apartmentStories,site.apartmentStories);
    assert.equal(site.parcelShape,shape);
    assert.deepEqual(tour(other).tourSite,site);
    assert.deepEqual(housing(db,id),original);
    const {home}=act("buy",{area,listingId,parcel:{lot,shape},move:!!original.home,
      expectedCents:(original.home?.saleCents??0)-sample.priceCents});
    const {origin,frontages}=travel({originId:home.siteId});
    assert.deepEqual(sample.layout,home.layout);
    assert.deepEqual(site.snapshot,frontages[home.siteId]);
    for(const key of ["x","z","facing","area","address","style","stories","hasGarage","apartmentFloor","apartmentStories",
      "exterior","buildSite","customLot","planWidth","planHeight"])assert.deepEqual(site[key],origin[key],key);
    assert.throws(()=>tour(other),{status:409});
  }
});

test("upgrading a one-address lease preserves the tenant, keys, receipts and existing landing",t=>{
  const {db,id,other,reopen,act}=start(t,true);
  const before=act("rent",{area:"city",listingId:"studio"});
  const user=who=>String(db.prepare("SELECT id FROM sessions WHERE character_id=?").get(who).id);
  homeVisit(db,id,user(id),{action:"grant",ownerId:id,code:visitDirectory(db,other).code,access:"key"});
  const guest=user(other);
  db.exec(`PRAGMA foreign_keys=OFF;
    CREATE TEMP TABLE original AS SELECT * FROM residential_sites;
    DROP TABLE residential_sites;
    CREATE TABLE residential_sites(character_id TEXT PRIMARY KEY REFERENCES player_housing(character_id) ON DELETE CASCADE,
      region_id TEXT NOT NULL REFERENCES regions(id),area TEXT NOT NULL,lot INTEGER NOT NULL,
      site_id TEXT NOT NULL UNIQUE,address TEXT,UNIQUE(region_id,lot));
    INSERT INTO residential_sites SELECT character_id,region_id,area,lot,site_id,address FROM original;
    DROP TABLE original;`);
  const restored=reopen();
  const after=housing(restored,id);
  assert.equal(after.home.siteId,before.home.siteId);
  assert.equal(after.home.apartmentFloor,before.home.apartmentFloor);
  assert.equal(restored.prepare("SELECT unit_floor FROM residential_sites WHERE character_id=?").get(id).unit_floor,before.home.apartmentFloor);
  assert.deepEqual(after.history,before.history);
  assert.equal(homeVisit(restored,other,guest,{action:"enter",ownerId:id}).data.home.siteId,before.home.siteId);
  assert.deepEqual(restored.prepare("PRAGMA foreign_key_check").all(),[]);
});

test("separate apartment leases share an address and stairs but keep distinct doors, keys and saved plans",t=>{
  const {db,id,other,reopen}=start(t,true);
  const lot=housingParcels(db,regionId,"city","single").vacant[0],parcel={lot,shape:"single"};
  const sign=who=>housing(db,who,regionId,undefined,undefined,"single",lot);
  const view=sign(id),model=view.listings.find(m=>m.id==="studio");
  const [first,second]=view.streetParcel.availableUnits;
  assert.ok(first>0&&second>0&&first!==second);
  const rent=(who,apartmentFloor)=>housingCheckout(db,who,"",{action:"rent",version:housing(db,who).version,regionId,area:"city",
    listingId:"studio",expectedCents:-model.rentCents,parcel,apartmentFloor});
  streetPresence(db,id,atSign(regionId,lot));
  const a=rent(id,first).home;
  assert.equal(a.apartmentFloor,first);
  const map=housingParcels(db,regionId,"city","single");
  assert.ok(!map.vacant.includes(lot));
  assert.equal(map.apartments.find(p=>p.lot===lot).model,"studio");
  assert.equal(sign(other).streetParcel.sharedModel,"studio");
  assert.deepEqual(sign(other).listings.map(o=>o.id),["studio"]);
  const preview=(listing,floor)=>housing(db,other,regionId,listing,undefined,"single",lot,floor);
  assert.throws(()=>preview("studio",first),{status:409});
  assert.throws(()=>preview("loft",second),{status:409});
  assert.throws(()=>preview("plot",second),{status:409});
  assert.throws(()=>rent(other,second),/sign/);
  const tours=commute(db,other,{action:"chunks",regionId,...location(lot),shopHomes:true});
  assert.ok(tours.chunks.some(chunk=>chunk.sales.some(([n,,model])=>n===lot&&model==="studio")));
  const previewB=preview("studio",second).tourSite;
  assert.equal(previewB.apartmentFloor,second);
  streetPresence(db,other,atSign(regionId,lot));
  const wallet=housing(db,other).cashCents;
  for(const floor of [first,undefined,0,second+.5,90])assert.throws(()=>rent(other,floor),{status:409});
  assert.equal(housing(db,other).cashCents,wallet);
  const b=rent(other,second).home;
  assert.equal(a.address,b.address);
  assert.notEqual(a.siteId,b.siteId);
  assert.equal(b.apartmentFloor,second);
  const world=reopen();
  assert.deepEqual(world.prepare("PRAGMA foreign_key_check").all(),[]);
  for(const [who,mine,theirs] of [[id,a,b],[other,b,a]]){
    const trip=commute(world,who,{action:"start",regionId,originId:mine.siteId});
    const neighbor=trip.places.find(p=>p.id===theirs.siteId);
    assert.equal(neighbor.accessible,false);
    assert.equal(neighbor.ownerId,"");
    assert.equal(neighbor.apartmentFloor,theirs.apartmentFloor);
    assert.equal(trip.origin.apartmentFloor,mine.apartmentFloor);
    assert.equal(exterior(world,who,"home",mine.siteId).apartmentFloor,mine.apartmentFloor);
    assert.ok(trip.frontages[mine.siteId].levels[0].pieces);
    assert.equal(trip.frontages[theirs.siteId].levels[0].pieces,undefined);
  }
  const session=who=>String(world.prepare("SELECT id FROM sessions WHERE character_id=?").get(who).id);
  assert.throws(()=>homeVisit(world,id,session(id),{action:"enter",ownerId:other}),{status:403});
  homeVisit(world,other,session(other),{action:"grant",ownerId:other,code:visitDirectory(world,id).code,access:"key"});
  const visit=homeVisit(world,id,session(id),{action:"enter",ownerId:other});
  assert.equal(visit.data.home.apartmentFloor,second);
  homeVisit(world,id,session(id),{action:"leave",ownerId:other,visitId:visit.visitId});
  changeHousing(world,id,{action:"move-out",version:housing(world,id).version,regionId,area:"city",listingId:"studio"});
  const vacancies=housing(world,id,regionId,undefined,undefined,"single",lot).streetParcel.availableUnits;
  assert.ok(vacancies.includes(first)&&!vacancies.includes(second));
  assert.deepEqual(housing(world,other).home,b);
});

test("the outer pavement stays dry on every coast and a full car length fits offshore",()=>{
  for(const point of [n=>[-n,100],n=>[width+n,100],n=>[100,-n],n=>[100,depth+n],n=>[-n,depth+n]]){
    for(const n of [0.01,4,6.35])assert.equal(openWater(regionId,...point(n)),false);
    for(const n of [6.37,8,12,15.9])assert.equal(openWater(regionId,...point(n)),true);
    assert.equal(openWater(regionId,...point(17)),false);
  }
});

test("an exact street quote uses the deed's region and area, and two simultaneous buyers pay for one parcel once",async t=>{
  const {db,tokens}=start(t);
  const live=new LiveService(db,reg,1,1);
  const server=createHttpServer(db,reg,live);
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  t.after(()=>{server.close();live.stop()});
  const request=async(i,path,body)=>{
    const res=await fetch("http://127.0.0.1:"+server.address().port+"/v1/"+path,{
      headers:{authorization:"Bearer "+tokens[i],"content-type":"application/json"},
      ...(body?{method:"POST",body:JSON.stringify(body)}:{})});
    return {status:res.status,data:await res.json()};
  };
  const shop={action:"chunks",regionId,x:245,z:250,shopHomes:true};
  const sales=async()=> (await request(0,"commute",shop)).data.chunks.flatMap(c=>c.sales);
  const [lot,shape,listingId]=(await sales()).find(([,size])=>size==="block");
  const cells=parcelLots(lot,shape),p=location(lot),area=areaAt(p.x,p.z);
  const query="housing?regionId="+regionId+"&lot="+lot+"&shape="+shape;
  assert.equal((await request(0,"housing?regionId=missing&lot="+lot)).status,404);
  assert.equal((await request(0,"commute",{...shop,regionId:"missing"})).status,404);
  for(const invalid of ["","fake","-1","2.75",String(width*depth/400)])
    assert.equal((await request(0,"housing?regionId="+regionId+"&lot="+invalid)).status,400);
  assert.equal((await request(0,query.replace("shape=block","shape=estate"))).status,400);
  const buyers=[0,1];
  const quotes=await Promise.all(buyers.map(i=>request(i,query+"&area=city")));
  const parcel={lot,shape,address:"Forged address"};
  const price=quotes[0].data.listings.find(m=>m.id===listingId).priceCents;
  assert.equal(listingId,"plot");
  assert.equal(area,"country");
  for(const {status,data} of quotes){
    assert.equal(status,200);
    assert.equal(data.area,area);
    assert.equal(data.streetParcel.lot,lot);
    assert.equal(data.streetParcel.shape,shape);
    assert.equal(data.streetParcel.address,streetAddress(lot,regionId));
    assert.equal(data.listings.find(m=>m.id===listingId).priceCents,price);
  }
  const purchase=i=>({action:"buy",regionId,area,listingId,parcel,version:quotes[i].data.version,expectedCents:-price});
  const walkthrough=await request(0,query+"&preview="+listingId);
  assert.equal(walkthrough.status,200);
  assert.equal(walkthrough.data.tourSite.id,"tour-"+lot);
  assert.equal(walkthrough.data.tourSite.snapshot.buildSite,true);
  assert.equal((await request(0,"housing",purchase(0))).status,409);
  await request(0,"commute",{...atSign(regionId,lot),y:3.1});
  assert.equal((await request(0,"housing",purchase(0))).status,409,"An upstairs pose cannot buy at street level");
  for(const i of buyers)assert.equal((await request(i,"commute",atSign(regionId,lot))).status,200);
  assert.equal((await request(0,"housing",{...purchase(0),expectedCents:-1})).status,409);
  const result=await Promise.all(buyers.map(i=>request(i,"housing",purchase(i))));
  assert.deepEqual(result.map(r=>r.status).sort(),[200,409]);
  const winner=result.findIndex(r=>r.status===200),loser=1-winner;
  const deed=result[winner].data.home;
  assert.equal(deed.listingId,listingId);
  assert.equal(deed.address,streetAddress(lot,regionId));
  assert.equal(deed.parcel.lot,lot);
  assert.equal(deed.parcel.shape,shape);
  assert.equal(deed.priceCents,price);
  assert.match(result[loser].data.error.message,/no longer available/);
  assert.equal((await request(loser,query)).status,409);
  assert.equal((await request(loser,query+"&preview="+listingId)).status,409);
  assert.equal((await request(loser,"housing?regionId="+regionId+"&lot="+cells[1])).status,409);
  assert.ok(!(await sales()).some(([n,size])=>parcelLots(n,size).some(cell=>cells.includes(cell))));
  for(const i of buyers){
    const {data}=await request(i,"housing");
    const bought=Number(i===winner);
    assert.equal(data.cashCents,quotes[i].data.cashCents-bought*price);
    assert.equal(data.version,quotes[i].data.version+bought);
    assert.equal(data.history.length,quotes[i].data.history.length+bought);
    assert.equal(!!data.home,!!bought);
  }
});

test("a restart preserves indoor, walking and seated returns separately from actual parking",t=>{
  const {db,id,other,act,travel,reopen}=start(t,true);
  const home=act("rent").home;
  const session=who=>db.prepare("SELECT id FROM sessions WHERE character_id=?").get(who).id;
  const visit=(who,action,params={})=>homeVisit(db,who,session(who),{action,ownerId:id,...params});
  const room=visit(id,"enter");
  visit(id,"sync",{visitId:room.visitId,version:room.version,x:5.12,y:7.22,yaw:.92});
  visit(id,"leave",{visitId:room.visitId});
  assert.equal(returnLocation(db,id).ownerId,id);
  const sitter=visit(id,"enter").people.find(p=>p.id===id);
  assert.deepEqual([sitter.x,sitter.y],[5.12,7.22]);
  assert.ok(Math.abs(sitter.yaw-.92)<1e-6);
  visit(id,"grant",{code:visitDirectory(db,other).code,access:"key"});
  const onFoot=()=>streetPresence(db,other,{regionId,mode:"foot",x:22,z:37,access:true});
  assert.deepEqual(onFoot().keys,[home.siteId]);
  visit(other,"enter");
  assert.equal(returnLocation(db,other).ownerId,id);
  visit(id,"grant",{code:visitDirectory(db,other).code,access:"none"});
  assert.deepEqual(returnLocation(db,other),{},"revoked guest falls back to their own residence");
  assert.deepEqual(onFoot().keys,[]);
  travel({originId:home.siteId});
  travel({action:"park",x:22,z:37.2,kind:"street",vehicle:"bike",yaw:Math.PI/2});
  const parked=travel().parking;
  streetPresence(db,id,{regionId,mode:"foot",x:1,z:23,yaw:1.2});
  leaveStreet(db,id);
  assert.equal(returnLocation(db,id).kind,"street");
  assert.deepEqual(travel({resume:true}).resume,{x:1,z:23,yaw:1.2,vehicle:""});
  streetPresence(db,id,{regionId,mode:"bike",vehicle:"bike",x:0,laneX:-1.5,z:42,yaw:1.6});
  leaveStreet(db,id);
  const restored=reopen(),next=commute(restored,id,{action:"start",regionId,resume:true});
  assert.deepEqual(next.resume,{x:-1.5,z:42,yaw:1.6,vehicle:"bike"});
  assert.deepEqual(next.parking,parked);
  streetPresence(restored,id,{regionId,mode:"car",vehicle:"not-owned",x:12,z:4,yaw:0});
  assert.equal(travel({resume:true}).resume.vehicle,"");
});

test("water recovery overrides impact debounce and restores the selected car and pedestrian at home after a restart",t=>{
  const {db,id,account,act,reopen,travel}=start(t,true);
  act("rent");
  const home=travel().origin;
  const away="us-gulf-coast",now=Date.now();
  const shop=(body,at=now)=>garage(db,reg,account,body,at);
  const lot=shop({action:"view"});
  const car=lot.offers.find(i=>i.sku.startsWith("puddlejumper-city-car"));
  const {sku,priceCents,monthlyCents}=car;
  const receipt=shop({action:"buy",revision:lot.revision,sku,priceCents,monthlyCents,financing:"loan",pickupRegion:away});
  travel({regionId:away});
  const drive=z=>streetPresence(db,id,{regionId:away,x:1780,z,yaw:0,vehicle:sku,mode:"car"},now);
  drive(1440);
  drive(1450); // Moving pose still dirty in the presence roster.
  assert.equal(shop({action:"impact",sku,mph:40}).damage,11);
  const body={action:"flood",sku,regionId:away,x:1780,z:1450.26,entryX:1780,entryZ:1447,
    placeId:"client-supplied",damage:1,price:1};
  const result=shop(body,now+1);
  assert.equal(result.damage,100);
  assert.equal(result.wearCents,monthlyCents);
  assert.equal(result.repairCents,Math.round(priceCents*.2));
  assert.equal(result.payoffCents,receipt.items[0].payoffCents);
  assert.equal(result.paintSeed,car.paintSeed);
  assert.equal(personalCosts(db,reg,id).items.find(v=>v.id===sku).monthlyCents,result.monthlyCents);
  assert.equal(result.regionId,regionId);
  assert.deepEqual(result.parking,{kind:"garage",x:home.x+(home.x%40===10?5:-5),z:home.z,
    yaw:home.facing>0?Math.PI:0,placeId:home.id});
  assert.equal(shop({action:"view"}).cash,receipt.cash);
  assert.equal(shop(body,now+2).replayed,true);
  assert.deepEqual({...returnLocation(db,id)},{kind:"street",regionId,siteId:home.id});
  const disk=reopen(),trip=travel({resume:true,originId:home.id});
  assert.deepEqual(trip.parking,result.parking);
  assert.equal(trip.damage,100);
  assert.equal(trip.resume,undefined);
  assert.equal(garage(disk,reg,account,{action:"view"}).items.find(v=>v.bay).damage,100);
  assert.deepEqual(travel({regionId:away,action:"frontage"}).parking,{});
});

test("a pedestrian may ask a stopped driver directly, with explicit consent and fresh proximity checks",t=>{
  const {db,id,other,account,travel}=start(t);
  const session=who=>String(db.prepare("SELECT id FROM sessions WHERE character_id=?").get(who).id);
  const at=Date.now(),delivery=8*21600000;
  const lot=garage(db,reg,account,{action:"view"},delivery);
  const {sku,priceCents,monthlyCents}=lot.offers.find(o=>o.sku==="puddlejumper-city-car-00");
  garage(db,reg,account,{action:"buy",sku,priceCents,monthlyCents,revision:lot.revision,financing:"cash",pickupRegion:regionId},delivery);
  const prior=travel().parking;
  const pose={x:51,z:37.2,yaw:1,speed:0,steer:0};
  const stand=(who,extra={})=>streetPresence(db,who,{...pose,mode:"foot",regionId,x:53,...extra},at,session(who));
  const send=(who,operation,body,elapsed=0)=>sharedRide(db,who,session(who),{operation,regionId,...body},at+elapsed);
  const ask=()=>send(other,"request",{driverId:id});
  const notice=who=>rideNotice(db,who,session(who),at);
  const drive=()=>stand(id,{mode:"car",stopped:true,vehicle:sku,x:51});
  stand(other);
  assert.throws(ask,{status:409});
  drive();
  stand(other,{x:100});
  assert.throws(ask,{status:409});
  stand(other,{x:57.1});
  assert.throws(ask,{status:409});
  stand(other,{x:57});
  const edge=ask();
  assert.throws(()=>send(id,"accept",{request:edge.request,pose:{...pose,x:50.8}}),{status:409});
  stand(other);
  const walked=ask();
  stand(other,{x:65});
  assert.throws(()=>send(id,"accept",{request:walked.request,pose}),{status:409});
  stand(other);
  const declined=ask();
  assert.equal(notice(id).name,"Jules");
  assert.throws(()=>send(other,"accept",{request:declined.request,pose}),{status:403});
  assert.throws(ask,{status:409});
  send(id,"decline",{request:declined.request});
  assert.match(notice(other).error,/declined/);
  const gone=ask();
  leaveStreet(db,id);
  assert.throws(()=>send(id,"accept",{request:gone.request,pose}),{status:409});
  assert.match(notice(other).error,/available/);
  drive();
  const moved=ask();
  assert.throws(()=>send(id,"accept",{request:moved.request,pose:{...pose,speed:10}}),{status:409});
  const pending=ask();
  const accepted=send(id,"accept",{request:pending.request,pose,controls:{volume:4,radio:1}});
  const joined=notice(other);
  assert.equal(joined.paintSeed,lot.offers.find(o=>o.sku===sku).paintSeed);
  assert.equal(travel().paintSeed,joined.paintSeed);
  assert.equal(joined.token,accepted.token);
  assert.equal(joined.peer.name,"Rory");
  assert.equal(joined.controls.volume,4);
  assert.throws(ask,{status:409});
  const {token}=accepted;
  const reply=send(other,"sync",{token,controls:{volume:2,glass1:2}});
  assert.equal(reply.controls.glass1,2);
  assert.equal(reply.controls.volume,2);
  assert.throws(()=>send(other,"sync",{token,controls:{volume:11}}),{status:400});
  send(id,"leave",{token,pose});
  assert.equal(send(other,"sync",{token}).ended,true);
  assert.deepEqual(travel().parking,prior);
});

test("crew board a stopped car directly with consent and control only their seat, climate and music",t=>{
  const {db,id,other,account,travel}=start(t);
  const session=who=>String(db.prepare("SELECT id FROM sessions WHERE character_id=?").get(who).id);
  const at=Date.now();
  const send=(who,operation,body,elapsed=0)=>sharedRide(db,who,session(who),{operation,regionId,...body},at+elapsed);
  const pose={x:70,z:37.2,yaw:Math.PI/2,speed:0,steer:0};
  meetCrew(db,reg,id,other);
  const delivery=8*21600000;
  const lot=garage(db,reg,account,{action:"view"},delivery);
  const {sku,priceCents,monthlyCents}=lot.offers.find(o=>o.sku==="puddlejumper-city-car-00");
  garage(db,reg,account,{action:"buy",sku,priceCents,monthlyCents,revision:lot.revision,financing:"cash",pickupRegion:regionId},delivery);
  const prior=travel().parking;
  const stand=(who,extra={})=>streetPresence(db,who,{...pose,mode:"foot",regionId,x:72,...extra},at,session(who));
  const drive=extra=>stand(id,{mode:"car",vehicle:sku,stopped:true,x:pose.x,...extra});
  const ask=body=>send(other,"request",{driverId:id,...body});
  const notice=who=>rideNotice(db,who,session(who),at);
  const board=()=>{
    const {request}=ask();
    assert.equal(notice(other).waiting,true);
    assert.equal(notice(id).request,request);
    return send(id,"accept",{request,pose,controls:{glass0:1,fan:2,radio:7,cue:10}});
  };
  stand(other);
  for(const operation of ["offer","nearby","join"])assert.throws(()=>send(id,operation,{vehicle:sku,pose}),{status:400});
  for(const extra of [{vehicle:"bike"},{stopped:false},{previewPaint:42}]){
    drive(extra);
    assert.throws(ask,{status:409});
  }
  drive();
  assert.equal(stand(other).players[0].stopped,true);
  assert.throws(()=>ask({regionId:"gb-london"}),{status:409});
  assert.throws(()=>ask({driverId:other}),{status:400});
  stand(other,{x:200});
  assert.throws(()=>ask({x:70,z:37.2}),{status:409});
  stand(other);
  const cancelled=ask();
  send(other,"cancel",cancelled);
  assert.equal(notice(id),undefined);
  const {token,peer}=board();
  assert.ok(peer.appearance);
  const joined=notice(other);
  assert.equal(joined.paintSeed,lot.offers.find(o=>o.sku===sku).paintSeed);
  assert.equal(travel().paintSeed,joined.paintSeed);
  assert.equal(joined.token,token);
  assert.equal(joined.vehicle,sku);
  assert.equal(joined.controls.glass0,1);
  assert.equal(joined.controls.fan,2);
  assert.deepEqual(Object.keys(joined.peer).sort(),["appearance","name"]);
  assert.throws(ask,{status:409});
  assert.throws(()=>send(other,"sync",{token,pose}),{status:403});
  assert.throws(()=>sharedRide(db,other,"other-session",{token,regionId,operation:"sync"},at),{status:403});
  for(const controls of [{glass0:1},{door0:1},{lights:1},{radio:-2},{radio:12},{cue:18000001},{heat:1.3},{extra:0}]){
    assert.throws(()=>send(other,"sync",{token,controls}));
  }
  const updated=send(other,"sync",{token,controls:{glass1:1,door1:1,heat:4,fan:1,radio:3,cue:1}},100);
  assert.ok(updated.revision>joined.revision);
  const picked=send(id,"sync",{token,revision:joined.revision},120);
  assert.equal(picked.controls.door1,1);
  assert.equal(picked.controls.cue,1);
  assert.deepEqual(send(other,"sync",{token,revision:picked.revision,lastPose:at},150),{});
  assert.throws(()=>send(id,"sync",{token,pose:{...pose,x:-100}}),{status:400});
  send(id,"sync",{token,pose:{...pose,x:69,speed:9}},200);
  const moving=send(other,"sync",{token,controls:{door1:1}},220);
  assert.equal(moving.pose.speed,9);
  assert.equal(moving.controls.door1,0);
  assert.equal(moving.controls.glass1,1);
  send(id,"leave",{token,pose:{...pose,x:20}},300);
  const stop=send(other,"sync",{token},350);
  assert.equal(stop.ended,true);
  assert.equal(stop.pose.x,20);
  assert.deepEqual(travel().parking,prior);
  const retry=board();
  assert.throws(()=>send(id,"leave",{token}),{status:409});
  send(other,"leave",{token:retry.token});
  assert.deepEqual(send(id,"sync",{token:retry.token}),{ended:true});
  const idle=board();
  assert.throws(()=>send(other,"sync",{token:idle.token},11000),{status:409});
  const last=board();
  db.prepare("DELETE FROM sessions WHERE character_id=?").run(other);
  assert.throws(()=>send(id,"sync",{token:last.token},1200),{status:409});
});

test("housing quotes use local cost and physical address band for rent, purchase and lease conversion",t=>{
  const {db,id,act,travel}=start(t);
  const offer=(area,region=regionId)=>housing(db,id,region,undefined,area).listings[0];
  const suburban=offer("suburb"),city=offer("city"),rural=offer("country");
  assert.equal(suburban.priceCents,1250000);
  assert.equal(suburban.rentCents,2800);
  assert.ok(city.rentCents>suburban.rentCents&&suburban.rentCents>rural.rentCents);
  assert.ok(offer("city","gb-london").priceCents>city.priceCents);
  assert.throws(()=>act("rent",{area:"free"}),{status:400});
  assert.throws(()=>act("rent",{area:"city",expectedCents:-rural.rentCents}),{status:409});
  assert.equal(db.prepare("SELECT count(*) n FROM residential_sites").get().n,0);
  for(const area of ["city","country","suburb"]){
    const listing=offer(area);
    const rental=act("rent",{area,expectedCents:-listing.rentCents}).home;
    const shop=travel().places.find(p=>p.mine);
    assert.equal(areaAt(shop.x,shop.z),area);
    assert.equal(rental.siteId,shop.id);
    assert.throws(()=>act("buy",{area:area==="country"?"suburb":"country"}),{status:409});
    assert.equal(act("buy",{expectedCents:-listing.priceCents}).home.siteId,rental.siteId);
    assert.equal(act("sell").home,null);
  }
});

test("authored addresses map to distinct plots, all active NPC and player businesses appear",t=>{
  const {db,id,account,travel}=start(t);
  const business=foundRestaurant(db,reg,account,{name:"Transit Cafe",regionId,finance:true});
  for(const {id:regionId,capacity} of db.prepare("SELECT * FROM regions").all()){
    const table=businessLots(regionId,capacity);
    assert.equal(new Set(table).size,capacity);
    assert.equal(new Set(table.flatMap(lot=>parcelLots(lot,"block"))).size,4*capacity);
    for(const [cell,n] of table.entries()){
      const p=location(n),site=addressPoint(regionId,cell);
      assert.ok(Math.abs(p.x-width*site.x)<45&&Math.abs(p.z-depth*site.y)<45);
    }
    const snapshot=travel({regionId});
    const active=db.prepare("SELECT id,build_width,build_height FROM restaurants WHERE status='active' AND region_id=?").all(regionId);
    for(const room of active){
      const venue=snapshot.places.find(place=>place.id===room.id);
      assert.equal(venue.shopShape,"block");
      assert.deepEqual([venue.buildWidth,venue.buildHeight],[room.build_width,room.build_height]);
      assert.ok(venue.address);
      assert.equal(venue.address,businessAddress(regionId,venue.cell));
    }
    const shared=db.prepare("SELECT place_id FROM district_parking WHERE region_id=? AND place_id LIKE 'public-%'").all(regionId);
    assert.deepEqual(snapshot.places.map(p=>p.id).sort(),[...active.map(p=>p.id),...shared.map(p=>p.place_id),
      "car-shop","car-shop-2","car-shop-3","car-shop-4","car-shop-5","pier-0","pier-1","pier-2",
      "fuel-0","fuel-1","fuel-2","fuel-3","fuel-4","clinic-0","clinic-1","clinic-2"].sort());
    const protectedLots=new Set([...table.flatMap(lot=>parcelLots(lot,"block")),...dealerLots(db,regionId,capacity),
      ...fishingSites(db,regionId,capacity).flatMap(lot=>parcelLots(lot,"block"))]);
    for(const pump of snapshot.places.filter(p=>p.kind==="fuel"||p.kind==="clinic")){
      const entrance=location(pump.firstLot);
      assert.equal(pump.x,entrance.x+10);
      assert.equal(pump.z,entrance.z);
      assert.ok(streetFront(regionId,pump.firstLot)&&!naturalWater(regionId,pump.x,pump.z));
      for(const cell of parcelLots(pump.firstLot,"block")){
        assert.ok(!protectedLots.has(cell));
        protectedLots.add(cell);
      }
    }
    const dealers=snapshot.places.filter(p=>p.kind==="dealer");
    assert.equal(new Set(dealers.map(p=>p.name)).size,5);
    assert.equal(new Set(dealers.slice(1).map(p=>[p.x>width/2,p.z>depth/2].join())).size,4);
    for(const shop of dealers)for(const other of dealers)
      if(shop!==other)assert.ok(Math.hypot(other.x-shop.x,other.z-shop.z)>320);
    const utilities=snapshot.places.filter(p=>["dealer","clinic","fuel","fishing"].includes(p.kind));
    assert.equal(utilities.length,16);
    for(const place of snapshot.places.filter(p=>p.kind==="parking")){
      const lot=Math.floor(place.z/20)*(width/20)+Math.floor(place.x/20);
      assert.equal(place.id,"public-"+lot);
      assert.ok(!protectedLots.has(lot));
      protectedLots.add(lot);
      assert.ok(snapshot.places.some(p=>p.kind==="restaurant"&&Math.hypot(p.x-place.x,p.z-place.z)<=76));
    }
    for(const place of utilities){
      const {x,z}=place.parkingLot;
      const lot=Math.floor(z/20)*(width/20)+Math.floor(x/20);
      assert.ok(!protectedLots.has(lot));
      protectedLots.add(lot);
      assert.equal(Math.max(Math.abs(Math.floor(x/40)-Math.floor(place.x/40)),Math.abs(Math.floor(z/40)-Math.floor(place.z/40))),1);
      assert.deepEqual(place.parkingLot,location(lot));
      const first=place.kind==="dealer"?0:6;
      for(let i=first;i<first+6;i++){
        const slot=publicBay(place,i);
        assert.ok(!openWater(regionId,slot.x,slot.z));
        assert.deepEqual([Math.floor(slot.x/20),Math.floor(slot.z/20)],[Math.floor(x/20),Math.floor(z/20)]);
        assert.deepEqual(checkedBay(db,regionId,id,"bike",slot),slot);
      }
    }
  }
  const target=travel({destinationId:business.id}).destination;
  assert.ok(target.mine&&target.accessible);
  assert.equal(target.name,"Transit Cafe");
  assert.equal(db.prepare("SELECT count(*) n FROM service_shifts").get().n,0);
  assert.equal(housing(db,id).home,null);
});

test("local crew members can commute before taking a job without reserving a seat",t=>{
  const {db,id,other,account}=start(t);
  manageCrew(db,reg,id,{action:"create"});
  const business=foundRestaurant(db,reg,account,{name:"Crew Cafe",regionId,finance:true});
  const route=()=>commute(db,other,{action:"start",regionId,destinationId:business.id}).destination;
  assert.throws(route,{status:409});
  meetCrew(db,reg,id,other);
  const place=route();
  assert.ok(place.crew&&place.accessible&&!place.mine&&!place.roleId);
  assert.equal(db.prepare("SELECT ready_until FROM crew_members WHERE character_id=?").get(other).ready_until,0);
  assert.equal(db.prepare("SELECT 1 FROM employments WHERE character_id=?").get(other),undefined);
  db.prepare("UPDATE characters SET home_region_id='gb-london' WHERE id=?").run(other);
  assert.throws(route,{status:409});
  db.prepare("UPDATE characters SET home_region_id=? WHERE id=?").run(regionId,other);
  manageCrew(db,reg,other,{action:"leave"});
  assert.throws(route,{status:409});
});

test("street walk-ins follow regional employment without hiding restaurants from sight",t=>{
  const {db,id,travel}=start(t);
  const shops=(area=regionId)=>travel({regionId:area}).places.filter(p=>p.kind==="restaurant"&&p.isNpc);
  const local=shops();
  assert.ok(local.length>1&&local.every(p=>!p.accessible));
  db.prepare(`INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at)
    VALUES('local-job',?,?,?,'server',?)`).run(id,local[0].id,regionId,Date.now());
  assert.ok(shops().some(p=>p.accessible&&p.id!==local[0].id));
  const remote=shops("gb-london");
  assert.ok(remote.length&&remote.every(p=>!p.accessible));
});

test("blocks persist across players and restart, overlay the live lots without duplicates or leaked owners",t=>{
  const {db,id,other,reopen,act,travel}=start(t,true);
  const home=act("rent").home;
  const count=()=>db.prepare("SELECT count(*) n FROM street_chunks").get().n;
  assert.equal(count(),0);
  const a=travel();
  assert.ok(count()<=9&&count()>=4);
  const cmd={action:"chunks",regionId,x:a.origin.x,z:a.origin.z};
  assert.deepEqual(commute(db,other,cmd).chunks,a.chunks);
  assert.equal(count(),a.chunks.length);
  const outsider=commute(db,other,{action:"start",regionId});
  const privateSite=outsider.places.find(p=>p.id===home.siteId);
  assert.equal(privateSite.ownerId,"");
  assert.equal(privateSite.accessible,false);
  assert.ok(!JSON.stringify(outsider).includes(id));
  assert.throws(()=>commute(db,other,{action:"start",regionId,destinationId:home.siteId}),{status:409});
  const lots=[...a.places,...a.chunks.flatMap(c=>c.buildings)].map(p=>p.x+" "+p.z);
  assert.equal(new Set(lots).size,lots.length);
  assert.throws(()=>travel({...cmd,x:NaN}),{status:400});
  assert.throws(()=>travel({...cmd,z:depth+21}),{status:400});
  const restored=reopen();
  assert.deepEqual(travel(cmd).chunks,a.chunks);
  assert.equal(housing(restored,id).home.siteId,home.siteId);
});

test("a pre-window family home has the same street-facing windows indoors and outdoors, without replacing the saved home",t=>{
  const {db,id,travel}=start(t);
  ensureResidence(db,id,Date.now());
  const old=housing(db,id).home.layout;
  for(const w of old.walls)if(w.edge==="south"&&w.y===old.height-1&&w.openingType==="window")w.openingType="solid";
  const before=JSON.stringify(old);
  db.prepare("UPDATE player_housing SET layout_json=? WHERE character_id=?").run(before,id);
  const home=housing(db,id).home;
  const positions=home.layout.walls.filter(w=>w.edge==="south"&&w.y===old.height-1&&w.openingType==="window").map(w=>w.x);
  const facade=cityResidences(db,home.regionId,id).find(h=>h.siteId===home.siteId).snapshot.levels[0];
  assert.deepEqual(positions,[2,3,14,15]);
  assert.deepEqual(facade.windows[2],positions);
  assert.equal(facade.pieces.length,old.objects.length);
  assert.equal(db.prepare("SELECT layout_json FROM player_housing WHERE character_id=?").get(id).layout_json,before);
});

test("committed walls and furniture project to nearby streets and the editor, with private glazing and no active visit",t=>{
  const {db,id,other,act,travel}=start(t);
  const house=act("buy",{listingId:"townhouse",area:"city"}).home;
  const site=house.siteId;
  const before=travel({originId:site});
  const anchor={action:"chunks",regionId,x:before.origin.x,z:before.origin.z};
  const initial=before.frontages[site];
  assert.equal(before.origin.stories,2);
  assert.deepEqual(initial.levels[0].windows[2],[2,3,14,15]);
  assert.deepEqual(initial.levels[1].windows[2],[2,3,9,14,15]);
  assert.equal(currentPresence(db,id),null);
  const {layout}=house;
  layout.walls.find(w=>w.edge==="south"&&w.x===3&&w.y===layout.height-1).openingType="solid";
  layout.walls.find(w=>w.edge==="south"&&w.x===4&&w.y===layout.height-1).openingType="window";
  layout.objects=[{id:"new-lamp",definitionId:"floor-lamp",x:2,y:layout.height-2,rotation:90}];
  const updated=act("save",{layout}).home;
  const snap=travel(anchor).frontages[site];
  assert.deepEqual(snap.levels[0].windows[2],[2,4,14,15]);
  assert.deepEqual(snap.levels[0].pieces,[["floor-lamp",2.5,layout.height-1.5,90,1,1]]);
  assert.ok(!JSON.stringify(snap).includes(updated.layout.objects[0].id));
  assert.deepEqual(exterior(db,id,"home",site).snapshot,snap);
  const neighbour=commute(db,other,anchor).frontages[site];
  assert.deepEqual(neighbour.levels[0],{windows:snap.levels[0].windows});
  assert.equal(travel({...anchor,x:0,z:0}).frontages[site],undefined);
  assert.equal(currentPresence(db,id),null);
  const session=db.prepare("SELECT id FROM sessions WHERE character_id=?").get(id).id;
  const joined=homeVisit(db,id,session,{action:"enter",ownerId:id});
  assert.deepEqual(joined.data.snapshot,snap);
  assert.equal(homeVisit(db,id,session,{action:"sync",ownerId:id,version:joined.version,visitId:joined.visitId,
    x:2.5,y:2.5,yaw:0}).data,undefined);
});

test("the window shares the street address and distant parking without ending the home visit",t=>{
  const {db,id,act,travel}=start(t);
  const site=act("rent",{area:"city"}).home.siteId;
  const session=db.prepare("SELECT id FROM sessions WHERE character_id=?").get(id).id;
  travel({action:"park",vehicle:"bike",kind:"street",x:10,z:2.8,yaw:Math.PI/2});
  homeVisit(db,id,session,{action:"enter",ownerId:id});
  const inside=travel({action:"frontage",originId:site});
  assert.equal(currentPresence(db,id),id);
  assert.equal(inside.origin.id,site);
  assert.equal(inside.parking.x,10);
  assert.ok(Math.hypot(inside.origin.x-10,inside.origin.z-2.8)>48);
  const outside=travel({originId:site});
  assert.equal(currentPresence(db,id),null);
  assert.deepEqual(outside.parking,inside.parking);
  assert.deepEqual(outside.chunks,inside.chunks);
});

test("parking persists, validates selected vehicle and curbs, and releases the garage on move-out",t=>{
  const {id,db,other,act,travel,reopen}=start(t,true);
  const site=act("rent").home.siteId;
  const p=travel().origin;
  const curb={action:"park",vehicle:"bike",kind:"street",x:10,z:2.8,yaw:Math.PI/2};
  assert.throws(()=>travel({...curb,x:2}),{status:400});
  assert.throws(()=>travel({...curb,vehicle:"car"}),{status:409});
  travel(curb);
  reopen();
  assert.equal(travel().parking.x,10);
  const garage={action:"park",vehicle:"bike",kind:"garage",x:p.x+(p.x%40===10?5:-5),z:p.z,placeId:site};
  assert.throws(()=>commute(reopen(),other,{...garage,regionId}),{status:403});
  travel(garage);
  assert.equal(travel().parking.placeId,site);
  act("move-out");
  assert.deepEqual(travel().parking,{});
});

function personalCar(db,account,now){
  const shop=body=>garage(db,reg,account,body,now);
  const list=shop({action:"view"});
  const {sku,priceCents,monthlyCents}=list.offers.find(i=>i.sku.startsWith("puddlejumper-city-car"));
  shop({action:"buy",revision:list.revision,sku,priceCents,monthlyCents,financing:"loan",pickupRegion:regionId});
  return sku;
}

test("restaurant blocks respect earlier deeds, gardens and bay reservations while excluding new sales",t=>{
  const {db,id,other,act,travel,reopen}=start(t,true);
  const shop=travel().places.find(p=>p.kind==="restaurant");
  const capacity=db.prepare("SELECT capacity FROM regions WHERE id=?").get(regionId).capacity;
  const lot=businessLots(regionId,capacity)[shop.cell];
  const cells=parcelLots(lot,"block");
  const [front,side,back,corner]=cells;
  for(const n of cells)assert.throws(()=>housing(db,id,regionId,undefined,undefined,"single",n),{status:409});
  const site=act("buy",{area:"suburb"}).home.siteId;
  const venue=()=>travel().places.find(p=>p.id===shop.id);
  for(const [neighbour,shape,expected] of [[side,"single","deep"],[corner,"wide","wide"],[corner,"corner","single"]]){
    db.prepare("UPDATE residential_sites SET lot=?,address='Saved Lane' WHERE site_id=?").run(neighbour,site);
    if(shape!=="single")db.prepare("INSERT OR REPLACE INTO residential_parcels(site_id,shape) VALUES(?,?)").run(site,shape);
    const current=venue();
    assert.equal(current.shopShape,expected);
    assert.equal(current.address,shop.address);
    const house=parcelLots(neighbour,shape);
    const used=parcelLots(front,current.shopShape);
    assert.ok(!used.some(n=>house.includes(n)));
    const nearby=travel({action:"chunks",x:shop.x,z:shop.z,shopHomes:true}).chunks;
    for(const chunk of nearby){
      assert.ok(!chunk.buildings.some(p=>cells.includes(Number(p.id.slice(4)))));
      assert.ok(!chunk.sales.some(([n,form])=>parcelLots(n,form).some(cell=>cells.includes(cell))));
    }
    const park=slot=>commute(db,other,{action:"park",regionId,vehicle:"bike",...slot});
    assert.throws(()=>park({...publicBay(shop,3),shopShape:"block"}),{status:400});
    assert.ok(park(publicBay(current,1)).ok);
  }
  const disk=reopen();
  const restore=()=>commute(disk,other,{action:"start",regionId});
  const saved=restore().places.find(p=>p.id===site);
  assert.deepEqual([saved.address,saved.x,saved.z,saved.parcelShape],["Saved Lane",location(corner).x,location(corner).z,"corner"]);
  assert.equal(restore().places.find(p=>p.id===shop.id).shopShape,"single");
  disk.prepare("DELETE FROM residential_sites WHERE site_id=?").run(site);
  const expanded=restore();
  assert.equal(expanded.places.find(p=>p.id===shop.id).shopShape,"block");
  assert.deepEqual(expanded.parking,publicBay(shop,1));
});

test("public bays have canonical poses, exclusive reservations and release on driving away",t=>{
  const {db,id,other,account,travel}=start(t);
  const now=Date.now(),vehicle=personalCar(db,account,now);
  const {places}=travel(),pier=places.find(p=>p.id==="pier-0"),restaurant=places.find(p=>p.kind==="restaurant");
  const park=(slot,who=id)=>commute(db,who,{action:"park",regionId,vehicle:who===id?vehicle:"bike",...slot},now);
  for(const place of [pier,places.find(p=>p.id==="fuel-0"),places.find(p=>p.id==="clinic-0"),places.find(p=>p.id==="car-shop-3"),restaurant]){
    const limit=place===restaurant?4:place.kind==="dealer"?6:12;
    for(let bay=0;bay<limit;bay++){
      const slot=publicBay(place,bay);
      assert.equal(park({...slot,yaw:1.2}).ok,true);
      assert.deepEqual(travel().parking,slot);
      assert.ok(Math.abs(slot.x-Math.round(slot.x/40)*40)>8);
      assert.throws(()=>park({...slot,x:slot.x+1}),{status:400});
      assert.throws(()=>park({...slot,bay:limit}),{status:400});
      assert.throws(()=>park({...slot,placeId:"bad"}),{status:400});
      assert.throws(()=>park(slot,other),{status:409});
      const fallback=park({...slot,curbIfTaken:true},other);
      assert.equal(fallback.parking.kind,"street");
      assert.deepEqual(commute(db,other,{action:"frontage",regionId}).parking,fallback.parking);
      assert.deepEqual(travel().parking,slot);
      const visitor=commute(db,other,{action:"places",regionId});
      assert.equal(visitor.places.find(p=>p.id===place.id).takenBays,1<<bay);
      assert.equal(travel({action:"places"}).places.find(p=>p.id===place.id).takenBays,undefined);
    }
    const slot=publicBay(place,limit-1);
    towDueCars(db,now+86400000);
    assert.deepEqual(travel().parking,slot);
    const drive={regionId,mode:"car",vehicle,x:slot.x,z:slot.z,stopped:true};
    streetPresence(db,id,drive,now);
    assert.throws(()=>park(slot,other),{status:409});
    const leave=Math.abs(Math.sin(slot.yaw))>.5?{x:Math.round(slot.x/40)*40}:{z:Math.round(slot.z/40)*40};
    const reply=streetPresence(db,id,{...drive,...leave,leavingLot:true},now+1000);
    assert.equal(reply.fallback.kind,"street");
    assert.equal(park(slot,other).ok,true);
  }
  db.prepare("UPDATE restaurants SET status='closed' WHERE id=?").run(restaurant.id);
  assert.equal(commute(db,other,{action:"start",regionId}).parking.kind,"street");
});

test("neighbour parking respects older gardens, hides one plot and keeps its address after sale and restart",t=>{
  const {db,id,travel,reopen,act}=start(t,true);
  const first=travel().places.find(p=>p.id==="car-shop");
  const lot=Math.floor(first.parkingLot.z/20)*(width/20)+Math.floor(first.parkingLot.x/20);
  const site=act("buy",{area:"suburb"}).home.siteId;
  // Reproduce an older district where a yard owns the otherwise best corner.
  db.prepare("UPDATE residential_sites SET lot=? WHERE site_id=?").run(parcelLots(lot,"block")[3],site);
  db.prepare("INSERT INTO residential_parcels VALUES(?,?)").run(site,"block");
  db.prepare("DELETE FROM district_parking WHERE region_id=? AND place_id=?").run(regionId,first.id);
  const shop=travel().places.find(p=>p.id===first.id);
  const {x,z}=shop.parkingLot,chosen=Math.floor(z/20)*(width/20)+Math.floor(x/20);
  assert.ok(!parcelLots(lot,"block").includes(chosen));
  for(const shape of ["single","deep","wide","corner","block"]){
    assert.throws(()=>housing(db,id,regionId,undefined,undefined,shape,chosen),{status:409});
  }
  const {chunks}=travel({action:"chunks",x,z,shopHomes:true});
  for(const c of chunks){
    assert.ok(!c.buildings.some(p=>p.id==="lot-"+chosen));
    assert.ok(!c.sales.some(([n,shape])=>parcelLots(n,shape).includes(chosen)));
  }
  db.prepare("DELETE FROM residential_sites WHERE site_id=?").run(site);
  const disk=reopen();
  const atlas=commute(disk,id,{action:"atlas",regionId});
  assert.deepEqual(atlas.places.find(p=>p.id===first.id).parkingLot,shop.parkingLot);
});

test("a manual exit keeps an aligned bay pose in either direction and rejects the aisle, crosswise, forged and taken spaces",t=>{
  const {db,id,other,travel,reopen}=start(t,true);
  const shop=travel().places.find(p=>p.id==="car-shop-2");
  const manual=(bay,dx,dz,turn)=>{const p=publicBay(shop,bay);return {...p,action:"park",vehicle:"bike",regionId,
    stopped:true,x:p.x+dx,z:p.z+dz,yaw:p.yaw+turn};};
  for(const args of [[0,.4,.23,Math.PI-.05],[3,.15,.3,.07],[4,.35,-.5,.15],[5,-.2,-.1,Math.PI+.12]]){
    const input=manual(...args);
    assert.equal(travel(input).ok,true);
    const saved=travel().parking;
    assert.equal(saved.placeId,shop.id);
    assert.deepEqual([saved.bay,saved.x,saved.z],[input.bay,input.x,input.z]);
    assert.ok(Math.abs(Math.cos(saved.yaw-input.yaw)-1)<1e-8);
    assert.throws(()=>commute(db,other,input),{status:409});
  }
  const prior=travel().parking;
  for(const args of [[0,1,0,0],[1,0,.6,0],[2,0,0,Math.PI/2],[3,0,0,.4],[4,.58,0,0],[5,0,-1,0]]){
    assert.throws(()=>travel(manual(...args)),{status:400});
  }
  assert.throws(()=>travel({...manual(4,0,0,0),placeId:"car-shop-1",parkingLot:shop.parkingLot}),{status:400});
  assert.throws(()=>travel({...manual(4,0,0,0),yaw:null}),{status:400});
  assert.deepEqual(commute(reopen(),id,{action:"start",regionId}).parking,prior);
});

test("late arrivals at a full pier and simultaneous tows get separate legal curb stops",t=>{
  const {db,id,other,travel}=start(t);
  const pier=travel().places.find(p=>p.id==="pier-0");
  const bay=publicBay(pier,2);
  const occupy=db.prepare(`INSERT INTO street_parking(character_id,sku,region_id,x,z,yaw,lot_id,bay,tow_at)
    VALUES(?,?,?,?,?,?,?,?,?)`);
  for(let i=0;i<12;i++){
    const slot=publicBay(pier,i);
    occupy.run(id,"lot-"+i,regionId,slot.x,slot.z,slot.yaw,pier.id,i,null);
  }
  const crowded={action:"park",regionId,vehicle:"bike",...bay,curbIfTaken:true};
  const positions=[];
  for(let i=0;i<22;i++){
    const stop=commute(db,other,crowded).parking;
    assert.equal(stop.kind,"street");
    const dx=Math.abs(stop.x-40*Math.round(stop.x/40)),dz=Math.abs(stop.z-40*Math.round(stop.z/40));
    const curb=dx<dz?curbOffset(Math.round(stop.x/40)*40,stop.z):curbOffset(stop.x,Math.round(stop.z/40)*40);
    assert.ok(Math.abs(Math.min(dx,dz)-curb)<.01 && Math.max(dx,dz)>=8);
    assert.ok(positions.every(p=>Math.hypot(p.x-stop.x,p.z-stop.z)>5.4));
    assert.deepEqual(commute(db,other,crowded).parking,stop);
    positions.push(stop);
    db.prepare("UPDATE street_parking SET sku=? WHERE character_id=? AND sku='bike'").run("overflow-"+i,other);
  }
  assert.equal(db.prepare("SELECT COUNT(*) n FROM street_parking WHERE lot_id=?").get(pier.id).n,12);
  for(let i=0;i<2;i++)occupy.run(id,"tow-"+i,regionId,1.5,12,0,null,null,100);
  towDueCars(db,100);
  const [a,b]=db.prepare("SELECT * FROM street_parking WHERE towed_at=100").all();
  assert.ok(!a.lot_id && !b.lot_id && Math.hypot(a.x-b.x,a.z-b.z)>5.4);
});

test("restaurant parties share municipal, venue and curb parking without personal or duplicate records",t=>{
  const {db,id,other,travel}=start(t);
  const now=Date.now();
  const {places}=travel();
  const shared=places.find(p=>p.kind==="parking");
  const site=places.find(p=>p.kind==="restaurant"&&Math.hypot(shared.x-p.x,shared.z-p.z)<=76);
  const bay=publicBay(shared,0);
  commute(db,id,{...bay,regionId,vehicle:"bike",action:"park"});
  db.prepare("INSERT INTO service_shifts(id,restaurant_id,state,opened_at,closes_at) VALUES(?,?,'open',?,?)")
    .run("evening",site.id,now,now+600000);
  const arrive=db.prepare("INSERT INTO parties(id,service_shift_id,size,state,service_phase,created_at) VALUES(?,'evening',?,'seated','ordering',?)");
  for(let i=0;i<30;i++)arrive.run("group-"+i,i%4+1,now+i);
  const stops=guestParking(db,regionId);
  assert.ok(stops.length>3&&stops.length<30);
  assert.equal(new Set(stops.map(([key,i])=>key+"/"+i)).size,stops.length);
  assert.ok(stops.some(([key,i])=>key===shared.id&&i>0));
  assert.ok(!stops.some(([key,i])=>key===shared.id&&i===0));
  assert.ok(stops.some(([key,i])=>key===site.id&&i<0));
  const occupied=stops.find(([key,i])=>key===site.id&&i>=0);
  const target=publicBay(site,occupied[1]);
  assert.throws(()=>commute(db,other,{...target,regionId,vehicle:"bike",action:"park"}),{status:409});
  assert.throws(()=>commute(db,other,{...target,regionId,vehicle:"bike",action:"park",kind:"street",stopped:true}),{status:409});
  assert.deepEqual(travel().guestParking,stops);
  const nearby={regionId,mode:"foot",x:site.x,z:site.z,parkingCheck:true};
  assert.deepEqual(streetPresence(db,other,nearby,now).guestParking,stops);
  const view=windowParking(db,regionId,site.id,now);
  assert.deepEqual(view,stops);
  assert.equal(windowParking(db,regionId,site.id,now+150),view);
  const live=new LiveService(db,reg,10,5,false,true,true);
  assert.deepEqual(live.snapshot("evening").restaurant.guestParking,stops);
  live.stop();
  assert.equal(streetPresence(db,other,{...nearby,parkingCheck:false},now+500).guestParking,undefined);
  db.prepare("UPDATE parties SET departed_at=? WHERE service_shift_id='evening'").run(now+1000);
  assert.deepEqual(streetPresence(db,other,nearby,now+2000).guestParking,[]);
  assert.deepEqual(windowParking(db,regionId,site.id,now+2000),[]);
  assert.ok(commute(db,other,{...target,regionId,vehicle:"bike",action:"park"}).ok);
});

test("ten real minutes after an unattended lane stop only the car is towed, including across restart",t=>{
  const {db,id,other,account,travel,reopen}=start(t,true);
  const now=Date.now(),vehicle=personalCar(db,account,now);
  const pier=travel().places.find(p=>p.id==="pier-0");
  const lane={regionId,action:"park",x:pier.x,z:pier.z-10+1.7,kind:"street",yaw:-Math.PI/2,vehicle,stopped:true,towAt:1};
  streetPresence(db,id,{regionId,mode:"car",vehicle,x:lane.x,z:lane.z},now-100);
  const {towAt}=commute(db,id,lane,now);
  assert.equal(towAt,now+600000);
  assert.equal(commute(db,id,lane,now+30000).towAt,towAt);
  const foot={regionId,mode:"foot",x:pier.x,z:pier.z-4,parkedSku:vehicle,towAt};
  streetPresence(db,id,foot,now+1000);
  const before=db.prepare("SELECT * FROM district_returns WHERE character_id=?").get(id);
  assert.equal(before.vehicle,"");
  const disk=reopen();
  const vehicleRow=()=>disk.prepare("SELECT * FROM street_parking WHERE character_id=? AND sku=?").get(id,vehicle);
  assert.equal(vehicleRow().tow_at,towAt);
  towDueCars(disk,towAt-1);
  assert.equal(vehicleRow().z,lane.z);
  assert.equal(streetPresence(disk,id,foot,towAt-1).parking,undefined);
  towDueCars(disk,towAt);
  const moved=vehicleRow();
  assert.equal(moved.tow_at,null);
  assert.equal(moved.towed_at,towAt);
  assert.ok(moved.lot_id);
  assert.deepEqual(disk.prepare("SELECT * FROM district_returns WHERE character_id=?").get(id),before);
  const notification=streetPresence(disk,id,foot,towAt+1);
  assert.equal(notification.parking.towedAt,towAt);
  assert.equal(notification.parking.kind,"lot");
  assert.equal(notification.parking.x,moved.x);
  assert.equal(streetPresence(disk,other,foot,towAt+1).parking,undefined);
  assert.deepEqual(commute(disk,id,{action:"start",regionId,resume:true},towAt+2).parking,notification.parking);
  towDueCars(disk,towAt+86400000);
  assert.deepEqual(vehicleRow(),moved);
});

test("the tow clock excludes curbside stops, active traffic, reboarding, bicycles and garages",t=>{
  const {db,id,other,account,travel,act}=start(t);
  const now=Date.now(),vehicle=personalCar(db,account,now);
  const stop={regionId,action:"park",kind:"street",vehicle,stopped:true,x:10,z:1.6,yaw:-Math.PI/2};
  const park=(fields={})=>commute(db,id,{...stop,...fields},now);
  const read=()=>db.prepare("SELECT * FROM street_parking WHERE character_id=? AND sku=?").get(id,vehicle);
  travel();
  for(const fields of [{z:2.8},{z:2.6},{x:2.8,z:22,yaw:0}]){
    assert.equal(park(fields).towAt,undefined);
    const legal=read();
    towDueCars(db,now+600001);
    assert.deepEqual(read(),legal);
  }
  const {towAt}=park({x:2.8,z:22,yaw:Math.PI/2});
  assert.equal(towAt,now+600000);
  const driver={regionId,mode:"car",vehicle,x:2.8,z:22,stopped:true};
  streetPresence(db,id,{...driver,previewPaint:2},now+100);
  assert.equal(read().tow_at,towAt);
  streetPresence(db,id,driver,towAt-1);
  assert.equal(read().tow_at,null);
  const stored=read();
  for(let i=0;i<20;i++)streetPresence(db,id,{...driver,x:0},towAt+i*1000);
  towDueCars(db,towAt+600000);
  assert.deepEqual(read(),stored);
  assert.equal(commute(db,other,{...stop,vehicle:"bike"},now).towAt,undefined);
  assert.throws(()=>park(),{status:409});
  commute(db,other,{...stop,vehicle:"bike",x:18},now);
  park();
  park({z:2.8,stopped:false});
  towDueCars(db,towAt);
  assert.equal(read().z,2.8);
  assert.equal(read().towed_at,null);
  act("rent");
  const home=travel().places.find(p=>p.kind==="home"&&p.mine);
  park({kind:"garage",placeId:home.id,x:home.x+(home.x%40===10?5:-5),z:home.z});
  const garage=read();
  towDueCars(db,towAt+600000);
  assert.deepEqual(read(),garage);
});

test("older lane stops get one grace period on upgrade while seated and curb returns stay intact",t=>{
  const {db,id,other,account,reopen}=start(t,true);
  const vehicle=personalCar(db,account,Date.now());
  db.exec(`DROP INDEX public_parking_space; DROP INDEX due_street_tows;
    ALTER TABLE street_parking DROP COLUMN bay;
    ALTER TABLE street_parking DROP COLUMN lot_id;
    ALTER TABLE street_parking DROP COLUMN towed_at;
    ALTER TABLE street_parking DROP COLUMN tow_at;`);
  const insert=db.prepare("INSERT OR REPLACE INTO street_parking(character_id,sku,region_id,x,z,yaw) VALUES(?,?,?,?,?,?)");
  insert.run(id,vehicle,regionId,10,1.7,-Math.PI/2);
  insert.run(id,"parallel",regionId,10,2.8,-Math.PI/2);
  insert.run(id,"angled",regionId,2.8,16,-Math.PI/2);
  insert.run(id,"bike",regionId,10,1.7,-Math.PI/2);
  insert.run(other,vehicle,regionId,11,1.7,-Math.PI/2);
  db.prepare("INSERT OR REPLACE INTO district_returns(character_id,kind,region_id,vehicle) VALUES(?,'street',?,?)")
    .run(other,regionId,vehicle);
  const now=Date.now();
  const upgraded=reopen();
  const deadlines=disk=>disk.prepare("SELECT character_id,sku,tow_at FROM street_parking WHERE tow_at IS NOT NULL ORDER BY sku").all();
  const rows=deadlines(upgraded);
  assert.deepEqual(rows.map(r=>r.sku).sort(),["angled",vehicle].sort());
  for(const row of rows){
    assert.equal(row.character_id,id);
    assert.ok(row.tow_at>=now+600000&&row.tow_at<=Date.now()+600000);
  }
  const restored=reopen();
  assert.deepEqual(deadlines(restored),rows);
  assert.match(restored.prepare("EXPLAIN QUERY PLAN SELECT * FROM street_parking WHERE tow_at<=? ORDER BY tow_at LIMIT 32")
    .get(now).detail,/due_street_tows/);
});

test("five walkable dealership blocks persist, mask scenery and avoid property sites",t=>{
  const {db,travel,other,act,reopen}=start(t,true);
  act("rent",{area:"city"});
  const shops=travel().places.filter(p=>p.kind==="dealer");
  assert.equal(shops.length,5);
  const capacity=Number(db.prepare("SELECT capacity FROM regions WHERE id=?").get(regionId).capacity);
  for(const shop of shops){
    assert.equal(shop.x%40,20);
    assert.equal(shop.z%40,10);
    assert.ok(shop.address);
    assert.deepEqual(commute(db,other,{action:"start",regionId,destinationId:shop.id}).destination,shop);
    const inBlock=p=>Math.floor(p.x/40)===Math.floor(shop.x/40)&&Math.floor(p.z/40)===Math.floor(shop.z/40);
    assert.equal(travel().places.filter(inBlock).length,1);
    assert.equal(businessLots(regionId,capacity).map(location).some(inBlock),false);
    assert.equal(travel({action:"chunks",x:shop.x,z:shop.z}).chunks.flatMap(c=>c.buildings).some(inBlock),false);
  }
  reopen();
  assert.deepEqual(travel({action:"places"}).places.filter(p=>p.kind==="dealer"),shops);
});

test("legacy single dealer and home parcel records migrate without relocating either address",t=>{
  const {db,travel,act,reopen}=start(t,true);
  const area="city",shape="deep";
  const {vacant,listings}=housingParcels(db,regionId,area,shape);
  const lot=vacant[0];
  const home=act("buy",{area,parcel:{lot,shape},expectedCents:-listings[0].priceCents}).home;
  const oldShop=travel({destinationId:"car-shop"}).destination;
  db.exec(`
    ALTER TABLE district_dealers RENAME TO shops;
    CREATE TABLE district_dealers(region_id TEXT PRIMARY KEY REFERENCES regions(id) ON DELETE CASCADE,first_lot INTEGER NOT NULL) WITHOUT ROWID;
    INSERT INTO district_dealers SELECT region_id,first_lot FROM shops WHERE branch=0;
    DROP TABLE shops;
    ALTER TABLE residential_parcels RENAME TO parcels;
    CREATE TABLE residential_parcels(site_id TEXT PRIMARY KEY REFERENCES residential_sites(site_id) ON DELETE CASCADE,
      shape TEXT NOT NULL CHECK(shape IN ('wide','deep','block'))) WITHOUT ROWID;
    INSERT INTO residential_parcels SELECT * FROM parcels;
    DROP TABLE parcels;`);
  const disk=reopen();
  const fresh=travel({originId:home.siteId,destinationId:"car-shop"});
  assert.equal(fresh.origin.address,home.address);
  assert.equal(fresh.origin.parcelShape,shape);
  assert.deepEqual(fresh.destination,oldShop);
  assert.equal(fresh.places.filter(p=>p.kind==="dealer").length,5);
  assert.deepEqual(disk.prepare("PRAGMA foreign_key_check").all(),[]);
  assert.ok(housingParcels(disk,regionId,area,"corner").vacant.length);
});

test("an L-shaped garden keeps clear setbacks, saves both wings, streams nearby and excludes the fourth address",t=>{
  const {db,id,other,act,travel,reopen}=start(t,true);
  const area="suburb",shape="corner";
  const lot=housingParcels(db,regionId,area,"block").vacant[0];
  const price=housingParcels(db,regionId,area,shape).listings[0].priceCents;
  const site=act("buy",{area,parcel:{lot,shape},expectedCents:-price}).home.siteId;
  const singles=housingParcels(db,regionId,area,"single");
  const quarters=parcelLots(lot,"block");
  assert.deepEqual(quarters.map(q=>singles.vacant.includes(q)),[false,false,false,true]);
  changeHousing(db,other,{action:"rent",listingId:"studio",version:0,regionId,area,
    parcel:{shape:"single",lot:quarters[3]},expectedCents:-singles.listings[0].rentCents});
  const {yard,exterior:base}=exterior(db,id,"home",site);
  assert.equal(yard.parcel.squares,3);
  assert.ok(yard.house.left>0&&yard.house.right<10&&yard.house.back> -9);
  const tile=([x,y])=>({x,y,surfaceId:"stone"});
  const lamp=([x,y])=>({x,y,definitionId:"lamp",rotation:0,colorId:"gold"});
  const save=(design,version=0)=>exterior(db,id,"home",site,{version,exterior:{...base,...design}});
  for(const pos of [[28,0],[0,-24],[14,-10],[27,-23],[11,-2],[13,-6],[5,-2],[-1,0],[12,5]]){
    assert.throws(()=>save({cells:[tile(pos)]}),{status:400});
    assert.throws(()=>save({objects:[lamp(pos)]}),{status:400});
  }
  for(const pos of [[1,-1],[10,1],[13,2],[6,2],[9,-3],[5,-1]])
    assert.throws(()=>save({objects:[lamp(pos)]}),{status:400});
  assert.throws(()=>save({cells:[tile([0,-9]),tile([0,-9])]}),{status:400});
  const cells=[[0,-2],[13,-8],[12,-9],[27,4],[14,4],[0,-23],[2,-23],[1,-23]].map(tile);
  const objects=[[0,-3],[11,-9],[8,2],[27,-9],[0,-23]].map(lamp);
  const design={...base,garageSide:"left",cells,objects};
  assert.deepEqual(save(design).exterior,design);
  const snapshot=travel({originId:site});
  const front=snapshot.frontages[site];
  assert.equal(snapshot.origin.exterior.cells,undefined);
  assert.equal(snapshot.origin.exterior.objects,undefined);
  assert.deepEqual(front.exterior.objects,objects);
  assert.deepEqual(front.exterior.paving[0],[0,-23,3,"stone"]);
  const far=travel({action:"chunks",x:snapshot.origin.x<width/2?width:0,z:0});
  assert.equal(far.frontages[site],undefined);
  const changed={...design,objects:objects.slice(1),garageSide:"right"};
  save(changed,1);
  assert.deepEqual(travel({originId:site}).frontages[site].exterior.objects,changed.objects);
  assert.deepEqual(exterior(reopen(),id,"home",site).exterior,changed);
});

test("a full block fits an uncompressed manor across the middle and protects its shifted approach",t=>{
  const {db,id,act,travel}=start(t);
  const area="suburb",shape="block",listingId="manor";
  const {vacant,listings}=housingParcels(db,regionId,area,shape);
  const offer=listings.find(entry=>entry.id===listingId);
  const {home}=act("buy",{listingId,area,parcel:{lot:vacant[0],shape},expectedCents:-offer.priceCents});
  const {yard,exterior:base,hasGarage}=exterior(db,id,"home",home.siteId);
  assert.deepEqual([home.layout.width,home.layout.height,hasGarage,yard.parcel.squares,yard.extension],[36,28,true,4,7]);
  // An 18 × 14 m house straddles the two front squares. The half-tile
  // door offset and setback round outwards for both garage orientations.
  assert.deepEqual(yard.house,{left:-12,right:7,back:-15});
  assert.deepEqual(yard.access,{left:-13,right:8,back:-16});
  const tile=([x,y])=>({x,y,surfaceId:"brick"});
  const lamp=([x,y])=>({x,y,definitionId:"lamp",rotation:90,colorId:"gold"});
  const save=(design,version=0)=>exterior(db,id,"home",home.siteId,{version,exterior:{...base,...design}});
  // The second frontage is stored at 14..27 and unfolds to -1..-14.
  for(const pos of [[0,-2],[14,-4],[25,-15],[6,-15],[27,-24],[28,2],[12,-6]]){
    assert.throws(()=>save({cells:[tile(pos)]}),{status:400});
    assert.throws(()=>save({objects:[lamp(pos)]}),{status:400});
  }
  const passage=[[7,-3],[26,-4],[4,-16],[14,2],[15,2],[16,2],[12,2]];
  for(const pos of passage)assert.throws(()=>save({objects:[lamp(pos)]}),{status:400});
  const cells=[...passage,[27,-23],[1,-17]].map(tile);
  const objects=[[27,-14],[8,-14],[1,-17],[27,-23],[5,2],[17,2]].map(lamp);
  const design={cells,objects,garageSide:"left"};
  assert.deepEqual(save(design).exterior,{...base,...design});
  assert.deepEqual(save({...design,garageSide:"right"},1).exterior.objects,objects);
  const visible=travel({originId:home.siteId});
  assert.equal(visible.origin.parcelShape,"block");
  assert.deepEqual(visible.frontages[home.siteId].exterior.objects,objects);
});

test("a full country block quotes the largest build grid and reserves both rear sections",t=>{
  const {db,id,act}=start(t);
  const area="country",shape="block",listingId="plot";
  const {vacant,listings}=housingParcels(db,regionId,area,shape);
  const offer=listings.find(entry=>entry.id===listingId);
  assert.deepEqual([offer.width,offer.height],[56,44]);
  const {home}=act("buy",{listingId,area,parcel:{lot:vacant[0],shape},expectedCents:-offer.priceCents});
  const {yard,exterior:base}=exterior(db,id,"home",home.siteId);
  assert.deepEqual([home.layout.width,home.layout.height,yard.extension,yard.uncovered],[56,44,7,true]);
  assert.deepEqual(yard.house,{left:-14,right:14,back:-23,front:0});
  assert.deepEqual(yard.access,{left:-15,right:15,back:-24,front:1});
  const save=(x,y)=>exterior(db,id,"home",home.siteId,{version:0,exterior:{...base,cells:[{x,y,surfaceId:"stone"}]}});
  for(const x of [0,14,27])assert.throws(()=>save(x,-23),{status:400});
  assert.equal(save(27,0).version,1);
});

test("garage parking follows a committed player opening, including after reload, relocation and demolition",t=>{
  const {db,id,other,act,travel,reopen}=start(t,true);
  const {home,construction}=act("buy",{listingId:"plot"});
  const site=home.siteId,layout=home.layout;
  const origin=()=>travel({originId:site}).origin;
  const x=origin().x+(origin().x%40===10?5:-5),z=origin().z;
  const park={action:"park",regionId,vehicle:"bike",kind:"garage",x,z,placeId:site};
  assert.equal(origin().hasGarage,false);
  assert.throws(()=>travel(park),/curb/);
  layout.garage={x:1,y:14};
  let cost=0;
  for(const tile of layout.cells){
    if(tile.x<1||tile.x>=9||tile.y>=14)continue;
    delete tile.unfinished;
    tile.surfaceId="white-hex";
    cost+=construction.floors[tile.surfaceId];
  }
  act("save",{layout,expectedCents:-cost});
  const place=origin();
  assert.deepEqual([place.buildSite,place.hasGarage,place.planWidth,place.planHeight,place.garage],
    [true,true,layout.width,layout.height,layout.garage]);
  assert.deepEqual(travel({originId:site}).frontages[site].garage,layout.garage);
  const editor=exterior(db,id,"home",site);
  assert.equal(editor.hasGarage,true);
  assert.throws(()=>exterior(db,id,"home",site,{version:editor.version,exterior:{...editor.exterior,garageSide:"right"}}),/floor plan/);
  const tree={x:Math.floor(editor.yard.custom.bay),y:3,definitionId:"maple",rotation:0,colorId:"gold"};
  assert.throws(()=>exterior(db,id,"home",site,{version:editor.version,exterior:{...editor.exterior,objects:[tree]}}),/driveway/);
  assert.throws(()=>commute(db,other,park),{status:403});
  assert.throws(()=>travel({...park,x:x+1}),/closer/);
  travel(park);
  assert.equal(travel().parking.placeId,site);
  layout.garage={x:2,y:14};
  for(const tile of layout.cells)if(tile.x===9&&tile.y<14){
    delete tile.unfinished;
    tile.surfaceId="white-hex";
  }
  act("save",{layout,expectedCents:-14*construction.floors["white-hex"]});
  const disk=reopen();
  const saved=commute(disk,id,{action:"start",regionId,originId:site});
  assert.deepEqual(saved.origin.garage,layout.garage);
  assert.deepEqual([saved.parking.kind,saved.parking.x,saved.parking.z],["garage",x,z]);
  layout.garage=null;
  changeHousing(disk,id,{action:"save",regionId,version:housing(disk,id).version,layout,expectedCents:0});
  assert.equal(commute(disk,id,{action:"start",regionId}).parking.kind,"street");
  assert.equal(towHome(disk,id,regionId,"bike").parking.kind,"street");
  assert.throws(()=>commute(disk,id,park),/curb/);
});

test("a legacy border planting can be repainted but its tile is reserved once moved",t=>{
  const {db,id,act}=start(t);
  const site=act("buy",{listingId:"townhouse",area:"city"}).home.siteId;
  const {exterior:base}=exterior(db,id,"home",site);
  const lamp={definitionId:"lamp",x:0,y:-5,rotation:0,colorId:"gold"};
  const save=(prop,version)=>exterior(db,id,"home",site,{version,exterior:{...base,objects:[prop]}});
  assert.throws(()=>save(lamp,0),{status:400});
  db.prepare("INSERT INTO property_exteriors(home_id,version,design) VALUES(?,1,?)")
    .run(site,JSON.stringify({...base,objects:[lamp]}));
  const repainted={...lamp,colorId:"sage"};
  assert.deepEqual(save(repainted,1).exterior.objects,[repainted]);
  assert.equal(save({...repainted,y:2},2).version,3);
  assert.throws(()=>save(lamp,3),{status:400});
});

test("a lot purchase charges once and collects the selected car outside without moving other vehicles",t=>{
  const {db,travel,account,id,reopen}=start(t,true);
  const shop=travel({destinationId:"car-shop-4"}).destination;
  const delivery=8*21600000;
  const view=()=>garage(db,reg,account,{action:"view"},delivery);
  const initial=view();
  const deal=initial.offers.find(o=>o.sku==="puddlejumper-city-car-00");
  const offer={...deal,key:deal.sku};
  const opts={action:"buy",sku:deal.sku,revision:initial.revision,financing:"cash",priceCents:deal.priceCents,monthlyCents:deal.monthlyCents,pickupRegion:regionId,pickupShop:shop.id};
  assert.throws(()=>garage(db,reg,account,{...opts,pickupShop:"car-shop-6"},delivery),{status:409});
  assert.throws(()=>garage(db,reg,account,{...opts,pickupRegion:undefined},delivery),{status:400});
  travel({action:"park",vehicle:"bike",kind:"street",x:10,z:2.8,yaw:Math.PI/2});
  assert.throws(()=>garage(db,reg,account,{...opts,priceCents:1},delivery),{status:409});
  assert.throws(()=>garage(db,reg,account,{...opts,monthlyCents:0},delivery),{status:409});
  assert.throws(()=>garage(db,reg,account,{...opts,action:"select"}),{status:409});
  assert.deepEqual(view(),initial);
  assert.equal(travel().vehicle,"bike");
  assert.equal(db.prepare("SELECT COUNT(*) n FROM street_parking WHERE character_id=?").get(id).n,1);
  const receipt=garage(db,reg,account,opts,delivery);
  assert.equal(receipt.cash,initial.cash-opts.priceCents);
  assert.equal(receipt.pickup.x,shop.x+6);
  assert.equal(receipt.pickup.z,shop.z-10+2.8);
  assert.equal(travel().vehicle,offer.key);
  assert.throws(()=>garage(db,reg,account,opts),{status:409});
  assert.equal(view().cash,receipt.cash);
  assert.equal(db.prepare("SELECT x FROM street_parking WHERE character_id=? AND sku='bike'").get(id).x,10);
  travel({action:"park",vehicle:offer.key,...receipt.pickup});
  reopen();
  assert.deepEqual(travel().parking,receipt.pickup);
});

test("exterior edits validate property ownership, rentals, paths, budgets and concurrent saves",t=>{
  const {db,id,other,account,act,travel}=start(t);
  const site=act("rent").home.siteId;
  const business=foundRestaurant(db,reg,account,{name:"Roof Garden",regionId,finance:true}).id;
  const basic=exterior(db,id,"home",site);
  const tree={x:0,y:0,definitionId:"maple",rotation:90,colorId:"sage"};
  const design={...basic.exterior,objects:[tree],cells:[{x:5,y:2,surfaceId:"brick"}]};
  const save=(exteriorData)=>exterior(db,id,"home",site,{version:0,exterior:exteriorData});
  assert.throws(()=>exterior(db,other,"restaurant",business),{status:403});
  assert.throws(()=>exterior(db,other,"home",site),{status:403});
  assert.throws(()=>save({...design,wallColorId:"sky"}),{status:403});
  assert.throws(()=>save({...design,garageSide:"left"}),{status:403});
  assert.throws(()=>save({...design,garageSide:"street"}),{status:400});
  assert.throws(()=>exterior(db,id,"restaurant",business,{version:0,exterior:{...design,garageSide:"left"}}),{status:400});
  for(const objects of [[tree,tree],[{...tree,x:5}],[{...tree,x:9}],[{...tree,rotation:-5}],[{...tree,definitionId:"bogus"}],Array(25).fill(tree)])
    assert.throws(()=>save({...design,objects}),{status:400});
  assert.equal(save(design).version,1);
  assert.throws(()=>save(design),{status:409});
  const street=travel({originId:site});
  const {objects,cells,...finishes}=design;
  assert.deepEqual(street.places.find(p=>p.id===site).exterior,finishes);
  assert.deepEqual(street.frontages[site].exterior,{...finishes,objects,paving:[[5,2,1,"brick"]]});
  const next={...design,roof:{styleId:"hip",colorId:"terracotta"}};
  act("buy");
  assert.equal(exterior(db,id,"home",site,{version:1,exterior:next}).version,2);
  assert.equal(exterior(db,id,"restaurant",business,{version:0,exterior:next}).version,1);
  act("sell");
  assert.equal(db.prepare("SELECT count(*) n FROM property_exteriors").get().n,1);
  assert.deepEqual(travel({destinationId:business}).destination.exterior,next);
});

test("relocating the garage preserves the saved vehicle, street address, garden and driveway after restart",t=>{
  const {db,id,act,travel,reopen}=start(t,true);
  const site=act("buy").home.siteId;
  const p=travel().origin;
  const bay={action:"park",vehicle:"bike",kind:"garage",x:p.x+(p.x%40===10?5:-5),z:p.z,placeId:site};
  travel(bay);
  const initial=exterior(db,id,"home",site);
  const side=initial.flipPlan?"right":"left";
  const garden={...initial.exterior,objects:[{definitionId:"maple",x:2,y:2,rotation:90,colorId:"gold"}]};
  const changes={...garden,garageSide:side};
  exterior(db,id,"home",site,{version:0,exterior:changes});
  assert.throws(()=>exterior(db,id,"home",site,{version:0,exterior:garden}),{status:409});
  const disk=reopen();
  const after=travel({originId:site,action:"frontage"});
  assert.deepEqual(after.frontages[site].exterior.objects,changes.objects);
  assert.equal(after.origin.exterior.garageSide,changes.garageSide);
  assert.equal(after.origin.address,p.address);
  assert.equal(after.parking.placeId,site);
  assert.equal(after.parking.x,bay.x);
  assert.equal(after.parking.z,bay.z);
  // A pre-update editor does not know the side field.
  assert.deepEqual(exterior(disk,id,"home",site,{version:1,exterior:garden}).exterior,changes);
  assert.throws(()=>exterior(disk,id,"home",site,{version:2,exterior:{...changes,objects:[{...garden.objects[0],x:9}]}}),{status:400});
});

test("a key granted during a drive reaches the friend's GPS places without leaving a visit",t=>{
  const {db,id,other,act}=start(t);
  act("rent");
  const session=who=>String(db.prepare("SELECT id FROM sessions WHERE character_id=?").get(who).id);
  const drive=params=>commute(db,other,{regionId,...params});
  const hostHome=places=>places.find(p=>p.kind==="home"&&!p.mine);
  // Jules heads out before Rory hands over a key.
  const before=drive({action:"start"});
  assert.equal(hostHome(before.places).accessible,false);
  assert.equal(hostHome(before.places).name,"Private home");
  homeVisit(db,id,session(id),{action:"grant",ownerId:id,code:visitDirectory(db,other).code,access:"key"});
  const refreshed=drive({action:"places"});
  assert.deepEqual(Object.keys(refreshed).sort(),["places","regionId"]);
  assert.equal(refreshed.regionId,regionId);
  const home=hostHome(refreshed.places);
  assert.equal(home.accessible,true);
  assert.equal(home.ownerId,id);
  assert.match(home.name,/^Rory/);
  assert.deepEqual(refreshed.places.map(p=>p.id),before.places.map(p=>p.id));
  // Looking out a window refreshes places too. That must never end the visit.
  homeVisit(db,other,session(other),{action:"enter",ownerId:id});
  assert.equal(currentPresence(db,other),id);
  drive({action:"places"});
  assert.equal(currentPresence(db,other),id);
  // A revoked key disappears on the next refresh.
  homeVisit(db,id,session(id),{action:"grant",ownerId:id,code:visitDirectory(db,other).code,access:"none"});
  assert.equal(hostHome(drive({action:"places"}).places).accessible,false);
});

test("perimeter lanes stream the nearest chunks instead of failing",t=>{
  const {db,id}=start(t);
  const chunks=(x,z)=>commute(db,id,{action:"chunks",regionId,x,z});
  const ids=r=>r.chunks.map(c=>c.x+","+c.z).sort();
  // The outer lane of each edge road sits up to half a lane outside the district.
  assert.deepEqual(ids(chunks(-3,500)),ids(chunks(0,500)));
  assert.deepEqual(ids(chunks(width+3,500)),ids(chunks(width,500)));
  assert.deepEqual(ids(chunks(500,-3)),ids(chunks(500,0)));
  assert.deepEqual(ids(chunks(500,depth+3)),ids(chunks(500,depth)));
  for(const [x,z] of [[-25,500],[width+25,500],[500,-25],[500,depth+25],[Number.NaN,500],["10",500],[500,null]])
    assert.throws(()=>chunks(x,z),/Stay within this district/);
});
