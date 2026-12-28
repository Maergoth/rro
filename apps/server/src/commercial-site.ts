import {crossesWall,dimensions,fits,markWall,wallSpan} from "./construction-geometry.js";
import {commercialSite,type CommercialBay,type CommercialCell,type CommercialFloor,type CommercialSite,type CommercialWall,type StairFlight} from "./commercial-site-record.js";
import type {ContentRegistry} from "./content.js";
import {newId} from "./database.js";
import {bayOptions,bounds,groundItem,lotProps,objectLimit,outdoorLimit,parking} from "./parking.js";
import {buildRate,property} from "./plots.js";
import {ApiError,type Database} from "./types.js";
import {STOREY,elevationAt} from "./commercial-walk.js";
import {floorAccess} from "./floor-visits.js";

export {commercialSite} from "./commercial-site-record.js";

type Input=Record<string,unknown>;
type Point={x:number;y:number};
type Ground=Pick<CommercialFloor,"cells"|"walls">;
type Footprint={x:number;z:number;w:number;d:number};
type Fixture=Point & {width:number;height:number;rotation:number};
type Piece=ReturnType<typeof lotProps>[number];
const FACES=["north","east","south","west"];
const OPEN=new Set(["door","service-door","arch"]);
const STAIR_PRICE=100000;
const RESERVED=new Set(["janitor","restroom"]);
const index=(p:Point,width:number)=>p.y*width+p.x;
const overlap=(a:Footprint,b:Footprint)=>2*Math.abs(a.x-b.x)<a.w+b.w && 2*Math.abs(a.z-b.z)<a.d+b.d;
const bayBox=(b:CommercialBay):Footprint=>{
  const {width,height}=dimensions({width:8,height:17},b.rotation);
  return {x:b.x*.5+width*.25,z:b.y*.5+height*.25,w:width*.5,d:height*.5};
};

function record(data:unknown):Input{
  if(!data||typeof data!=="object"||Array.isArray(data))throw new ApiError(400,"Invalid lot plan.");
  return data as Input;
}

function rows(data:unknown,max:number,label:string){
  if(!Array.isArray(data)||data.length>max)throw new ApiError(400,"Invalid "+label+" in the lot plan.");
  return data.map(record);
}

function integer(n:unknown,max:number,label:string){
  if(typeof n!=="number" || !Number.isInteger(n) || n<0 || n>=max)throw new ApiError(400,"Invalid "+label+" in the lot plan.");
  return n;
}

function turn(n:unknown){
  if(n===undefined)return 0;
  if(n!==0&&n!==90&&n!==180&&n!==270)throw new ApiError(400,"Use a quarter turn.");
  return n;
}

function edgeKey(w:Point&{edge:string},width:number,height:number){
  const span=wallSpan(width,height,w.x,w.y,w.edge);
  if(!span)throw new ApiError(400,"Unknown wall edge.");
  return span.cut??w.x+"/"+w.y+"/"+w.edge;
}

