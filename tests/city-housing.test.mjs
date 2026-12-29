import assert from "node:assert/strict";
import {mkdtempSync,rmSync} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";
import test from "node:test";
import {authenticateSession,signup} from "../dist/server/auth.js";
import {cityPresence} from "../dist/server/city-presence.js";
import {cityRoomPoint,cityWakePoint} from "../dist/server/city-home-frame.js";
import {cityBusinesses,cityHome,cityHouses,getCity,localLandFactor} from "../dist/server/city-world.js";
import {LiveService} from "../dist/server/live-service.js";
import {phoneFood} from "../dist/server/restaurant-logos.js";
import {employmentDetails} from "../dist/server/npc-jobs.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {homeVisit,visitDirectory} from "../dist/server/home-visits.js";
import {household} from "../dist/server/household.js";
import {compactHomePlan,furnitureById,homeFloors,reachableForWake,storageLimit} from "../dist/server/home-layout.js";
import {chooseStartingHome,cityResidences,housing,housingCheckout,housingSummary,retrofitStockHomes} from "../dist/server/housing.js";
import {buyStartingCar} from "../dist/server/starting-car.js";
import {train} from "../dist/server/training.js";
import {buildDeed} from "../tools/three/deed-fixture.mjs";
import {residence} from "../tools/three/city-houses.mjs";
const reg=loadContent();
const region="us-gulf-coast";
function fixture(t,file=":memory:"){
  const db=createDatabase(file,reg);
  t.after(()=>{if(db.isOpen)db.close();});
  function player(name){
    const {account,sessionToken}=signup(db,reg,{username:name,email:name+"@test.invalid",password:"LocalTesting123!",displayName:name});
    const id=account.characterId,{sessionId}=authenticateSession(db,sessionToken);
    train(db,reg,id,{starter:true,points:1,strengths:["dexterity","dexterity","luck","stamina","intellect"],skills:["cook-fundamental-1"]});
    buyStartingCar(db,reg,id,{bike:true});
    db.prepare("UPDATE characters SET cash_cents=200000000 WHERE id=?").run(id);
    return {id,sessionId};
  }
  return {db,player};
}

function quote(db,p,site,floor,action="buy"){
  const market=housing(db,p.id,site.region,undefined,undefined,site.shape,site.lot);
  assert.equal(market.listings.length,1);
  const offer=market.listings[0];
  assert.equal(offer.id,site.model);
  assert.equal(market.streetParcel.widthM,site.width);
  assert.equal(market.streetParcel.depthM,site.depth);
  assert.equal(market.streetParcel.id,site.id);
  assert.equal(market.streetParcel.revision,site.revision);
  return {action,parcel:market.streetParcel,version:market.version,area:site.area,regionId:site.region,
    listingId:offer.id,apartmentFloor:floor,move:true,
    expectedCents:(market.home?.saleCents??0)-(action==="rent"?offer.rentCents:offer.priceCents)};
}
function walk(db,p,site,now,point=site.sign){
  const send=(body,time)=>cityPresence(db,p.id,p.sessionId,{regionId:site.region,revision:site.revision,...body},time);
  send({action:"start"},now-1700000);
  send({action:"presence",mode:"foot",x:point[0],y:site.padCm*.01,z:point[1],yaw:0},now);
}
const act=(db,p,body,now)=>housingCheckout(db,p.id,p.sessionId,body,now);
const visit=(db,p,body,now)=>homeVisit(db,p.id,p.sessionId,body,now);

// Check the whole footprint and the walkable side of each fitting, not
// just its anchor. Positive Y is south. A clockwise quarter turn faces west.
function checkRooms(plan){
  for(const [i,level] of homeFloors(plan).entries()){
    const clear=reachableForWake(plan,i);
    const surface=(x,y)=>level.cells[y*level.width+x]?.surfaceId;
    const pieces=level.objects.map(({id,definitionId,x,y,rotation})=>{
      const {category,width,height}=furnitureById.get(definitionId);
      const [w,h]=rotation%180?[height,width]:[width,height];
      const [dx,dy]=[[0,1],[-1,0],[0,-1],[1,0]][rotation/90];
      return {id,category,x,y,w,h,dx,dy,frontX:x+Math.floor((w+dx*(w+1))/2),frontY:y+Math.floor((h+dy*(h+1))/2)};
    });
    if(!i)for(const kind of ["range","fridge","toilet","shower","vanity"])assert.ok(pieces.some(p=>p.category===kind),kind);
    if(!i)assert.ok(pieces.some(p=>["table-two","coffee-table","island","counter"].includes(p.category)),"no serving surface");
    for(const {id,category,x,y,w,h,dx,dy,frontX,frontY} of pieces){
      if(category==="desk"){
        assert.ok(pieces.some(p=>p.category==="chair"&&p.x===frontX&&p.y===frontY&&p.dx===-dx&&p.dy===-dy),id+" desk faces away from its chair");
        continue;
      }
      if(category==="chair"){
        assert.ok(pieces.some(p=>["table-two","desk"].includes(p.category)&&frontX>=p.x&&frontX<p.x+p.w&&frontY>=p.y&&frontY<p.y+p.h),id+" turned away from work surface");
        continue;
      }
      const kitchen=["range","fridge","sink","counter-sink","washer","island"].includes(category);
      const bathroom=["toilet","shower","vanity"].includes(category);
      if(!kitchen&&!bathroom)continue;
      const expected=kitchen?"terrazzo":"white-hex";
      for(let a=x;a<x+w;a++)for(let b=y;b<y+h;b++)assert.equal(surface(a,b),expected,id+" in wrong room");
      assert.equal(surface(frontX,frontY),expected,id+" faces out of its room");
      assert.ok(clear(frontX,frontY),id+" has no usable approach");
    }
  }
}

test("every shipped apartment, cottage, terrace and manor has accessible kitchens, desks and separate bathroom fittings",()=>{
  for(const [key,site] of [["studio",cityHouses.studio],["cottage",cityHouses.cottage],["townhouse",cityHouses.terrace],
    ...cityHouses.manors.map(site=>["manor",site])]){
    const fresh=residence(key,key==="manor"?cityHouses.manors.indexOf(site):0);
    assert.deepEqual(site,JSON.parse(JSON.stringify(fresh)),key+" stale survey");
    checkRooms(site.layout);
  }
});

