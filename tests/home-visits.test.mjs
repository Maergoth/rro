import assert from "node:assert/strict";
import {once} from "node:events";
import {mkdtempSync,rmSync} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";
import test from "node:test";
import {authenticateSession,login,logout,signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {train} from "../dist/server/training.js";
import {buyStartingCar} from "../dist/server/starting-car.js";
import {changeStyle,styleRatings,styleShop} from "../dist/server/style-shop.js";
import {changeHousing,housing,settleHousing} from "../dist/server/housing.js";
import {accessibleHomes,currentPresence,homeVisit,leaveHome,visitDirectory} from "../dist/server/home-visits.js";
import {homeSnapshot} from "../dist/server/home-snapshot.js";
import {commute} from "../dist/server/commute.js";
import {location} from "../dist/server/district-lots.js";
import {characterAttributes} from "../dist/server/attributes.js";
import {returnLocation,STREET_STALE_MS,streetPlayer,streetPresence} from "../dist/server/street-presence.js";
import {homePlan,prepareHome} from "../dist/server/home-layout.js";
import {createHttpServer} from "../dist/server/http-server.js";
import {LiveService} from "../dist/server/live-service.js";
import {walkToFamily} from "./property-walk.mjs";
const reg=loadContent(),regionId="us-mid-atlantic",password="Testgame123!";
function fixture(t,file=":memory:"){
  const db=createDatabase(file,reg);
  t.after(()=>{if(db.isOpen)db.close()});
  function player(name){
    const {account,sessionToken}=signup(db,reg,{username:name,email:name+"@test.invalid",password,displayName:name});
    const id=account.characterId,{sessionId}=authenticateSession(db,sessionToken);
    train(db,reg,id,{starter:true,points:1,strengths:["dexterity","dexterity","luck","stamina","intellect"],skills:["cook-fundamental-1"]});
    buyStartingCar(db,reg,id,{bike:true});
    return {id,sessionId,account,sessionToken,code:visitDirectory(db,id).code};
  }
  const host=player("Morgan"),guest=player("Riley");
  db.prepare("UPDATE characters SET cash_cents=? WHERE id=?").run(3000000,host.id);
  function act(action,body={}){
    return changeHousing(db,host.id,{action,regionId,version:housing(db,host.id).version,...body});
  }
  const studio=act("rent",{listingId:"studio"});
  studio.home.layout.objects.push({id:"new-chair",definitionId:"chair",x:0,y:0,rotation:0});
  act("save",{layout:studio.home.layout});
  const visit=(who,action,extra={},now)=>homeVisit(db,who.id,who.sessionId,{action,ownerId:host.id,...extra},now);
  const grant=(access,canMove=false,now)=>visit(host,"grant",{code:guest.code,access,canMove},now);
  return {db,host,guest,visit,grant,act};
}

function withBed(db,host,act){
  const {layout}=housing(db,host.id).home;
  layout.objects.push({id:"new-bed",definitionId:"bed",x:1,y:0,rotation:0});
  const state=act("save",{layout});
  return {state,bed:state.home.layout.objects.find(o=>o.definitionId==="bed")};
}
function nearBed(visit,who,bedId){
  const {visitId,version}=visit(who,"enter");
  const base={visitId,version,bedId};
  visit(who,"sync",{...base,x:4.5,y:1.5,yaw:0});
  return base;
}

test("sharing a bed persists per character, divides stats offline and never grants a guest the deed",t=>{
  const dir=mkdtempSync(join(tmpdir(),"rro-beds-")),file=join(dir,"world.sqlite");
  const {db,host,guest,visit,act,grant}=fixture(t,file);
  t.after(()=>{if(db.isOpen)db.close();rmSync(dir,{recursive:true,force:true})});
  const {state,bed}=withBed(db,host,act);
  const share=(db,who)=>characterAttributes(db,who.id).find(a=>a.attributeId==="stamina").homeBonus;
  // Linen bed (.4) plus the studio chair (.1).
  assert.equal(share(db,host),.5);
  grant("invite");
  const request=nearBed(visit,guest,bed.id);
  assert.throws(()=>visit(guest,"sleep",request),{status:403});
  assert.equal(share(db,guest),undefined);
  grant("key");
  assert.equal(housing(db,host.id).residents,1);
  assert.throws(()=>visit(guest,"sleep",{...request,visitId:"wrong"}),{status:403});
  assert.throws(()=>visit(guest,"sleep",{...request,version:request.version-1}),{status:409});
  assert.throws(()=>visit(guest,"sleep",{...request,bedId:state.home.layout.objects[0].id}),{status:409});
  visit(guest,"sync",{...request,x:9.5,y:7.5,yaw:0});
  assert.throws(()=>visit(guest,"sleep",{...request,x:4.5,y:1.5,yaw:0}),/closer/);
  visit(guest,"sync",{...request,x:4.5,y:1.5,yaw:0});
  const result=visit(guest,"sleep",request);
  assert.equal(result.residents,2);
  assert.equal(visit(guest,"sleep",request).residents,2);
  const own=nearBed(visit,host,bed.id);
  assert.equal(visit(host,"sleep",own).residents,2);
  assert.equal(visitDirectory(db,host.id).friends.find(p=>p.id===guest.id).resident,true);
  assert.equal(accessibleHomes(db,guest.id)[0].resident,true);
  assert.equal(share(db,host),.25);
  assert.equal(share(db,guest),.25);
  assert.equal(housing(db,host.id).bonuses.stamina,.25);
  assert.throws(()=>visit(guest,"save",{...request,layout:state.home.layout}),{status:403});
  visit(guest,"leave",request);
  assert.equal(share(db,host),.25);
  const outside=visit(guest,"enter",{door:[2,5]}).people.find(p=>p.id===guest.id);
  assert.equal(outside.y,7.5);
  const woke=visit(guest,"enter").people.find(p=>p.id===guest.id);
  assert.equal(woke.floor,0);
  assert.ok(woke.y<5 && (woke.x<1||woke.x>4||woke.y>4));
  assert.ok(Math.hypot(woke.x-4.5,woke.y-1.5)>=1.35);
  db.close();
  const saved=createDatabase(file,reg);
  try{
    const spawn=returnLocation(saved,guest.id);
    assert.equal(spawn.bed,true);
    assert.equal(spawn.ownerId,host.id);
    assert.equal(spawn.siteId,state.home.siteId);
    assert.equal(share(saved,guest),.25);
    const leave=()=>homeVisit(saved,guest.id,guest.sessionId,{action:"clear-spawn",ownerId:host.id});
    assert.equal(leave().homes[0].access,"key");
    assert.throws(leave,{status:409});
    assert.equal(returnLocation(saved,guest.id).ownerId,undefined);
    assert.equal(share(saved,guest),undefined);
    assert.equal(share(saved,host),.5);
    assert.equal(returnLocation(saved,host.id).bed,true);
  }finally{saved.close()}
});

test("bed spawns follow upstairs moves and clear on storage, lost access and sale",t=>{
  const {db,host,guest,visit,act,grant}=fixture(t);
  const {bed}=withBed(db,host,act);
  grant("key");
  const moveIn=()=>visit(guest,"sleep",nearBed(visit,guest,bed.id));
  moveIn();
  grant("invite");
  assert.equal(returnLocation(db,guest.id).bed,undefined);
  grant("key");
  moveIn();
  visit(guest,"decline");
  assert.equal(returnLocation(db,guest.id).bed,undefined);
  grant("key");
  moveIn();
  grant("none");
  assert.equal(returnLocation(db,guest.id).bed,undefined);
  grant("key");
  moveIn();
  const owned=act("buy",{listingId:"studio"});
  const stairs={x:4,y:3,width:2,height:3};
  const two=act("save",{layout:{...owned.home.layout,stairs,upperFloors:[{}]}});
  const layout=two.home.layout,upper=layout.upperFloors[0];
  layout.objects=layout.objects.filter(o=>o.id!==bed.id);
  for(const cell of upper.cells)delete cell.unfinished;
  upper.objects=[{...bed,x:0,y:0,rotation:90}];
  const moved=act("save",{layout});
  const entry=visit(guest,"enter");
  const awake=entry.people.find(p=>p.id===guest.id);
  assert.equal(awake.floor,1);
  assert.ok(awake.x>4||awake.y>3);
  visit(guest,"sync",{visitId:entry.visitId,version:moved.version,x:4.5,y:1.5,yaw:0,floor:0});
  assert.throws(()=>visit(guest,"sleep",{visitId:entry.visitId,version:moved.version,bedId:bed.id,floor:1}),/current floor/);
  const stored=act("save",{layout:{...layout,upperFloors:[{objects:[]}]}});
  assert.equal(returnLocation(db,guest.id).bed,undefined);
  assert.equal(stored.residents,1);
  assert.ok(stored.inventory.some(o=>o.id===bed.id));
  stored.home.layout.objects.push(bed);
  act("save",{layout:stored.home.layout});
  moveIn();
  act("sell");
  assert.equal(returnLocation(db,guest.id).bed,undefined);
  assert.equal(db.prepare("SELECT count(*) AS n FROM home_sleep").get().n,0);
});

test("one Save commits the yard, interior and wallet together or rolls all three back",t=>{
  const {db,host,guest,visit,act,grant}=fixture(t);
  const {state,bed}=withBed(db,host,act);
  grant("key",true);
  const request=nearBed(visit,guest,bed.id);
  visit(guest,"sleep",request);
  const outside={version:state.outside.version,exterior:structuredClone(state.outside.exterior)};
  outside.exterior.cells=[{x:1,y:1,surfaceId:"brick"}];
  const layout=structuredClone(state.home.layout);
  layout.objects=layout.objects.filter(o=>o.id!==bed.id);
  layout.objects.push({id:"new-lamp",definitionId:"floor-lamp",x:0,y:1,rotation:0});
  assert.throws(()=>visit(guest,"save",{...request,layout,outside}),{status:403});
  for(const [patch,status] of [[{version:999},409],[{exterior:{...outside.exterior,wallColorId:"slate"}},403],
      [{exterior:{...outside.exterior,cells:[{x:4000,y:1,surfaceId:"brick"}]}},400]]){
    assert.throws(()=>act("save",{layout,outside:{...outside,...patch}}),{status});
    const current=housing(db,host.id);
    assert.equal(current.cashCents,state.cashCents);
    assert.equal(current.version,state.version);
    assert.deepEqual(current.home.layout,state.home.layout);
    assert.deepEqual(current.outside,state.outside);
    assert.equal(returnLocation(db,guest.id).bed,true);
  }
  const next=act("save",{layout,outside});
  assert.equal(next.version,state.version+1);
  assert.equal(next.outside.version,state.outside.version+1);
  assert.deepEqual(next.outside.exterior.cells,outside.exterior.cells);
  assert.equal(next.cashCents,state.cashCents-state.furniture.find(d=>d.id==="floor-lamp").priceCents);
  assert.equal(returnLocation(db,guest.id).bed,undefined);
  assert.ok(next.inventory.some(o=>o.id===bed.id));
  assert.throws(()=>act("save",{layout,outside,version:state.version}),{status:409});
});

test("admission can reuse only a current authorised ground floor and catalog",t=>{
  const {db,host,guest,visit,act}=fixture(t);
  const {siteId,layout}=housing(db,host.id).home;
  const current=housing(db,host.id).version;
  const params={siteId,stagedVersion:current};
  assert.throws(()=>visit(guest,"enter",params),{status:403});
  const warm=visit(host,"enter",params);
  assert.equal(warm.reuseGround,true);
  assert.deepEqual(warm.data.home.layout,{});
  assert.ok(warm.data.furniture.length>1);
  assert.equal(warm.data.cashCents,housing(db,host.id).cashCents);
  const repeat=visit(host,"enter",{...params,hasCatalog:true});
  assert.equal(repeat.data.furniture,undefined);
  const [chair]=layout.objects;
  chair.x=2;
  const changed=act("save",{layout});
  const stale=visit(host,"enter",{...params,hasCatalog:true});
  assert.equal(stale.reuseGround,undefined);
  assert.deepEqual(stale.data.home.layout,changed.home.layout);
  assert.ok(stale.data.furniture.length>1);
});

test("window sync uses the visited lot's public street footprint and caches looks without registering a visitor outdoors",t=>{
  const {db,host,guest,visit,grant}=fixture(t);
  const {lot}=db.prepare("SELECT lot FROM residential_sites WHERE character_id=?").get(host.id);
  const point=location(lot),sign=point.x>140?-1:1;
  const now=Date.now();
  const report=(who,extra={})=>streetPresence(db,who.id,{regionId,x:point.x,z:point.z,mode:"foot",...extra},now,who.sessionId);
  grant("key");
  report(guest);
  const {visitId,version}=visit(guest,"enter",{},now);
  const sync=(known,at=now)=>visit(guest,"sync",{visitId,version,streetKnown:known,regionId:"wrong",streetX:point.x+sign*80},at);
  assert.equal(streetPlayer(db,guest.id,now),undefined);
  assert.throws(()=>visit(guest,"sync",{visitId:"expired",streetKnown:[]}),{status:403});
  assert.equal(report(host).players.length,0);
  assert.equal(sync().streetPlayers,undefined);
  assert.equal(sync("bad").streetPlayers,undefined);
  const first=sync([]);
  assert.equal(first.data,undefined);
  assert.deepEqual(first.streetPlayers.map(p=>p.id),[host.id]);
  assert.ok(first.streetPlayers[0].look);
  for(const key of ["session","sessionId","accountId","ownerId","checkpoint","regionId","inventory","cashCents"])
    assert.equal(Object.hasOwn(first.streetPlayers[0],key),false);
  assert.equal(sync([host.id]).streetPlayers[0].look,undefined);
  report(host,{mode:"bike",vehicle:"bike",x:point.x+sign*40});
  assert.equal(sync([host.id]).streetPlayers[0].mode,"bike");
  report(host,{mode:"car",vehicle:"car",x:point.x+sign*80});
  assert.deepEqual(sync([]).streetPlayers,[]);
  const other=String(db.prepare("SELECT id FROM regions WHERE id<>? LIMIT 1").get(regionId).id);
  report(host,{regionId:other});
  assert.deepEqual(sync([]).streetPlayers,[]);
  report(host,{watch:true,passenger:true});
  assert.deepEqual(sync([]).streetPlayers,[]);
  report(host);
  assert.deepEqual(sync([],now+STREET_STALE_MS+1).streetPlayers,[]);
  assert.equal(streetPlayer(db,guest.id,now),undefined);
  visit(guest,"leave",{visitId});
  assert.throws(()=>sync([]),{status:403});
});

test("only a nearby permitted walker can stage a home, without spending an invite or creating presence",t=>{
  const {db,host,guest,visit,grant}=fixture(t);
  const {lot,site_id:siteId}=db.prepare("SELECT lot,site_id FROM residential_sites WHERE character_id=?").get(host.id);
  const point=location(lot);
  const here=(mode="foot",offset=0)=>streetPresence(db,guest.id,{regionId,x:point.x+offset,z:point.z,yaw:0,vx:0,vz:0,mode},Date.now(),guest.sessionId);
  const look=()=>visit(guest,"approach",{siteId});
  // Only the owner's own ground floor can be staged while parking.
  streetPresence(db,host.id,{regionId,x:point.x,z:point.z,yaw:0,vx:0,vz:0,mode:"car"},Date.now(),host.sessionId);
  assert.equal(visit(host,"approach",{siteId}).home.siteId,siteId);
  assert.equal(currentPresence(db,host.id),null);
  assert.throws(look,{status:409});
  here();
  assert.throws(look,{status:403});
  grant("invite");
  here("car");
  assert.throws(look,{status:409});
  here("foot",point.x<100?60:-60);
  assert.throws(look,{status:409});
  here();
  assert.throws(()=>visit(guest,"approach",{siteId:"wrong"}),{status:403});
  const preview=look();
  assert.deepEqual(Object.keys(preview.home).sort(),["layout","siteId"]);
  assert.deepEqual(preview.inventory,[]);
  assert.equal(preview.home.layout.upperFloors,undefined);
  assert.deepEqual(new Set(preview.furniture.map(x=>x.id)),new Set(preview.home.layout.objects.map(x=>x.definitionId)));
  assert.deepEqual(look(),preview);
  assert.equal(currentPresence(db,guest.id),null);
  assert.throws(()=>visit(guest,"enter",{siteId:"wrong"}),{status:409});
  grant("none");
  assert.throws(look,{status:403});
  assert.throws(()=>visit(guest,"enter",{siteId}),{status:403});
  grant("invite");
  look();
  const joined=visit(guest,"enter",{siteId});
  assert.equal(joined.access,"invite");
  assert.equal(streetPlayer(db,guest.id,Date.now()),undefined);
  visit(guest,"leave",{visitId:joined.visitId});
  here();
  assert.throws(look,{status:403});
  assert.throws(()=>visit(guest,"enter",{siteId}),{status:403});
});

test("confirmed builder sales settle once with the final layout and preserve unselected storage",t=>{
  const {db,host,guest,visit,grant,act}=fixture(t);
  const before=housing(db,host.id),{layout}=before.home;
  const chair=layout.objects[0],price=before.furniture.find(f=>f.id===chair.definitionId).priceCents;
  const refund=Math.floor(price/2),empty={...layout,objects:[]};
  const award={id:"piece-reward",definitionId:before.furniture.find(f=>f.rewardOnly).id};
  db.prepare("UPDATE player_housing SET storage_json=? WHERE character_id=?").run(JSON.stringify([award]),host.id);
  const sale={layout:empty,saleIds:[chair.id],expectedSaleCents:refund,expectedCents:refund};
  const initial=housing(db,host.id);
  for(const patch of [
    {saleIds:[chair.id,chair.id]},{saleIds:["new-unpaid"]},{saleIds:[guest.id]},{saleIds:{}},{layout},
    {expectedSaleCents:refund+1},{expectedCents:undefined},{expectedCents:refund+1}
  ])assert.throws(()=>act("save",{...sale,...patch}));
  assert.throws(()=>act("save",{...sale,saleIds:[award.id]}),/Legendary/);
  assert.deepEqual(housing(db,host.id),initial);
  grant("key",true);
  const guestRoom=visit(guest,"enter");
  assert.throws(()=>visit(guest,"save",{...sale,visitId:guestRoom.visitId,version:initial.version}),{status:403});
  const room=visit(host,"enter");
  const sold=visit(host,"save",{...sale,visitId:room.visitId,version:room.version}).data;
  assert.equal(sold.cashCents,initial.cashCents+refund);
  assert.deepEqual(sold.home.layout.objects,[]);
  assert.deepEqual(sold.inventory,[award]);
  assert.deepEqual(sold.bonuses,{});
  assert.throws(()=>act("save",{...sale,version:room.version}),{status:409});
  assert.throws(()=>act("save",sale),/owned piece/);
  assert.throws(()=>act("sell-item",{itemId:chair.id}),{status:409});
  assert.equal(housing(db,host.id).cashCents,sold.cashCents);
  const bought=act("save",{layout:{...empty,objects:[{...chair,id:"new-replacement"}]}});
  const replacement=bought.home.layout.objects[0];
  const exchanged=act("save",{...sale,saleIds:[replacement.id],expectedCents:refund-price,
    layout:{...empty,objects:[{...chair,id:"new-exchange"}]}});
  assert.equal(exchanged.cashCents,bought.cashCents+refund-price);
  assert.notEqual(exchanged.home.layout.objects[0].id,replacement.id);
  assert.deepEqual(exchanged.inventory,[award]);
});

test("an owned studio expands one flight at a time up to 20 levels with safe compact saves and shared occupancy",t=>{
  const dir=mkdtempSync(join(tmpdir(),"rro-tower-"));
  const file=join(dir,"world.sqlite");
  const {db,host,guest,act,visit,grant}=fixture(t,file);
  t.after(()=>{if(db.isOpen)db.close();rmSync(dir,{recursive:true,force:true})});
  const rental=housing(db,host.id);
  const stairs={x:2,y:2,width:2,height:3};
  const drafts=count=>Array.from({length:count-1},()=>({}));
  const add=(prior,count)=>({...prior.home.layout,stairs,upperFloors:drafts(count)});
  assert.throws(()=>act("save",{layout:add(rental,2)}),{status:403});
  const owned=act("buy",{listingId:"studio"});
  const {stairsCents,maxFloors,floors}=owned.construction;
  assert.equal(maxFloors,20);
  assert.equal(stairsCents,25000);
  grant("key",true);
  const {visitId}=visit(guest,"enter");
  const sync=(floor,version,x=.5,y=.5)=>visit(guest,"sync",{visitId,floor,version,x,y,yaw:0});
  assert.throws(()=>sync(1,owned.version),{status:400});
  assert.throws(()=>act("save",{layout:add(owned,2),expectedCents:0}),{status:409});
  assert.throws(()=>sync(1,owned.version),{status:400});
  const two=act("save",{layout:add(owned,2),expectedCents:-stairsCents});
  assert.deepEqual(two.home.layout.cells,owned.home.layout.cells);
  assert.ok(two.home.layout.upperFloors[0].buildSite);
  assert.ok(two.home.layout.upperFloors[0].cells.every(c=>c.unfinished));
  assert.equal(sync(1,owned.version).data.home.floorCount,2);
  const next=add(two,3);
  const bad=patch=>assert.throws(()=>act("save",{layout:{...next,...patch}}),{status:400});
  bad({stairs:undefined});
  bad({upperFloors:[null,{}]});
  bad({upperFloors:[{},{stairs}]});
  bad({upperFloors:[]});
  bad({upperFloors:drafts(21)});
  bad({upperFloors:[{},{objects:[{id:"new-chair",definitionId:"chair",x:1,y:1,rotation:0}]}]});
  assert.throws(()=>visit(guest,"save",{visitId,version:two.version,layout:next}),{status:400});
  // The third level includes a paid finish in the same edit as the stairs.
  const third=next.upperFloors[1]=structuredClone(two.home.layout.upperFloors[0]);
  delete third.cells[0].unfinished;
  third.cells[0].surfaceId="oak-plank";
  const three=act("save",{layout:next,expectedCents:-stairsCents-floors["oak-plank"]});
  assert.equal(sync(2,two.version).data.home.floorCount,3);
  assert.throws(()=>sync(3,three.version),{status:400});
  const twenty=act("save",{layout:add(three,20),expectedCents:-17*stairsCents});
  assert.equal(twenty.cashCents,owned.cashCents-19*stairsCents-floors["oak-plank"]);
  assert.deepEqual(twenty.home.layout.upperFloors[1],third);
  assert.equal(twenty.home.floorCount,20);
  const guestView=sync(19,three.version);
  assert.equal(guestView.data.snapshot.levels.length,20);
  assert.deepEqual(guestView.data.snapshot.levels.at(-1).steps,[2,2]);
  assert.deepEqual(Object.keys(homeSnapshot(twenty.home.layout,false).levels[19]),["windows","gaps"]);
  assert.throws(()=>sync(20,twenty.version),{status:400});
  sync(19,twenty.version,1.5,1.5);
  assert.throws(()=>act("save",{layout:{...add(twenty,20),stairs:{...stairs,x:1,y:1}}}),/standing on/);
  sync(19,twenty.version);
  const top=structuredClone(twenty.home.layout.upperFloors.at(-1));
  delete top.cells[0].unfinished;
  for(const tile of top.cells)if(tile.x>=6&&tile.x<9&&tile.y>=1&&tile.y<5)delete tile.unfinished;
  for(const tile of top.cells)if(tile.x<2&&tile.y===2)delete tile.unfinished;
  top.objects=[{id:"new-lamp",definitionId:"floor-lamp",x:0,y:0,rotation:0},
    {id:"new-bed",definitionId:"bed",x:6,y:1,rotation:0},
    {id:"new-cabinet",definitionId:"wardrobe",x:0,y:2,rotation:0}];
  const draft=add(twenty,20);
  draft.upperFloors[18]=top;
  assert.throws(()=>act("save",{layout:draft}),/standing there/);
  sync(19,twenty.version,4.5,1.5);
  const placed=act("save",{layout:draft});
  const [lamp,bed,cabinet]=placed.home.layout.upperFloors[18].objects;
  const compact=add(placed,20);
  compact.upperFloors[18]={objects:[lamp,bed,cabinet]};
  assert.throws(()=>act("save",{layout:{...compact,objects:[{...lamp,x:1}]}}),/duplicate piece/);
  const saved=act("save",{layout:compact,expectedCents:0});
  assert.deepEqual(saved.home.layout,placed.home.layout);
  const places=commute(db,host.id,{action:"places",regionId}).places;
  assert.equal(places.find(place=>place.id===saved.home.siteId).stories,20);
  const asleep=visit(guest,"sleep",{visitId,version:saved.version,bedId:bed.id});
  assert.equal(asleep.floor,19);
  assert.equal(asleep.wardrobe.capacity,6);
  changeStyle(db,guest.id,{action:"buy",itemId:"top-1"});
  const open=()=>visit(guest,"wardrobe",{visitId,version:saved.version,operation:"open",wardrobeId:cabinet.id});
  assert.equal(open().slots[0],"top-1");
  sync(0,saved.version);
  assert.throws(open,/no longer on this floor/);
  visit(guest,"leave",{visitId});
  db.close();
  const reopened=createDatabase(file,reg);
  try {
    assert.deepEqual(housing(reopened,host.id).home.layout,saved.home.layout);
    const restored=homeVisit(reopened,guest.id,guest.sessionId,{action:"enter",ownerId:host.id});
    const wake=restored.people.find(p=>p.id===guest.id);
    assert.equal(wake.floor,19,"the bed overrides the last ground-floor position after restart");
    assert.ok(wake.x>=5.5&&(wake.x<6||wake.x>=9||wake.y<1||wake.y>=5),"wake beside the bed");
  }
  finally {reopened.close()}
});

test("owner stairs update both floors and sync to visitors after validation and restart",t=>{
  const dir=mkdtempSync(join(tmpdir(),"rro-stairs-"));
  const file=join(dir,"world.sqlite");
  const {db,host,guest,visit,grant,act}=fixture(t,file);
  t.after(()=>{if(db.isOpen)db.close();rmSync(dir,{recursive:true,force:true})});
  act("move-out");
  db.prepare("UPDATE characters SET cash_cents=25000000 WHERE id=?").run(host.id);
  const purchased=act("buy",{listingId:"plot"}),site=purchased.home.layout;
  assert.equal(site.stairs,undefined);
  assert.deepEqual(homeSnapshot(site,false).levels[0].gaps,[[0,0,22],[1,0,18],[2,0,22],[3,0,18]]);
  grant("key",true);
  const arriving=visit(guest,"enter");
  assert.throws(()=>visit(guest,"sync",{visitId:arriving.visitId,x:1,y:1,yaw:0,floor:1}),{status:400});
  const original=act("save",{layout:{...site,stairs:{x:12,y:13,width:2,height:3},upperFloors:[site]},
    expectedCents:-purchased.construction.stairsCents}).home.layout;
  visit(guest,"sync",{visitId:arriving.visitId,x:1,y:1,yaw:0,floor:1});
  visit(guest,"leave",{visitId:arriving.visitId});
  const stairs={...original.stairs,x:3,y:4},upper=original.upperFloors[0];
  const layout={...original,stairs};
  const wall=(x,y,edge)=>({x,y,edge,openingType:"solid",wallStyleId:"painted-plaster"});
  const bad=(patch,pattern)=>assert.throws(()=>act("save",{layout:{...layout,...patch}}),pattern);
  for(const patch of [{x:-1},{x:3.5},{y:original.height-2},{height:1},{width:3}])
    bad({stairs:{...stairs,...patch}},/inside|size/);
  bad({upperFloors:[{...upper,stairs}]},/existing floor/);
  bad({upperFloors:[{...upper,walls:[...upper.walls,wall(3,4,"east")]}]},/stairwell/);
  bad({walls:[...layout.walls,wall(2,3,"south"),wall(2,4,"south"),wall(1,4,"east")]},/path around/);
  bad({stairs:{...stairs,x:Math.floor(layout.width/2),y:layout.height-3}},/doors away/);
  bad({upperFloors:[{...upper,objects:[{id:"new-lamp",definitionId:"floor-lamp",x:3,y:5,rotation:0}]}]},/staircase/);
  assert.deepEqual(housing(db,host.id).home.layout,original);
  grant("key",true);
  const visitor=visit(guest,"enter"),visitId=visitor.visitId;
  assert.throws(()=>visit(guest,"save",{visitId,version:visitor.version,layout:{objects:[],stairs}}),/cannot be moved/);
  visit(guest,"sync",{visitId,x:3.5,y:4.5,yaw:0,floor:1});
  assert.throws(()=>act("save",{layout}),/standing on/);
  visit(guest,"sync",{visitId,x:1.5,y:1.5,yaw:0,floor:1});
  const saved=act("save",{layout,expectedCents:0});
  assert.equal(saved.cashCents,purchased.cashCents-purchased.construction.stairsCents);
  assert.deepEqual(saved.home.layout.stairs,stairs);
  assert.equal(saved.home.layout.upperFloors[0].stairs,undefined);
  const update=visit(guest,"sync",{visitId,version:visitor.version});
  assert.deepEqual(update.data.home.layout.stairs,stairs);
  assert.equal(update.version,saved.version);
  db.close();
  const reopened=createDatabase(file,reg);
  try { assert.deepEqual(housing(reopened,host.id).home.layout,saved.home.layout); }
  finally { reopened.close(); }
});

test("inset doors on every side of a custom home open onto the covered tile only",t=>{
  const {db,host,guest,visit,grant,act}=fixture(t);
  act("move-out");
  db.prepare("UPDATE characters SET cash_cents=25000000 WHERE id=?").run(host.id);
  const layout=act("buy",{listingId:"plot"}).home.layout;
  const add=(x,y,edge,door)=>layout.walls.push({x,y,edge,openingType:door?"door":"solid",wallStyleId:"painted-plaster"});
  for(let i=2;i<10;i++){
    add(i,1,"south",i===6);
    add(9,i,"east",i===6);
    add(i,9,"south",i===6);
    add(1,i,"east",i===6);
  }
  add(4,4,"east",true);
  act("save",{layout});
  const doorAt=(side,x,y)=>[side,-1-x-y*layout.width];
  const west=doorAt(3,2,6);
  assert.throws(()=>visit(guest,"enter",{door:west}),{status:403});
  grant("key");
  for(const door of [doorAt(1,4,4),doorAt(1,1,6),doorAt(3,2,5),[0,-1.5],[4,-3],[3,-1e10]])
    assert.throws(()=>visit(guest,"enter",{door}),{status:409});
  for(const [side,[x,y]] of [[6,2],[9,6],[6,9],[2,6]].entries()){
    const entry=visit(guest,"enter",{door:doorAt(side,x,y)});
    const person=entry.people.find(p=>p.id===guest.id);
    assert.deepEqual([person.x,person.y,person.yaw],[x+.5,y+.5,[Math.PI,Math.PI/2,0,-Math.PI/2][side]]);
    const other=visit(host,"enter",{door:doorAt(side,x,y)});
    const next=other.people.find(p=>p.id===host.id);
    assert.ok(next.x>2&&next.x<10&&next.y>2&&next.y<10,"Second arrival must stay inside the building");
    assert.ok(Math.hypot(next.x-person.x,next.y-person.y)>1);
    visit(host,"leave",{visitId:other.visitId});
    visit(guest,"leave",{visitId:entry.visitId});
  }
  layout.walls.find(w=>w.x===1&&w.y===6).openingType="solid";
  act("save",{layout});
  assert.throws(()=>visit(guest,"enter",{door:west}),{status:409});
});

test("ground-floor exits persist, protect their landing and admit invited visitors at the chosen opening",t=>{
  const {db,host,guest,visit,grant,act}=fixture(t);
  const layout=housing(db,host.id).home.layout;
  const positions=[["north",2,0],["east",9,5],["south",7,7],["west",0,3]];
  for(const [edge,x,y] of positions)
    layout.walls.find(w=>w.edge===edge&&w.x===x&&w.y===y).openingType="door";
  assert.throws(()=>act("save",{layout}),/Rental/);
  db.prepare("UPDATE characters SET cash_cents=? WHERE id=?").run(100000000,host.id);
  const bought=act("buy",{listingId:"studio"});
  const save=change=>act("save",{layout:{...layout,...change}});
  assert.throws(()=>save({objects:[{...layout.objects[0],x:2,y:0}]}),/door clear/);
  assert.throws(()=>save({walls:layout.walls.map(w=>w.x===5&&w.y===7&&w.edge==="south"?{...w,openingType:"solid"}:w)}),/front door/);
  const divider=Array.from({length:8},(_,y)=>({x:3,y,edge:"east",openingType:"solid",wallStyleId:"oak-panel"}));
  assert.throws(()=>save({walls:layout.walls.concat(divider)}),/enclosed room/);
  const state=save({});
  assert.equal(bought.cashCents-state.cashCents,4*(state.construction.openings.door+state.construction.walls["painted-plaster"]));
  const plan=housing(db,host.id).home.layout;
  const snap=homeSnapshot(plan,false);
  assert.deepEqual(snap.doors,[[2],[5],[7],[3]]);
  assert.deepEqual(Object.keys(snap.levels[0]),["windows"]);
  assert.throws(()=>visit(guest,"enter",{door:[0,2]}),{status:403});
  grant("invite");
  for(const door of [[0,1],[3,8],[1,5.5],[2,"7"],[1,5,1],null])
    assert.throws(()=>visit(guest,"enter",{door}),{status:409});
  assert.equal(currentPresence(db,guest.id),null);
  const first=visit(guest,"enter",{door:[0,2]});
  assert.deepEqual(first.data.snapshot.doors,snap.doors);
  const other=visit(host,"enter",{door:[0,2]});
  assert.ok(Math.hypot(...["x","y"].map(k=>other.people[0][k]-other.people[1][k]))>1);
  visit(host,"leave",{visitId:other.visitId});
  visit(guest,"leave",{visitId:first.visitId});
  assert.throws(()=>visit(guest,"enter",{door:[0,2]}),{status:403});
  grant("key");
  for(const [side,[,x,y]] of positions.entries()){
    const arrival=visit(guest,"enter",{door:[side,side%2?y:x]});
    const person=arrival.people.find(p=>p.id===guest.id);
    assert.deepEqual([person.x,person.y,person.floor,person.yaw],[x+.5,y+.5,0,[Math.PI,Math.PI/2,0,-Math.PI/2][side]]);
    visit(guest,"leave",{visitId:arrival.visitId});
  }
  const resumed=visit(guest,"enter");
  assert.deepEqual([resumed.people[0].x,resumed.people[0].y],[.5,3.5]);
  visit(guest,"leave",{visitId:resumed.visitId});
  const normal=visit(guest,"enter",{door:[2,5]});
  assert.deepEqual([normal.people[0].x,normal.people[0].y],[5.5,7.5]);
});

test("upper storeys never lead directly onto the street",()=>{
  const spec={id:"townhouse",width:18,height:16,floorCount:2,objectLimit:64,bonusSlots:1};
  const before=homePlan(spec),edit=structuredClone(before);
  edit.upperFloors[0].walls.find(w=>w.edge==="north"&&w.x===2).openingType="door";
  assert.throws(()=>prepareHome(spec,before,[],false,edit),/ground floor/);
});

test("wardrobes keep six persistent hangers each and protect clothing from visitors and stale changes",t=>{
  const {db,host,guest,visit,grant,act}=fixture(t);
  const layout=housing(db,host.id).home.layout;
  for(let i=0;i<2;i++)layout.objects.push({id:"new-rail-"+i,definitionId:"wardrobe",x:1+i*3,y:1,rotation:0});
  const [one,two]=act("save",{layout}).home.layout.objects.filter(o=>o.definitionId==="wardrobe");
  for(const itemId of ["top-1","top-2","top-3","legs-1","shoes-1","legs-2","shoes-3","charm"])
    changeStyle(db,host.id,{action:"buy",itemId});
  grant("key",true);
  const owner=visit(host,"enter"),other=visit(guest,"enter");
  const pose={x:3.1,y:3.5,yaw:0,version:owner.version,visitId:owner.visitId};
  const use=(operation,itemId,revision,wardrobeId=one.id)=>visit(host,"wardrobe",{...pose,operation,itemId,revision,wardrobeId});
  assert.throws(()=>visit(guest,"wardrobe",{...pose,visitId:other.visitId,operation:"open",wardrobeId:one.id}),/resident/);
  assert.throws(()=>use("open",null,null,"bogus"),/no longer/);
  assert.throws(()=>visit(host,"wardrobe",{...pose,x:9.5,y:7.5,operation:"open",wardrobeId:one.id}),/closer/);
  const first=use("open");
  assert.deepEqual(first.slots,["top-1","top-2","top-3","legs-1","shoes-1","legs-2"]);
  assert.deepEqual(first.packed,[]);
  assert.equal(use("open",null,null,two.id).slots[0],"shoes-3");
  assert.throws(()=>use("hang","shoes-3"),/already/);
  assert.throws(()=>use("equip","shoes-3",first.draftRevision),/hanging/);
  assert.throws(()=>use("equip","charm",first.draftRevision),/own/);
  assert.throws(()=>use("equip","shoes-6",first.draftRevision),/own/);
  const cash=()=>db.prepare("SELECT cash_cents FROM characters WHERE id=?").get(host.id).cash_cents;
  const before=cash();
  const equipped=use("equip","top-1",first.draftRevision);
  assert.equal(equipped.appearance.creator.top,1);
  assert.ok(styleRatings(db,host.id).dexterity>0);
  assert.throws(()=>use("equip","top-2",first.draftRevision),/changed/);
  visit(host,"sync",{...pose,activity:"change"});
  const sync=()=>visit(guest,"sync",{...pose,visitId:other.visitId});
  const remote=sync();
  assert.equal(remote.data,undefined);
  assert.equal(remote.slots,undefined);
  const seen=remote.people.find(p=>p.id===host.id);
  assert.equal(seen.appearance.creator.top,1);
  assert.equal(seen.activity,"change");
  visit(host,"sync",{...pose,activity:"shower"});
  assert.equal(sync().people.find(p=>p.id===host.id).activity,"shower");
  visit(host,"sync",{...pose,activity:"bath"});
  assert.equal(sync().people.find(p=>p.id===host.id).activity,"bath");
  visit(host,"sync",{...pose,activity:"fake"});
  assert.equal(sync().people.find(p=>p.id===host.id).activity,undefined);
  assert.equal(use("unequip","top-1",equipped.draftRevision).appearance.creator.top,0);
  assert.equal(cash(),before);
  assert.equal(use("open",null,null,two.id).slots[0],"shoes-3");
  assert.throws(()=>use("hang","shoes-3"),/already/);
  assert.ok(use("pack","top-2").packed.includes("top-2"));
  assert.equal(use("open").slots[1],"");
  assert.equal(use("hang","top-2",null,two.id).slots[1],"top-2");
  visit(host,"leave",pose);
  assert.throws(()=>use("open"),/ended/);
  pose.visitId=visit(host,"enter").visitId;
  assert.equal(use("open",null,null,two.id).slots[1],"top-2");
  db.prepare("DELETE FROM style_items WHERE character_id=?").run(host.id);
  assert.equal(db.prepare("SELECT count(*) AS n FROM home_wardrobe_slots").get().n,0);
});

test("roommates have private rails at the bed address and keep their own garments through moves and loss of access",t=>{
  const {db,host,guest,visit,grant,act}=fixture(t);
  const ownVisit=(action,body={})=>{
    if(action==="enter")walkToFamily(db,guest);
    return homeVisit(db,guest.id,guest.sessionId,{action,ownerId:guest.id,...body});
  };
  const wardrobe=(player,room,cabinet,operation="open",itemId,revision)=>visit(player,"wardrobe",{
    visitId:room.visitId,version:room.version,wardrobeId:cabinet.id,x:cabinet.x+.5,y:cabinet.y+1.5,yaw:0,
    operation,itemId,revision});
  const buy=(player,itemId)=>changeStyle(db,player.id,{action:"buy",itemId});
  const profile=()=>styleShop(db,guest.id,"cook",false);
  const first=ownVisit("enter");
  const old=first.data.home.layout.objects.find(o=>o.definitionId==="wardrobe");
  buy(guest,"shoes-1");
  assert.equal(profile().wardrobe.capacity,6);
  const {state,bed}=withBed(db,host,act);
  state.home.layout.objects.push({id:"new-cabinet",definitionId:"wardrobe",x:4,y:0,rotation:0});
  const decorated=act("save",{layout:state.home.layout});
  const cabinet=decorated.home.layout.objects.find(o=>o.definitionId==="wardrobe");
  grant("key");
  const resident=nearBed(visit,guest,bed.id);
  assert.throws(()=>wardrobe(guest,resident,cabinet),{status:403});
  assert.equal(visit(guest,"sleep",resident).isResident,true);
  const owner=visit(host,"enter");
  buy(guest,"legs-2");
  buy(host,"top-3");
  const theirs=wardrobe(guest,resident,cabinet),mine=wardrobe(host,owner,cabinet);
  assert.deepEqual(theirs.slots.filter(Boolean),["legs-2","shoes-1"]);
  assert.deepEqual(mine.slots.filter(Boolean),["top-3"]);
  assert.equal(theirs.styleShop.wardrobe.used,2);
  assert.equal(mine.styleShop.wardrobe.used,1);
  assert.throws(()=>wardrobe(guest,resident,cabinet,"sell","top-3",theirs.draftRevision),{status:403});
  const worn=wardrobe(guest,resident,cabinet,"equip","legs-2",theirs.draftRevision);
  assert.equal(worn.appearance.creator.legs,2);
  assert.equal(wardrobe(host,owner,cabinet).appearance.creator?.legs??0,0);
  const away=ownVisit("enter");
  assert.equal(away.isResident,false);
  assert.throws(()=>ownVisit("wardrobe",{visitId:away.visitId,version:away.version,operation:"open",
    wardrobeId:old.id,x:6.5,y:1.5,yaw:0}),{status:403});
  const back=visit(guest,"enter");
  assert.equal(back.isResident,true);
  const stored=act("save",{layout:{...decorated.home.layout,objects:decorated.home.layout.objects.filter(o=>o.id!==cabinet.id)}});
  assert.equal(stored.wardrobe.capacity,0);
  const changed=visit(guest,"sync",{visitId:back.visitId,version:back.version});
  assert.deepEqual(changed.wardrobe,{capacity:0,used:2,free:0});
  assert.throws(()=>buy(guest,"top-5"),/Wardrobe full/);
  grant("none");
  const home=ownVisit("enter");
  assert.equal(home.isResident,true);
  const reopened=ownVisit("wardrobe",{visitId:home.visitId,version:home.version,operation:"open",
    wardrobeId:old.id,x:6.5,y:1.5,yaw:0});
  assert.deepEqual(reopened.slots.filter(Boolean).sort(),["legs-2","shoes-1"]);
  assert.deepEqual(reopened.styleShop.wardrobe,{capacity:6,used:2,free:4});
  assert.equal(reopened.appearance.creator.legs,2);
});

test("two authenticated clients exchange a one-visit invitation, private room state and poses",async t=>{
  const {db,host,guest}=fixture(t);
  const live=new LiveService(db,reg,10,5),server=createHttpServer(db,reg,live);
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  t.after(()=>{server.close();live.stop()});
  const path="http://127.0.0.1:"+server.address().port+"/v1/";
  const call=async(who,body,status=200,url="housing/visits")=>{
    const res=await fetch(path+url,{headers:{authorization:"Bearer "+who.sessionToken,"content-type":"application/json"},
      ...(body?{method:"POST",body:JSON.stringify(body)}:{})});
    const result=await res.json();
    assert.equal(res.status,status,JSON.stringify(result.error));
    return result;
  };
  const ownerId=host.id;
  await call({},null,401);
  const {code}=await call(guest);
  await call(guest,{action:"enter",ownerId,code:host.code,characterId:host.id},403);
  await call(guest,{action:"grant",ownerId,access:"key",code},409);
  await call(host,{action:"grant",friendId:guest.id,access:"key"},404);
  await call(host,{action:"grant",code:host.code,access:"key"},404);
  await call(host,{action:"grant",code,access:"key",canMove:"false"},400);
  const directory=await call(host,{action:"grant",code:code.toLowerCase(),access:"invite"});
  assert.equal(directory.friends[0].id,guest.id);
  const home=(await call(guest)).homes[0];
  assert.equal(home.ownerName,"Morgan");
  assert.equal(home.ownerId,ownerId);
  assert.equal(home.access,"invite");
  assert.equal((await call(guest,null,200,"bootstrap")).homeInvites,1);
  const a=await call(host,{action:"enter",ownerId});
  const b=await call(guest,{action:"enter",ownerId});
  assert.equal((await call(guest)).homes.length,0);
  assert.equal(b.access,"invite");
  assert.equal(b.canMove,false);
  assert.ok(a.data.cashCents>0 && a.data.history.length>0);
  assert.equal(b.data.cashCents,0);
  assert.deepEqual(b.data.history,[]);
  assert.deepEqual(b.data.inventory,[]);
  assert.equal(b.data.home.priceCents,undefined);
  assert.equal(b.data.home.siteId,home.siteId);
  assert.ok(home.siteId);
  assert.equal(b.people.length,2);
  assert.ok(Math.hypot(b.people[0].x-b.people[1].x,b.people[0].y-b.people[1].y)>1);
  assert.deepEqual(b.data.home.layout,a.data.home.layout);
  const sync={ownerId,action:"sync",visitId:b.visitId,version:b.version};
  await call(guest,{...sync,x:500,y:2,yaw:0},400);
  await call(host,sync,403);
  await call(guest,{...sync,x:2.5,y:3.5,yaw:Math.PI*2+.25,appearance:{creator:{spoof:true}},displayName:"Fake"});
  const change=await call(host,{...sync,visitId:a.visitId});
  assert.equal(change.data,undefined);
  const other=change.people.find(p=>p.id===guest.id);
  assert.equal(other.displayName,"Riley");
  assert.equal(other.appearance.creator?.spoof,undefined);
  assert.equal(other.x,2.5);
  assert.ok(Math.abs(other.yaw-.25)<1e-5);
  await call(guest,{...sync,action:"save",layout:b.data.home.layout,canMove:true},403);
  await call(host,{action:"grant",friendId:guest.id,access:"invite",canMove:true});
  assert.equal((await call(guest,sync)).canMove,true);
  await call(guest,{...sync,action:"leave"});
  await call(guest,{action:"enter",ownerId},403);
  assert.equal((await call(host,{...sync,visitId:a.visitId})).people.length,1);
  await call(host,{...sync,action:"leave",visitId:a.visitId});
  assert.equal(db.prepare("SELECT count(*) AS n FROM home_visitors").get().n,0);
  assert.equal(db.prepare("SELECT count(*) AS n FROM service_shifts").get().n,0);
});

test("visitor saves only move existing pieces, protect people and resync exactly once after a revision",t=>{
  const {db,host,guest,visit,grant}=fixture(t);
  grant("key",true);
  const a=visit(host,"enter"),b=visit(guest,"enter");
  const mine={visitId:a.visitId,version:a.version},theirs={visitId:b.visitId,version:b.version};
  const original=b.data.home.layout,chair=original.objects[0];
  const save=layout=>visit(guest,"save",{...theirs,layout});
  visit(host,"sync",{...mine,x:4.5,y:2.5,yaw:0});
  visit(guest,"sync",{...theirs,x:3.5,y:1.5,yaw:0});
  assert.throws(()=>save({objects:[{...chair,x:4,y:2}]}),{status:409});
  assert.throws(()=>save({objects:[]}),{status:403});
  assert.throws(()=>save({objects:[{...chair,id:"new-spoof"}]}),{status:403});
  assert.throws(()=>save({objects:[{...chair,definitionId:"bookcase"}]}),{status:400});
  assert.throws(()=>save({...original,walls:[]}),{status:400});
  assert.throws(()=>save({...original,cells:original.cells.map(c=>({...c,surfaceId:"pattern-cement"}))}),{status:403});
  assert.throws(()=>save({objects:[{...chair,x:5,y:7}]}),{status:400});
  assert.equal(housing(db,host.id).version,a.version);
  const guestWallet=housing(db,guest.id).cashCents;
  const saved=save({objects:[{...chair,x:3,y:4,rotation:90}]});
  assert.equal(saved.version,a.version+1);
  assert.equal(saved.data.cashCents,0);
  assert.equal(saved.data.home.layout.objects[0].rotation,90);
  assert.throws(()=>save(original),{status:409});
  assert.throws(()=>visit(host,"save",{...mine,layout:original}),{status:409});
  const sync=visit(host,"sync",mine);
  assert.equal(sync.version,saved.version);
  assert.deepEqual(sync.data.home.layout,saved.data.home.layout);
  assert.deepEqual(sync.data.bonuses,a.data.bonuses);
  assert.equal(sync.data.cashCents,a.data.cashCents);
  assert.match(sync.data.history[0].description,/Riley/);
  assert.equal(housing(db,guest.id).cashCents,guestWallet);
  assert.equal(visit(host,"sync",{...mine,version:sync.version}).data,undefined);
  const add={id:"new-chair",definitionId:"chair",x:3,y:1,rotation:0};
  const edit={...mine,version:sync.version,layout:{...original,objects:[chair,add]},expectedCents:-5000};
  assert.throws(()=>visit(host,"save",edit),{status:409});
  add.y=5;
  assert.throws(()=>visit(host,"save",{...edit,expectedCents:0}),{status:409});
  assert.equal(visit(host,"save",edit).data.cashCents,a.data.cashCents-5000);
  const refresh=visit(guest,"sync",theirs);
  assert.equal(refresh.data.home.layout.objects.length,2);
  grant("key",false);
  assert.equal(visit(guest,"sync",theirs).canMove,false);
  assert.throws(()=>save(original),{status:403});
  grant("none");
  assert.throws(()=>visit(guest,"sync",theirs),{status:403});
  assert.equal(currentPresence(db,guest.id),null);
});

test("passes expire before admission, disconnects end visits and keys survive reconnects and server restarts",t=>{
  const dir=mkdtempSync(join(tmpdir(),"rro-visits-")),file=join(dir,"world.sqlite");
  const {db,host,guest,visit,grant}=fixture(t,file);
  let reopened;
  t.after(()=>{if(reopened?.isOpen)reopened.close();rmSync(dir,{recursive:true,force:true});});
  const at=Date.now();
  grant("invite",false,at);
  assert.throws(()=>visit(guest,"enter",{},at+1800000),{status:403});
  assert.equal(accessibleHomes(db,guest.id,at+1800000).length,0);
  grant("invite",true,at);
  const b=visit(guest,"enter",{},at);
  assert.throws(()=>visit(guest,"sync",{visitId:b.visitId},at+21000),{status:403});
  assert.throws(()=>visit(guest,"enter",{},at+21000),{status:403});
  grant("key",true);
  const first=visit(guest,"enter"),second=visit(guest,"enter");
  assert.notEqual(first.visitId,second.visitId);
  visit(guest,"leave",{visitId:first.visitId});
  assert.equal(currentPresence(db,guest.id),host.id);
  assert.throws(()=>visit(guest,"sync",{visitId:first.visitId}),{status:403});
  const token=login(db,{login:"Riley",password}).sessionToken;
  const alt={...guest,sessionId:authenticateSession(db,token).sessionId};
  assert.throws(()=>visit(alt,"enter"),{status:409});
  assert.throws(()=>visit(alt,"sync",{visitId:second.visitId}),{status:403});
  logout(db,guest.sessionToken);
  assert.equal(currentPresence(db,guest.id),null);
  assert.throws(()=>visit(guest,"enter"),{status:401});
  visit(alt,"enter");
  db.close();
  reopened=createDatabase(file,reg);
  assert.equal(currentPresence(reopened,guest.id),null);
  assert.equal(visitDirectory(reopened,guest.id).code,guest.code);
  const again=action=>homeVisit(reopened,guest.id,alt.sessionId,{action,ownerId:host.id});
  assert.equal(again("enter").canMove,true);
  again("decline");
  assert.throws(()=>again("enter"),{status:403});
});

test("releasing a home or losing the lease clears access, conversion to ownership preserves it",t=>{
  const {db,host,guest,visit,grant,act}=fixture(t);
  grant("key");
  visit(guest,"enter");
  act("buy",{listingId:"studio"});
  assert.equal(currentPresence(db,guest.id),host.id);
  assert.equal(accessibleHomes(db,guest.id).length,1);
  act("sell");
  assert.equal(currentPresence(db,guest.id),null);
  assert.equal(accessibleHomes(db,guest.id).length,0);
  const rental=act("rent",{listingId:"studio"});
  assert.throws(()=>visit(guest,"enter"),{status:403});
  grant("key");
  visit(host,"enter");
  visit(guest,"enter");
  db.prepare("UPDATE characters SET cash_cents=0 WHERE id=?").run(host.id);
  settleHousing(db,rental.home.nextRentAt);
  assert.equal(currentPresence(db,host.id),null);
  assert.equal(currentPresence(db,guest.id),null);
  assert.equal(accessibleHomes(db,guest.id).length,0);
});

test("crew invitations, travel and entering a restaurant release the active room",t=>{
  const {db,host,guest,visit}=fixture(t);
  db.prepare("INSERT INTO crews VALUES(?,?)").run(host.id,"test-code");
  for(const person of [host,guest])db.prepare("INSERT INTO crew_members VALUES(?,?,?,0)").run(person.id,host.id,"auto");
  assert.equal(visitDirectory(db,host.id).friends[0].access,"none");
  visit(host,"grant",{friendId:guest.id,access:"key"});
  visit(guest,"enter");
  leaveHome(db,guest.id);
  assert.equal(currentPresence(db,guest.id),null);
  const live=new LiveService(db,reg,1,1);
  t.after(()=>live.stop());
  const venue=db.prepare("SELECT id,region_id FROM restaurants WHERE is_npc=1 LIMIT 1").get();
  db.prepare("INSERT INTO employments (id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES (?,?,?,?,?,?)")
    .run("job-test",guest.id,venue.id,venue.region_id,"server",Date.now());
  const shift=live.openShift(venue.id,null,1,4).id;
  for(const kind of ["employee","guest"]){
    visit(guest,"enter");
    live.join(guest.account,shift,{kind,roleId:"server"});
    assert.equal(currentPresence(db,guest.id),null);
    assert.throws(()=>visit(guest,"enter"),{status:409});
    live.leave(guest.account,shift);
  }
});