function normalizeFloors(input:unknown,reg:ContentRegistry,width:number,height:number,saved:Ground[]){
  const area=width*height;
  const surfaces=new Map(reg.content.construction.surfaces.map(s=>[s.id,s]));
  const styles=new Map(reg.content.construction.wallStyles.map(s=>[s.id,s]));
  let cost=0;
  const floors:CommercialFloor[]=[];
  let below=new Set<number>();
  const seen=new Set<string>();
  for(const raw of rows(input,4,"floors")){
    const level=floors.length;
    const original=saved[level];
    const oldCells=new Map(original?.cells.map(c=>[index(c,width),c]));
    const oldWalls=new Map(original?.walls.map(w=>[edgeKey(w,width,height),w]));
    const oldObjects=new Map((original as CommercialFloor|undefined)?.objects?.map(o=>[o.id,o]));
    const floor:CommercialFloor={cells:[],walls:[],objects:[]};
    const occupied=new Set<number>();
    const point=(r:Input)=>({x:integer(r.x,width,"column"),y:integer(r.y,height,"row")});
    for(const cell of rows(raw.cells,area,"floor tiles")){
      const p=point(cell),key=index(p,width),prior=oldCells.get(key);
      if(occupied.has(key))throw new ApiError(400,"Send each floor tile once.");
      if(level&&!below.has(key))throw new ApiError(409,"Build a floor below each upstairs tile first.");
      const material=surfaces.get(String(cell.surfaceId));
      if(!material)throw new ApiError(400,"Choose a floor surface.");
      occupied.add(key);
      if(!prior)cost+=buildRate;
      const changed=prior?.surfaceId!==material.id;
      if(changed)cost+=material.costCents;
      floor.cells.push({...p,surfaceId:material.id,walkable:prior?.walkable??1,
        roomTag:prior && (!changed||RESERVED.has(prior.roomTag))?prior.roomTag:material.spaceType});
    }
    if(level&&!occupied.size)throw new ApiError(409,"Finish the upper floor or remove it.");
    const serviceCells=original?.cells.filter(c=>RESERVED.has(c.roomTag))??[];
    const servicePresent=serviceCells.filter(c=>occupied.has(index(c,width))).length;
    if(servicePresent && servicePresent!==serviceCells.length)
      throw new ApiError(409,"Leave the restroom and supply area intact or remove all of its tiles together.");
    const keys=new Set<string|number>();
    for(const item of rows(raw.walls,2*area+width+height,"walls")){
      const p=point(item),edge=String(item.edge),openingType=String(item.openingType??"solid");
      const key=edgeKey({...p,edge},width,height),wall=oldWalls.get(key);
      if(keys.has(key))throw new ApiError(400,"Send each physical wall edge once.");
      keys.add(key);
      if(!OPEN.has(openingType)&&openingType!=="solid"&&openingType!=="window")throw new ApiError(400,"Unknown wall opening.");
      const style=styles.get(String(item.wallStyleId));
      if(!style)throw new ApiError(400,"Choose a wall finish.");
      const span=wallSpan(width,height,p.x,p.y,edge)!;
      if(level&&!occupied.has(span.index)&&!occupied.has(span.next??-1))
        throw new ApiError(409,"Place upstairs walls on a finished floor.");
      if(level&&OPEN.has(openingType)&&(!occupied.has(span.index)||!occupied.has(span.next??-1)))
        throw new ApiError(409,"Leave a landing on both sides of an upstairs doorway.");
      if(!wall||wall.wallStyleId!==style.id||wall.openingType!==openingType)cost+=style.costCents;
      floor.walls.push({...p,id:wall?.id??newId("wall"),edge,wallStyleId:style.id,openingType,rotation:FACES.indexOf(edge)*90});
    }
    if(level)for(const piece of rows(raw.objects??[],objectLimit(width,height),"decorations")){
      const def=reg.furnitureById.get(String(piece.definitionId));
      if(def?.category!=="Decor")throw new ApiError(409,"Choose a decorative piece for this floor.");
      const old=oldObjects.get(String(piece.id));
      if(old&&old.definitionId!==def.id)throw new ApiError(409,"Remove the previous decoration before replacing it.");
      const id=old?.id??newId("decor");
      if(seen.has(id))throw new ApiError(400,"Send each decoration once.");
      seen.add(id);
      if(!old)cost+=def.costCents;
      floor.objects.push({...point(piece),id,definitionId:def.id,rotation:turn(piece.rotation),width:def.width,height:def.height,
        rank:1,state:"operational",wear:0,costCents:def.costCents});
    }
    below=occupied;
    floors.push(floor);
  }
  if(!floors.length)throw new ApiError(400,"Include the lot's ground floor.");
  return {floors,cost};
}

function stairsFor(value:unknown,levels:number,width:number,height:number){
  const stairs:StairFlight[]=[];
  for(const row of rows(value,Math.floor(width*height/24)*(levels-1),"stairs")){
    const level=integer(row.level,levels-1,"stair level");
    const x=integer(row.x,width-2,"stair column"),y=integer(row.y,height-7,"stair row");
    if(stairs.some(s=>Math.abs(s.level-level)<=1 && Math.abs(s.x-x)<3 && Math.abs(s.y-y)<8))
      throw new ApiError(409,"Separate overlapping stair runs.");
    stairs.push({level,x,y});
  }
  for(let n=1;n<levels;n++)if(!stairs.some(s=>s.level===n-1))throw new ApiError(409,"Connect every upper floor with stairs.");
  return stairs;
}

