import test from "node:test";
import assert from "node:assert/strict";
import {createDatabase} from "../dist/server/database.js";
import {loadContent} from "../dist/server/content.js";
import {signup} from "../dist/server/auth.js";
import {getLayout,foundRestaurant} from "../dist/server/layout-service.js";
import {propertyCards} from "../dist/server/market-card.js";
import {LiveService} from "../dist/server/live-service.js";
import {collisionMap,INPUT_HZ,walk} from "../dist/server/movement.js";
import {diningTables,floorAccess,walkPath} from "../dist/server/floor-visits.js";
import {trashCans} from "../dist/server/trash-cans.js";
import {tableGroups} from "../dist/server/host-service.js";
import {workStop,near} from "../dist/server/floor-work.js";
import {classic,legacyRoomPlan,roomPlan} from "../dist/server/room-plans.js";

const reg=loadContent(),regionId="us-mid-atlantic";
function fixture(t){
  const db=createDatabase(":memory:",reg);
  t.after(()=>db.close());
  return db;
}

function audit(layout,concept){
  const {width,height,objects,cells}=layout;
  const free=new Set(cells.filter(c=>c.walkable).map(c=>c.x+c.y*width));
  for(const o of objects){
    const def=reg.furnitureById.get(o.definitionId);
    const [w,h]=o.rotation%180?[def.height,def.width]:[def.width,def.height];
    assert.ok(o.x>=0 && o.y>=0 && o.x+w<=width && o.y+h<=height);
    for(let y=o.y;y<o.y+h;y++)for(let x=o.x;x<o.x+w;x++)
      assert.ok(free.delete(x+y*width),concept+" overlap at "+x+","+y+" "+o.definitionId);
  }
  // Walk each edge with the same wall and footprint checks as the client.
  const map={...collisionMap(layout,reg),speed:INPUT_HZ};
  const start=Math.floor(layout.entrance.x)+width*Math.floor(layout.entrance.y);
  assert.ok(free.has(start));
  const reached=new Set([start]);
  for(const cell of reached){
    const x=cell%width+.5,y=Math.floor(cell/width)+.5;
    for(const [dx,dy] of [[1,0],[-1,0],[0,1],[0,-1]]){
      if(x+dx<0 || x+dx>=width || y+dy<0 || y+dy>=height)continue;
      const step=walk(map,x,y,dx,dy,1);
      if(step.x===x+dx && step.y===y+dy)reached.add(cell+dx+dy*width);
    }
  }
  assert.equal(reached.size,free.size,concept+" contains an unreachable aisle");
  for(const [x,y] of [[0,3],[1,3],[13,1],[13,2],[13,7],[14,7],[13,8],[14,8],[23,2]])
    assert.ok(reached.has(x+y*width),concept+" blocked an entrance or service lane");
  const approach=stop=>[...reached].some(i=>near({position_x:i%width+.5,position_y:Math.floor(i/width)+.5},stop,layout));
  for(const kind of ["seat","pour","prep","sear","inspect","rack","trash","maintenance"])
    assert.ok(approach(workStop(layout,reg,kind,{},0)),concept+" "+kind);
  assert.ok(approach({...layout.janitorDock,reach:2.55}));
  assert.ok(approach(workStop(layout,reg,"scrub",{surface:"restroom"},0)));
  const tables=diningTables(layout,reg.furnitureById);
  assert.equal(tables.length,8);
  assert.equal(tables.reduce((n,t)=>n+t.seats,0),32);
  for(const table of tables)assert.ok(approach(workStop(layout,reg,"order",{},0,table.tableObjectId)));
  for(let n=1;n<=16;n++)assert.ok(tableGroups(layout,reg.furnitureById,tables,n).length,concept+" cannot seat "+n);
}

