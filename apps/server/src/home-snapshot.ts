import {furnitureById as catalog,homeFloors,readHomePlan,type HomeLayout} from "./home-layout.js";
import {chunkSize,isApartment,location,width,depth} from "./district-lots.js";
import type {Database} from "./types.js";

const sides=["north","east","south","west"];

// Older flats opened at street level and could have side doors. Keep their
// finish and sightlines, but only the original door leads to the landing.
// Normalize on read, including the plan used to price the next ordinary save.
export function readResidencePlan(json:string,tenure:unknown,model:unknown,area:unknown){
  const plan=readHomePlan(json,tenure);
  if(!plan.buildSite&&isApartment(model,area))
    for(const wall of plan.walls)if(exteriorDoor(plan,wall))wall.openingType="window";
  return plan;
}

// Additional ground-floor entrances use the same side and tile numbering
// as windows. The fixed front door is implicit, including on legacy plans.
export function exteriorDoor(plan:HomeLayout,wall:HomeLayout["walls"][number]){
  if(wall.openingType!=="door")return;
  const {x,y,edge}=wall;
  if(edge==="north"&&y===0)return [0,x] as const;
  if(edge==="east"&&x===plan.width-1)return [1,y] as const;
  if(edge==="south"&&y===plan.height-1&&(plan.sparse||x!==Math.floor(plan.width/2)))return [2,x] as const;
  if(edge==="west"&&x===0)return [3,y] as const;
}

// Walk from the lot boundary through missing walls. A door, its glazing
// and a garage opening all belong to the building even while open. The
// exterior carries only exposed panels and merged roof rectangles.
function envelope(level:ReturnType<typeof homeFloors>[number]){
  const {width,height}=level,stride=width*2+1;
  const edges=new Uint8Array(stride*(height*2+1)),yard=new Uint8Array(width*height);
  const stack:number[]=[];
  const center=(x:number,y:number)=>(2*y+1)*stride+2*x+1;
  const offset:Record<string,number>={north:-stride,east:1,south:stride,west:-1};
  for(const w of level.walls)edges[center(w.x,w.y)+offset[w.edge]!]=1;
  if(level.garage){
    const {x,y,width:span=8}=level.garage;
    for(let i=0;i<span;i++)edges[center(x+i,y)-stride]=1;
  }
  function enter(cell:number,edge:number){
    if(!edges[edge]&&!yard[cell]){yard[cell]=1;stack.push(cell);}
  }
  for(let x=0;x<width;x++){
    enter(x,center(x,0)-stride);
    enter(width*(height-1)+x,center(x,height-1)+stride);
  }
  for(let y=0;y<height;y++){
    enter(y*width,center(0,y)-1);
    enter((y+1)*width-1,center(width-1,y)+1);
  }
  while(stack.length){
    const i=stack.pop()!,x=i%width,y=Math.floor(i/width),c=center(x,y);
    if(x>0)enter(i-1,c-1);
    if(x<width-1)enter(i+1,c+1);
    if(y>0)enter(i-width,c-stride);
    if(y<height-1)enter(i+width,c+stride);
  }
  type Strip=[number,number,number,number];
  const cover:Strip[]=[],last=new Map<number,Strip>();
  for(let y=0;y<height;y++){
    let x=0;
    while(x<width){
      if(yard[y*width+x]){x++;continue;}
      const left=x++;
      while(x<width&&!yard[y*width+x])x++;
      const prev=last.get(left);
      if(prev&&prev[2]===x-left&&prev[1]+prev[3]===y)prev[3]++;
      else{
        const rect:Strip=[left,y,x-left,1];
        cover.push(rect);
        last.set(left,rect);
      }
    }
  }
  return {cover,yard,exposed:(wall:HomeLayout["walls"][number])=>{
    const cell=wall.y*width+wall.x;
    return yard[cell]||yard[cell+(wall.edge==="south"?width:1)];
  }};
}

// For doors inset from the surveyed boundary the negative index identifies
// the occupied-side tile. Resolve both sides against the actual saved walls
// and flood fill. A partition between rooms can never be a street entrance.
export function insetDoor(plan:HomeLayout,side:unknown,index:unknown){
  if(!plan.buildSite||typeof index!=="number"||!Number.isInteger(index)||index>=0||
     typeof side!=="number"||!Number.isInteger(side)||side<0||side>3)return;
  const {width,height}=plan,cell=-1-index;
  if(cell>=width*height)return;
  const x=cell%width,y=Math.floor(cell/width);
  const nx=x+Number(side===1)-Number(side===3),ny=y+Number(side===2)-Number(side===0);
  if(nx<0||ny<0||nx>=width||ny>=height)return;
  const edge=side%2?"east":"south";
  if(!plan.walls.some(w=>w.openingType==="door"&&w.edge===edge&&w.x===Math.min(x,nx)&&w.y===Math.min(y,ny)))return;
  const {yard}=envelope(plan);
  if(!yard[cell]&&yard[ny*width+nx])return {x,y,yard};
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
    // A house may be entirely inset from the deed. Public geometry needs
    // its silhouette and openings, never the furnishings or wall finishes.
    const shell:Array<[number,number,number,number,string]>=[];
    const inset=runs.length?envelope(level):undefined;
    if(inset){
      const panels=level.walls.filter(w=>(w.edge==="east"&&w.x<width-1||w.edge==="south"&&w.y<height-1)&&inset.exposed(w));
      panels.sort((a,b)=>a.edge.localeCompare(b.edge)||(a.edge==="east"?a.x-b.x||a.y-b.y:a.y-b.y||a.x-b.x));
      for(const w of panels){
        const dx=Number(w.edge==="south"),dy=1-dx,x=w.x+dy,y=w.y+dx;
        const prev=shell.at(-1);
        if(prev&&prev[4]===w.openingType&&prev[0]+prev[2]===x&&prev[1]+prev[3]===y&&!!prev[2]===!!dx){
          prev[2]+=dx;prev[3]+=dy;
        }else shell.push([x,y,dx,dy,w.openingType]);
      }
    }
    const elevation={windows,...(runs.length?{gaps:runs}:{}),...(shell.length?{shell}:{}),
      ...(inset?.cover.length?{cover:inset.cover}:{})};
    const walls:[number,number,number,number,string?][]=[];
    const paint:[number,number,number,string][]=[];
    const addWall=(x:number,y:number,dx:number,dy:number,style:string)=>{
      walls.push(style==="painted-plaster"?[x,y,dx,dy]:[x,y,dx,dy,style]);
    };
    for(const w of level.walls){
      if(w.openingType==="window"){
        const side=sides.indexOf(w.edge);
        if([w.y,width-1-w.x,height-1-w.y,w.x][side]===0)windows[side]!.push(side%2?w.y:w.x);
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
  return {width,height,levels,...(plan.buildSite?{buildSite:true}:{}),...(plan.garage?{garage:plan.garage}:{}),...(doors.some(edge=>edge.length)?{doors}:{})};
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
  const read=db.prepare(`SELECT h.layout_json,h.tenure,h.listing_id,s.area FROM residential_sites s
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
      cached[access]=homeSnapshot(readResidencePlan(String(home.layout_json),home.tenure,home.listing_id,home.area),!!row.allowed);
    }
    if(row.garden&&cached.garden!==row.garden){
      cached.garden=Number(row.garden);
      cached.exterior=streetYard(String(garden.get(site)!.design));
    }
    result[site]=row.garden?{...cached[access]!,exterior:cached.exterior!}:cached[access]!;
  }
  return result;
}
