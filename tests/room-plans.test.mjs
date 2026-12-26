import test from "node:test";
import assert from "node:assert/strict";
import {readFileSync,mkdtempSync,rmSync} from "node:fs";
import {join} from "node:path";
import {tmpdir} from "node:os";
import {DatabaseSync} from "node:sqlite";
import {serviceShell} from "../dist/server/floor-shell.js";
import {createDatabase} from "../dist/server/database.js";
import {loadContent} from "../dist/server/content.js";
import {signup} from "../dist/server/auth.js";
import {getLayout,foundRestaurant,upgradeVenueLayouts} from "../dist/server/layout-service.js";
import {propertyCards} from "../dist/server/market-card.js";
import {LiveService} from "../dist/server/live-service.js";
import {collisionMap,INPUT_HZ,walk} from "../dist/server/movement.js";
import {ranked} from "../dist/server/equipment-ranks.js";
import {diningTables,floorAccess,walkPath} from "../dist/server/floor-visits.js";
import {trashCans} from "../dist/server/trash-cans.js";
import {tableGroups} from "../dist/server/host-service.js";
import {workStop,near,markWorkPoints,requireWorkPosition} from "../dist/server/floor-work.js";
import {classic,legacyRoomPlan,roomPlan,previousHall} from "../dist/server/room-plans.js";
import {restaurantMenu} from "../dist/server/menu.js";
import {recipeProtein} from "../dist/server/protein-cuts.js";
import {receive,totalCuts} from "../dist/server/protein-stock.js";
import {venueFormat} from "../dist/server/npc-venues.js";

const reg=loadContent(),regionId="us-mid-atlantic";
function fixture(t){
  const db=createDatabase(":memory:",reg);
  t.after(()=>db.close());
  return db;
}

function audit(layout,concept){
  markWorkPoints(layout,reg);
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
  const start=Math.floor(layout.entrance.x)+width*Math.floor(layout.entrance.y);
  assert.ok(free.has(start));
  function walkAisles(plan){
    const map={...collisionMap(plan,reg),speed:INPUT_HZ};
    const reached=new Set([start]);
    for(const cell of reached){
      const x=cell%width+.5,y=Math.floor(cell/width)+.5;
      for(const [dx,dy] of [[1,0],[-1,0],[0,1],[0,-1]]){
        if(x+dx<0 || x+dx>=width || y+dy<0 || y+dy>=height)continue;
        // Reach every service aisle without relying on the extra room a
        // walker has between chairs inside a table's reserved footprint.
        if(!free.has(cell+dx+dy*width))continue;
        const step=walk(map,x,y,dx,dy,1);
        if(step.x===x+dx && step.y===y+dy)reached.add(cell+dx+dy*width);
      }
    }
    return reached;
  }
  // An automatic ice unit occupies floor cells independently of purchased
  // furniture. Test both states, including collision with the unit itself.
  assert.equal(walkAisles({...layout,iceMachine:null}).size,free.size,concept+" contains an unreachable aisle");
  const ice=layout.iceMachine;
  assert.equal(ice?.width*ice?.height,2,concept+" missing ice machine");
  const reached=walkAisles(layout);
  const blocked=[...free].filter(n=>!reached.has(n));
  const footprint=[];
  for(let y=ice.y;y<ice.y+ice.height;y++)for(let x=ice.x;x<ice.x+ice.width;x++)footprint.push(x+width*y);
  assert.deepEqual(blocked.sort((a,b)=>a-b),footprint,concept+" machine must block only its own footprint");
  const controls=layout.interactionPoints[ice.id];
  assert.equal(controls.length,2,concept+" ice and hot water");
  for(const {x,y} of controls)
    assert.ok(reached.has(Math.floor(x)+width*Math.floor(y)),concept+" inaccessible ice machine control");
  const split=layout.restroom.x;
  for(const [x,y] of [[0,3],[1,3],[split-1,1],[split-1,2],[split-1,7],[split,7],[split-1,8],[split,8],[width-1,2]])
    assert.ok(reached.has(x+y*width),concept+" blocked an entrance or service lane");
  const approach=stop=>[...reached].some(i=>near({position_x:i%width+.5,position_y:Math.floor(i/width)+.5},stop,layout));
  const terminals=objects.filter(o=>o.definitionId==="pos-terminal");
  assert.equal(terminals.length,2);
  assert.deepEqual(layout.pos.terminalIds,terminals.map(o=>o.id));
  for(const unit of terminals){
    assert.equal(layout.interactionPoints[unit.id].length,1);
    assert.ok(approach(workStop(layout,reg,"",{},0,unit.id)),concept+" POS");
  }
  for(const kind of ["seat","pour","prep","sear","inspect","rack","trash","maintenance"])
    assert.ok(approach(workStop(layout,reg,kind,{},0)),concept+" "+kind);
  assert.ok(approach({...layout.janitorDock,reach:2.55}));
  assert.ok(approach(workStop(layout,reg,"scrub",{surface:"restroom"},0)));
  const tables=diningTables(layout,reg.furnitureById);
  assert.equal(tables.length,({24:8,40:22,52:37,68:50})[width]+objects.filter(o=>o.definitionId==="bar-pair").length);
  assert.equal(tables.reduce((n,t)=>n+t.seats,0),({24:32,40:102,52:184,68:256})[width]);
  if(width>24)assert.ok(tables.some(table=>table.seats===8));
  if(width>=52)for(const shape of ["round","square"])
    assert.ok(objects.some(o=>o.definitionId===`table-${shape}-8`));
  for(const {tableObjectId:id} of tables){
    assert.ok(approach(workStop(layout,reg,"order",{},0,id)));
    assert.ok(layout.interactionPoints[id]?.length,concept+" missing service position for "+id);
    for(const {x,y} of layout.interactionPoints[id])
      assert.ok(reached.has(Math.floor(x)+width*Math.floor(y)),concept+" blocked approach to "+id);
  }
  for(let n=1;n<=16;n++)assert.ok(tableGroups(layout,reg.furnitureById,tables,n).length,concept+" cannot seat "+n);
}

