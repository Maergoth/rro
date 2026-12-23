import {furnitureById as catalog,homeFloors,readHomePlan,type HomeLayout} from "./home-layout.js";
import {chunkSize,location,width,depth} from "./district-lots.js";
import type {Database} from "./types.js";

const sides=["north","east","south","west"];

// Additional ground-floor entrances use the same side and tile numbering
// as windows. The fixed front door is implicit, including on legacy plans.
export function exteriorDoor(plan:HomeLayout,wall:HomeLayout["walls"][number]){
  if(wall.openingType!=="door")return;
  const {x,y,edge}=wall;
  if(edge==="north"&&y===0)return [0,x] as const;
  if(edge==="east"&&x===plan.width-1)return [1,y] as const;
  if(edge==="south"&&y===plan.height-1&&x!==Math.floor(plan.width/2))return [2,x] as const;
  if(edge==="west"&&x===0)return [3,y] as const;
}

// The four elevations are public. Only residents and people with access see
// through the glass. Never include owner IDs, saved item IDs or occupancy.
export function homeSnapshot(plan:HomeLayout,inside:boolean) {
  const {width,height}=plan;
  const doors:number[][]=[[],[],[],[]];
  const levels=homeFloors(plan).map((level,index)=>{
    const windows:number[][]=[[],[],[],[]];
    const runs:number[][]=[];
    if(level.buildSite){
      // Only four thin strips matter for public gaps, even in a tower
      // with thousands of interior partitions.
      const built=[new Uint8Array(width),new Uint8Array(height),new Uint8Array(width),new Uint8Array(height)];
      for(const w of level.walls){
        if(w.edge==="north"&&w.y===0)built[0]![w.x]=1;
        if(w.edge==="east"&&w.x===width-1)built[1]![w.y]=1;
        if(w.edge==="south"&&w.y===height-1)built[2]![w.x]=1;
        if(w.edge==="west"&&w.x===0)built[3]![w.y]=1;
      }
      for(let side=0;side<4;side++){
        for(let i=0;i<(side%2?height:width);i++){
          if(built[side]![i])continue;
          const last=runs.at(-1);
          if(last&&last[0]===side&&last[1]! + last[2]! === i)last[2]=last[2]!+1;
          else runs.push([side,i,1]);
        }
      }
    }
    const elevation={windows,...(runs.length?{gaps:runs}:{})};
    const walls:[number,number,number,number,string?][]=[];
    const paint:[number,number,number,string][]=[];
    const addWall=(x:number,y:number,dx:number,dy:number,style:string)=>{
      walls.push(style==="painted-plaster"?[x,y,dx,dy]:[x,y,dx,dy,style]);
    };
    for(const w of level.walls){
      if(w.openingType==="window"){
        const side=sides.indexOf(w.edge);
        windows[side]!.push(side%2?w.y:w.x);
      }else if(index===0&&w.openingType==="door"){
        const door=exteriorDoor(plan,w);
        if(door)doors[door[0]]!.push(door[1]);
      }else if(inside&&w.openingType==="solid"){
        if(w.edge==="east"&&w.x+1<width)addWall(w.x+1,w.y,0,1,w.wallStyleId);
        if(w.edge==="south"&&w.y+1<height)addWall(w.x,w.y+1,1,0,w.wallStyleId);
      }
      if(inside&&w.wallStyleId!=="painted-plaster"){
        const side=sides.indexOf(w.edge);
        if([w.y,width-1-w.x,height-1-w.y,w.x][side]===0)paint.push([side,side%2?w.y:w.x,1,w.wallStyleId]);
      }
    }
    for(const edge of windows)edge.sort((a,b)=>a-b);
    if(!inside)return elevation;
    // Encode contiguous stripes, including non-default bathroom and kitchen finishes.
    const stripes:Array<[number,number,number,string]>=[];
    for(const {x,y,surfaceId:finish,unfinished} of level.cells){
      const surfaceId=unfinished?(index?"site-slab":"site-earth"):finish;
      const last=stripes.at(-1);
      if(last&&last[1]===y&&last[0]+last[2]===x&&last[3]===surfaceId)last[2]++;
      else stripes.push([x,y,1,surfaceId]);
    }
    const pieces=level.objects.map(({x,y,rotation,definitionId})=>{
      const def=catalog.get(definitionId)!;
      const w=rotation%180?def.height:def.width,h=rotation%180?def.width:def.height;
      const piece=[definitionId,x+w/2,y+h/2,rotation,def.width,def.height];
      // The street renderer maps this category to the same room mesh family.
      // Legacy pieces keep their six fields, including in mixed rooms.
      if(def.family){
        piece.push(def.category);
        if(def.collection)piece.push(def.collection);
      }
      return piece;
    });
    // A window needs the stair opening, interior finishes and switched
    // surfaces for the same light layout. Never transmit live switch state.
    const lining:typeof paint=[];
    for(const row of paint.sort((a,b)=>a[0]-b[0]||a[1]-b[1])){
      const prev=lining.at(-1);
      if(prev&&prev[0]===row[0]&&prev[1]+prev[2]===row[1]&&prev[3]===row[3])prev[2]++;
      else lining.push(row);
    }
    const controls=[...new Set(level.switches?.map(s=>s.y*width+s.x))];
    return {...elevation,walls,stripes,pieces,...(plan.stairs?{steps:[plan.stairs.x,plan.stairs.y]}:{}),
      ...(lining.length?{lining}:{}),...(controls.length?{controls}:{})};
  });
  for(const edge of doors)edge.sort((a,b)=>a-b);
  return {width,height,levels,...(plan.buildSite?{buildSite:true}:{}),...(doors.some(edge=>edge.length)?{doors}:{})};
}

