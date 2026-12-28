import test from "node:test";
import assert from "node:assert/strict";
import {mkdtempSync,rmSync} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {generatePlots} from "../dist/server/plots.js";
import {reserve,groundItem} from "../dist/server/parking.js";
import {commercialSite} from "../dist/server/commercial-site-record.js";
import {propertyCards} from "../dist/server/market-card.js";
import {commitLayoutDraft,editLot,editParking,expandRestaurant,foundRestaurant,getFurnitureEffects,getLayout,
  paintFloor,placeObject,streetDiningRoom,upsertWall} from "../dist/server/layout-service.js";
import {LiveService} from "../dist/server/live-service.js";

const reg=loadContent(),regionId="us-mid-atlantic";
const pad=(x,y,w,h,surfaceId="sealed-concrete")=>Array.from({length:w*h},(_,i)=>({x:x+i%w,y:y+Math.floor(i/w),surfaceId}));
const wall=(x,y,edge="south",openingType="solid")=>({x,y,edge,openingType,wallStyleId:"painted-plaster"});
function parcel(layout){
  const bays=layout.parking.filter(b=>b.space).map(({index,x,y,rotation,space,front,side})=>({
    index,x:y===undefined?index*8:x,y:y??layout.lot.height-17,rotation:rotation??0,space,front,side
  }));
  return structuredClone({floors:[{cells:layout.cells,walls:layout.walls},...layout.site?.upper??[]],
    stairs:layout.site?.stairs??[],bays,outside:layout.outside,clear:[]});
}
function setup(t,{empty=false,disk=false}={}){
  const dir=disk?mkdtempSync(join(tmpdir(),"commercial-lot-")):null;
  const path=dir?join(dir,"site.sqlite"):":memory:";
  let db=createDatabase(path,reg);
  t.after(()=>{db.close();if(dir)rmSync(dir,{recursive:true,force:true});});
  const {account}=signup(db,reg,{username:"lot_owner",email:"lot@example.invalid",displayName:"Lot owner",password:"Lot_owner123!"});
  const plot=empty?generatePlots(account.characterId).find(p=>!p.building[0]):null;
  const {id}=foundRestaurant(db,reg,account,{regionId,name:"Terrace",finance:true,ownerOptIn:true,plotId:plot?.id});
  const read=()=>getLayout(db,reg,id);
  const save=(site,base=read(),objects=[])=>commitLayoutDraft(db,reg,account,id,{draftVersion:base.draftVersion,site,objects});
  return {db,id,account,read,save,reopen(){db.close();db=createDatabase(path,reg);return db;}};
}
function annex(plan){
  const tiles=pad(25,20,7,10);
  plan.floors[0].cells.push(...tiles);
  plan.floors.push({cells:tiles.map(c=>({...c})),walls:[wall(25,20,"north","window")],
    objects:[{id:"new",definitionId:"plants",x:29,y:23,rotation:0}]});
  plan.stairs.push({x:26,y:21,level:0});
  return plan;
}

test("a freeform annex, stair, raised room, patio and rotated parking persist across reload and agree on all views",t=>{
  const {id,save,read,reopen}=setup(t,{disk:true});
  const base=read();
  assert.equal(base.lotDraft,true);
  assert.equal(base.site,undefined);
  const site=annex(parcel(base));
  site.floors[0].cells.push(...pad(24,10,6,2,"brick-paver"));
  site.outside.push({id:"temp",x:13.5,z:5.5,sku:"bicycle-rack-00",rotation:0});
  site.bays[1]={...site.bays[1],x:8,y:32,rotation:90,index:25};
  const {layout,costCents}=save(site,base);
  const decor=reg.furnitureById.get("plants"),rack=groundItem(reg,"bicycle-rack-00");
  const expected=140*(base.lot.buildRate+1200)+100000+decor.costCents+12*(base.lot.buildRate+3500)+rack.priceCents+
    reg.content.construction.wallStyles.find(w=>w.id==="painted-plaster").costCents+
    base.parkingOptions.find(o=>o.sku===site.bays[1].space).priceCents;
  assert.equal(costCents,expected);
  assert.equal(layout.treasuryCents,base.treasuryCents-expected);
  assert.equal(layout.width,base.lot.width);
  assert.equal(layout.height,base.lot.height);
  assert.equal(layout.site.upper[0].cells.length,70);
  assert.equal(layout.site.upper[0].objects[0].definitionId,"plants");
  assert.equal(layout.parking[1].rotation,90);
  assert.equal(layout.parking[1].x,8);
  assert.deepEqual(layout.outside[0].span,rack.span);
  assert.throws(()=>save(site,base),/layout changed/);
  const db=reopen();
  const current=read();
  assert.deepEqual(current.site,layout.site);
  const shift=getLayout(db,reg,id,false),front=streetDiningRoom(db,reg,id).layout;
  assert.deepEqual(front.site,layout.site);
  assert.deepEqual(shift.site,layout.site);
  assert.equal(front.draftVersion,undefined);
  assert.equal(front.treasuryCents,undefined);
  assert.equal(front.collision.upper.length,1);
  assert.deepEqual(front.collision.stairs,site.stairs);
  assert.deepEqual(front.parking,layout.parking);
  assert.equal(shift.area.totalSqFt,Math.round((layout.cells.length+70)*.25*10.76391));
  const live=new LiveService(db,reg,1,1);
  try{
    assert.equal(live.listRestaurants(regionId).find(h=>h.id===id).areaSqFt,shift.area.totalSqFt);
    assert.equal(propertyCards(db,reg,regionId,1,Date.now()).get(id).building,(layout.cells.length+70)*layout.lot.buildRate);
  }finally{live.stop();}
  assert.equal(save(parcel(current)).costCents,0);
  assert.equal(db.prepare("SELECT COUNT(*) AS n FROM house_assets WHERE unit=?").get(layout.site.upper[0].objects[0].id).n,1);
});

