import test from "node:test";
import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {equipmentShop} from "../dist/server/equipment.js";
import {ranked} from "../dist/server/equipment-ranks.js";
import {getLayout,moveObject,placeObject,sellObject} from "../dist/server/layout-service.js";
import {diningTables} from "../dist/server/floor-visits.js";
import {markWorkPoints} from "../dist/server/floor-work.js";
import {tableGroups} from "../dist/server/host-service.js";
const reg=loadContent(),furniture=reg.furnitureById;

test("A single and a pair join along the guest rail, with service from the staff aisle",()=>{
  for(const rotation of [0,90,180,270]){
    const vertical=rotation%180!==0;
    const cells=Array.from({length:256},(_,i)=>({x:i%16,y:i>>4,roomTag:"dining",walkable:true}));
    const part=(definitionId,offset)=>({id:definitionId,definitionId,rotation,
      x:3+(vertical?0:offset),y:3+(vertical?offset:0),rank:1,state:"operational",wear:0});
    const well=part("bar-well",0),pair=part("bar-pair",4),one=part("bar-seat",7);
    const layout={width:16,height:16,cells,walls:[],objects:[one,pair,well],entrance:{x:.5,y:.5},walkToWork:true};
    markWorkPoints(layout,reg);
    const tables=diningTables(layout,furniture);
    assert.deepEqual(tables.map(t=>t.seats),[1,1,1]);
    assert.equal(new Set(tables.map(t=>t.tableObjectId)).size,3);
    assert.equal(tableGroups(layout,furniture,tables,2).length,2);
    assert.equal(tableGroups(layout,furniture,tables,3).length,1);
    const points=layout.interactionPoints[pair.id];
    assert.equal(points.length,3);
    assert.ok(points.every(p=>(vertical?p.x:p.y)===([0,270].includes(rotation)?5.5:2.5)));
    well.wear=100;
    assert.equal(diningTables(layout,furniture).length,3);
    assert.deepEqual(diningTables({...layout,objects:[one,pair]},furniture),[]);
    const divider=vertical?{x:3,y:6,edge:"south"}:{x:6,y:3,edge:"east"};
    assert.deepEqual(diningTables({...layout,walls:[{...divider,openingType:"solid"}]},furniture),[]);
    const obstruct=vertical?{x:rotation===90?5:2,y:7}:{x:7,y:rotation===0?2:5};
    assert.equal(diningTables({...layout,cells:cells.map(c=>c.x===obstruct.x&&c.y===obstruct.y?{...c,walkable:false}:c)},furniture).length,1);
    assert.equal(ranked(furniture.get(pair.id),10).width,3);
  }
});

test("Building a bar charges for usable seats only and never strands attached guests",t=>{
  const db=createDatabase(":memory:",reg),id="rr-bellwether";
  t.after(()=>db.close());
  const {account}=signup(db,reg,{username:"StoolBuyer",displayName:"Sam",email:"sam@test.invalid",password:randomUUID()});
  db.prepare("UPDATE restaurants SET is_npc=0,owner_character_id=?,treasury_cents=10000000 WHERE id=?").run(account.characterId,id);
  getLayout(db,reg,id);
  db.prepare("DELETE FROM object_instances WHERE restaurant_id=?").run(id);
  const buy=(sku,x,rotation=0)=>{
    const item=equipmentShop(db,reg,id).offers.find(o=>o.definitionId===sku && o.rank===1);
    assert.ok(item,sku);
    return placeObject(db,reg,account,id,{...item,x,y:5,rotation});
  };
  const cash=()=>db.prepare("SELECT treasury_cents FROM restaurants WHERE id=?").get(id).treasury_cents;
  const tables=()=>diningTables(getLayout(db,reg,id),furniture);
  const well=buy("bar-well",2),start=cash();
  assert.throws(()=>buy("bar-seat",7),/Bar seating/);
  assert.throws(()=>buy("bar-pair",6,180),/Bar seating/);
  assert.equal(cash(),start);
  const pair=buy("bar-pair",6),one=buy("bar-seat",9);
  assert.deepEqual(tables().map(t=>t.seats),[1,1,1]);
  const paid=cash();
  assert.ok(paid<start);
  assert.throws(()=>sellObject(db,reg,account,id,pair.id),/Bar seating/);
  assert.throws(()=>moveObject(db,reg,account,id,well.id,{x:1,y:5,rotation:0}),/Bar seating/);
  assert.equal(cash(),paid);
  assert.deepEqual(tables().map(t=>t.tableObjectId),[pair.id,pair.id+"/2",one.id]);
  for(const o of [one,pair,well])sellObject(db,reg,account,id,o.id);
  assert.deepEqual(tables(),[]);
});

test("Stock supper clubs offer bar seats as actual accessible tables",t=>{
  const db=createDatabase(":memory:",reg);
  t.after(()=>db.close());
  const layout=getLayout(db,reg,"rr-harbor-light");
  const pair=layout.objects.find(o=>o.definitionId==="bar-pair");
  assert.ok(pair);
  assert.deepEqual(diningTables(layout,furniture).filter(o=>o.tableObjectId.startsWith(pair.id)).map(t=>t.seats),[1,1]);
});