// Keep the address directory small. The same nearby blocks that have a
// facade get the actual yard, with runs of identical paving sent once.
function streetYard(raw:string){
  const {cells,...design}=JSON.parse(raw) as {cells:{x:number,y:number,surfaceId:string}[],objects:unknown[]};
  const paving:[number,number,number,string][]=[];
  for(const {x,y,surfaceId} of cells.sort((a,b)=>a.y-b.y||a.x-b.x)){
    const last=paving.at(-1);
    if(last&&last[1]===y&&last[0]+last[2]===x&&last[3]===surfaceId)last[2]++;
    else paving.push([x,y,1,surfaceId]);
  }
  return {...design,paving};
}
type Snapshot=ReturnType<typeof homeSnapshot>&{exterior?:ReturnType<typeof streetYard>};
type Cached={version:number;outside?:Snapshot;inside?:Snapshot;garden?:number;exterior?:ReturnType<typeof streetYard>};
const caches=new WeakMap<Database,Map<string,Cached>>();

// Project at most the same neighbourhood as the returned street chunks.
// Key by the lease's site and committed revision. Cache hits skip the large
// layout column entirely. No periodic refresh, home instance or schema change.
export function nearbyFrontages(db:Database,region:string,visitor:string,now:number,center:{x:number;z:number}) {
  const cache=caches.get(db)??new Map<string,Cached>();
  caches.set(db,cache);
  const result:Record<string,Snapshot>={};
  const cx=Math.floor(Math.min(center.x,width-1)/chunkSize),cz=Math.floor(Math.min(center.z,depth-1)/chunkSize);
  const columns=width/20,span=chunkSize/20;
  const sites=db.prepare(`SELECT s.site_id, s.lot, h.version, f.version AS garden, s.character_id=? OR a.visitor_id IS NOT NULL AS allowed
    FROM residential_sites s JOIN player_housing h ON h.character_id=s.character_id
    LEFT JOIN property_exteriors f ON f.home_id=s.site_id
    LEFT JOIN home_access a ON a.owner_id=s.character_id AND a.visitor_id=? AND (a.invite_until IS NULL OR a.invite_until>?)
    WHERE s.region_id=? AND s.lot BETWEEN ? AND ? AND (s.lot % ?) BETWEEN ? AND ?`).all(visitor,visitor,now,region,
      (cz-1)*span*columns,(cz+2)*span*columns-1,columns,(cx-1)*span,(cx+2)*span-1);
  const read=db.prepare(`SELECT h.layout_json,h.tenure FROM residential_sites s
    JOIN player_housing h ON h.character_id=s.character_id WHERE s.site_id=?`);
  const garden=db.prepare("SELECT design FROM property_exteriors WHERE home_id=?");
  for(const row of sites){
    const p=location(Number(row.lot));
    if(Math.abs(Math.floor(p.x/chunkSize)-cx)>1||Math.abs(Math.floor(p.z/chunkSize)-cz)>1)continue;
    const site=String(row.site_id),version=Number(row.version);
    let cached=cache.get(site);
    if(!cached||cached.version!==version){
      cached={version};
      if(cache.size>=192)cache.delete(cache.keys().next().value!);
      cache.set(site,cached);
    }
    const access=row.allowed?"inside":"outside";
    if(!cached[access]){
      const home=read.get(site)!;
      cached[access]=homeSnapshot(readHomePlan(String(home.layout_json),home.tenure),!!row.allowed);
    }
    if(row.garden&&cached.garden!==row.garden){
      cached.garden=Number(row.garden);
      cached.exterior=streetYard(String(garden.get(site)!.design));
    }
    result[site]=row.garden?{...cached[access]!,exterior:cached.exterior!}:cached[access]!;
  }
  return result;
}