function exterior(db:Database,id:string,reg:ContentRegistry,input:Input){
  const lot=property(db,id),{width,height}=lot;
  const boxes:Footprint[]=[];
  let cost=0;
  const clear=input.clear??[];
  if(!Array.isArray(clear)||clear.length>lot.obstacles.length||new Set(clear).size!==clear.length||
    clear.some(key=>!lot.obstacles.some(o=>o.id===key)))throw new ApiError(409,"That obstacle changed. Reload the lot.");
  for(const o of lot.obstacles){
    if(clear.includes(o.id))cost+=o.costCents;
    else boxes.push({x:o.x,z:o.z,w:o.span,d:o.span});
  }
  lot.obstacles=lot.obstacles.filter(o=>!clear.includes(o.id));
  function occupy(box:Footprint){
    if(box.x*2<box.w||box.z*2<box.d||box.x*2+box.w>width||box.z*2+box.d>height)
      throw new ApiError(409,"Keep outdoor items inside the lot.");
    if(boxes.some(b=>overlap(b,box)))throw new ApiError(409,"Keep parking, outdoor furniture and obstacles clear of one another.");
    boxes.push(box);
  }
  const bays:CommercialBay[]=[],old=parking(db,id),options=bayOptions(reg);
  for(const b of rows(input.bays,Math.min(256,Math.floor(width*height/136)),"parking bays")){
    const index=integer(b.index,256,"parking number");
    if(bays.some(p=>p.index===index))throw new ApiError(400,"Send each parking bay once.");
    const previous=old.find(p=>p.index===index);
    const bay={index,x:integer(b.x,width,"bay column"),y:integer(b.y,height,"bay row"),rotation:turn(b.rotation),
      space:String(b.space??""),front:String(b.front??""),side:String(b.side??"")};
    for(const slot of ["space","front","side"] as const){
      const sku=bay[slot];
      if(!sku&&slot!=="space")continue;
      const option=options.find(o=>o.sku===sku&&o.slot===slot);
      if(!option)throw new ApiError(400,"Choose a valid parking fitting.");
      if(previous?.[slot]!==sku)cost+=option.priceCents;
    }
    occupy(bayBox(bay));
    bays.push(bay);
  }
  for(const b of old){
    if(!b.vehicle)continue;
    const placed=bays.find(p=>p.index===b.index);
    if(!placed||placed.x!==(b.y===undefined?b.index*8:b.x)||placed.y!==(b.y??height-17)||
        placed.rotation!==(b.rotation??0)||placed.space!==b.space)
      throw new ApiError(409,"Release the parked vehicle before moving its bay.");
  }
  const previous=new Map(lotProps(db,id).map(p=>[p.id,p]));
  const outside:Piece[]=[];
  for(const item of rows(input.outside,outdoorLimit(lot),"outdoor pieces")){
    const old=previous.get(String(item.id));
    const sku=String(item.sku),{x,z}=item;
    if(typeof x!=="number"||typeof z!=="number"||!Number.isInteger(x*4)||!Number.isInteger(z*4))
      throw new ApiError(400,"Place outdoor pieces in quarter metres.");
    const prop={x,z,rotation:turn(item.rotation),id:old?.id??newId("lot"),sku};
    if(outside.some(o=>o.id===prop.id))throw new ApiError(400,"Send each outdoor piece once.");
    if(old?.sku!==sku)cost+=groundItem(reg,sku).priceCents;
    occupy(bounds(reg,prop));
    outside.push(prop);
  }
  return {lot,bays: bays.sort((a,b)=>a.index-b.index),outside,boxes,cost};
}

