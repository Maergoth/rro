import test from "node:test";
import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import {mkdtempSync,rmSync} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {generatePlots} from "../dist/server/plots.js";
import {reserve,groundItem} from "../dist/server/parking.js";
import {commercialSite} from "../dist/server/commercial-site-record.js";
import {floorAccess} from "../dist/server/floor-visits.js";
import {markWorkPoints,near,workStop} from "../dist/server/floor-work.js";
import {propertyCards} from "../dist/server/market-card.js";
import {commitLayoutDraft,editLot,editParking,expandRestaurant,foundRestaurant,getFurnitureEffects,getLayout,
  paintFloor,placeObject,streetDiningRoom,upsertWall} from "../dist/server/layout-service.js";
import {LiveService} from "../dist/server/live-service.js";
import {batchChallenge} from "../dist/server/visual-tasks.js";
import {produce,storeIngredient} from "../dist/server/pantry.js";
import {visualAnswer,pourTime} from "./visual-inputs.mjs";

const reg=loadContent(),regionId="us-mid-atlantic";
const pad=(x,y,w,h,surfaceId="sealed-concrete")=>Array.from({length:w*h},(_,i)=>({x:x+i%w,y:y+Math.floor(i/w),surfaceId}));
const wall=(x,y,edge="south",openingType="solid")=>({x,y,edge,openingType,wallStyleId:"painted-plaster"});
const place=(definitionId,x,y,level=0,rotation=0)=>({action:"place",definitionId,x,y,level,rotation});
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
    objects:[]});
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
  const {layout,costCents}=save(site,base,[place("plants",29,23,1)]);
  const decor=reg.furnitureById.get("plants"),rack=groundItem(reg,"bicycle-rack-00");
  const expected=140*(base.lot.buildRate+1200)+100000+decor.costCents+12*(base.lot.buildRate+3500)+rack.priceCents+
    reg.content.construction.wallStyles.find(w=>w.id==="painted-plaster").costCents+
    base.parkingOptions.find(o=>o.sku===site.bays[1].space).priceCents;
  assert.equal(costCents,expected);
  assert.equal(layout.treasuryCents,base.treasuryCents-expected);
  assert.equal(layout.width,base.lot.width);
  assert.equal(layout.height,base.lot.height);
  assert.equal(layout.site.upper[0].cells.length,70);
  assert.deepEqual(layout.site.upper[0].objects,[]);
  const plants=layout.objects.find(o=>o.level===1);
  assert.equal(plants.definitionId,"plants");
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
  assert.equal(db.prepare("SELECT COUNT(*) AS n FROM house_assets WHERE unit=?").get(plants.id).n,1);
});

function tower(t,disk=false){
  const fixture=setup(t,{empty:true,disk});
  const {db,id,read,save}=fixture;
  db.prepare("UPDATE restaurants SET treasury_cents=100000000 WHERE id=?").run(id);
  const start=read(),site=parcel(start);
  site.clear=start.lot.obstacles.map(o=>o.id);
  site.bays=[];
  site.floors=Array.from({length:4},(_,level)=>({cells:pad(2,2,20,16),walls:level?[]:[wall(10,17,"south","door")]}));
  site.stairs=[0,1,2].map(level=>({level,x:3+4*(level%2),y:4}));
  const actions=[0,1,2,3].map(level=>place("table-two",15,8,level));
  actions.push(place("range",12,4,1),place("prep",17,4,1),place("pass",12,12,1),
    place("dish-machine",12,4,2),place("service-station",17,4,2),place("mop-bucket",12,12,2),
    place("host-stand",12,4,3),place("bar-well",12,12,3));
  const {layout}=save(site,start,actions);
  return {...fixture,layout};
}