test("a district has distinct dining rooms, navigable kitchens and accurate appraisals before visiting",t=>{
  const db=fixture(t),cards=()=>propertyCards(db,reg,regionId,70,Date.now());
  const before=cards();
  const plans=new Set(),lines=new Set(),surfaces=new Set();
  for(const {id,concept} of db.prepare("SELECT id,concept FROM restaurants WHERE is_npc=1 AND region_id=?").all(regionId)){
    const layout=getLayout(db,reg,id,false);
    assert.ok(layout.walls.some(w=>w.openingType==="window"),concept+" should have street light");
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

test("every region has destination restaurants with clear parking, matching menus and daily stock",t=>{
  const db=fixture(t);
  const regions=new Set(),formats=new Set(),floors=new Set();
  const venues=db.prepare("SELECT id,region_id,build_width FROM restaurants WHERE is_npc=1 AND build_width>24").all();
  for(const {id,region_id,build_width} of venues){
    const spec=venueFormat(id,build_width);
    const layout=getLayout(db,reg,id,false);
    if(!floors.has(spec.scale)){audit(layout,id);floors.add(spec.scale);}
    assert.ok(layout.area.totalSqFt>=3200 && layout.area.kitchenPercent>=37 && layout.area.kitchenPercent<=40,id);
    assert.ok(layout.parking.filter(b=>b.space).length>=6,id);
    for(const bay of layout.parking){
      assert.ok(!bay.blocked);
      assert.ok(bay.x+2<=layout.lot.width*.5);
    }
    assert.ok(layout.lot.street>layout.height*.5);
    const menu=restaurantMenu(db,id);
    const needed=new Map();
    for(const slot of menu.mains){
      const cut=recipeProtein(slot,menu);
      assert.ok(cut,id+" missing protein on "+slot);
      needed.set(cut,(needed.get(cut)??0)+menu.dailySales[slot]);
    }
    const counts=()=>{
      const stock=new Map();
      for(const {protein,portions} of totalCuts(db,id))stock.set(protein,(stock.get(protein)??0)+portions);
      return stock;
    };
    receive(db,id,Date.now());
    assert.deepEqual(counts(),needed,id);
    receive(db,id,Date.now());
    assert.deepEqual(counts(),needed,id+" duplicated a delivery");
    regions.add(region_id);
    formats.add(spec.cuisine);
  }
  assert.equal(regions.size,db.prepare("SELECT COUNT(*) n FROM regions").get().n);
  assert.ok(formats.size>=8);
  assert.equal(floors.size,3);
});

test("each generated drinks station and pass has a reachable working face, including heated pickup",t=>{
  const db=fixture(t);
  for(const id of ["rr-bellwether","rr-us-mid-atlantic-04","rr-cascade","rr-harbor-light"]){
    const layout=getLayout(db,reg,id,false);
    markWorkPoints(layout,reg);
    assert.ok(!layout.objects.some(o=>["espresso","water-station"].includes(o.definitionId)));
    const bars=layout.objects.filter(o=>o.definitionId==="service-station");
    const passes=layout.objects.filter(o=>["pass","expo-pass-heated"].includes(o.definitionId));
    assert.equal(bars.length,layout.width>24?2:1);
    assert.equal(passes.length,layout.width===68?3:layout.width===52?2:1);
    for(const [units,kind] of [[bars,"pour"],[passes,"inspect"],[passes,"tray"]]){
      const stop=workStop(layout,reg,kind,{},0);
      assert.deepEqual(new Set(stop.objectIds??[stop.objectId]),new Set(units.map(o=>o.id)));
      for(const unit of units){
        const points=layout.interactionPoints[unit.id];
        assert.ok(points.length,id+" "+unit.definitionId);
        for(const p of points)requireWorkPosition(db,reg,{service_shift_id:"test",character_id:"server",
          position_x:p.x,position_y:p.y},layout,{phase_index:0},{},kind,true);
      }
    }
  }
});

test("round and square sets have reachable seats and directional service gaps at every rotation",()=>{
  const cells=Array.from({length:256},(_,i)=>({x:i%16,y:i>>4,roomTag:"dining",walkable:true}));
  for(const shape of ["round","square"])for(let seats=2;seats<=8;seats++){
    const definitionId=`table-${shape}-${seats}`;
    for(const rotation of [0,90,180,270])for(const rank of [1,5,10]){
      const set={id:"set",definitionId,x:4,y:4,rank,rotation,state:"operational",wear:0};
      const layout={width:16,height:16,cells,walls:[],objects:[set],entrance:{x:.5,y:.5}};
      markWorkPoints(layout,reg);
      assert.deepEqual(diningTables(layout,reg.furnitureById),[{tableObjectId:"set",seats,label:"T1"}]);
      const points=layout.interactionPoints.set;
      const stop=workStop(layout,reg,"order",{},0,"set");
      assert.ok(points.length && points.every(p=>near({position_x:p.x,position_y:p.y},stop,layout)),definitionId+" rank "+rank);
      if(seats===2)assert.ok(points.every(p=>rotation%180?p.y!==stop.y:p.x!==stop.x));
      if(seats===8 && shape==="square" && rank===1)assert.equal(points.length,4);
    }
  }
});

test("booth rails stop walkers in both finishes without blocking the centre of an adjacent aisle",()=>{
  const cells=Array.from({length:256},(_,i)=>({x:i%16,y:i>>4,roomTag:"dining",walkable:true}));
  const {models}=JSON.parse(readFileSync("artwork/3d/models/catalog.json","utf8"));
  const benches=models.filter(m=>m.seats?.some(s=>s.type==="bench"));
  assert.ok(benches.some(m=>m.id==="banquette" && m.variant==="alternate"));
  for(const model of benches)for(const rotation of [0,90,180,270])for(const rank of [1,5,10]){
    const bench={id:"seat",definitionId:model.id,variant:model.variant,rotation,rank,x:4,y:4,state:"operational",wear:0};
    const layout={width:16,height:16,cells,walls:[],objects:[bench],entrance:{x:.5,y:.5}};
    const map={...collisionMap(layout,reg),speed:INPUT_HZ*.01};
    const {width,height}=ranked(reg.furnitureById.get(model.id),rank);
    const x=4+(rotation%180?height:width)/2,y=4+(rotation%180?width:height)/2;
    const label=model.key+" @ "+rotation+" rank "+rank;
    markWorkPoints(layout,reg);
    const points=layout.interactionPoints.seat;
    assert.ok(points.length,label+" has no service points");
    for(const p of points){
      const dx=Math.sign(p.x-x),dy=Math.sign(p.y-y);
      const approach=walk(map,p.x+dx*.1,p.y+dy*.1,-dx,-dy,Math.round(10*Math.hypot(dx,dy)));
      assert.ok(Math.hypot(approach.x-p.x,approach.y-p.y)<.02,label+" unreachable service point");
    }
    const right=Math.round(Math.cos(rotation*Math.PI/180)),down=Math.round(Math.sin(rotation*Math.PI/180));
    for(const sign of [-1,1])for(const axis of [0,1]){
      const dx=sign*(axis?-down:right),dy=sign*(axis?right:down);
      const span=axis?height:width;
      // Bounds in metres, with art Y pointing north and game Y south.
      let edge=(axis?-sign:sign)>0?model.max[axis]:-model.min[axis];
      if(axis===1 && (model.id==="precision-dining-booth" || model.id==="banquette")){
        const parked=Math.max(...model.seats.map(seat=>seat.park))*.5;
        edge=Math.min((model.max[1]-model.min[1]+parked)/2,.67);
      }
      const rail=edge*span/model.footprint[axis];
      const start=span/2+.5;
      const stop=walk(map,x+dx*start,y+dy*start,-dx,-dy,60);
      const distance=Math.hypot(stop.x-x,stop.y-y);
      assert.ok(distance*.5>=rail+.05 && distance<start,label+" stop "+distance*.5+" rail "+rail);
      const along=walk(map,x+dx*start-dy,y+dy*start+dx,dy,-dx,200);
      assert.ok(Math.hypot(along.x-x-dx*start-dy,along.y-y-dy*start+dx)<1e-6,label+" aisle");
      const escape=walk(map,x+dx*(distance-.14),y+dy*(distance-.14),dx,dy,25);
      assert.ok(Math.hypot(escape.x-x,escape.y-y)>distance,label+" escape");
    }
  }
});

test("staff can round every eight-top corner while the rim and parked chairs stay solid",()=>{
  const cells=Array.from({length:256},(_,i)=>({x:i%16,y:i>>4,walkable:true}));
  for(const shape of ["round","square"])for(const rotation of [0,90,180,270]){
    const definitionId="table-"+shape+"-8";
    const layout={width:16,height:16,cells,walls:[],objects:[{id:"set",definitionId,x:4,y:4,rotation,rank:10}],
      tableSlides:[{id:"set",x:5,y:5}]};
    const map=collisionMap(layout,reg),step=map.speed/INPUT_HZ;
    const approach=(x,y,dx,dy)=>{
      const p=walk(map,7.5+x,7.5+y,dx,dy,100);
      return Math.hypot(p.x-7.5,p.y-7.5);
    };
    const stopsAt=(actual,want)=>assert.ok(actual>=want-.0001 && actual<want+step+.0001,
      definitionId+" stopped at "+actual+", expected "+want);
    for(const dx of [-1,1])for(const dy of [-1,1]){
      // The round set has a diagonal chair where the square one has a bare rim.
      stopsAt(approach(dx*3,dy*3,-dx,-dy),shape==="round"?2.7:1.52*Math.SQRT2+.4);
      stopsAt(approach(dx*3,0,-dx,0),2.7);
      const offset=shape==="round"?.77:1.2;
      stopsAt(approach(dx*3,dy*offset,-dx,0),shape==="round"?1.92:Math.hypot(1.92,offset));
    }
    // Restoring a table over an employee must still let them walk free.
    assert.ok(approach(0,0,1,0)>3);
  }
});

test("a previous dining room is preserved during play and edited floors are never overwritten",t=>{
  const db=fixture(t),id="rr-harbor-light";
  const layout=getLayout(db,reg,id,false);
  const old=layout.objects.filter(o=>/^table-(round|square)-/.test(o.definitionId));
  assert.equal(old.length,6);
  db.prepare("DELETE FROM application_meta WHERE key=?").run("hall-dining-v1/"+id);
  for(const o of old)db.prepare("UPDATE object_instances SET definition_id='banquette',grid_y=grid_y+1,wear=17 WHERE id=?").run(o.id);
  db.prepare("INSERT INTO service_shifts(id,restaurant_id,state,opened_at,closes_at) VALUES(?,?,'open',?,?)")
    .run(id,id,Date.now(),Date.now()+3600000);
  const current=()=>getLayout(db,reg,id,false).objects.filter(o=>old.some(p=>p.id===o.id));
  assert.ok(current().every(o=>o.definitionId==="banquette"));
  db.prepare("UPDATE service_shifts SET state='closed' WHERE id=?").run(id);
  db.prepare("UPDATE object_instances SET equipment_rank=2 WHERE id=?").run(old[0].id);
  assert.ok(current().every(o=>o.definitionId==="banquette"));
  db.prepare("UPDATE object_instances SET equipment_rank=1 WHERE id=?").run(old[0].id);
  const upgraded=current();
  for(const o of old){
    const item=upgraded.find(u=>u.id===o.id);
    assert.deepEqual([item.definitionId,item.x,item.y,item.wear],[o.definitionId,o.x,o.y,17]);
  }
  assert.deepEqual(current(),upgraded);
});

test("original large kitchens refit only between shifts, retaining table identities and equipment wear",t=>{
  const db=fixture(t);
  for(const id of ["rr-us-mid-atlantic-04","rr-cascade","rr-harbor-light"]){
    const format=venueFormat(id),{split:s,width:w,height:h}=format;
    const current=getLayout(db,reg,id,false);
    // Restore the previous stock shell, including its smaller four-cell washroom.
    db.prepare("DELETE FROM application_meta WHERE key=?").run("hall-kitchen-v2/"+id);
    db.prepare("DELETE FROM object_instances WHERE restaurant_id=? AND id NOT GLOB 'pos_*'").run(id);
    const before=previousHall(format);
    before.forEach(([sku,x,y,turn],i)=>db.prepare(`INSERT INTO object_instances
      (id,restaurant_id,definition_id,grid_x,grid_y,rotation,wear,placed_at,updated_at)
      VALUES(?,?,?,?,?,?,34,1,1)`).run(id+i,id,sku,x,y,turn));
    db.prepare(`DELETE FROM wall_edges WHERE restaurant_id=? AND NOT (
      edge IN ('west','north') OR (edge='east' AND grid_x IN (?,?))
      OR (edge='south' AND (grid_y=? OR (grid_y=3 AND grid_x BETWEEN ? AND ?))))`).run(id,w-1,s-1,h-1,s,s+3);
    db.prepare("UPDATE wall_edges SET updated_at=1 WHERE restaurant_id=?").run(id);
    for(let y=0;y<4;y++)db.prepare(`INSERT INTO wall_edges(id,restaurant_id,grid_x,grid_y,edge,wall_style_id,opening_type,rotation,updated_at)
      VALUES(?,?,?,?,'east','subway-tile','solid',90,1)`).run("east"+id+y,id,s+3,y);
    db.prepare(`UPDATE floor_cells SET room_tag=CASE WHEN grid_x<? THEN 'restroom' ELSE 'kitchen' END,
      walkable=grid_x<? OR grid_x>=? WHERE restaurant_id=? AND room_tag='restroom'`).run(s+4,s+2,s+4,id);
    db.prepare("UPDATE floor_cells SET updated_at=1 WHERE restaurant_id=?").run(id);
    db.prepare("INSERT INTO service_shifts(id,restaurant_id,state,opened_at,closes_at) VALUES(?,?,'open',?,?)")
      .run(id,id,Date.now(),Date.now()+3600000);
    assert.equal(getLayout(db,reg,id,false).walkIn.width,3);
    db.prepare("UPDATE service_shifts SET state='closed' WHERE id=?").run(id);
    const upgraded=getLayout(db,reg,id,false);
    assert.deepEqual(upgraded.walkIn,current.walkIn);
    const coords=l=>l.objects.filter(o=>o.definitionId!=="pos-terminal").map(o=>[o.definitionId,o.x,o.y,o.rotation].join("/")).sort();
    assert.deepEqual(coords(upgraded),coords(current),id);
    assert.equal(upgraded.walls.length,current.walls.length);
    before.forEach(([sku,x,y],i)=>{
      if(["water-station","espresso"].includes(sku))return;
      const live=upgraded.objects.find(o=>o.id===id+i);
      assert.equal(live.wear,34);
      if(sku==="table-two" && live.definitionId==="bar-pair"){
        const well=upgraded.objects.find(o=>o.definitionId==="bar-well");
        assert.deepEqual([live.x+live.width,live.y,live.rotation],[well.x,well.y,well.rotation]);
        return;
      }
      if(sku==="banquette" && live.definitionId.startsWith("table-")){
        assert.deepEqual([live.x,live.y],[x,y-1]);
        assert.match(live.definitionId,/^table-(round|square)-[4578]$/);
        return;
      }
      assert.equal(live.definitionId,sku);
      if(reg.furnitureById.get(sku).stats.seats)assert.deepEqual([live.x,live.y],[x,y]);
    });
    assert.deepEqual(getLayout(db,reg,id,false),upgraded);
  }
});

test("the coastal flagship advertises a full-sized crew, menu and usable floor, including before the first visit",t=>{
  const db=fixture(t),live=LiveService.career(db,reg),id="rr-harbor-light";
  t.after(()=>live.stop());
  const listing=()=>live.listRestaurants(regionId).find(r=>r.id===id);
  const first=listing();
  assert.equal(first.seats,256);
  assert.equal(first.burners,22);
  assert.equal(first.areaSqFt,8417);
  assert.equal(first.staff.length,29);
  assert.equal(first.staff.filter(s=>s.roleId==="bartender").length,1);
  assert.ok(first.staff.every(s=>s.level>=4));
  assert.equal(db.prepare("SELECT COUNT(*) n FROM floor_cells WHERE restaurant_id=?").get(id).n,0);
  const shift=live.openShift(id,null);
  const state=live.snapshot(shift.id);
  assert.equal(state.layout.crewPositions.length,first.staff.length);
  assert.equal(state.dutySlots.length,first.staff.length);
  assert.equal(state.layout.parking.filter(b=>b.space).length,20);
  assert.equal(state.kitchen.appliances.length,5);
  assert.equal(state.kitchen.capacity,first.burners);
  const cuts=totalCuts(db,id);
  assert.equal(cuts.reduce((n,c)=>n+c.portions,0),850);
  assert.deepEqual(new Set(cuts.map(c=>c.protein)),new Set(["salmon","scallops","lobster","shrimp","tuna",
    "swordfish","trout","fish","portobello","cauliflower","chicken","steak"]));
  const opened=listing();
  assert.equal(opened.seats,first.seats);
  assert.equal(opened.burners,first.burners);
  const range=state.kitchen.appliances[0];
  db.prepare("UPDATE object_instances SET wear=100 WHERE id=?").run(range.id);
  assert.equal(listing().burners,first.burners-range.count);
});

test("Baltimore keeps a full service hall when a flagship closes, with a fresh employer, menu and history",t=>{
  const db=fixture(t),live=LiveService.career(db,reg);
  t.after(()=>live.stop());
  const active=()=>live.listRestaurants(regionId).filter(r=>r.seats===256);
  const [original]=active();
  assert.equal(original.id,"rr-harbor-light");
  const history=new Set([original.id]);
  let last=original;
  for(const cuisine of ["supper","smoke","pier"]){
    db.prepare("UPDATE restaurants SET rating=1.33 WHERE id=?").run(last.id);
    live.runNpcEcology();
    const halls=active();
    assert.equal(halls.length,1);
    const [next]=halls;
    assert.ok(!history.has(next.id));
    assert.equal(next.cell,original.cell);
    assert.equal(venueFormat(next.id).cuisine,cuisine);
    assert.equal(next.burners,22);
    assert.equal(next.staff.length,29);
    assert.equal(next.reviewCount,0);
    assert.equal(db.prepare("SELECT status FROM restaurants WHERE id=?").get(last.id).status,"failed");
    if(cuisine==="supper"){
      assert.equal(next.name,"Chesapeake Supper Club");
      assert.ok(next.jobOpenings.includes("server"));
    }
    const menu=restaurantMenu(db,next.id);
    assert.equal(menu.mains.length,16);
    assert.equal(menu.mains.reduce((n,k)=>n+menu.dailySales[k],0),850);
    audit(getLayout(db,reg,next.id,false),next.name);
    live.runNpcEcology();
    assert.deepEqual(active().map(h=>h.id),[next.id]);
    history.add(next.id);
    last=next;
  }
});

test("live floor reuse respects table slides, damage, same-tick geometry edits and rollbacks",t=>{
  const db=fixture(t),id="rr-harbor-light";
  const room=()=>({...getLayout(db,reg,id,false),walkToWork:true});
  const access=layout=>floorAccess(layout,reg.furnitureById);
  const first=room(),base=access(first),again=room();
  assert.equal(first.cells,again.cells);
  assert.equal(first.walls,again.walls);
  assert.equal(access(again),base);
  const table=base.tables[0].tableObjectId;
  const unit=first.objects.find(o=>o.id===table);
  const shifted={...again,tableSlides:[{id:table,x:unit.x+1,y:unit.y}]};
  assert.equal(access(shifted).fixtures.find(o=>o.id===table).x,unit.x+1);
  assert.equal(access(room()).fixtures.find(o=>o.id===table).x,unit.x);
  const wear=db.prepare("UPDATE object_instances SET wear=? WHERE id=?");
  wear.run(100,table);
  assert.equal(access(room()).tables.length,base.tables.length-1);
  wear.run(0,table);
  assert.equal(access(room()).tables.length,base.tables.length);
  const p=base.interactionPoints[table][0],x=Math.floor(p.x),y=Math.floor(p.y);
  const door=first.walls.find(w=>w.openingType==="service-door" && !w.walkIn);
  db.exec("BEGIN");
  db.prepare("UPDATE floor_cells SET walkable=0 WHERE restaurant_id=? AND grid_x=? AND grid_y=?").run(id,x,y);
  const blocked=room();
  assert.equal(access(blocked).reached[base.index(x,y)],0);
  db.prepare("UPDATE wall_edges SET opening_type='solid' WHERE id=?").run(door.id);
  const sealed=room();
  assert.equal(sealed.walls.find(w=>w.id===door.id).openingType,"solid");
  assert.equal(blocked.walls.find(w=>w.id===door.id).openingType,"service-door");
  db.exec("ROLLBACK");
  const restored=room();
  assert.equal(access(restored).reached[base.index(x,y)],1);
  assert.deepEqual(restored.walls,first.walls);
  assert.deepEqual(restored.cells,first.cells);
  assert.equal(Object.isFrozen(getLayout(db,reg,id).cells),false,"the builder still gets an editable plan");
});

test("the live floor notices edits from another connection, rollbacks and reincarnated wall IDs",t=>{
  const dir=mkdtempSync(join(tmpdir(),"rro-geometry-"));
  const file=join(dir,"town.db");
  const db=createDatabase(file,reg),writer=new DatabaseSync(file);
  t.after(()=>{writer.close();db.close();rmSync(dir,{recursive:true,force:true})});
  const id="rr-harbor-light",read=()=>serviceShell(db,id);
  getLayout(db,reg,id);
  getLayout(db,reg,"rr-evergreen");
  db.exec("BEGIN");
  const first=read();
  db.exec("ROLLBACK");
  const unchanged=read();
  assert.equal(read(),unchanged);
  assert.equal(first.cells.length,unchanged.cells.length);
  const wall=first.walls[0];
  const shown=()=>read().walls.find(w=>w.id===wall.id)?.rotation;
  db.exec("SAVEPOINT rotate");
  const edit=db.prepare("UPDATE wall_edges SET rotation=? WHERE id=?");
  edit.run(90,wall.id);
  assert.equal(shown(),90);
  db.exec("ROLLBACK TO rotate");
  edit.run(180,wall.id);
  assert.equal(shown(),180,"different branch with the same edit count");
  db.exec("RELEASE rotate");
  writer.prepare("UPDATE wall_edges SET rotation=270 WHERE id=?").run(wall.id);
  assert.equal(shown(),270);
  const after=read();
  db.prepare("UPDATE floor_cells SET room_tag='bar' WHERE restaurant_id=?").run("rr-evergreen");
  assert.equal(read(),after,"an edit at the café leaves this room alone");
  db.exec("SAVEPOINT replace_wall");
  db.prepare("DELETE FROM wall_edges WHERE id=?").run(wall.id);
  assert.equal(shown(),undefined);
  db.prepare(`INSERT INTO wall_edges(id,restaurant_id,grid_x,grid_y,edge,wall_style_id,opening_type,rotation,updated_at)
    VALUES(?,?,?,?,?,?,?,0,0)`).run(wall.id,id,wall.x,wall.y,wall.edge,wall.wallStyleId,wall.openingType);
  assert.equal(shown(),0);
  db.exec("ROLLBACK TO replace_wall; RELEASE replace_wall");
  assert.equal(shown(),270);
});

test("an existing NPC floor is enlarged only between shifts with its identity and service history intact",t=>{
  const db=fixture(t);
  const restore=id=>{
    db.prepare("DELETE FROM restaurant_plots WHERE restaurant_id=?").run(id);
    db.prepare("DELETE FROM restaurant_menus WHERE restaurant_id=?").run(id);
    db.prepare("UPDATE restaurants SET build_width=24,build_height=16 WHERE id=?").run(id);
    return getLayout(db,reg,id,false);
  };
  const id="rr-harbor-light";
  const prior=restore(id);
  assert.equal(prior.width,24);
  const table=prior.objects.find(o=>o.definitionId==="table-four");
  db.prepare("UPDATE object_instances SET wear=34 WHERE id=?").run(table.id);
  db.prepare("INSERT INTO service_shifts(id,restaurant_id,state,opened_at,closes_at) VALUES('busy',?,'open',?,?)")
    .run(id,Date.now(),Date.now()+3600000);
  upgradeVenueLayouts(db,reg);
  assert.equal(getLayout(db,reg,id,false).width,24);
  db.prepare("UPDATE service_shifts SET state='closed' WHERE id='busy'").run();
  upgradeVenueLayouts(db,reg);
  assert.equal(db.prepare("SELECT build_width FROM restaurants WHERE id=?").get(id).build_width,68);
  const expanded=getLayout(db,reg,id,false);
  assert.equal(expanded.width,68);
  assert.equal(expanded.parking.filter(b=>b.space && !b.blocked).length,20);
  assert.equal(expanded.objects.find(o=>o.id===table.id)?.wear,34);
  assert.deepEqual(getLayout(db,reg,id,false),expanded);
  const custom="rr-junction";
  restore(custom);
  db.prepare("UPDATE object_instances SET primary_color='#229955' WHERE restaurant_id=? AND definition_id='range'").run(custom);
  assert.equal(getLayout(db,reg,custom,false).width,24);
  const personal="rr-cascade";
  restore(personal);
  db.prepare("UPDATE restaurants SET is_npc=0 WHERE id=?").run(personal);
  assert.equal(getLayout(db,reg,personal,false).width,24);
});

// Model an existing save from before basins and cold delivery aisles.
function restorePrevious(db,id,old=classic){
  const objects=getLayout(db,reg,id,false).objects;
  if(old===classic){
    db.prepare(`UPDATE wall_edges SET opening_type='solid' WHERE restaurant_id=? AND grid_y=0
      AND edge='north' AND grid_x BETWEEN 5 AND 9 AND opening_type='window'`).run(id);
    db.prepare("DELETE FROM application_meta WHERE key=?").run("street-windows-v1/"+id);
  }
  for(const [i,obj] of objects.entries()){
    const prior=old.objects[i];
    if(!prior)db.prepare("DELETE FROM object_instances WHERE id=?").run(obj.id);
    else {
      assert.equal(prior[0]==="espresso"?"linen-storage":prior[0],obj.definitionId);
      db.prepare("UPDATE object_instances SET definition_id=?,grid_x=?,grid_y=?,rotation=? WHERE id=?").run(...prior,obj.id);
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
    const split=layout.restroom.x,larger=split>14;
    const clean=face(larger?"dish-machine-high-temp":"dish-machine"),sink=face("three-comp-sink");
    const service={x:split-.5,y:7.5},returnDoor={x:split-.5,y:larger?14.5:8.5};
    route("cold delivery",dock,cold,larger?8:5,(x,y)=>y<(larger?8:4));
    route("dry delivery",dock,face("dry-storage-rack"),5,(x,y)=>y<4);
    route("cold to prep",cold,prep,larger?layout.width-split+2:9);
    route("prep to range",prep,stove,5);
    route("range to plating",stove,face("pass"),6);
    route("food pickup",service,face("pass",-1),6,(x,y)=>x<split+4);
    route("dirty returns",returnDoor,clean,11,(x,y)=>x<split+4 && y>=(larger?14:8));
    route("wash up",clean,sink,5);
    const can=cans.find(o=>o.id==="sink");
    // The high-temp pit has a four-tile face. Measure from the closest
    // unloading tile on that face, keeping the same three-tile reach.
    const unload=larger?Math.max(clean.x-2,Math.min(clean.x+1,can.x)):clean.x;
    assert.ok(Math.hypot(can.x-unload,can.y-clean.y)<=3,id+" dish can");
    for(const sku of ["service-station","espresso"]){
      if(fixtures.some(f=>f.def.id===sku))route(sku,service,face(sku),14,x=>x<split);
    }
  }
});

test("only unmodified NPC kitchens are upgraded from v3, preserving every fixture ID and wear",t=>{
  const db=fixture(t),seen=new Set();
  for(const {id,concept,style} of db.prepare("SELECT id,concept,style FROM restaurants WHERE is_npc=1 AND build_width=24").all()){
    const old=legacyRoomPlan(concept,style);
    if(seen.has(old))continue;
    seen.add(old);
    restorePrevious(db,id,old);
    db.prepare("UPDATE object_instances SET wear=34 WHERE restaurant_id=?").run(id);
    // Included terminals fit after the legacy room is restored. They are
    // separate from the fixtures that existed and accrued wear in v3.
    const read=()=>getLayout(db,reg,id,false).objects.filter(o=>o.definitionId!=="pos-terminal");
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