function floorGraph(floor:Ground,width:number,height:number,level:number,stairs:StairFlight[]){
  const cells=new Map(floor.cells.map(c=>[index(c,width),c]));
  const doors=new Set<number>(),cuts=new Set<number>(),closed=new Set<number>();
  const occupied=new Set<number>();
  const reserved=new Set<number>();
  for(const w of floor.walls){
    const span=wallSpan(width,height,w.x,w.y,w.edge)!;
    const passage=OPEN.has(w.openingType);
    markWall(doors,cuts,span,passage);
    if(!passage&&span.cut!==null)closed.add(span.cut);
  }
  for(const flight of stairs){
    if(level!==flight.level && level!==flight.level+1)continue;
    for(let dy=0;dy<8;dy++)for(let dx=0;dx<3;dx++){
      const n=index(flight,width)+dy*width+dx;
      const tile=cells.get(n);
      if(!tile?.walkable||RESERVED.has(tile.roomTag)||crossesWall(cuts,width,n,dx>0,dy>0))
        throw new ApiError(409,"Keep the whole stair run and both landings on clear floor on both levels.");
      if(doors.has(n)&&dy>0&&dy<7)throw new ApiError(409,"Open a door onto the stair landing instead of the steps.");
      reserved.add(n);
      if(dy>0&&dy<7)occupied.add(n);
    }
  }
  function furniture(obj:Fixture){
    const span=dimensions(obj,obj.rotation);
    const {x,y}=obj;
    if(!fits(width,height,x,y,span.width,span.height))throw new ApiError(409,"Keep the piece inside the lot.");
    for(let dy=0;dy<span.height;dy++)for(let dx=0;dx<span.width;dx++){
      const n=index(obj,width)+dy*width+dx;
      if(!cells.get(n)?.walkable)throw new ApiError(409,"Lay a floor under each piece of furniture first.");
      if(doors.has(n)||crossesWall(cuts,width,n,dx>0,dy>0)||reserved.has(n))
        throw new ApiError(409,"Keep furnishings clear of walls, doors and stairs.");
      if(occupied.has(n))throw new ApiError(409,"Furniture footprints overlap.");
      occupied.add(n);
    }
  }
  function outdoor(box:Footprint){
    const x0=Math.floor(box.x*2-box.w),y0=Math.floor(box.z*2-box.d);
    for(let y=y0;y<box.z*2+box.d;y++)for(let x=x0;x<box.x*2+box.w;x++){
      const n=x+y*width;
      const tile=cells.get(n);
      if((tile && tile.roomTag!=="outdoor")||occupied.has(n)||reserved.has(n)||doors.has(n)||crossesWall(cuts,width,n,x>x0,y>y0))
        throw new ApiError(409,"Keep parking and patio objects outside the building and clear of doors and stairs.");
    }
  }
  function blockOutdoor(box:Footprint){
    const x0=Math.floor(box.x*2-box.w),y0=Math.floor(box.z*2-box.d);
    for(let y=y0;y<box.z*2+box.d;y++)for(let x=x0;x<box.x*2+box.w;x++)occupied.add(y*width+x);
  }
  for(const [n,tile] of cells)if(!tile.walkable)occupied.add(n);
  return {cells,occupied,reserved,closed,furniture,outdoor,blockOutdoor};
}

function reach(width:number,height:number,graph:ReturnType<typeof floorGraph>,seeds:number[],upstairs:boolean){
  const visit=new Set<number>();
  function offer(n:number){
    if(!graph.occupied.has(n) && (!upstairs||graph.cells.has(n)))visit.add(n);
  }
  for(const n of seeds)offer(n);
  for(const n of visit){
    if(n%width>0&&!graph.closed.has((n-1)*2))offer(n-1);
    if(n%width<width-1&&!graph.closed.has(n*2))offer(n+1);
    if(n>=width&&!graph.closed.has((n-width)*2+1))offer(n-width);
    if(n<(height-1)*width&&!graph.closed.has(n*2+1))offer(n+width);
  }
  return visit;
}