test("a four-storey restaurant serves stacked tables and working equipment on their own floors",t=>{
  const {id,read,save,reopen,layout}=tower(t,true);
  assert.ok(layout.openingChecklist.ready,JSON.stringify(layout.openingChecklist.items.filter(i=>i.level==="required"&&!i.have)));
  assert.equal(layout.toolBays.mop.elevation,6);
  assert.deepEqual(layout.objects.filter(o=>o.id.startsWith("pos_")).map(o=>o.level).sort(),[2,3]);
  const restored=reopen(),live=getLayout(restored,reg,id,false);
  const access=floorAccess({...live,walkToWork:true},reg.furnitureById);
  assert.deepEqual(access.tables.map(t=>t.level),[0,1,2,3]);
  markWorkPoints(live,reg);
  for(const item of live.objects){
    const target=access.interactionPoints[item.id]?.[0],height=(item.level??0)*3;
    assert.equal(target.elevation??0,height);
    const stop=workStop(live,reg,"",{},0,item.id);
    const worker={position_x:target.x,position_y:target.y,elevation:height};
    assert.ok(near(worker,stop,live),item.definitionId);
    assert.ok(!near({...worker,elevation:height?0:3},stop,live),item.definitionId);
    const path=access.route(live.entrance,target);
    assert.ok(path?.length && (!height||path.some(p=>p.elevation>0&&p.elevation<3)),item.definitionId);
    assert.ok(access.route(target,live.entrance)?.length);
  }
  const current=read(),table=current.objects.find(o=>o.definitionId==="table-two" && o.level===1);
  const move=(level,x=15,y=8)=>({action:"move",objectId:table.id,level,x,y,rotation:0});
  const draft=parcel(current);
  for(const [change,reason] of [
    [move(0),/overlap|occupied/],[move(2),/overlap/],[move(2,7,4),/stairs/],
    [move(2,1,2),/floor/],[move(2.5),/storey/],[move(4),/storey/],
    [place("range",14,16,3),/service route/]
  ])assert.throws(()=>save(draft,current,[change]),reason);
  const removeFloor=parcel(current);
  removeFloor.floors.pop();
  removeFloor.stairs.pop();
  assert.throws(()=>save(removeFloor,current),/removing its floor/);
  assert.deepEqual(read(),current);
  const moved=save(draft,current,[move(3,19,8)]);
  assert.equal(moved.costCents,0);
  assert.equal(moved.layout.objects.find(o=>o.id===table.id).level,3);
  const sold=save(draft,moved.layout,[{action:"sell",objectId:table.id}]);
  assert.ok(sold.costCents<0);
  assert.equal(read().objects.some(o=>o.id===table.id),false);
});

function openTower(t){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  const {db,id,account}=tower(t);
  storeIngredient(db,id,null,produce.find(p=>p.ingredient==="tomato"),1,0,Date.now());
  db.prepare("UPDATE object_instances SET equipment_rank=2 WHERE restaurant_id=? AND definition_id='range'").run(id);
  const live=LiveService.career(db,reg);
  t.after(()=>live.stop());
  const shiftId=live.openShift(id,account).id;
  live.join(account,shiftId,{kind:"employee",roleId:"cook"});
  const view=()=>live.view(live.snapshot(shiftId),account.characterId);
  const {layout}=view();
  const send=(type,payload)=>live.handleCommand(account,{id:randomUUID(),shiftId,type,payload});
  function stand(piece,elevation){
    const p=layout.interactionPoints[piece.id][0];
    assert.equal(p.elevation??0,(piece.level??0)*3);
    db.prepare(`UPDATE shift_presences SET position_x=?,position_y=?,elevation=?
      WHERE service_shift_id=? AND character_id=?`).run(p.x,p.y,elevation??p.elevation??0,shiftId,account.characterId);
  }
  return {db,id,live,layout,shiftId,send,view,stand};
}

test("on shift, prep, timers, cleaning gear, pours and mixing require the worker on the equipment's floor",t=>{
  const {db,layout,shiftId,send,view,stand}=openTower(t);
  function use(definitionId,operation,error){
    const piece=layout.objects.find(o=>o.definitionId===definitionId);
    stand(piece,0);
    assert.throws(()=>operation(piece.id),error);
    stand(piece);
    return operation(piece.id);
  }
  const sliced=use("prep",()=>send("kitchen.prep",{ingredient:"tomato",runId:randomUUID(),
    inputs:visualAnswer(batchChallenge(shiftId,"Tomato"))}),/prep counter/);
  assert.equal(sliced.portions,5);
  const timer=use("range",applianceId=>send("timer.wind",{applianceId,grip:"kitchen"}),/this timer/);
  assert.equal(timer.eggTimer.grip,"kitchen");
  use("pass",objectId=>send("floor.tray",{objectId,operation:"take",size:"large"}),/tray/);
  send("floor.tray",{objectId:layout.objects.find(o=>o.definitionId==="pass").id,operation:"return"});
  use("mop-bucket",()=>send("floor.tool",{tool:"mop",operation:"take"}),/cleaning station/);
  send("floor.tool",{tool:"mop",operation:"return"});
  db.prepare("UPDATE service_shifts SET service_mode='open' WHERE id=?").run(shiftId);
  const pour=use("service-station",()=>send("floor.pour",{drink:"soda"}),/Walk to/);
  assert.ok(pour.openDrink);
  assert.ok(send("task.release",{taskId:pour.taskId}).released);
  const mix=use("bar-well",wellId=>send("bar.claim",{wellId,recipeId:"island"}),/bar well/);
  assert.ok(view().bar.preparing.some(job=>job.id===mix.ticketId));
});