test("a district has distinct dining rooms, navigable kitchens and accurate appraisals before visiting",t=>{
  const db=fixture(t),cards=()=>propertyCards(db,reg,regionId,70,Date.now());
  const before=cards();
  const plans=new Set(),lines=new Set(),surfaces=new Set();
  for(const {id,concept} of db.prepare("SELECT id,concept FROM restaurants WHERE is_npc=1 AND region_id=?").all(regionId)){
    const layout=getLayout(db,reg,id,false);
    const signature=choose=>JSON.stringify(layout.objects.filter(o=>choose(o.definitionId)).map(o=>[o.definitionId,o.x,o.y,o.rotation]));
    const seating=signature(id=>!!reg.furnitureById.get(id).stats.seats);
    if(!plans.has(seating))audit(layout,concept);
    plans.add(seating);
    lines.add(signature(id=>["range","pass","prep","dish-machine"].includes(id)));
    surfaces.add(layout.cells[0].surfaceId);
  }
  assert.ok(plans.size>=6 && lines.size>=4 && surfaces.size>=6);
  const after=cards();
  for(const [id,value] of before)assert.equal(after.get(id).contents,value.contents,id);
});

// Model an existing save from before basins and cold delivery aisles.
function restorePrevious(db,id,old=classic){
  const objects=getLayout(db,reg,id,false).objects;
  for(const [i,obj] of objects.entries()){
    const prior=old.objects[i];
    if(!prior)db.prepare("DELETE FROM object_instances WHERE id=?").run(obj.id);
    else {
      assert.equal(prior[0],obj.definitionId);
      db.prepare("UPDATE object_instances SET grid_x=?,grid_y=?,rotation=? WHERE id=?").run(...prior.slice(1),obj.id);
    }
  }
}

test("NPC kitchen work routes use the right side of each counter without crossing the hot line",t=>{
  const db=fixture(t);
  const layouts=db.prepare("SELECT id FROM restaurants WHERE is_npc=1 AND build_width>0").all();
  assert.ok(layouts.length>100);
  for(const {id} of layouts){
    const layout=getLayout(db,reg,id,false);
    const map={...collisionMap(layout,reg),speed:INPUT_HZ};
    const {fixtures,reached,index}=floorAccess(layout,reg.furnitureById);
    const cans=trashCans(db,"test",layout,reg);
    assert.equal(cans.length,3);
    const excluded=new Set(cans.map(o=>index(Math.floor(o.x),Math.floor(o.y))));
    const face=(sku,side=1)=>{
      const {id:objectId,x,y,w,h}=fixtures.find(o=>o.def.id===sku);
      const rotation=layout.objects.find(o=>o.id===objectId).rotation;
      const [dx,dy]=[[0,1],[-1,0],[0,-1],[1,0]][rotation/90];
      // Stand on the first clear tile beyond the chosen edge of the rotated footprint.
      const offset=(length,direction)=>direction<0?-1:direction>0?length:Math.floor(length/2);
      return {x:x+offset(w,side*dx)+.5,y:y+offset(h,side*dy)+.5};
    };
    const route=(label,a,b,tiles,lane=()=>true)=>{
      const path=walkPath(a,b,map.width,map.height,(x,y,nx,ny)=>{
        const cell=index(Math.floor(nx),Math.floor(ny));
        if(!reached[cell] || excluded.has(cell) || !lane(nx,ny))return false;
        const step=walk(map,x,y,nx-x,ny-y,1);
        return step.x===nx && step.y===ny;
      });
      assert.ok(path && path.length<=tiles,id+" "+label+" "+JSON.stringify({a,b,tiles:path?.length}));
    };
    const dock=layout.dumpster.door,cold=layout.walkIn.door,prep=face("prep"),stove=face("range");
    const clean=face("dish-machine"),sink=face("three-comp-sink");
    const service={x:13.5,y:7.5},returnDoor={x:13.5,y:8.5};
    route("cold delivery",dock,cold,5,(x,y)=>y<4);
    route("dry delivery",dock,face("dry-storage-rack"),5,(x,y)=>y<4);
    route("cold to prep",cold,prep,9);
    route("prep to range",prep,stove,5);
    route("range to plating",stove,face("pass"),6);
    route("food pickup",service,face("pass",-1),6,(x,y)=>x<18);
    route("dirty returns",returnDoor,clean,11,(x,y)=>x<18 && y>=8);
    route("wash up",clean,sink,5);
    const can=cans.find(o=>o.id==="sink");
    assert.ok(Math.hypot(can.x-clean.x,can.y-clean.y)<=3,id+" dish can");
    for(const sku of ["service-station","espresso"]){
      if(fixtures.some(f=>f.def.id===sku))route(sku,service,face(sku),14,x=>x<14);
    }
  }
});