function mainDoor(ground:Ground,graph:ReturnType<typeof floorGraph>,width:number,height:number):CommercialSite["entrance"]{
  const candidates:{x:number;y:number;edge:string;score:number}[]=[];
  const exterior=(n:number|null)=>n===null || !graph.cells.has(n)||graph.cells.get(n)?.roomTag==="outdoor";
  // Start outside the lot, through any open edge. A courtyard enclosed by
  // buildings, walls or parked cars cannot serve as a street entrance.
  const barriers=new Set(ground.walls.map(w=>edgeKey(w,width,height)));
  const blocked=new Set([...graph.occupied,...graph.reserved]);
  for(const n of graph.cells.keys())if(!exterior(n))blocked.add(n);
  const boundary:number[]=[];
  function seed(x:number,y:number,edge:string){
    if(!barriers.has(edgeKey({x,y,edge},width,height)))boundary.push(y*width+x);
  }
  for(let x=0;x<width;x++){seed(x,0,"north");seed(x,height-1,"south");}
  for(let y=0;y<height;y++){seed(0,y,"west");seed(width-1,y,"east");}
  const yard=reach(width,height,{...graph,occupied:blocked},boundary,false);
  let formal=false;
  function offer(n:number,edge:string,priority:number){
    if(!graph.cells.get(n)?.walkable||graph.reserved.has(n)||graph.occupied.has(n))return;
    if(priority)formal=true;
    const next=wallSpan(width,height,n%width,Math.floor(n/width),edge)!.next;
    if(next!==null&&!yard.has(next))return;
    candidates.push({x:n%width+.5,y:Math.floor(n/width)+.5,edge,score:priority*10+(edge==="south"?1:0)});
  }
  for(const w of ground.walls){
    if(!OPEN.has(w.openingType))continue;
    const {next,index:n,reverse}=wallSpan(width,height,w.x,w.y,w.edge)!;
    const rank=w.openingType==="door"?3:w.openingType==="arch"?2:1;
    if(exterior(next))offer(n,w.edge,rank);
    if(next!==null&&exterior(n))offer(next,reverse,rank);
  }
  // Patios can open directly onto the yard without a wall or door.
  if(!formal)for(const tile of ground.cells){
    for(const edge of FACES){
      const {next,index:n}=wallSpan(width,height,tile.x,tile.y,edge)!;
      if(!exterior(next))continue;
      if(!barriers.has(edgeKey({...tile,edge},width,height)))offer(n,edge,0);
    }
  }
  candidates.sort((a,b)=>b.score-a.score || b.y-a.y || a.x-b.x);
  if(candidates[0]){
    const {x,y,edge}=candidates[0];
    return {x,y,edge};
  }
  if(ground.cells.length)throw new ApiError(409,"Leave a clear path from the street to the entrance.");
  return {x:width*.5+.5,y:height-.5,edge:"south"};
}

function persistGround(db:Database,id:string,floor:Ground,now:number){
  db.prepare("DELETE FROM section_connections WHERE restaurant_id=?").run(id);
  db.prepare("DELETE FROM wall_edges WHERE restaurant_id=?").run(id);
  db.prepare("DELETE FROM floor_cells WHERE restaurant_id=?").run(id);
  const cell=db.prepare("INSERT INTO floor_cells(restaurant_id,grid_x,grid_y,surface_id,room_tag,walkable,updated_at) VALUES (?,?,?,?,?,?,?)");
  const wall=db.prepare("INSERT INTO wall_edges(id,restaurant_id,grid_x,grid_y,edge,wall_style_id,opening_type,rotation,updated_at) VALUES (?,?,?,?,?,?,?,?,?)");
  for(const c of floor.cells)cell.run(id,c.x,c.y,c.surfaceId,c.roomTag,c.walkable,now);
  for(const w of floor.walls)wall.run(w.id,id,w.x,w.y,w.edge,w.wallStyleId,w.openingType,w.rotation,now);
}