test("only a stock kitchenette with room for one more piece receives the breakfast counter",t=>{
  const {db,player}=fixture(t),owner=player("Shiro"),now=Date.now();
  const site=getCity("jp-kanto").ordinary.find(p=>p.address==="17 Shiro Way");
  walk(db,owner,site,now);
  act(db,owner,quote(db,owner,site,1),now);
  const read=db.prepare("SELECT version,layout_json,storage_json FROM player_housing WHERE character_id=?");
  const current=read.get(owner.id),old=JSON.parse(current.layout_json);
  const bar=old.objects.pop();
  assert.equal(bar.definitionId,"counter");
  const clear=reachableForWake(JSON.parse(current.layout_json),0);
  assert.ok(clear(bar.x+1,bar.y)&&clear(bar.x+1,bar.y+1)&&clear(5,7),"blocked counter or entry");
  const edited=structuredClone(old);
  edited.objects.find(p=>p.definitionId==="rug").rotation=180;
  const packed=Array.from({length:storageLimit-old.objects.length},(_,i)=>({id:"extra-"+i,definitionId:"chair"}));
  db.prepare("INSERT OR IGNORE INTO application_meta(key,value) VALUES ('fitted_kitchens_v1','1')").run();
  for(const [layout,storage,eligible] of [[edited,[],false],[old,packed,false],[old,packed.slice(0,1),true]]){
    db.prepare("UPDATE player_housing SET layout_json=?,storage_json=? WHERE character_id=?")
      .run(JSON.stringify(layout),JSON.stringify(storage),owner.id);
    db.prepare("DELETE FROM application_meta WHERE key='fitted_kitchens_v2'").run();
    const before=read.get(owner.id);
    retrofitStockHomes(db);
    retrofitStockHomes(db);
    const after=read.get(owner.id);
    assert.equal(after.version,before.version+Number(eligible));
    assert.equal(after.storage_json,before.storage_json);
    assert.equal(after.layout_json,eligible?current.layout_json:before.layout_json);
  }
});

test("151 Danneel Street keeps the open kitchen and private bath through the tour and deed transfer",t=>{
  const {db,player}=fixture(t),owner=player("Danneel");
  const site=getCity(region).ordinary.find(p=>p.address==="151 Danneel Street");
  assert.equal(site.homePlan,"terrace");
  const before=housing(db,owner.id,region,site.model,site.area,site.shape,site.lot);
  const plan=before.home.layout;
  checkRooms(plan);
  assert.deepEqual(plan.stairs,{x:10,y:11,width:2,height:3});
  const range=plan.objects.find(p=>p.definitionId==="range"),table=plan.objects.find(p=>p.definitionId==="table-two");
  assert.ok(range.x>=11&&table.x>=11);
  assert.ok(plan.walls.some(w=>w.edge==="south"&&w.y===4&&w.x===9&&w.openingType==="door"));
  assert.ok(!plan.walls.some(w=>w.edge==="south"&&w.y<=table.y&&w.x===table.x),"wall cuts kitchen off from table");
  const now=Date.now();
  walk(db,owner,site,now);
  const bought=act(db,owner,quote(db,owner,site),now);
  assert.deepEqual(bought.home.layout,plan);
  const house=cityResidences(db,region,owner.id,now).find(h=>h.lot===site.lot);
  assert.deepEqual(house.layout,plan);
  assert.deepEqual(house.snapshot,before.tourSite.snapshot);
});

test("the same numbered street address follows a restaurant from the property market to the job and Food apps",t=>{
  const {db,player}=fixture(t),worker=player("Carmen");
  const live=LiveService.career(db,reg);
  t.after(()=>live.stop());
  const city=getCity(region);
  const map=live.listWorld().countries.flatMap(c=>c.regions).find(r=>r.id===region);
  const rows=live.listRestaurants(region);
  const food=phoneFood(db,worker.id,{regionId:region}).restaurants;
  const {commercial,walks}=cityBusinesses(db,region);
  assert.ok(commercial.length&&walks.length);
  for(const site of commercial)assert.equal(site.address,map.market.cells[site.cell].address);
  for(const walk of walks){
    const id=walk.restaurantId,cell=walk.venue.cell,address=city.venues[cell].address;
    assert.ok(address);
    assert.equal(walk.address,address);
    assert.equal(map.market.cells[cell].address,address);
    assert.equal(map.sites.find(r=>r.id===id).address,address);
    assert.equal(rows.find(r=>r.id===id).address,address);
    assert.equal(food.find(r=>r.id===id).address,address);
  }
  const target=walks.find(w=>w.built);
  assert.equal(live.getRestaurant(target.restaurantId).address,target.address);
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,'server',?)")
    .run("regional-job",worker.id,target.restaurantId,region,Date.now());
  assert.equal(employmentDetails(db,worker.id).address,target.address);
});

test("a family's first arrival and invited visitors follow the selected address when a street label changes",t=>{
  const {db,player}=fixture(t),owner=player("Val"),visitor=player("Emory");
  const listings=()=>housing(db,owner.id,region,undefined,undefined,undefined,undefined,undefined,true,true).cityListings;
  const offers=listings().filter(p=>p.id==="house");
  assert.ok(offers.some(p=>p.parcel.widthM<=16));
  assert.ok(offers.some(p=>p.parcel.widthM>=55));
  assert.deepEqual(offers,listings().filter(p=>p.id==="house"));
  const distance=p=>Math.hypot(p.parcel.sign[0]-getCity(region).trip.unit.sign[0],p.parcel.sign[1]-getCity(region).trip.unit.sign[1]);
  const chosen=offers.find(p=>distance(p)>2000&&p.parcel.widthM<=16);
  assert.ok(chosen);
  chooseStartingHome(db,owner.id,{regionId:region,action:"family",area:chosen.area,parcel:chosen.parcel});
  const arrival=()=>cityPresence(db,owner.id,owner.sessionId,{regionId:region,action:"start"}).spawn;
  const [x,z]=chosen.parcel.sign;
  let spawn=arrival();
  assert.ok(Math.hypot(spawn.x-x,spawn.z-z)<3);
  db.prepare("UPDATE residential_sites SET address='Older surveyed street' WHERE character_id=?").run(owner.id);
  db.prepare("UPDATE city_returns SET revision='old' WHERE character_id=?").run(owner.id);
  spawn=arrival();
  assert.ok(Math.hypot(spawn.x-x,spawn.z-z)<3);
  const deed=housingSummary(db,owner.id);
  assert.equal(deed.address,chosen.address);
  assert.equal(deed.parcel.address,chosen.address);
  const now=Date.now();
  visit(db,owner,{action:"grant",code:visitDirectory(db,visitor.id,now).code,access:"key"},now);
  const friend=visitDirectory(db,visitor.id,now).homes.find(h=>h.ownerId===owner.id);
  assert.equal(friend.address,chosen.address);
  assert.equal(friend.parcel.address,chosen.address);
  assert.equal(cityResidences(db,region,visitor.id,now)[0].address,chosen.address);
});

