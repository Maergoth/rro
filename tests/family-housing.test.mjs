import assert from "node:assert/strict";
import {once} from "node:events";
import {mkdtempSync,rmSync} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";
import test from "node:test";
import {authenticateSession,signup} from "../dist/server/auth.js";
import {checkout,draftRevision} from "../dist/server/character-checkout.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {exterior} from "../dist/server/exterior.js";
import {prepareHome} from "../dist/server/home-layout.js";
import {accessibleHomes,homeVisit,visitDirectory} from "../dist/server/home-visits.js";
import {cityPresence} from "../dist/server/city-presence.js";
import {changeHousing,creditShiftIncome,housing,housingCheckout,ensureResidence,housingSummary,settleHousing} from "../dist/server/housing.js";
import {createHttpServer} from "../dist/server/http-server.js";
import {LiveService} from "../dist/server/live-service.js";
import {wallet} from "../dist/server/wallet.js";

const reg=loadContent(),regionId="ca-great-lakes",area="country";
const training={starter:true,points:1,strengths:["dexterity","dexterity","luck","stamina","intellect"],
  skills:["cook-fundamental-1"]};
const creator={head:2,hair:6,tone:2,beard:0,top:0,apron:2,legs:0,shoes:0,
  primary:"333333",secondary:"222222",hair_primary:"abcdef",hair_secondary:"123456",broad:true,earrings:false,towel:false};

function player(db,name){
  const {account,sessionToken}=signup(db,reg,{username:name,password:"Testing123!",email:name+"@test.invalid",displayName:name});
  const id=account.characterId,{sessionId}=authenticateSession(db,sessionToken);
  const draft={training,creator,car:{bike:true},finishSetup:true,revision:draftRevision(db,id),changes:[]};
  const save=(choices={})=>checkout(db,reg,account,sessionToken,{...draft,...choices},()=>{});
  const visit=(action,extra={})=>homeVisit(db,id,sessionId,{action,ownerId:id,...extra});
  const approach=(home)=>{
    const {spawn}=cityPresence(db,id,sessionId,{action:"start",regionId:home.regionId,home:true});
    const [x,z]=home.parcel.sign;
    return cityPresence(db,id,sessionId,{action:"presence",regionId:home.regionId,revision:home.parcel.revision,
      mode:"foot",x,z,y:spawn.y,yaw:spawn.yaw});
  };
  return {id,sessionToken,sessionId,save,visit,draft,approach};
}

test("a new account can choose a family home, with no fee or automatic furniture bonuses",async t=>{
  const db=createDatabase(":memory:",reg),live=new LiveService(db,reg,10,5);
  const server=createHttpServer(db,reg,live);
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  t.after(()=>{server.close();live.stop();db.close()});
  const {id,sessionToken,draft,approach}=player(db,"Morgan");
  const request=async(path,body)=>{
    const response=await fetch("http://127.0.0.1:"+server.address().port+"/v1/"+path,{
      headers:{"content-type":"application/json",authorization:"Bearer "+sessionToken},
      ...(body?{method:"POST",body:JSON.stringify(body)}:{})});
    const data=await response.json();
    assert.equal(response.status,200,JSON.stringify(data.error));
    return data;
  };
  const before=await request("bootstrap");
  const {incomePercent,listings}=before.housingOptions;
  assert.equal(incomePercent,2);
  const options=listings.filter(row=>row.regionId===regionId&&row.id==="studio");
  assert.equal(options.length,3);
  assert.ok(options.find(o=>o.area==="city").monthlyCents>options.find(o=>o.area===area).monthlyCents);
  await request("character/checkout",{...draft,housing:{action:"family",regionId,area:"suburb"}});
  const after=await request("bootstrap");
  assert.equal(after.character.homeRegionId,regionId);
  assert.equal(after.character.homeCountryId,"ca");
  assert.equal(after.character.cashCents,before.character.cashCents);
  assert.equal(after.housing.tenure,"family");
  assert.equal(after.housing.area,"suburb");
  assert.ok(after.housing.cityLot);
  approach(after.housing);
  const room=await request("housing/visits",{action:"enter",ownerId:id});
  assert.equal(room.canMove,false);
  assert.equal(room.data.home.siteId,after.housing.siteId);
  const {home,bonuses,inventory}=room.data;
  assert.equal(home.parents.length,2);
  assert.equal(home.layout.objects.filter(o=>o.definitionId==="bed").length,2);
  assert.deepEqual(prepareHome(home,home.layout,[],false,home.layout).bonuses,{});
  assert.deepEqual(bonuses,{});
  assert.deepEqual(inventory,[]);
  settleHousing(db,Date.now()+90*86400000);
  assert.equal(wallet(db,id).cashCents,before.character.cashCents);
});