function persistExterior(db:Database,id:string,ext:ReturnType<typeof exterior>){
  // Preserve ownership periods on moves and untouched mounts.
  const upsert=db.prepare(`INSERT INTO lot_props(id,restaurant_id,sku,x,z,rotation) VALUES (?,?,?,?,?,?)
    ON CONFLICT(id) DO UPDATE SET sku=excluded.sku,x=excluded.x,z=excluded.z,rotation=excluded.rotation`);
  for(const p of ext.outside)upsert.run(p.id,id,p.sku,p.x,p.z,p.rotation);
  for(const p of lotProps(db,id))if(!ext.outside.some(o=>o.id===p.id))
    db.prepare("DELETE FROM lot_props WHERE restaurant_id=? AND id=?").run(id,p.id);
  const mount=db.prepare(`INSERT INTO parking_mounts(restaurant_id,bay_index,slot,sku) VALUES (?,?,?,?)
    ON CONFLICT(restaurant_id,bay_index,slot) DO UPDATE SET sku=excluded.sku`);
  for(const b of ext.bays)for(const slot of ["space","front","side"] as const)
    if(b[slot])mount.run(id,b.index,slot,b[slot]);
  for(const row of db.prepare("SELECT bay_index,slot FROM parking_mounts WHERE restaurant_id=?").all(id)){
    const b=ext.bays.find(b=>b.index===row.bay_index);
    if(!b?.[row.slot as "space"|"side"|"front"])db.prepare("DELETE FROM parking_mounts WHERE restaurant_id=? AND bay_index=? AND slot=?")
      .run(id,row.bay_index!,row.slot!);
  }
  db.prepare(`INSERT INTO restaurant_plots(restaurant_id,site_json) VALUES (?,?)
    ON CONFLICT(restaurant_id) DO UPDATE SET site_json=excluded.site_json`).run(id,JSON.stringify(ext.lot));
}

// The caller holds the same transaction as equipment purchases, stock and
// ledger changes. Never commit a second transaction for an exterior edit.
export function writeCommercialPlan(db:Database,reg:ContentRegistry,id:string,base:Input,value:unknown,now:number){
  const input=record(value),saved=commercialSite(db,id);
  const ext=exterior(db,id,reg,input),{width,height}=ext.lot;
  const {floors,cost}=normalizeFloors(input.floors,reg,width,height,[base as Ground,...(saved?.upper??[])]);
  const stairs=stairsFor(input.stairs??[],floors.length,width,height);
  const ground=floors[0]!;
  const graph=floorGraph(ground,width,height,0,stairs);
  for(const box of ext.boxes)graph.outdoor(box);
  for(const box of ext.boxes)graph.blockOutdoor(box);
  const entrance=mainDoor(ground,graph,width,height);
  const site:CommercialSite={entrance,upper:floors.slice(1),stairs,bays:ext.bays};
  // Decorations have normal ownership and upkeep, without joining the
  // ground-floor station inventory or granting any equipment capacity.
  const retained=new Set(site.upper.flatMap(f=>f.objects.map(o=>o.id)));
  const old=new Set(saved?.upper.flatMap(f=>f.objects.map(o=>o.id)));
  for(const key of old)if(!retained.has(key))
    db.prepare("UPDATE house_assets SET released_at=? WHERE source='object_instances' AND unit=? AND released_at IS NULL").run(now,key);
  for(const f of site.upper)for(const obj of f.objects)if(!old.has(obj.id))
    db.prepare("INSERT INTO house_assets VALUES(?,'object_instances',?,?,?,NULL)").run(id,obj.id,obj.definitionId,now);
  persistGround(db,id,ground,now);
  persistExterior(db,id,ext);
  db.prepare("UPDATE restaurants SET build_width=?,build_height=? WHERE id=?").run(width,height,id);
  db.prepare(`INSERT INTO commercial_sites(restaurant_id,revision,plan_json) VALUES (?,?,?)
    ON CONFLICT(restaurant_id) DO UPDATE SET revision=excluded.revision,plan_json=excluded.plan_json`)
    .run(id,newId("plan"),JSON.stringify(site));
  return cost+ext.cost+Math.max(0,stairs.length-(saved?.stairs.length??0))*STAIR_PRICE;
}