test("Tokyo apartments offer and reserve the 19th landing above a public lobby",t=>{
  const {db,player}=fixture(t),owner=player("Kei"),now=Date.now();
  const regionId="jp-kanto",city=getCity(regionId);
  const site=city.ordinary.find(s=>s.model==="studio"&&s.stories===20&&s.tower&&s.paved);
  assert.ok(site);
  const quote=()=>housing(db,owner.id,regionId,undefined,undefined,site.shape,site.lot);
  const offer=quote();
  assert.equal(offer.streetParcel.tower,true);
  assert.equal(offer.streetParcel.paved,true);
  assert.equal(offer.streetParcel.stories,20);
  assert.deepEqual(offer.streetParcel.availableUnits,Array.from({length:19},(_,i)=>i+1));
  const preview=housing(db,owner.id,regionId,site.model,site.area,site.shape,site.lot,19);
  assert.equal(preview.tourSite.apartmentStories,20);
  assert.equal(preview.tourSite.tower,true);
  assert.equal(preview.tourSite.paved,true);
  assert.equal(preview.tourSite.apartmentFloor,19);
  chooseStartingHome(db,owner.id,{regionId,action:"visit",area:site.area,parcel:offer.streetParcel},now);
  const send=data=>cityPresence(db,owner.id,owner.sessionId,{regionId,revision:city.revision,...data},now);
  const {spawn}=send({action:"start"});
  assert.ok(Math.hypot(spawn.x-site.sign[0],spawn.z-site.sign[1])<3);
  send({action:"presence",...spawn});
  const lease={regionId,action:"rent",listingId:site.model,area:site.area,version:offer.version,
    expectedCents:-offer.listings[0].rentCents,parcel:offer.streetParcel,move:true};
  assert.throws(()=>act(db,owner,{...lease,apartmentFloor:20},now),{status:409});
  const saved=act(db,owner,{...lease,apartmentFloor:19},now);
  assert.equal(saved.home.apartmentFloor,19);
  assert.equal(saved.home.address,site.address);
  const [home]=JSON.parse(JSON.stringify(cityResidences(db,regionId,owner.id,now)));
  assert.equal(home.apartmentStories,20);
  assert.equal(home.tower,true);
  assert.equal(home.paved,true);
  assert.deepEqual(home.exterior,preview.tourSite.exterior);
  assert.equal(quote().streetParcel.stories,20);
  assert.deepEqual(quote().streetParcel.availableUnits,Array.from({length:18},(_,i)=>i+1));
});

test("the thirteen city arrival addresses have furnished units and real leases at their signs",t=>{
  const {db,player}=fixture(t);
  const buyer=player("Yarrow");
  const regions=db.prepare("SELECT id FROM regions ORDER BY id").all();
  assert.equal(regions.length,13);
  for(const {id} of regions){
    const site=getCity(id).trip.unit,now=Date.now();
    const order=quote(db,buyer,site,1,"rent");
    const preview=housing(db,buyer.id,id,site.model,site.area,site.shape,site.lot,1);
    assert.deepEqual(preview.streetParcel.availableUnits,Array.from({length:site.stories-1},(_,i)=>i+1));
    assert.equal(preview.home.width,10);
    assert.equal(preview.home.height,8);
    assert.equal(preview.home.apartmentStories,site.stories);
    assert.equal(preview.tourSite.x,site.centerX);
    assert.equal(preview.tourSite.z,site.centerZ);
    assert.deepEqual(preview.tourSite.snapshot,{...cityHome(site).snapshot,cityLot:true});
    walk(db,buyer,site,now);
    const moved=act(db,buyer,order,now);
    assert.equal(moved.home.rentCents,-order.expectedCents);
    assert.equal(moved.home.parcel.lot,site.lot);
    assert.equal(moved.home.address,site.address);
    assert.equal(moved.home.apartmentFloor,1);
    assert.deepEqual(moved.home.layout,preview.home.layout);
    assert.equal(moved.inventory.length,0);
    assert.equal(db.prepare("SELECT count(*) AS count FROM residential_sites").get().count,1);
  }
});

test("purchases require a fresh, matching on-foot sign and cannot be routed through creation",t=>{
  const {db,player}=fixture(t);
  const buyer=player("Fern"),site=getCity(region).trip.unit,now=Date.now();
  const order=quote(db,buyer,site,2);
  assert.throws(()=>chooseStartingHome(db,buyer.id,{...order,expectedCents:-order.expectedCents},now),{status:409,message:/sale sign/});
  assert.throws(()=>act(db,buyer,order,now),{status:409});
  walk(db,buyer,site,now);
  assert.throws(()=>act(db,{...buyer,sessionId:"another"},order,now),{status:409});
  assert.throws(()=>act(db,buyer,order,now+9000),{status:409});
  const changes=[
    {parcel:{...order.parcel,shape:"block"}},{parcel:{...order.parcel,revision:"old"}},
    {parcel:{...order.parcel,id:"other"}},{regionId:"gb-london"},{area:"suburb"},
    {listingId:"manor"},{apartmentFloor:undefined},{apartmentFloor:4},{expectedCents:-1}
  ];
  for(const change of changes)assert.throws(()=>act(db,buyer,{...order,...change},now));
  assert.equal(housingSummary(db,buyer.id),null);
  assert.equal(cityResidences(db,region,buyer.id).length,0);
  const moved=act(db,buyer,order,now);
  assert.equal(moved.home.tenure,"own");
  assert.equal(moved.home.apartmentFloor,2);
  assert.equal(moved.cashCents,200000000+order.expectedCents);
});