test("legacy characters enter a furnished read-only family home and can move without taking its contents or keys",t=>{
  const db=createDatabase(":memory:",reg);
  t.after(()=>db.close());
  const host=player(db,"Jordan"),guest=player(db,"Frankie");
  host.save();
  guest.save();
  const ownerId=host.id;
  db.prepare("UPDATE characters SET home_region_id=? WHERE id=?").run(regionId,ownerId);
  ensureResidence(db,ownerId,Date.now());
  assert.throws(()=>host.visit("enter"),/Walk onto this property/);
  host.approach(housingSummary(db,ownerId));
  const first=host.visit("enter");
  const {home,version}=first.data;
  assert.equal(home.regionId,regionId);
  assert.equal(host.visit("enter").data.home.siteId,home.siteId);
  const code=visitDirectory(db,guest.id).code;
  assert.throws(()=>host.visit("grant",{code,access:"key",canMove:true}),{status:403});
  host.visit("grant",{code,access:"key"});
  assert.throws(()=>guest.visit("enter",{ownerId}),/Walk through the door/);
  assert.equal(first.canMove,false);
  assert.equal(first.data.home.parents.length,2);
  assert.throws(()=>guest.visit("save",{ownerId,visitId:first.visitId,layout:home.layout,version}),/Walk onto this property/);
  assert.throws(()=>exterior(db,ownerId,"home",home.siteId,{},undefined,host.sessionId),{status:403});
  const act=(action,values={})=>changeHousing(db,ownerId,{action,version,regionId,...values});
  assert.throws(()=>act("sell"),{status:409});
  assert.throws(()=>act("save",{layout:home.layout}),{status:403});
  assert.throws(()=>act("buy",{listingId:"estate"}),{status:409});
  assert.equal(housingSummary(db,ownerId).siteId,home.siteId);
  assert.equal(accessibleHomes(db,guest.id).length,1);
  const own=act("rent",{listingId:"loft"});
  assert.equal(own.home.tenure,"rent");
  assert.deepEqual(own.inventory,[]);
  assert.deepEqual(own.home.layout.objects,[]);
  assert.equal(accessibleHomes(db,guest.id).length,0);
  assert.throws(()=>guest.visit("sync",{ownerId,visitId:first.visitId}),{status:403});
  assert.equal(creditShiftIncome(db,ownerId,10000),0);
  assert.equal(host.visit("enter").data.home.siteId,own.home.siteId);
});

