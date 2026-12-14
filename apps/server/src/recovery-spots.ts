import type {ContentRegistry} from "./content.js";
import {floorAccess} from "./floor-visits.js";
import {exteriorDoors} from "./trash-bags.js";

type Point={x:number;y:number};
type Door=Point & {edge:string};
type Room=Point & {width:number;height:number;door:Door};
type Wall=Door & {openingType:string};
type Plan={
  width:number;height:number;entrance?:Partial<Point>;
  cells:(Point & {roomTag:string;walkable:number})[];
  objects:(Point & {definitionId:string;rotation:number})[];
  walls:Wall[];
};
type Places={walkIn:Room|null;dumpster:Room|null;walls:Wall[]};
type Access=NonNullable<ReturnType<typeof floorAccess>>;
const edges=["east","south","west","north"] as const;
const sides=[[1,0],[0,1],[-1,0],[0,-1]] as const;
const cache=new Map<string,Places>();
function within(room:Room,x:number,y:number){
  return x>=room.x && y>=room.y && x<room.x+room.width && y<room.y+room.height;
}

export function recoverySpot(layout:Record<string,unknown>,x:number,y:number){
  const inside=layout.walkIn as Room|undefined;
  if(inside && within(inside,x,y))return "walkIn";
  const outside=layout.dumpster as Room|undefined;
  if(outside && within(outside,x,y))return "dumpster";
  return null;
}

// The usable apron includes a short threshold over the wall line. A
// continuous rectangle across the whole side would allow walking through
// a closed wall beside the service door. The far 1.5 tiles hold the bin.
export type Bounds=[number,number,number,number];
export function padBounds(room:Room):[Bounds,Bounds]{
  const {x,y,width,height,door}=room;
  const {edge}=door;
  const dx=Number(edge==="east")-Number(edge==="west");
  const dy=Number(edge==="south")-Number(edge==="north");
  const cx=door.x+dx*.5,cy=door.y+dy*.5;
  return [[x+.35+Number(dx<0)*1.5,y+.35+Number(dy<0)*1.5,
    x+width-.35-Number(dx>0)*1.5,y+height-.35-Number(dy>0)*1.5],
    [cx-.5,cy-.5,cx+.5,cy+.5]];
}

function apron(plan:Plan,access:Access){
  const exit=exteriorDoors(plan).find(d=>access.reached[access.index(Math.floor(d.x),Math.floor(d.y))]);
  if(!exit)return null;
  const {x,y,edge}=exit;
  return {
    x:edge==="east"?plan.width:edge==="west"?-4:Math.max(0,Math.min(plan.width-4,x-2)),
    y:edge==="south"?plan.height:edge==="north"?-4:Math.max(0,Math.min(plan.height-4,y-2)),
    width:4,height:4,door:{x,y,edge},
  };
}