test("Homes on the phone compares real signs, prices and remaining apartment floors",t=>{
  const {db,player}=fixture(t);
  const reader=player("Harper"),city=getCity(region),site=city.trip.unit,now=Date.now();
  const offers=area=>housing(db,reader.id,region,undefined,area,undefined,undefined,undefined,true).cityListings;
  const all=offers();
  assert.deepEqual(new Set(all.map(p=>p.id)),new Set(["studio","house","manor","plot"]));
  for(const offer of all){
    const siteMarket=housing(db,reader.id,region,undefined,undefined,undefined,offer.parcel.lot);
    assert.equal(offer.priceCents,siteMarket.listings[0].priceCents);
    assert.equal(offer.rentCents,siteMarket.listings[0].rentCents);
  }
  const first=offers("city")[0];
  assert.equal(first.address,site.address);
  assert.equal(first.parcel.id,site.id);
  assert.deepEqual(first.parcel.sign,site.sign);
  assert.equal(first.listingId,undefined);
  assert.equal(first.layout,undefined);
  const suburb=offers("suburb");
  assert.deepEqual(new Set(suburb.map(row=>row.id)),new Set(["house","plot","manor"]));
  const country=offers("country");
  assert.ok(country.some(row=>row.parcel.widthM===500&&row.parcel.depthM===500));
  for(const listing of [...suburb,...country]){
    const market=housing(db,reader.id,region,undefined,undefined,"single",listing.parcel.lot);
    assert.equal(market.listings[0].priceCents,listing.priceCents);
    assert.equal(market.listings[0].rentCents,listing.rentCents);
  }
  const apartments=Array.from({length:site.stories-1},(_,i)=>i+1);
  for(const floor of apartments){
    const tenant=player("Tenant"+floor);
    assert.deepEqual(offers("city")[0].parcel.availableUnits,apartments.slice(floor-1));
    walk(db,tenant,site,now);
    act(db,tenant,quote(db,tenant,site,floor,"rent"),now);
  }
  assert.ok(offers("city").every(row=>row.parcel.lot!==site.lot));
  const elsewhere=city.ordinary.find(p=>p.model==="studio"&&p!==site);
  walk(db,reader,elsewhere,Date.now());
  assert.equal(offers("city")[0].parcel.lot,elsewhere.lot);
});

test("a single regional market prices nearby housing density and accepts family houses along open roads",t=>{
  const {db,player}=fixture(t),buyer=player("Willow"),city=getCity(region);
  const homes=city.ordinary.filter(p=>p.model==="house");
  const wide=homes.find(p=>p.width===70);
  assert.ok(wide);
  assert.deepEqual(localLandFactor(wide),localLandFactor({...wide,area:"city",model:"studio"}));
  assert.ok(new Set(homes.map(p=>localLandFactor(p))).size>20);
  assert.ok(homes.every(p=>localLandFactor(p)>=.75&&localLandFactor(p)<=1.4));
  chooseStartingHome(db,buyer.id,{action:"family",regionId:region,area:wide.area,
    parcel:{id:wide.id,lot:wide.lot,shape:wide.shape,revision:wide.revision}});
  assert.equal(housing(db,buyer.id).home.parcel.id,wide.id);
});

test("a lease on an older four-storey walk-up keeps its landing, address and sale terms after the survey refresh",t=>{
  const dir=mkdtempSync(join(tmpdir(),"rro-walkup-")),file=join(dir,"world.sqlite");
  let restored;
  t.after(()=>{if(restored?.isOpen)restored.close();rmSync(dir,{recursive:true,force:true});});
  const {db,player}=fixture(t,file),tenant=player("Ash"),now=Date.now();
  const old=getCity(region).trip.unit;
  const lease=quote(db,tenant,old,3,"rent");
  walk(db,tenant,old,now);
  const start=act(db,tenant,lease,now);
  // The original survey only put walk-ups on a 16 m urban frontage.
  const site=getCity(region).ordinary.find(o=>o.width===16&&o.model==="house");
  db.prepare("UPDATE residential_sites SET lot=?,address=? WHERE character_id=?").run(site.lot,site.address,tenant.id);
  db.prepare("DELETE FROM application_meta WHERE key='surveyed_walkups_v1'").run();
  db.close();
  restored=createDatabase(file,reg);
  const after=getCity(region).ordinary.find(o=>o.id===site.id);
  assert.deepEqual([after.model,after.stories,after.lot,after.address],["studio",4,site.lot,site.address]);
  assert.deepEqual(cityHome(after).snapshot,cityHome(old).snapshot);
  const homes=cityResidences(restored,region,tenant.id);
  assert.equal(homes[0].apartmentFloor,3);
  assert.equal(homes[0].apartmentStories,4);
  assert.deepEqual(homes[0].layout,start.home.layout);
  const market=housing(restored,tenant.id,region,undefined,undefined,"single",site.lot);
  assert.equal(market.home.rentCents,start.home.rentCents);
  assert.deepEqual(market.streetParcel.availableUnits,[1,2]);
});

