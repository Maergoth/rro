import type {ContentRegistry} from "./content.js";
import {activeDishMachine} from "./dish-machine.js";
import {stairLanes,STOREY,type Flight} from "./commercial-walk.js";
import {floorAccess} from "./floor-visits.js";
import type {Database,Snapshot} from "./types.js";

const cans=["sink","prep","pass"] as const;
const directions=[[1,0],[0,1],[-1,0],[0,-1]] as const;
type Can=typeof cans[number];
type Bin={id:Can;x:number;y:number;elevation?:number;bagX?:number;bagY?:number};

// A full can can overflow. Never lose waste to a capacity clamp or move it
// to a different station just because somebody opened the floor view.
export function addWaste(db:Database,shiftId:string,n:number,destination?:Can){
  if(!Number.isSafeInteger(n) || n<=0)return;
  const added={sink:0,prep:0,pass:0};
  for(let i=0;i<n;i++)added[destination??cans[Math.floor(Math.random()*cans.length)]!]++;
  db.prepare(`INSERT INTO shift_trash_cans(shift_id,can,count)
    VALUES (?,'sink',?),(?,'prep',?),(?,'pass',?)
    ON CONFLICT(shift_id,can) DO UPDATE SET count=count+excluded.count`)
    .run(shiftId,added.sink,shiftId,added.prep,shiftId,added.pass);
}

export function emptyCan(db:Database,shiftId:string,id:string){
  return Number(db.prepare("DELETE FROM shift_trash_cans WHERE shift_id=? AND can=? RETURNING count")
    .get(shiftId,id)?.count??0);
}

export function trashCounts(db:Database,shiftId:string){
  const totals={sink:0,prep:0,pass:0};
  for(const row of db.prepare("SELECT can,count FROM shift_trash_cans WHERE shift_id=?").all(shiftId))
    totals[row.can as Can]=Number(row.count);
  return totals;
}

function placeCans(layout:Snapshot["layout"],registry:ContentRegistry){
  const access=floorAccess({...layout,walkToWork:true},registry.furnitureById);
  if(!access)return [];
  const {width,room,reachable,index,blocked,fixtures}=access;
  const pit=activeDishMachine(layout.objects as {id:string;definitionId:string;state?:string;wear?:number}[]);
  const stations={
    sink:pit && fixtures.find(o=>o.id===pit.id),
    prep:fixtures.find(o=>o.def.id==="prep" || o.def.id==="prep-table-refrigerated" || o.def.id.endsWith("-prep-counter")),
    pass:fixtures.find(o=>o.def.id==="pass" || o.def.id==="expo-pass-heated" || o.def.id.endsWith("-expo-pass")),
  };
  const dock=layout.janitorDock as {x:number;y:number}|null;
  const site=layout.site as {stairs?:Flight[];upper?:{walls:unknown}[]}|undefined;
  const lanes=stairLanes(site?.stairs??[],width,access.height);
  const doors=new Set(lanes.keys());
  const level=(n:number)=>Math.floor(n/(width*access.height));
  const row=(n:number)=>Math.floor(n/width)%access.height;
  // Keep both sides of an opening clear even on one-sided wall records.
  const offsets:Record<string,[number,number]>={north:[0,-1],south:[0,1],west:[-1,0],east:[1,0]};
  for(const [storey,layer] of [layout,...(site?.upper??[])].entries())for(const w of layer.walls as {x:number;y:number;edge:string;openingType:string}[]){
    if(!["door","arch","service-door"].includes(w.openingType))continue;
    const [dx,dy]=offsets[w.edge]!;
    doors.add(index(w.x,w.y,storey));
    doors.add(index(w.x+dx,w.y+dy,storey));
  }
  const cold=layout.walkIn as {x:number;y:number;width:number;height:number}|null;
  const floor=new Set(reachable.filter(n=>!doors.has(n) && !["restroom","janitor"].includes(room[n]!)
    && !(cold && !level(n) && n%width>=cold.x && n%width<cold.x+cold.width && Math.floor(n/width)>=cold.y && Math.floor(n/width)<cold.y+cold.height)
    && !(dock && !level(n) && Math.abs(n%width+.5-dock.x)<1 && Math.abs(Math.floor(n/width)+.5-dock.y)<1)));
  const kitchen=(n:number)=>room[n]==="kitchen" || room[n]==="storage";
  const x=(n:number)=>n%width+.5,y=(n:number)=>row(n)+.5;
  // Keep the aisle between facing prep and cooking stations open. A tied
  // bag needs space alongside its can, preferably on the same quiet edge.
  const traffic=new Set<number>();
  for(const f of fixtures){
    if(!(f.def.burners || f===stations.prep || f===stations.pass || f===stations.sink ||
      f.def.id==="three-comp-sink" || f.def.id==="dry-storage-rack"))continue;
    if(f.w>f.h){
      for(let i=0;i<f.w;i++)for(const j of [-1,f.h])traffic.add(index(f.x+i,f.y+j,f.level));
    }else{
      for(let j=0;j<f.h;j++)for(const i of [-1,f.w])traffic.add(index(f.x+i,f.y+j,f.level));
    }
  }
  const obtrusion=(n:number)=>(traffic.has(n)?10:0)+(blocked[n]?0:2);
  const adjacent=(n:number)=>{
    let target=-1;
    for(const [side,[dx,dy]] of directions.entries()){
      const next=index(n%width+dx,row(n)+dy,level(n));
      if(!(blocked[n]! & (1<<side)) && floor.has(next) && kitchen(n)===kitchen(next)
        && (target<0 || obtrusion(next)<obtrusion(target)))target=next;
    }
    return target;
  };
  const result:Bin[]=[];
  // Never cut the only path to a station, a door or another section.
  const open=new Set(reachable);
  const keepsAislesConnected=(removed:number)=>{
    const start=reachable.find(n=>n!==removed && open.has(n));
    if(start===undefined)return false;
    const seen=new Set([start]);
    for(const n of seen){
      const landing=lanes.get(n);
      if(landing!==undefined && open.has(landing))seen.add(landing);
      for(const [side,[dx,dy]] of directions.entries()){
        const next=index(n%width+dx,row(n)+dy,level(n));
        if(next!==removed && !(blocked[n]! & (1<<side)) && open.has(next))seen.add(next);
      }
    }
    return seen.size===open.size-1;
  };
  for(const points of Object.values(access.interactionPoints)){
    for(const p of points)floor.delete(index(Math.floor(p.x),Math.floor(p.y),(p.elevation??0)/STOREY));
  }
  for(const id of cans){
    const station=stations[id];
    const cx=station?station.x+station.w/2:width*.75;
    const cy=station?station.y+station.h/2:access.height*(1+cans.indexOf(id))/4;
    const candidates:{n:number,score:number}[]=[];
    for(const n of floor){
      if(level(n)!==(station?.level??0))continue;
      // Keep the long working face of the counter clear by preferring the
      // short ends. Unmarked custom shells may have no kitchen tags yet.
      const dx=Math.abs(x(n)-cx),dy=Math.abs(y(n)-cy);
      const end=station && (station.w>station.h?dx>station.w/2:dy>station.h/2);
      const bag=adjacent(n);
      const score=dx*dx+dy*dy+(end?0:4)+(kitchen(n)?0:width*width+access.height**2)
        +obtrusion(n)+(bag<0?5:obtrusion(bag)*.25);
      candidates.push({n,score});
    }
    // Use the generic cleanup task on a shell too small for all three.
    // Returning a partial set would strand the missing station's waste.
    const chosen=candidates.sort((a,b)=>a.score-b.score).find(c=>keepsAislesConnected(c.n))?.n;
    if(chosen===undefined)return [];
    open.delete(chosen);
    floor.delete(chosen);
    result.push({id,...access.point(chosen)});
  }
  // Reserve bag positions only after every can has a place. A cramped
  // station can leave the bag on its lid instead of clipping a counter.
  for(const bin of result){
    const next=adjacent(index(Math.floor(bin.x),Math.floor(bin.y),(bin.elevation??0)/STOREY));
    if(next>=0){
      bin.bagX=x(next);
      bin.bagY=y(next);
      floor.delete(next);
    }
  }
  return result;
}

