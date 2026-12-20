import test from "node:test";
import assert from "node:assert/strict";
import { signup } from "../dist/server/auth.js";
import { loadContent } from "../dist/server/content.js";
import { createDatabase } from "../dist/server/database.js";
import { editParking, expandRestaurant, foundRestaurant, getLayout, moveObject, paintFloor, placeObject, sellObject, upsertWall } from "../dist/server/layout-service.js";
import {supplier} from "../dist/server/supplier.js";
import {markWorkPoints} from "../dist/server/floor-work.js";

function studio(t) {
  const registry=loadContent(), db=createDatabase(":memory:",registry);
  t.after(()=>db.close());
  const {account}=signup(db,registry,{username:"studio_user",displayName:"Studio",password:"Studio!234",email:"studio@example.invalid"});
  const {id}=foundRestaurant(db,registry,account,{regionId:"us-mid-atlantic",name:"Red House",finance:true});
  db.prepare("UPDATE restaurants SET treasury_cents=5000000 WHERE id=?").run(id);
  return {
    db,registry,account,id,
    view:()=>getLayout(db,registry,id),
    apply:(method,body)=>method(db,registry,account,id,body),
    ledger:()=>db.prepare("SELECT amount_cents AS amount FROM ledger_entries WHERE restaurant_id=? AND category='construction'").all(id).map(e=>e.amount),
    reserve:()=>db.prepare("INSERT INTO parking_reservations (restaurant_id,bay_index,occupant) VALUES (?,0,'fleet')").run(id),
    funds:(value)=>db.prepare("UPDATE restaurants SET treasury_cents=? WHERE id=?").run(value,id)
  };
}

test("POS terminals persist independently, return after sale and remain usable with handhelds",t=>{
  const {db,registry,account,id,view}=studio(t);
  const first=view();
  const [a,b]=first.pos.terminalIds;
  const original=first.objects.find(o=>o.id===a);
  const counter=first.objects.find(o=>o.definitionId==="host-stand");
  assert.equal(original.definitionId,"pos-terminal");
  assert.ok(a!==counter.id && b!==counter.id);
  assert.throws(()=>moveObject(db,registry,account,id,a,counter),/overlap/);
  const destination={x:6,y:3,rotation:90};
  const changed=moveObject(db,registry,account,id,a,destination).layout;
  assert.deepEqual(changed.objects.find(o=>o.id===a),{...original,...destination});
  assert.deepEqual(changed.objects.find(o=>o.id===counter.id),counter);
  assert.deepEqual(view().pos.terminalIds,[a,b]);
  markWorkPoints(changed,registry);
  assert.deepEqual(changed.interactionPoints[a],[{x:5.5,y:3.5}]);
  for(const unit of [a,b])assert.equal(sellObject(db,registry,account,id,unit).refundCents,0);
  const restored=view();
  markWorkPoints(restored,registry);
  assert.ok(restored.pos.terminalIds.some(unit=>restored.interactionPoints[unit].length));
  assert.equal(restored.treasuryCents,first.treasuryCents);
  const bought=placeObject(db,registry,account,id,{definitionId:"pos-terminal",...destination});
  assert.ok(bought.layout.pos.terminalIds.includes(bought.id));
  supplier(db,registry,account,{restaurantId:id,action:"buyTablets"});
  const upgraded=view();
  assert.ok(upgraded.pos.tablets);
  assert.deepEqual(upgraded.pos.terminalIds,bought.layout.pos.terminalIds);
  assert.deepEqual(upgraded.objects.filter(o=>o.definitionId==="pos-terminal").map(o=>o.id),bought.layout.pos.terminalIds);
});

test("dragged additions reject stale estimates and keep both sides of the connected doorway clear",t=>{
  const {view,apply,ledger}=studio(t);
  const start=view();
  const add={addWidth:4,fromWidth:start.width,fromHeight:start.height};
  const next=apply(expandRestaurant,add);
  assert.equal(next.costCents,4*start.height*start.lot.buildRate);
  assert.throws(()=>apply(expandRestaurant,add),/changed/);
  const {x,y,edge}=next.layout.connections[0];
  const stripe={wallStyleId:"exposed-brick",x,y:0,edge,length:y+1};
  assert.throws(()=>apply(upsertWall,stripe),/stay open/);
  assert.deepEqual(view(),next.layout);
  assert.deepEqual(ledger(),[-next.costCents]);
});