test("one landing per household, private furnishings, visit keys, conversion and release",t=>{
  const {db,player}=fixture(t);
  const owner=player("Sienna"),other=player("Rowan"),site=getCity(region).trip.unit,now=Date.now();
  const buy=quote(db,other,site,1),rent=quote(db,owner,site,1,"rent");
  walk(db,owner,site,now);
  walk(db,other,site,now);
  const leased=act(db,owner,rent,now);
  assert.throws(()=>act(db,other,buy,now),{status:409});
  const open=quote(db,other,site,2);
  assert.deepEqual(open.parcel.availableUnits,[2,3]);
  act(db,other,open,now);
  const records=()=>cityResidences(db,region,other.id,now);
  assert.deepEqual(records().map(r=>r.apartmentFloor),[1,2]);
  const [hidden,visible]=records();
  assert.equal(hidden.ownerId,"");
  assert.equal(hidden.layout,undefined);
  assert.equal(hidden.snapshot.levels[0].pieces,undefined);
  assert.ok(visible.layout.objects.length&&visible.furniture.length);
  const code=visitDirectory(db,other.id,now).code,ownerId=owner.id,siteId=leased.home.siteId;
  visit(db,owner,{action:"grant",code,access:"key"},now);
  assert.equal(records()[0].ownerId,owner.id);
  assert.equal(visitDirectory(db,other.id,now).homes[0].apartmentFloor,1);
  assert.throws(()=>visit(db,other,{action:"enter",ownerId,siteId},now),/Walk through the door/);
  const convert={...buy,version:leased.version};
  assert.throws(()=>act(db,owner,{...convert,parcel:undefined,apartmentFloor:undefined},now),{status:409});
  const own=act(db,owner,convert,now);
  assert.equal(own.home.siteId,siteId);
  assert.equal(own.home.tenure,"own");
  assert.deepEqual(own.home.layout,leased.home.layout);
  const layout=structuredClone(own.home.layout);
  const piece=layout.objects.pop();
  const save={action:"save",regionId:region,version:own.version,layout};
  assert.throws(()=>act(db,owner,{...save,saleIds:[piece.id]},now),/stays with/);
  const saved=act(db,owner,save,now);
  assert.equal(saved.inventory[0].id,piece.id);
  assert.throws(()=>act(db,owner,{action:"sell-item",regionId:region,version:saved.version,itemId:piece.id},now),/stays with/);
  const released=act(db,owner,{action:"sell",regionId:region,version:saved.version,expectedCents:saved.home.saleCents},now);
  assert.equal(released.inventory.length,0);
  assert.equal(records().length,1);
  assert.equal(visitDirectory(db,other.id,now).homes.length,0);
  assert.deepEqual(quote(db,owner,site,1).parcel.availableUnits,[1,3]);
});

test("street furniture requires a fresh occupied flat, wakes at the saved bed and ignores supplied local poses",t=>{
  const {db,player}=fixture(t);
  const owner=player("Robin"),visitor=player("Jess"),site=getCity(region).trip.unit;
  let now=Date.now();
  walk(db,owner,site,now);
  walk(db,visitor,site,now);
  act(db,owner,quote(db,owner,site,1,"rent"),now);
  const home=cityResidences(db,region,owner.id,now)[0];
  const {width,height,objects}=home.layout;
  const plan=JSON.stringify([width,height,false,0]),design=JSON.stringify(home.exterior);
  const common={street:true,siteId:home.siteId,ownerId:owner.id,version:home.version};
  const rest={...common,action:"sleep",bedId:objects.find(p=>p.definitionId==="bed").id};
  const cabinet={...common,action:"wardrobe",operation:"open",wardrobeId:objects.find(p=>p.definitionId==="wardrobe").id};
  const use=(p,body)=>visit(db,p,body,now);
  const move=(p,x,y,floor=1)=>cityPresence(db,p.id,p.sessionId,{regionId:region,revision:site.revision,
    ...cityWakePoint(site,{x,y,floor:0,yaw:0},floor,plan,design),action:"presence",mode:"foot"},now+=2000);
  assert.throws(()=>use(owner,rest),/Walk inside/);
  move(owner,5.5,4.5,2);
  assert.throws(()=>use(owner,{...cabinet,x:5,y:1,floor:0}),/Walk inside/);
  move(owner,5.5,4.5);
  assert.throws(()=>use(owner,{...cabinet,journey:"previous"}),/Walk inside/);
  assert.throws(()=>use(owner,{...rest,version:0}),/layout changed/);
  assert.equal(use(owner,{...cabinet,x:150,y:150,floor:7}).slots.length,6);
  assert.equal(use(owner,rest).bedId,rest.bedId);
  const code=visitDirectory(db,visitor.id,now).code;
  use(owner,{action:"grant",code,access:"invite"});
  move(visitor,5.5,4.5);
  assert.throws(()=>use(visitor,cabinet),/residents/);
  assert.throws(()=>use(visitor,rest),/house key/);
  now+=9000;
  assert.throws(()=>use(owner,rest),/Walk inside/);
  move(owner,5.5,8.5);
  assert.throws(()=>use(owner,cabinet),/Walk inside/);
  const {spawn}=cityPresence(db,owner.id,owner.sessionId,{action:"start",regionId:region,bed:true},now);
  const inside=cityRoomPoint(site,spawn,1,plan,design);
  assert.ok(inside.floor===0);
  assert.ok(inside.x<=4&&inside.y<=5,"wake beside the bed instead of the entrance");
});

test("only current room occupants see anchored sitting, fitting and sleeping gestures",t=>{
  const {db,player}=fixture(t);
  const owner=player("Jamie"),guest=player("Courtney"),site=getCity(region).trip.unit;
  let now=Date.now();
  walk(db,owner,site,now);
  walk(db,guest,site,now);
  act(db,owner,quote(db,owner,site,1,"rent"),now);
  const home=cityResidences(db,region,owner.id,now)[0];
  const {width,height,objects}=home.layout;
  const plan=JSON.stringify([width,height,false,0]),design=JSON.stringify(home.exterior);
  const gesture=(kind,sku)=>({kind,objectId:objects.find(item=>item.definitionId===sku).id});
  const sit=gesture("sit","chair"),rest=gesture("rest","bed"),change=gesture("change","wardrobe");
  const move=(p,homePose,x=5.5,y=4.5,unit=1)=>cityPresence(db,p.id,p.sessionId,{regionId:region,revision:site.revision,
    ...cityWakePoint(site,{x,y,floor:0,yaw:0},unit,plan,design),action:"presence",mode:"foot",homePose,takeSeat:true},now+=1250);
  const visible=(unit=1)=>move(guest,undefined,5.5,4.5,unit).players.find(p=>p.id===owner.id);
  move(owner,sit);
  assert.equal(visible().homePose,undefined,"physical proximity alone grants no access");
  const code=visitDirectory(db,guest.id,now).code;
  visit(db,owner,{action:"grant",code,access:"key"},now);
  assert.equal(visible(2).homePose,undefined,"the apartment above sees no private activity");
  const shown=visible();
  assert.deepEqual(shown.homePose,sit);
  move(guest,change);
  assert.equal(move(owner,sit).players.find(p=>p.id===guest.id).homePose,undefined,"a key alone cannot use a resident wardrobe");
  assert.equal(move(guest,sit).seatedObject,undefined);
  move(owner);
  assert.equal(move(guest,sit).seatedObject,sit.objectId);
  assert.deepEqual(move(owner).players.find(p=>p.id===guest.id).homePose,sit);
  const {x,z}=cityWakePoint(site,{x:5.5,y:4.5,floor:0,yaw:0},1,plan,design);
  assert.deepEqual([shown.x,shown.z],[x,z],"a seat never changes a movement checkpoint");
  move(owner);
  assert.equal(visible().homePose,undefined);
  move(owner,change);
  assert.deepEqual(visible().homePose,change);
  move(owner,rest);
  assert.equal(visible().homePose,undefined,"lying down requires a confirmed bed");
  visit(db,owner,{street:true,siteId:home.siteId,ownerId:owner.id,version:home.version,action:"sleep",bedId:rest.objectId},now);
  move(owner,{...rest,x:45,y:35,floor:2});
  assert.deepEqual(visible().homePose,rest);
  for(const invalid of [{...sit,objectId:"missing"},gesture("sit","wardrobe"),gesture("change","chair"),{kind:"sit",objectId:[]} ]){
    move(owner,invalid);
    assert.equal(visible().homePose,undefined);
  }
  move(owner,sit,8.5,6.5);
  assert.equal(visible().homePose,undefined,"the seat is beyond reach");
  move(owner,sit);
  assert.deepEqual(visible().homePose,sit);
  visit(db,owner,{action:"grant",code,access:"none"},now);
  assert.equal(visible().homePose,undefined,"revocation clears the pose before another owner report");
});