// Run after all moves, purchases and any automatically supplied terminal.
// Assess the final arrangement so a swap never collides with its old position.
export function checkCommercialPlan(db:Database,id:string,layout:Input,reg:ContentRegistry){
  const site=layout.site as CommercialSite;
  const width=Number(layout.width),height=Number(layout.height);
  const levels=[layout as Ground,...site.upper];
  const people=db.prepare(`SELECT p.position_x x,p.position_y y,p.elevation h FROM shift_presences p
    JOIN service_shifts s ON s.id=p.service_shift_id WHERE s.restaurant_id=? AND p.left_at IS NULL
    AND s.state IN ('crew-call','open','closing')`).all(id) as (Point&{h:number})[];
  for(const p of people){
    if(Math.round(p.h/STOREY)>=levels.length || Math.abs(elevationAt(site.stairs,p.x,p.y,p.h)-p.h)>.001)
      throw new ApiError(409,"Someone is using this level or staircase.");
  }
  let seeds=[Math.floor(site.entrance.x)+Math.floor(site.entrance.y)*width];
  for(let level=0;level<levels.length;level++){
    const floor=levels[level]!;
    const graph=floorGraph(floor,width,height,level,site.stairs);
    const objects=level?site.upper[level-1]!.objects:layout.objects as Fixture[];
    for(const piece of objects)graph.furniture(piece);
    if(!level){
      for(const b of site.bays)graph.outdoor(bayBox(b));
      for(const p of layout.outside as Piece[])graph.outdoor(bounds(reg,p));
      for(const b of site.bays)graph.blockOutdoor(bayBox(b));
      for(const p of layout.outside as Piece[])graph.blockOutdoor(bounds(reg,p));
      for(const o of (layout.lot as ReturnType<typeof property>).obstacles)
        graph.blockOutdoor({x:o.x,z:o.z,w:o.span,d:o.span});
      const entry=mainDoor(floor,graph,width,height);
      if(entry.x!==site.entrance.x||entry.y!==site.entrance.y||entry.edge!==site.entrance.edge)
        throw new ApiError(409,"Leave a clear path from the street to the entrance.");
    }
    if(!level&&floor.cells.length&&graph.occupied.has(seeds[0]!))throw new ApiError(409,"Leave the front entrance clear.");
    const linked=reach(width,height,graph,seeds,level>0);
    for(const p of people){
      if(Math.abs(p.h-level*STOREY)>.001||!fits(width,height,Math.floor(p.x),Math.floor(p.y)))continue;
      const n=Math.floor(p.x)+Math.floor(p.y)*width;
      if(!linked.has(n))throw new ApiError(409,"Keep a clear route out for everyone on the property.");
      for(const w of floor.walls){
        if(OPEN.has(w.openingType))continue;
        const x=w.x+Number(w.edge==="east"),y=w.y+Number(w.edge==="south");
        const along=w.edge==="north"||w.edge==="south";
        const dx=Math.max(x-p.x,p.x-x-Number(along),0),dy=Math.max(y-p.y,p.y-y-Number(!along),0);
        if(dx*dx+dy*dy<.16-1e-6)throw new ApiError(409,"Someone is standing in the path of that wall.");
      }
    }
    if(level)for(const n of graph.cells.keys())if(!linked.has(n)&&!graph.occupied.has(n))
      throw new ApiError(409,"Connect the upstairs rooms to a stair landing.");
    seeds=[];
    for(const flight of site.stairs.filter(s=>s.level===level)){
      const n=index(flight,width);
      if(![0,1,2].some(i=>linked.has(n+7*width+i)))throw new ApiError(409,"Leave a clear route to the stairs.");
      seeds.push(n,n+1,n+2);
    }
  }
  const occupied=db.prepare(`SELECT t.object_id FROM (SELECT party_id,object_id FROM party_tables UNION ALL
    SELECT party_id,object_id FROM party_group_tables WHERE ordinal>0) t JOIN parties p ON p.id=t.party_id
    JOIN service_shifts s ON s.id=p.service_shift_id WHERE s.restaurant_id=? AND s.state IN ('open','closing')
    AND p.departed_at IS NULL AND p.state<>'walked-out'`).all(id);
  if(occupied.length){
    const access=floorAccess({...layout,walkToWork:true},reg.furnitureById);
    if(occupied.some(row=>!access?.interactionPoints[String(row.object_id)]?.length))
      throw new ApiError(409,"Leave a service route to every occupied table.");
  }
}