test("bare land accepts a detached, inset L-shaped room, an open patio and complete demolition",t=>{
  const {read,save,id,db}=setup(t,{empty:true});
  const start=read();
  assert.equal(start.width,0);
  assert.ok(start.draftVersion);
  const site=parcel(start);
  const x=start.lot.width-5,y=start.lot.height-5;
  site.clear=start.lot.obstacles.map(o=>o.id);
  site.floors[0]={cells:[...pad(x,y,3,2),...pad(x,y+2,1,2),...pad(0,0,2,2,"outdoor-paver")],walls:[wall(x,y+3,"south","door")]};
  const one=save(site);
  assert.equal(one.layout.lot.obstacles.length,0);
  assert.equal(one.costCents,8*3000+4*5300+start.lot.obstacles.reduce((sum,o)=>sum+o.costCents,0)+
    reg.content.construction.wallStyles.find(w=>w.id==="painted-plaster").costCents);
  assert.deepEqual(one.layout.entrance,{x:x+.5,y:y+3.5,edge:"south"});
  assert.equal(one.layout.cells.length,12);
  assert.equal(streetDiningRoom(db,reg,id).layout.entrance.y,y+3.5);
  const up=parcel(one.layout);
  up.floors[0]={cells:[],walls:[]};
  save(up);
  assert.equal(read().cells.length,0,"an empty lot must not respawn a starter diner");
  assert.equal(getLayout(db,reg,id,false).objects.length,0);
});

test("a door across a sealed yard cannot serve as a public approach",t=>{
  const {read,save}=setup(t,{empty:true});
  const before=read(),site=parcel(before);
  site.clear=before.lot.obstacles.map(o=>o.id);
  site.floors[0]={cells:pad(9,8,3,3),walls:[wall(10,10,"south","door"),
    wall(10,11,"east"),wall(10,11,"west"),wall(10,11,"south")]};
  assert.throws(()=>save(site),/path from the street/);
  assert.deepEqual(read(),before);
  site.floors[0].walls.pop();
  const placed=save(site).layout;
  assert.deepEqual(placed.entrance,{x:10.5,y:10.5,edge:"south"});
  const blocked=parcel(placed);
  blocked.bays.push({index:3,x:6,y:12,rotation:0,space:"marked-parking-bay-00"});
  assert.throws(()=>save(blocked),/path from the street/);
});