test("street appliances spend household portions once and wash fixtures are private to the room",t=>{
  const {db,player}=fixture(t);
  const owner=player("Rory"),guest=player("Morgan"),site=getCity(region).trip.unit;
  let now=Date.now();
  for(const p of [owner,guest])walk(db,p,site,now);
  act(db,owner,quote(db,owner,site,1,"rent"),now);
  const code=visitDirectory(db,guest.id,now).code;
  visit(db,owner,{action:"grant",code,access:"key"},now);
  const home=cityResidences(db,region,owner.id,now)[0];
  const {width,height}=home.layout;
  const plan=JSON.stringify([width,height,false,0]),design=JSON.stringify(home.exterior);
  const fixtures=[["fridge",3,0],["range",0,0],["table-two",7,0],["subway-shower",0,5],["brook-bath",7,5]]
    .map(([definitionId,x,y])=>({id:"local-"+definitionId,definitionId,x,y,rotation:0}));
  db.prepare("UPDATE player_housing SET layout_json=json_set(layout_json,'$.objects',json(?)) WHERE character_id=?")
    .run(JSON.stringify(fixtures),owner.id);
  const report=(p,x,y,homePose,unit=1)=>cityPresence(db,p.id,p.sessionId,{regionId:region,revision:site.revision,
    ...cityWakePoint(site,{x,y,floor:0,yaw:0},unit,plan,design),action:"presence",mode:"foot",takeSeat:true,homePose},now+=1100);
  const kitchen=(action,extra={})=>household(db,reg,owner.id,owner.sessionId,{action,ownerId:owner.id,
    version:home.version,siteId:home.siteId,street:true,...extra},now);
  const supplies=kitchen("view");
  const order={recipe:"omelet",fixture:"local-range",revision:supplies.revision};
  assert.throws(()=>kitchen("cook",order),{status:403});
  report(owner,9,3);
  assert.throws(()=>kitchen("cook",order),{status:409},"range out of reach");
  report(owner,3,3);
  for(const changed of [{journey:"stale"},{version:home.version-1},{siteId:"wrong"},{fixture:"local-fridge"}])
    assert.throws(()=>kitchen("cook",{...order,...changed}));
  const cooked=kitchen("cook",order);
  assert.equal(cooked.lots[0].portions,supplies.lots[0].portions-1);
  assert.equal(kitchen("view").meal.id,"omelet");
  assert.throws(()=>kitchen("cook",order),{status:409});
  report(owner,7,3);
  const eaten=kitchen("eat",{fixture:"local-table-two",revision:cooked.revision});
  assert.equal(eaten.earned,50);
  assert.equal(kitchen("view").meal,undefined);
  for(const [kind,objectId,x] of [["shower","local-subway-shower",2.5],["bath","local-brook-bath",6.5]]){
    const pose={kind,objectId};
    assert.equal(report(owner,x,4,{kind:"sit",objectId}).seatedObject,undefined);
    assert.equal(report(owner,x,4,pose).seatedObject,objectId);
    const peek=(unit)=>report(guest,x,4,undefined,unit).players.find(p=>p.id===owner.id)?.homePose;
    assert.equal(peek(2),undefined);
    assert.deepEqual(peek(1),pose);
    assert.equal(report(guest,x,4,pose).seatedObject,undefined);
    report(owner,x,4);
    assert.equal(report(guest,x,4,pose).seatedObject,objectId);
    report(guest,x,4);
  }
});

test("regional seats exclude other occupants until standing, walking, losing access or disconnecting",t=>{
  const {db,player}=fixture(t);
  const owner=player("Delaney"),guest=player("Chris"),site=getCity(region).trip.unit;
  let now=Date.now();
  for(const p of [owner,guest])walk(db,p,site,now);
  act(db,owner,quote(db,owner,site,1,"rent"),now);
  const home=cityResidences(db,region,owner.id,now)[0];
  const code=visitDirectory(db,guest.id,now).code;
  const grant=access=>visit(db,owner,{action:"grant",code,access},now);
  grant("key");
  const {width,height,objects}=home.layout;
  const plan=JSON.stringify([width,height,false,0]),design=JSON.stringify(home.exterior);
  const chair=objects.find(item=>item.definitionId==="chair").id;
  const report=(p,action="claim",x=5.5)=>cityPresence(db,p.id,p.sessionId,{regionId:region,revision:site.revision,
    ...cityWakePoint(site,{x,y:4.5,floor:0,yaw:0},1,plan,design),action:"presence",mode:"foot",
    takeSeat:action==="claim",homePose:action==="stand"?undefined:{kind:"sit",objectId:chair}},now+=1000).seatedObject;
  assert.equal(report(owner),chair);
  assert.equal(report(owner),chair,"a lost receipt is safe to retry");
  assert.equal(report(guest),undefined);
  assert.equal(report(owner,"hold"),chair);
  assert.equal(report(owner,"hold",5.8),undefined,"walking frees even a nearby chair");
  assert.equal(report(guest),chair);
  assert.equal(report(guest,"stand"),undefined);
  assert.equal(report(guest,"hold"),undefined,"a heartbeat cannot take a chair");
  assert.equal(report(owner),chair);
  now+=8100;
  assert.equal(report(guest),chair,"silent connection timeout");
  assert.equal(report(owner,"hold"),undefined,"late owner cannot steal it");
  grant("none");
  assert.equal(report(owner),chair,"revoked admission cannot pin a chair");
  grant("key");
  assert.equal(report(guest),undefined);
  cityPresence(db,owner.id,owner.sessionId,{regionId:region,revision:site.revision,action:"leave"},now);
  assert.equal(report(guest),chair,"explicit disconnect releases immediately");
});