// Keep the last few physical floor plans, never actors or shift counters.
// Furniture slides and a change of active machine affect the usable aisles.
const rooms=new WeakMap<ContentRegistry,Map<string,Bin[]>>();
const staticTiles=new WeakMap<object,string>();
function tileKey(layout:Snapshot["layout"]){
  const cells=layout.cells as {x:number;y:number;roomTag:string;walkable:number}[];
  const known=staticTiles.get(cells);
  if(known)return known;
  const width=Number(layout.width);
  const tiles=new Uint8Array(width*Number(layout.height));
  for(const cell of cells){
    if(!cell.walkable)continue;
    const tag=cell.roomTag;
    tiles[cell.y*width+cell.x]=tag==="kitchen" || tag==="storage"?1:tag==="restroom" || tag==="janitor"?2:3;
  }
  const result=tiles.join("");
  if(Object.isFrozen(cells))staticTiles.set(cells,result);
  return result;
}
export function canPositions(layout:Snapshot["layout"],registry:ContentRegistry){
  let cache=rooms.get(registry);
  if(!cache){cache=new Map();rooms.set(registry,cache);}
  const objects=layout.objects as {id:string;definitionId:string;x:number;y:number;rotation:number;level?:number;state:string;wear:number}[];
  // Floor textures, wall finishes and per-object wear don't affect usable
  // tiles. Key only the distinctions used by the placement search.
  const walls=layout.walls as {x:number;y:number;edge:string;openingType:string}[];
  const key=JSON.stringify([layout.width,layout.height,layout.entrance,layout.janitorDock,layout.iceMachine,
    layout.site,layout.site?layout.outside:undefined,layout.site?layout.parking:undefined,tileKey(layout),walls.map(w=>[w.x,w.y,w.edge,w.openingType]),layout.tableSlides,activeDishMachine(objects)?.id,
    objects.map(o=>[o.id,o.definitionId,o.x,o.y,o.rotation,o.level,(o as {rank?:number}).rank])]);
  const found=cache.get(key);
  if(found)return found;
  const bins=placeCans(layout,registry);
  if(cache.size>=32)cache.delete(cache.keys().next().value!);
  cache.set(key,bins);
  return bins;
}

export function trashCans(db:Database,shiftId:string,layout:Snapshot["layout"],registry:ContentRegistry){
  const counts=trashCounts(db,shiftId);
  return canPositions(layout,registry).map(bin=>({...bin,count:counts[bin.id],capacity:12}));
}