test("only unmodified NPC kitchens are upgraded from v3, preserving every fixture ID and wear",t=>{
  const db=fixture(t),seen=new Set();
  for(const {id,concept,style} of db.prepare("SELECT id,concept,style FROM restaurants WHERE is_npc=1 AND build_width>0").all()){
    const old=legacyRoomPlan(concept,style);
    if(seen.has(old))continue;
    seen.add(old);
    restorePrevious(db,id,old);
    db.prepare("UPDATE object_instances SET wear=34 WHERE restaurant_id=?").run(id);
    const read=()=>getLayout(db,reg,id,false).objects;
    const was=read();
    db.prepare("DELETE FROM application_meta WHERE key=?").run("kitchen-v4/"+id);
    const now=read();
    assert.deepEqual(now.map(o=>[o.definitionId,o.x,o.y,o.rotation]),roomPlan(concept,style).objects,id);
    for(const item of was)assert.equal(now.find(o=>o.id===item.id)?.wear,34);
    assert.deepEqual(read(),now);
  }
  assert.equal(seen.size,6);
  for(const [id,sql] of [
    ["rr-bellwether","UPDATE floor_cells SET surface_id='white-hex' WHERE restaurant_id=? AND grid_x=1 AND grid_y=1"],
    ["rr-common-table","UPDATE object_instances SET primary_color='#554433' WHERE restaurant_id=? AND definition_id='range'"]
  ]){
    const {concept,style}=db.prepare("SELECT concept,style FROM restaurants WHERE id=?").get(id);
    restorePrevious(db,id,legacyRoomPlan(concept,style));
    db.prepare(sql).run(id);
    const before=getLayout(db,reg,id,false);
    db.prepare("DELETE FROM application_meta WHERE key=?").run("kitchen-v4/"+id);
    assert.deepEqual(getLayout(db,reg,id,false),before);
  }
});

test("renovate an older NPC room once between shifts, retaining wear and leaving owner and custom rooms intact",t=>{
  const db=fixture(t),live=new LiveService(db,reg,1,1);
  const owner=signup(db,reg,{username:"FloorPlan",displayName:"Floor Plan",email:"floor@test.invalid",password:"Production!234"}).account;
  const {id:personal}=foundRestaurant(db,reg,owner,{regionId,name:"Hands Off",finance:true});
  const npc="rr-bellwether",edited="rr-common-table";
  const read=id=>getLayout(db,reg,id,false);
  db.prepare("UPDATE restaurants SET concept='Neighborhood Bistro',style='Heritage' WHERE id=?").run(edited);
  restorePrevious(db,npc);
  restorePrevious(db,edited);
  const stamp=read(npc).objects.find(o=>o.definitionId==="table-two");
  const shift=live.openShift(npc,null).id;
  db.prepare("UPDATE object_instances SET wear=32 WHERE id=?").run(stamp.id);
  const existing=read(npc),unchanged=read(personal);
  read(edited);
  db.prepare("UPDATE object_instances SET grid_y=0 WHERE restaurant_id=? AND definition_id='table-two' AND grid_y=1").run(edited);
  const custom=read(edited);
  for(const id of [personal,npc,edited]){
    db.prepare("DELETE FROM application_meta WHERE key=?").run("dining-room-v3/"+id);
    db.prepare("DELETE FROM application_meta WHERE key=?").run("kitchen-v4/"+id);
    db.prepare("UPDATE restaurants SET concept='Breakfast Counter',style='Diner' WHERE id=?").run(id);
  }
  assert.deepEqual(read(npc),existing);
  assert.deepEqual(read(personal),unchanged);
  assert.deepEqual(read(edited),custom);
  live.closeShift(shift);
  live.stop();
  const renovated=read(npc);
  assert.equal(renovated.cells[0].surfaceId,"white-hex");
  assert.equal(renovated.objects.find(o=>o.id===stamp.id).wear,32);
  assert.deepEqual(read(npc),renovated);
});