test("a city invitation covers one physical entry, remembered while inside but never on the landing or after reconnect",t=>{
  const {db,player}=fixture(t);
  const owner=player("Jordan"),other=player("Mackenzie"),site=getCity(region).trip.unit;
  let now=Date.now();
  walk(db,owner,site,now);
  walk(db,other,site,now);
  act(db,owner,quote(db,owner,site,1,"rent"),now);
  const code=visitDirectory(db,other.id,now).code;
  const grant=access=>visit(db,owner,{action:"grant",access,code},now);
  const home=()=>cityResidences(db,region,other.id,now)[0];
  const here=()=>visitDirectory(db,owner.id,now).friends[0].here;
  const inner=((site.centerX%40+40)%40)<20?1:-1;
  const send=(action,extra={})=>cityPresence(db,other.id,other.sessionId,
    {action,regionId:region,revision:site.revision,...extra},now+=2000);
  const step=(depth,level=1)=>send("presence",{mode:"foot",x:site.centerX+.8*inner+.25*site.facing,
    z:site.centerZ-(1.5+depth)*site.facing,y:.055+site.padCm*.01+2.65*level,yaw:0});
  grant("invite");
  assert.throws(()=>visit(db,other,{action:"enter",ownerId:owner.id,siteId:home().siteId},now),/Walk through the door/);
  step(.5,2);
  step(-.2);
  assert.equal(here(),false);
  assert.equal(visitDirectory(db,other.id,now).homes.length,1);
  step(.55);
  assert.equal(here(),true);
  assert.equal(db.prepare("SELECT region_id FROM city_current WHERE character_id=?").get(other.id).region_id,region);
  assert.equal(visitDirectory(db,other.id,now).homes.length,0);
  for(let i=0;i<12;i++)step(.65);
  assert.equal(here(),true);
  assert.ok(home().layout);
  step(-.1);
  assert.equal(here(),false);
  assert.equal(db.prepare("SELECT region_id FROM city_current WHERE character_id=?").get(other.id).region_id,region);
  assert.equal(home().layout,undefined);
  step(.55);
  assert.equal(here(),false);
  step(-.2);
  grant("key");
  for(let i=0;i<2;i++){
    step(.55);
    assert.equal(here(),true);
    step(-.2);
    assert.equal(here(),false);
    assert.ok(home().layout);
  }
  step(.55);
  grant("none");
  step(.55);
  assert.equal(here(),false);
  assert.equal(home().layout,undefined);
  step(-.2);
  grant("invite");
  step(.55);
  assert.equal(here(),true);
  send("leave");
  send("start");
  assert.equal(here(),false);
  assert.equal(home().layout,undefined);
  grant("invite");
  step(.55);
  now+=21000;
  step(.55);
  assert.equal(here(),false);
  assert.equal(home().layout,undefined);
});

test("a full city apartment leaves a waiting guest's one-time invitation intact",t=>{
  const {db,player}=fixture(t);
  const owner=player("Robin"),site=getCity(region).trip.unit,now=Date.now();
  walk(db,owner,site,now);
  act(db,owner,quote(db,owner,site,1,"rent"),now);
  const inner=((site.centerX%40+40)%40)<20?1:-1;
  const send=(guest,depth,time)=>cityPresence(db,guest.id,guest.sessionId,{action:"presence",mode:"foot",
    regionId:region,revision:site.revision,x:site.centerX+.8*inner+.25*site.facing,
    z:site.centerZ-(1.5+depth)*site.facing,y:.055+site.padCm*.01+2.65,yaw:0},now+time);
  const guests=Array.from({length:9},(_,i)=>{
    const guest=player("Neighbour"+i);
    walk(db,guest,site,now);
    visit(db,owner,{action:"grant",code:visitDirectory(db,guest.id,now).code,access:"invite"},now);
    return guest;
  });
  for(const guest of guests)send(guest,.6,2000);
  const waiting=guests[8];
  assert.ok(cityResidences(db,region,guests[0].id,now+2000)[0].layout);
  assert.equal(cityResidences(db,region,waiting.id,now+2000)[0].layout,undefined);
  assert.equal(visitDirectory(db,waiting.id,now+2000).homes.length,1);
  send(guests[0],-.6,4000);
  assert.ok(cityResidences(db,region,waiting.id,now+4000)[0].layout);
  send(waiting,.6,6000);
  assert.equal(visitDirectory(db,waiting.id,now+6000).homes.length,0);
});