for(const action of ["rent","buy","build","finance"])test("first "+action+" requires a viewing and a fresh, on-site quote",t=>{
  const db=createDatabase(":memory:",reg);
  t.after(()=>db.close());
  const {id,save,approach,sessionId}=player(db,"Robin");
  const area=action==="build"?"suburb":"city",listingId=action==="build"?"plot":"studio";
  const offer=housing(db,id,regionId,undefined,area,undefined,undefined,undefined,true).cityListings.find(o=>o.id===listingId);
  const {parcel,terms}=offer;
  const price=action==="rent"?offer.rentCents:action==="finance"?terms.downCents:offer.priceCents;
  const initial={regionId,area,parcel};
  const cash=()=>wallet(db,id).cashCents;
  const funds=value=>db.prepare("UPDATE characters SET cash_cents=? WHERE id=?").run(value,id);
  funds(price-1);
  assert.throws(()=>save({housing:{...initial,action,listingId,expectedCents:price}}),{status:409});
  assert.equal(cash(),price-1);
  const viewing={...initial,action:"visit"};
  assert.throws(()=>save({housing:viewing,changes:[{kind:"invalid"}]}),{status:400});
  assert.equal(housingSummary(db,id),null);
  save({housing:viewing});
  const order={...initial,action:action==="rent"?"rent":"buy",listingId,version:0,
    expectedCents:-price,apartmentFloor:parcel.availableUnits?.[0],
    ...(action==="finance"?{payment:"loan",loanTotalCents:terms.totalCents}:{})};
  const confirm=(extra={})=>housingCheckout(db,id,sessionId,{...order,...extra});
  assert.throws(()=>confirm(),{status:409});
  approach(initial);
  assert.throws(()=>confirm(),{status:409});
  funds(price+1100);
  assert.throws(()=>confirm({expectedCents:-1}),{status:409});
  if(action==="finance")assert.throws(()=>confirm({loanTotalCents:1}),{status:409});
  assert.equal(db.prepare("SELECT count(*) AS n FROM home_loans").get().n,0);
  assert.equal(db.prepare("SELECT count(*) AS n FROM residential_sites").get().n,0);
  assert.equal(cash(),price+1100);
  const home=confirm().home;
  assert.equal(cash(),1100);
  assert.equal(home.tenure,action==="rent"?"rent":"own");
  assert.equal(home.listingId,listingId);
  assert.equal(home.area,area);
  assert.equal(home.regionId,regionId);
  if(action==="finance")assert.equal(home.loan.balanceCents,terms.totalCents-terms.downCents);
});

test("stairs connect two protected floors sharing one inventory, bill and furniture bonus cap",t=>{
  const db=createDatabase(":memory:",reg);
  t.after(()=>db.close());
  const host=player(db,"Casey"),guest=player(db,"Alex");
  host.save();
  guest.save();
  const id=host.id,listingId="townhouse";
  const act=(action,extra={})=>changeHousing(db,id,{version:housing(db,id).version,action,regionId,...extra});
  const rental=act("rent",{listingId,area});
  assert.equal(rental.home.floorCount,2);
  assert.equal(exterior(db,id,"home",rental.home.siteId).stories,2);
  const layout=rental.home.layout,upper=layout.upperFloors[0],{x,y}=layout.stairs;
  const lamp=(id,x,y)=>({id:"new-"+id,definitionId:"floor-lamp",x,y,rotation:0});
  const bad=(patch,re)=>assert.throws(()=>act("save",{layout:{...layout,...patch}}),re);
  bad({stairs:{...layout.stairs,x:x-1}},/cannot be moved/);
  bad({upperFloors:[]},/Keep all/);
  bad({upperFloors:[{...upper,walls:upper.walls.slice(1)}]},/exterior/i);
  bad({upperFloors:[{...upper,objects:[lamp(0,x,y)]}]},/staircase/);
  bad({objects:[lamp(0,x,y+2)]},/door/);
  bad({objects:[lamp(0,0,0)],upperFloors:[{...upper,objects:[lamp(0,1,1)]}]},/duplicate/);
  assert.equal(rental.home.objectLimit,1000);
  bad({objects:[lamp(0,0,0)],upperFloors:[{...upper,objects:Array.from({length:rental.home.objectLimit},(_,i)=>lamp(i+1,i%8,Math.floor(i/8)))}]},/1000 pieces/);
  const fake=structuredClone(upper);
  fake.walls[0].wallStyleId="oak-panel";
  bad({upperFloors:[fake]},/Rental/);
  assert.deepEqual(housing(db,id),rental);
  layout.objects.push(lamp(1,0,0),lamp(2,1,0));
  upper.objects.push(lamp(3,0,0),lamp(4,1,0));
  const placed=act("save",{layout});
  assert.equal(placed.cashCents,rental.cashCents-4*7500);
  assert.deepEqual(placed.bonuses,{dexterity:.3});
  const code=visitDirectory(db,guest.id).code;
  host.visit("grant",{code,access:"key",canMove:true});
  const owner=host.visit("enter");
  const {data,visitId}=guest.visit("enter",{ownerId:id});
  assert.equal(data.home.floorCount,2);
  const sync=(floor)=>guest.visit("sync",{ownerId:id,visitId,floor,x:2.5,y:.5,yaw:0});
  assert.throws(()=>sync(2),/existing floor/);
  assert.throws(()=>sync(.5),/existing floor/);
  sync(1);
  assert.equal(host.visit("sync",{visitId:owner.visitId}).people.find(p=>p.id===guest.id).floor,1);
  const move=structuredClone(placed.home.layout);
  move.upperFloors[0].objects.push({...move.objects.pop(),x:2});
  assert.throws(()=>act("save",{layout:move}),/standing there/);
  sync(0);
  const moved=act("save",{layout:move});
  assert.equal(moved.cashCents,placed.cashCents);
  const upstairs=moved.home.layout.upperFloors[0].objects.slice();
  const swapped=guest.visit("save",{ownerId:id,visitId,version:moved.version,layout:{
    objects:[...moved.home.layout.objects,{...upstairs.pop(),x:4}],upperFloors:[{objects:upstairs}]}});
  assert.equal(swapped.data.home.layout.objects.length,2);
  assert.equal(swapped.data.home.layout.upperFloors[0].objects.length,2);
  const emptied=act("move-out");
  assert.equal(emptied.inventory.length,4);
  assert.deepEqual(emptied.bonuses,{});
  ensureResidence(db,id,Date.now());
  host.approach(housingSummary(db,id));
  const back=host.visit("enter").data;
  assert.equal(back.home.tenure,"family");
  assert.deepEqual(back.inventory,emptied.inventory);
});