test("a server pours on the third storey and hands the glass to the guest upstairs, never through the floor",t=>{
  const {db,id,live,layout,shiftId,send,view,stand}=openTower(t);
  db.prepare("UPDATE service_shifts SET service_mode='open' WHERE id=?").run(shiftId);
  const tables=layout.objects.filter(o=>o.definitionId==="table-two");
  const table=tables.find(o=>o.level===3);
  const desk=layout.objects.find(o=>o.definitionId==="host-stand");
  const block=tableObjectId=>send("host.block",{tableObjectId,blocked:true});
  stand(desk,0);
  assert.throws(()=>block(table.id),/host stand/);
  stand(desk);
  for(const other of tables)if(other.id!==table.id)block(other.id);
  db.prepare("INSERT INTO protein_lots(restaurant_id,protein,thickness,portions,unit_cents) VALUES (?,'patty',0,30,125)").run(id);
  const party=live.createParty(shiftId,"npc",null,2,.1,"refill");
  assert.ok(party);
  const greeting=db.prepare("SELECT * FROM service_tasks WHERE party_id=? AND activity_id='host-busser-arrival-dialogue'").get(party);
  live.finishNpcWork(greeting,id,getFurnitureEffects(db,reg,id),5);
  const guest=()=>view().parties.find(p=>p.id===party);
  assert.equal(guest().tableObjectId,table.id);
  live.createTask(shiftId,"server-beverage-discovery",party,null,{part:"refill",refillSeat:1,drinkId:"soda"});
  stand(layout.objects.find(o=>o.definitionId==="service-station"));
  const {taskId}=send("floor.pour",{drink:"soda"});
  const pour=view().tasks.find(r=>r.id===taskId);
  t.mock.timers.tick(pourTime(pour.challenge));
  send("task.action",{taskId,phase:0,inputs:visualAnswer(pour.challenge)});
  const tray=view().tasks.find(r=>r.context.pourId===taskId);
  const {challenge}=send("task.claim",{taskId:tray.id,visual:true});
  send("task.action",{taskId:tray.id,phase:0,inputs:visualAnswer(challenge)});
  const offer=()=>send("table.serve",{taskId:tray.id,objectId:table.id});
  stand(tables.find(o=>o.level===2));
  assert.throws(offer,/seated party/);
  stand(table);
  assert.equal(offer().taskId,tray.id);
  send("task.action",{taskId:tray.id,phase:1,inputs:[2]});
  assert.deepEqual(guest().servedDrinks.map(d=>d?.id??null),[null,"soda"]);
});

test("legacy upstairs art joins the normal inventory without resetting its ownership period",t=>{
  const {db,id,read,save,reopen}=setup(t,{disk:true});
  const old=save(annex(parcel(read()))).layout.site;
  old.upper[0].objects.push({id:"old-decor",definitionId:"plants",x:29,y:23,rotation:0});
  db.prepare("UPDATE commercial_sites SET plan_json=? WHERE restaurant_id=?").run(JSON.stringify(old),id);
  db.prepare("INSERT INTO house_assets VALUES(?,'object_instances','old-decor','plants',1234,NULL)").run(id);
  db.prepare("DELETE FROM application_meta WHERE key='commercial_fixtures_v1'").run();
  for(let i=0;i<2;i++){
    const restored=reopen(),current=read();
    assert.deepEqual(current.site.upper[0].objects,[]);
    assert.equal(current.objects.find(o=>o.id==="old-decor").level,1);
    const periods=restored.prepare("SELECT acquired_at,released_at FROM house_assets WHERE unit='old-decor'").all();
    assert.deepEqual(periods.map(o=>[o.acquired_at,o.released_at]),[[1234,null]]);
  }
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
    [s=>s.floors[1].objects.push(place("range",29,23,1)),/furniture/],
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
  assert.throws(()=>save(annex(parcel(base)),base,[place("plants",26,23,1)]),/stairs/);
  assert.deepEqual(read(),base);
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
