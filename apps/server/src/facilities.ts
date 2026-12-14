import {newId} from "./database.js";
import type {ContentRegistry} from "./content.js";
import type {Database} from "./types.js";

const amenityKey=(id:string)=>"facilities-1/"+id;
const room={x:14,y:0,width:4,height:4,door:{x:13.5,y:2.5},sink:{x:17,y:3},toilet:{x:17,y:1}};
const dock={x:15,y:5};
export function facilitiesRecorded(db:Database,id:string){
  return !!db.prepare("SELECT 1 FROM application_meta WHERE key=?").get(amenityKey(id));
}

// Install the permanent fixtures only on an untouched furnished starter.
// An edited or occupied floor keeps its tiles, stations, workers and routes.
export function furnishFacilities(db:Database,id:string,now:number,checkExisting=false){
  const key=amenityKey(id);
  if(checkExisting && db.prepare("SELECT 1 FROM service_shifts WHERE restaurant_id=? AND state IN ('open','closing')").get(id))return;
  if(!db.prepare("INSERT OR IGNORE INTO application_meta(key,value) VALUES(?,'custom')").run(key).changes)return;
  if(checkExisting){
    const count=db.prepare("SELECT COUNT(*) n FROM wall_edges WHERE restaurant_id=?").get(id);
    if(count?.n!==96 || db.prepare(`SELECT 1 FROM floor_cells WHERE restaurant_id=?
      AND ((grid_x>=14 AND (surface_id<>'rubber-kitchen' OR room_tag NOT IN ('kitchen','storage')))
        OR (grid_x<14 AND (surface_id<>'sealed-concrete' OR room_tag<>'dining')) OR walkable=0) LIMIT 1`).get(id))return;
    if(db.prepare(`SELECT COUNT(*) n FROM wall_edges WHERE restaurant_id=? AND grid_x=13
      AND edge='east' AND grid_y<6 AND opening_type='solid'`).get(id)?.n!==6)return;
  }
  db.prepare("UPDATE application_meta SET value='furnished' WHERE key=?").run(key);
  db.prepare("UPDATE object_instances SET grid_x=18,updated_at=? WHERE restaurant_id=? AND definition_id='range' AND grid_x=16 AND grid_y=3").run(now,id);
  db.prepare(`UPDATE floor_cells SET room_tag='restroom',surface_id='quarry-tile',walkable=(grid_x<16),updated_at=?
    WHERE restaurant_id=? AND grid_x BETWEEN 14 AND 17 AND grid_y<4`).run(now,id);
  db.prepare(`UPDATE floor_cells SET room_tag='janitor',walkable=0,updated_at=?
    WHERE restaurant_id=? AND grid_x IN (14,15) AND grid_y IN (4,5)`).run(now,id);
  db.prepare("UPDATE wall_edges SET opening_type='door',updated_at=? WHERE restaurant_id=? AND grid_x=13 AND edge='east' AND grid_y IN (1,2)").run(now,id);
  const add=db.prepare(`INSERT INTO wall_edges (id,restaurant_id,grid_x,grid_y,edge,wall_style_id,opening_type,rotation,updated_at)
    VALUES (?,?,?,?,?,'subway-tile','solid',?,?)`);
  for(let i=0;i<4;i++){
    add.run(newId("wall"),id,17,i,"east",90,now);
    add.run(newId("wall"),id,14+i,3,"south",180,now);
  }
}

type Layout={width:number,height:number,cells:{x:number,y:number,roomTag:string,walkable:number}[],
  walls:{x:number,y:number,edge:string,openingType:string}[],entrance?:{x:number,y:number},
  objects:{x:number,y:number,rotation:number,definitionId:string}[]};

// Empty shells and custom saves have no fixed closet. Keep their shared
// equipment in a reachable free perimeter bay, preferring a kitchen wall.
function temporaryDock(plan:Layout,reg:ContentRegistry){
  const {width:w,height:h,entrance,cells}=plan;
  const index=(x:number,y:number)=>x+w*y;
  const free=new Set(cells.filter(c=>c.walkable).map(c=>index(c.x,c.y)));
  for(const item of plan.objects){
    const def=reg.furnitureById.get(item.definitionId);if(!def)continue;
    for(let y=0;y<(item.rotation%180?def.width:def.height);y++)
      for(let x=0;x<(item.rotation%180?def.height:def.width);x++)free.delete(index(item.x+x,item.y+y));
  }
  const blocked=new Set<string>(),doors=new Set<number>();
  for(const {x,y,edge,openingType} of plan.walls){
    const n=index(x,y),dir=edge==="west"?-1:edge==="east"?1:edge==="south"?w:-w;
    if(["door","service-door","arch"].includes(openingType)){doors.add(n);continue;}
    blocked.add(n+":"+dir);blocked.add((n+dir)+":"+(-dir));
  }
  const start=entrance?index(Math.floor(entrance.x),Math.floor(entrance.y)):-1;
  const reachable=new Set<number>();
  if(free.has(start))reachable.add(start);
  for(const n of reachable){
    for(const dir of [w,-w,1,-1]){
      if(dir===1 && n%w===w-1 || dir===-1 && n%w===0)continue;
      if(free.has(n+dir) && !blocked.has(n+":"+dir))reachable.add(n+dir);
    }
  }
  for(let y=h-2;y>=0;y--)for(let x=w-2;x>=0;x--){
    if(x!==w-2 && y!==h-2 && y && x)continue;
    const n=index(x,y);
    if([n,n+1,n+w,n+w+1].every(i=>reachable.has(i) && !doors.has(i)) &&
      !blocked.has(n+":1") && !blocked.has(n+w+":1") && !blocked.has(n+":"+w) && !blocked.has(n+1+":"+w))
      return {x:x+1,y:y+1};
  }
  const fallback=[...reachable].reverse().find(n=>!doors.has(n))??start;
  return fallback>=0 ? {x:fallback%w+.5,y:Math.floor(fallback/w)+.5}:null;
}

export function amenities(layout:Record<string,unknown>,reg:ContentRegistry){
  const plan=layout as Layout;
  const tags=new Map<string,number>();
  for(const cell of plan.cells)tags.set(cell.roomTag,1+(tags.get(cell.roomTag)??0));
  const installed=tags.get("restroom")===16 && tags.get("janitor")===4;
  const total=plan.cells.length;
  const kitchen=(tags.get("kitchen")??0)+(tags.get("storage")??0);
  const sq=(cells:number)=>Math.round(cells*reg.content.construction.grid.cellMeters**2*10.76391);
  return {restroom:installed?room:null,janitorDock:installed?dock:temporaryDock(plan,reg),
    area:{totalSqFt:sq(total),kitchenSqFt:sq(kitchen),diningSqFt:sq(tags.get("dining")??0),
      restroomSqFt:sq(tags.get("restroom")??0),kitchenPercent:total?Math.round(100*kitchen/total):0}};
}