test("server rejects unsupported floors, unsafe stairs, trespassing plans, stale reservations and overlapping equipment atomically",t=>{
  const {db,id,read,save,account}=setup(t);
  const base=read();
  for(const [edit,reason] of [
    [s=>s.floors[1].cells.push(...pad(24,19,1,1)),/below/],
    [s=>s.stairs.splice(0),/Connect every/],
    [s=>s.floors[1].objects[0].definitionId="range",/decorative/],
    [s=>s.floors[1].objects[0].x=26,/stairs/],
    [s=>s.floors[1].walls.push(wall(26,23)),/stair run/],
    [s=>s.floors[1].cells.push(...pad(3,3,1,1)),/stair landing/],
    [s=>s.floors[0].cells.push(...pad(32,1,1,1)),/column/],
    [s=>s.floors[0].walls.push(wall(4,1,"east")),/walls/],
    [s=>s.floors[0].walls.push(wall(1,1,"east"),wall(2,1,"west")),/once/],
    [s=>s.bays[1].x=7,/clear of one another/],
    [s=>s.bays[0].y=1,/outside the building/],
    [s=>s.outside.push({sku:"parking-lamp-00",x:30,z:1,rotation:0}),/inside the lot/]
  ]){
    const plan=annex(parcel(base));
    edit(plan);
    assert.throws(()=>save(plan,base),reason);
    assert.deepEqual(read(),base);
    assert.equal(commercialSite(db,id),undefined);
  }
  assert.throws(()=>commitLayoutDraft(db,reg,{...account,characterId:"someone-else"},id,{draftVersion:base.draftVersion,site:parcel(base)}),/owner/);
  reserve(db,id,"fleet");
  const blocked=parcel(base);
  blocked.bays.shift();
  assert.throws(()=>save(blocked,base),/parked vehicle/);
  const moved=save(parcel(base),base);
  assert.equal(moved.costCents,0);
  assert.equal(moved.layout.parking[0].vehicle,"fleet");
  for(const fn of [expandRestaurant,editParking,editLot,upsertWall,paintFloor,placeObject])
    assert.throws(()=>fn(db,reg,account,id,{action:"place"}),/lot plan/);
  assert.throws(()=>commitLayoutDraft(db,reg,account,id,{draftVersion:moved.layout.draftVersion,cells:pad(0,1,1,1)}),/lot plan/);
  db.prepare("UPDATE restaurants SET treasury_cents=1 WHERE id=?").run(id);
  const before=read();
  assert.throws(()=>save(annex(parcel(before))),/treasury/);
  assert.deepEqual(read(),before);
});

test("first save to the whole deed keeps the active crew in their original aisles",t=>{
  const {db,id,read,save,account}=setup(t);
  const original=new LiveService(db,reg,1,1);
  const shift=original.openShift(id,account,2,1).id;
  original.stop();
  const live=LiveService.career(db,reg);
  t.after(()=>live.stop());
  const crew=()=>live.snapshot(shift).layout.crewPositions.map(({id,x,y})=>({id,x,y})).sort((a,b)=>a.id.localeCompare(b.id));
  const base=read(),before=crew();
  assert.ok(before.length>1&&before.some(p=>p.y>1));
  const {layout,costCents}=save(parcel(base),base);
  assert.ok(layout.width>base.width);
  assert.equal(costCents,0);
  assert.deepEqual(crew(),before);
});

test("a live NPC table and a worker on an upper landing survive a patio edit and prevent unsafe construction",t=>{
  const {db,id,read,save,account}=setup(t);
  const live=new LiveService(db,reg,1,1);
  t.after(()=>live.stop());
  const {layout}=save(annex(parcel(read())));
  const shift="working",now=Date.now();
  db.prepare("INSERT INTO service_shifts(id,restaurant_id,state,opened_at,closes_at,seating_limit,service_mode) VALUES (?,?,'open',?,?,8,'open')").run(shift,id,now,now+3600000);
  db.prepare("INSERT INTO shift_presences(service_shift_id,character_id,kind,position_x,position_y,elevation,joined_at,last_seen_at) VALUES (?,?,'employee',26.5,21.5,3,?,?)").run(shift,account.characterId,now,now);
  const party=live.createParty(shift,"npc",null,2,.1,"dinner");
  assert.ok(party);
  const prep=db.prepare("SELECT * FROM service_tasks WHERE party_id=? AND activity_id='host-busser-arrival-dialogue'").get(party);
  live.finishNpcWork(prep,id,getFurnitureEffects(db,reg,id),5);
  const table=db.prepare("SELECT object_id FROM party_tables WHERE party_id=?");
  const objectId=table.get(party).object_id;
  const safe=parcel(layout);
  safe.floors[0].cells.push(...pad(31,39,1,1,"outdoor-paver"));
  const changed=save(safe).layout;
  assert.equal(table.get(party).object_id,objectId);
  assert.throws(()=>save(safe,changed,[{action:"sell",objectId}]),/guests/);
  const unsafe=parcel(changed);
  unsafe.floors.pop();
  unsafe.stairs=[];
  assert.throws(()=>save(unsafe,changed),/Someone is using/);
  assert.equal(table.get(party).object_id,objectId);
  assert.deepEqual(read().site,changed.site);
});