test("cottages and terraces, all three manor plans and a custom garage use the real survey across restart",t=>{
  const folder=mkdtempSync(join(tmpdir(),"rro-deeds-")),file=join(folder,"city.sqlite");
  const {db,player}=fixture(t,file);
  let resumed;
  t.after(()=>{if(resumed?.isOpen)resumed.close();rmSync(folder,{recursive:true,force:true});});
  const buyer=player("Meadow"),city=getCity(region),now=Date.now();
  const manors=city.lots.filter(s=>s.model==="manor");
  assert.equal(manors.length,3);
  const narrow=city.ordinary.find(s=>s.homePlan==="cottage"&&s.width===16);
  const wide=city.ordinary.find(s=>s.homePlan==="terrace"&&s.width>=24);
  for(const site of [narrow,wide,...manors]){
    const order=quote(db,buyer,site);
    const tour=housing(db,buyer.id,region,site.model,site.area,site.shape,site.lot);
    assert.deepEqual(tour.tourSite.snapshot,{...cityHome(site).snapshot,cityLot:true});
    walk(db,buyer,site,now);
    const bought=act(db,buyer,order,now);
    assert.equal(bought.home.apartmentFloor,undefined);
    assert.deepEqual(bought.home.layout,tour.home.layout);
    assert.equal(bought.home.floorCount,site.stories);
    assert.equal(bought.outside.x,site.centerX);
    assert.equal(bought.outside.z,site.centerZ);
    assert.equal(bought.outside.yard.parcel.widthM,site.width);
    assert.equal(bought.outside.hasGarage,site!==narrow);
    assert.equal(bought.outside.exterior.wallColorId,tour.tourSite.exterior.wallColorId);
    assert.deepEqual(bought.outside.exterior.roof,tour.tourSite.exterior.roof);
    assert.throws(()=>quote(db,buyer,site),{status:409});
    if(site.model==="house"){
      const opened=act(db,buyer,{action:"save",expandLot:true,regionId:region,version:bought.version},now);
      const {layout}=opened.home;
      assert.ok(layout.buildSite);
      assert.equal(layout.width,Math.floor(2*(site.lateral?site.depth:site.width)));
      assert.equal(layout.height,Math.floor(2*(site.lateral?site.width:site.depth)));
      assert.deepEqual(layout.objects.map(o=>o.id),bought.home.layout.objects.map(o=>o.id));
    }
  }
  const land=city.lots.find(s=>s.model==="plot");
  const order=quote(db,buyer,land);
  walk(db,buyer,land,now);
  const plot=act(db,buyer,order,now);
  assert.ok(plot.home.layout.buildSite);
  assert.equal(plot.home.parcel.depthM,500);
  assert.equal(plot.home.layout.objects.length,0);
  const layout=buildDeed(plot.home.layout);
  assert.equal(layout.width,1000);
  assert.equal(layout.height,1000);
  assert.ok(layout.sparse);
  assert.deepEqual(plot.home.layout.cells,[]);
  const save={regionId:region,action:"save",version:plot.version,layout};
  assert.throws(()=>act(db,buyer,save,now),/Walk onto/);
  walk(db,buyer,land,now,[land.x+.5,land.z+land.depth-.5]);
  layout.cells.sort((a,b)=>a.y-b.y||a.x-b.x);
  const packed=compactHomePlan(layout);
  assert.ok(packed.tileRuns.length<40&&!packed.cells);
  for(const bad of [[[0,1,"no-surface"]],[[999999,2,"oak-plank"]],[[3,2,"oak-plank"],[4,1,"oak-plank"]],[[0,-2,"oak-plank"]]]){
    assert.throws(()=>act(db,buyer,{...save,layout:{...packed,tileRuns:bad}},now),{status:400});
  }
  const saved=act(db,buyer,{...save,layout:packed,foundation:{x:land.x-50,z:land.z-50}},now);
  const stored=db.prepare("SELECT layout_json FROM player_housing WHERE character_id=?").get(buyer.id);
  assert.deepEqual(JSON.parse(stored.layout_json).tileRuns,packed.tileRuns);
  assert.equal(saved.home.layout.cells.length,layout.cells.length);
  assert.deepEqual(saved.outside.garage,layout.garage);
  db.close();
  resumed=createDatabase(file,reg);
  const after=housing(resumed,buyer.id);
  assert.equal(after.home.siteId,saved.home.siteId);
  assert.deepEqual(after.home.layout,saved.home.layout);
  assert.deepEqual(cityResidences(resumed,region,buyer.id)[0].garage,layout.garage);
  const expected={x:land.x+land.width*.5,z:land.z+land.depth*.5};
  const site=()=>cityResidences(resumed,region,buyer.id)[0];
  assert.deepEqual(site().foundation,expected);
  assert.deepEqual(site().snapshot.levels[0].cover,[[992,0,8,10],[4,980,72,12]]);
  walk(resumed,buyer,land,now+5000,[land.centerX,land.centerZ]);
  const extra=structuredClone(layout);
  extra.cells.push({x:999,y:999,surfaceId:"oak-plank"});
  assert.throws(()=>act(resumed,buyer,{...save,version:after.version,layout:{...extra,cells:[...extra.cells,{x:1000,y:999,surfaceId:"oak-plank"}]}},now+5000),{status:400});
  const extended=act(resumed,buyer,{...save,layout:extra,version:after.version},now+5000);
  assert.deepEqual(site().foundation,expected,"editing from another corner must not move an existing home");
  const cleared=act(resumed,buyer,{...save,layout:{...plot.home.layout,garage:null},version:extended.version},now+5000);
  assert.deepEqual(site().foundation,expected);
  assert.equal(site().chooseFoundation,undefined);
  const restored=act(resumed,buyer,{...save,version:cleared.version},now+5000);
  assert.deepEqual(site().foundation,{x:land.centerX,z:land.centerZ});
  const inside=[land.centerX+land.facing*(5-250),land.centerZ+land.facing*(493-250)];
  walk(resumed,buyer,land,now+6000,inside);
  const atHome=()=>resumed.prepare("SELECT visit_id FROM home_visitors WHERE character_id=?").get(buyer.id);
  assert.match(atHome().visit_id,/^city-/,"walking inside a detached building lets the owner gather a crew");
  walk(resumed,buyer,land,now+7000,[land.centerX,land.centerZ]);
  assert.equal(atHome(),undefined,"the yard between buildings stays outdoors");
  act(resumed,buyer,{action:"sell",regionId:region,version:restored.version,expectedCents:restored.home.saleCents},now+7000);
  assert.equal(site(),undefined);
  walk(resumed,buyer,land,now+8000);
  const again=act(resumed,buyer,quote(resumed,buyer,land),now+8000);
  assert.equal(again.home.layout.walls.length,0);
  assert.equal(again.home.layout.cells.length,0);
  assert.equal(again.home.layout.garage,undefined);
  walk(resumed,buyer,land,now+9000,inside);
  // A second floor over just the cottage leaves the other building and
  // the 490 m gap between them untouched.
  const loft={cells:layout.cells.filter(c=>c.x>=992),objects:[],switches:[],
    walls:layout.walls.filter(w=>w.x>=991).map(w=>({...w,openingType:"solid"}))};
  const stairs={x:994,y:2,width:2,height:3};
  const taller=act(resumed,buyer,{...save,version:again.version,layout:{...packed,stairs,upperFloors:[loft]}},now+9000);
  assert.deepEqual(taller.home.layout.stairs,stairs);
  assert.equal(taller.home.layout.upperFloors[0].cells.length,80);
  assert.deepEqual(site().snapshot.levels[1].cover,[[992,0,8,10]]);
});