// Reserve a compact walk-in on unoccupied kitchen tiles. Reject a footprint
// if enclosing it would sever even one existing aisle outside the room.
function cooler(plan:Plan,access:Access):Room|null{
  const {width,height,index,reached,reachable,blocked,room}=access;
  const available=new Set(reachable.filter(n=>room[n]==="kitchen" || room[n]==="storage"));
  const receiving=apron(plan,access)?.door;
  const racks=access.fixtures.filter(o=>o.def.id==="dry-storage-rack");
  for(const w of plan.walls){
    const side=edges.indexOf(w.edge as typeof edges[number]);
    const offset=sides[side];
    if(!offset)continue;
    const other=index(w.x+offset[0],w.y+offset[1]);
    if(w.openingType==="solid")continue;
    available.delete(index(w.x,w.y));
    available.delete(other);
  }
  const candidates:(Room & {score:number})[]=[];
  for(const [w,h] of [[3,3],[3,2],[2,3],[2,2]] as const){
    for(const n of available){
      const x=n%width,y=Math.floor(n/width);
      if(x+w>width || y+h>height)continue;
      let free=true;
      for(let py=y;py<y+h;py++)for(let px=x;px<x+w;px++){
        const tile=index(px,py);
        if(!available.has(tile) || (px+1<x+w && blocked[tile]!&1) || (py+1<y+h && blocked[tile]!&2))free=false;
      }
      if(!free)continue;
      const border=Number(x===0 || x+w===width)+Number(y===0 || y+h===height);
      const byRack=racks.some(o=>o.y===y && (x+w===o.x || x===o.x+o.w)
        || o.x===x && (y+h===o.y || y===o.y+o.h));
      let neighbors=0;
      for(let i=0;i<w;i++)neighbors+=Number(!!reached[index(x+i,y-1)])+Number(!!reached[index(x+i,y+h)]);
      for(let j=0;j<h;j++)neighbors+=Number(!!reached[index(x-1,y+j)])+Number(!!reached[index(x+w,y+j)]);
      // Prefer storage at the back, with a clear approach in front.
      for(const [side,[dx,dy]] of sides.entries()){
        const px=x+(dx===1?w-1:dx<0?0:Math.floor(w/2));
        const py=y+(dy===1?h-1:dy<0?0:Math.floor(h/2));
        if(!available.has(index(px+dx,py+dy)) || blocked[index(px,py)]! & (1<<side))continue;
        const clear=Number(!!reached[index(px+2*dx,py+2*dy)]);
        const loadingDistance=receiving?Math.hypot(receiving.x-px-.5-dx,receiving.y-py-.5-dy):0;
        const score=border*13+neighbors+clear*3-5*loadingDistance+(byRack?8:0);
        candidates.push({x,y,width:w,height:h,score,door:{x:px+.5,y:py+.5,edge:edges[side]!}});
      }
    }
    candidates.sort((a,b)=>b.score-a.score || b.x-a.x);
    for(const candidate of candidates){
      const {x,y,width:w,height:h,door}=candidate;
      const seen=Uint8Array.from(reached);
      for(let py=y;py<y+h;py++)for(let px=x;px<x+w;px++)seen[index(px,py)]=0;
      const start=reachable.find(n=>seen[n]);
      if(start===undefined)continue;
      const queue=[start];
      seen[start]=0;
      for(const n of queue)for(const [side,[dx,dy]] of sides.entries()){
        if(blocked[n]! & (1<<side))continue;
        const next=index(n%width+dx,Math.floor(n/width)+dy);
        if(seen[next]){seen[next]=0;queue.push(next);}
      }
      if(queue.length===reachable.length-w*h)return {x,y,width:w,height:h,door};
    }
    candidates.length=0;
  }
  return null;
}

function partitions(plan:Plan,cold:Room){
  const walls:Wall[]=[];
  const {x,y,width,height,door}=cold;
  for(let py=y;py<y+height;py++)for(let px=x;px<x+width;px++){
    for(const [side,[dx,dy]] of sides.entries()){
      const nx=px+dx,ny=py+dy,edge=edges[side]!;
      if(within(cold,nx,ny) || nx<0 || ny<0 || nx>=plan.width || ny>=plan.height)continue;
      if(plan.walls.some(w=>w.x===px && w.y===py && w.edge===edge ||
        w.x===nx && w.y===ny && w.edge===edges[(side+2)%4]))continue;
      const through=door.x===px+.5 && door.y===py+.5 && door.edge===edge;
      walls.push({x:px,y:py,edge,openingType:through?"service-door":"solid",
        walkIn:true,wallStyleId:"subway-tile",rotation:(side+1)%4*90,id:"walk-in/"+px+"/"+py+"/"+edge} as Wall);
    }
  }
  return walls;
}

// Generate once per physical shell. Temporary table slides, occupancy, and
// cosmetic wear never move a cooler around a player mid-shift.
export function recoveryLayout(layout:Record<string,unknown>,content:ContentRegistry){
  const plan=layout as Plan;
  const key=JSON.stringify([plan.width,plan.height,plan.entrance,
    plan.cells.map(c=>[c.x,c.y,c.roomTag,c.walkable]),plan.objects.map(o=>[o.definitionId,o.x,o.y,o.rotation]),
    plan.walls.map(w=>[w.x,w.y,w.edge,w.openingType])]);
  let places=cache.get(key);
  if(!places){
    const access=floorAccess({...layout,tableSlides:[]},content.furnitureById);
    const walkIn=access && cooler(plan,access);
    const dumpster=access && apron(plan,access);
    places={walkIn,dumpster,walls:walkIn?partitions(plan,walkIn):[]};
    if(cache.size>=128)cache.delete(cache.keys().next().value!);
    cache.set(key,places);
  }
  return {walkIn:places.walkIn,dumpster:places.dumpster,walls:plan.walls.concat(places.walls)};
}