test("floor finishes define space use in the builder and in service without moving plumbing",t=>{
  const {view,apply,db,id,registry}=studio(t);
  const spaces={"rubber-kitchen":"kitchen","quarry-tile":"kitchen","slate-tile":"bathroom",
    "oak-plank":"dining","terrazzo":"bar","outdoor-paver":"outdoor"};
  const original=view();
  for(const [surfaceId,space] of Object.entries(spaces)){
    const {layout}=apply(paintFloor,{surfaceId,roomTag:"anything",area:{x:0,y:0,width:1,height:1}});
    assert.equal(layout.cells[0].roomTag,space);
    assert.equal(layout.floorTypes[surfaceId],space);
    const live=getLayout(db,registry,id,false);
    assert.deepEqual(live.floorTypes,layout.floorTypes);
    assert.equal(live.cells[0].roomTag,space);
    assert.deepEqual(live.restroom,original.restroom);
  }
  const unit=original.cells.find(c=>c.roomTag==="restroom");
  assert.ok(unit);
  const {layout}=apply(paintFloor,{surfaceId:"rubber-kitchen",cells:[unit]});
  assert.equal(layout.cells.find(c=>c.x===unit.x && c.y===unit.y).roomTag,"restroom");
  assert.deepEqual(layout.restroom,original.restroom);
});

test("floor and wall strokes are atomic, server-priced, and skip unchanged cells",t=>{
  const {view,apply,ledger,funds}=studio(t);
  const floor={surfaceId:"quarry-tile",area:{x:0,y:0,width:6,height:4},priceCents:1};
  const wall={x:4,y:0,length:4,edge:"north",wallStyleId:"exposed-brick",priceCents:1};
  const before=view();
  assert.throws(()=>apply(paintFloor,{...floor,area:{...floor.area,width:99999}}),/inside/);
  assert.throws(()=>apply(upsertWall,{...wall,x:22}),/inside/);
  assert.deepEqual(view(),before);
  const first=apply(paintFloor,floor);
  assert.equal(first.changed,24);
  assert.equal(first.costCents,24*2200);
  const wider=apply(paintFloor,{...floor,area:{...floor.area,width:7}});
  assert.equal(wider.changed,4);
  assert.equal(wider.costCents,4*2200);
  const earlier=apply(upsertWall,wall);
  assert.equal(earlier.changed,4);
  assert.equal(earlier.costCents,4*8200);
  const later=apply(upsertWall,{...wall,length:6});
  assert.equal(later.changed,2);
  assert.equal(later.costCents,2*8200);
  assert.throws(()=>apply(upsertWall,wall),/already/);
  assert.throws(()=>apply(paintFloor,floor),/already/);
  funds(10000);
  const after=view();
  assert.throws(()=>apply(upsertWall,{...wall,x:10}),/treasury/);
  assert.throws(()=>apply(paintFloor,{...floor,area:{...floor.area,x:10}}),/treasury/);
  assert.deepEqual(view(),after);
  assert.deepEqual(ledger().sort(),[-24*2200,-4*2200,-4*8200,-2*8200].sort());
});

test("a cleared lot builds to the sidewalk and keeps the public entrance",t=>{
  const {view,apply,ledger}=studio(t);
  const {lot,parking,width,height}=view();
  const extend=delta=>apply(expandRestaurant,delta).layout;
  const add={addWidth:lot.width-width,addHeight:12};
  assert.throws(()=>extend(add),/marked bays/);
  for(const b of parking.filter(b=>b.space))
    apply(editParking,{bay:b.index,slot:"space",replaceSku:b.space,remove:true,clearFittings:true});
  const wing=extend(add);
  const full=extend({addHeight:lot.height-wing.height});
  assert.equal(full.cells.length,lot.width*lot.height);
  assert.ok(full.entrance && (full.entrance.y===.5||full.entrance.y===lot.height-.5));
  assert.ok(full.parking.every(b=>b.blocked&&!b.space));
  assert.equal(ledger().reduce((sum,value)=>sum+value,0),-(lot.width*lot.height-width*height)*lot.buildRate);
  for(const step of [{addWidth:1},{addHeight:1}])assert.throws(()=>extend(step),/property line/);
  assert.deepEqual(view().entrance,full.entrance);
});

test("whole-bay removal cleans up old fittings only on request and protects a parked vehicle",t=>{
  const {view,apply,reserve}=studio(t);
  for(const bay of [0,1]){
    apply(editParking,{bay,slot:"front",sku:"wheel-stop-00"});
    apply(editParking,{bay,slot:"side",sku:"ev-charger-00"});
  }
  reserve();
  const remove={slot:"space",replaceSku:"marked-parking-bay-00",remove:true,clearFittings:true};
  const before=view();
  assert.throws(()=>apply(editParking,{...remove,bay:0}),/vehicle/);
  assert.throws(()=>apply(editParking,{...remove,bay:1,clearFittings:false}),/fittings/);
  assert.deepEqual(view(),before);
  const result=apply(editParking,{...remove,bay:1});
  assert.equal(result.layout.treasuryCents,before.treasuryCents);
  for(const field of ["front","side","space"])assert.equal(result.layout.parking[1][field],"");
  assert.deepEqual(result.layout.parking[0],before.parking[0]);
  const access=apply(editParking,{bay:1,slot:"space",sku:"accessible-parking-bay-00",replaceSku:""});
  assert.equal(access.layout.parking[1].space,"accessible-parking-bay-00");
  assert.equal(access.costCents,8500);
});
