import test from "node:test";
import assert from "node:assert/strict";
import { signup } from "../dist/server/auth.js";
import { loadContent } from "../dist/server/content.js";
import { createDatabase } from "../dist/server/database.js";
import { editParking, expandRestaurant, foundRestaurant, getLayout, paintFloor, upsertWall } from "../dist/server/layout-service.js";

function studio(t) {
  const registry=loadContent(), db=createDatabase(":memory:",registry);
  t.after(()=>db.close());
  const {account}=signup(db,registry,{username:"studio_user",displayName:"Studio",password:"Studio!234",email:"studio@example.invalid"});
  const {id}=foundRestaurant(db,registry,account,{regionId:"us-mid-atlantic",name:"Red House"});
  db.prepare("UPDATE restaurants SET treasury_cents=5000000 WHERE id=?").run(id);
  return {
    view:()=>getLayout(db,registry,id),
    apply:(method,body)=>method(db,registry,account,id,body),
    ledger:()=>db.prepare("SELECT amount_cents AS amount FROM ledger_entries WHERE restaurant_id=? AND category='construction'").all(id).map(e=>e.amount),
    reserve:()=>db.prepare("INSERT INTO parking_reservations (restaurant_id,bay_index,occupant) VALUES (?,0,'fleet')").run(id),
    funds:(value)=>db.prepare("UPDATE restaurants SET treasury_cents=? WHERE id=?").run(value,id)
  };
}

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