test("upgrading the two-tenure schema preserves the actual property, storage, billing and keys",t=>{
  const dir=mkdtempSync(join(tmpdir(),"rro-family-"));
  const path=join(dir,"world.sqlite");
  let db=createDatabase(path,reg);
  t.after(()=>{if(db.isOpen)db.close();rmSync(dir,{recursive:true,force:true})});
  const owner=player(db,"Taylor"),friend=player(db,"Jordan");
  owner.save();
  friend.save();
  const id=owner.id;
  const state=changeHousing(db,id,{version:0,action:"rent",regionId,listingId:"loft"});
  state.home.layout.objects.push({id:"new-chair",definitionId:"chair",x:0,y:0,rotation:0});
  const placed=changeHousing(db,id,{version:state.version,action:"save",regionId,layout:state.home.layout});
  const saved=changeHousing(db,id,{version:placed.version,action:"save",regionId,layout:{...placed.home.layout,objects:[]}});
  owner.visit("grant",{code:visitDirectory(db,friend.id).code,access:"key",canMove:true});
  const keys=accessibleHomes(db,friend.id);
  db.exec(`PRAGMA foreign_keys=OFF;
    CREATE TEMP TABLE copy AS SELECT * FROM player_housing;
    DROP TABLE player_housing;
    CREATE TABLE player_housing (
      character_id TEXT PRIMARY KEY REFERENCES characters(id) ON DELETE CASCADE, version INTEGER,
      region_id TEXT REFERENCES regions(id),listing_id TEXT,tenure TEXT CHECK(tenure IN ('rent','own')),
      price_cents INTEGER,rent_cents INTEGER,due_day INTEGER,layout_json TEXT,storage_json TEXT,bonuses_json TEXT,notice TEXT);
    INSERT INTO player_housing SELECT * FROM copy;`);
  db.close();
  db=createDatabase(path,reg);
  assert.equal(db.prepare("PRAGMA foreign_keys").get().foreign_keys,1);
  assert.deepEqual(housing(db,id),saved);
  assert.deepEqual(accessibleHomes(db,friend.id),keys);
  assert.deepEqual(db.prepare("PRAGMA foreign_key_check").all(),[]);
  changeHousing(db,id,{action:"move-out",regionId,version:saved.version});
  assert.deepEqual(accessibleHomes(db,friend.id),[]);
  assert.equal(db.prepare("SELECT count(*) AS n FROM residential_sites").get().n,0);
});
