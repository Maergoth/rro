import type {ContentRegistry} from "./content.js";
import {floorAccess} from "./floor-visits.js";
import {exteriorDoors} from "./trash-bags.js";
import {stairFootprint} from "./commercial-site-record.js";
import {avoidGroundFixtures,type CommercialGround} from "./commercial-walk.js";

type Point={x:number;y:number};
type Door=Point & {edge:string};
type Room=Point & {width:number;height:number;door:Door};
export type IceMachine=Point & {id:string;width:number;height:number;rotation:number;front:Point[]};
type Wall=Door & {openingType:string};
type Plan=CommercialGround&{
  width:number;height:number;entrance?:Partial<Point>;
  site?:{upper?:unknown[]};
  cells:(Point & {roomTag:string;walkable:number})[];
  objects:(Point & {definitionId:string;rotation:number;rank?:number;level?:number})[];
  walls:Wall[];
};
type Places={walkIn:Room|null;dumpster:Room|null;walls:Wall[];iceMachine:IceMachine|null};
type Access=NonNullable<ReturnType<typeof floorAccess>>;
const edges=["east","south","west","north"] as const;
const sides=[[1,0],[0,1],[-1,0],[0,-1]] as const;
const cache=new Map<string,Places>();
function within(room:Room,x:number,y:number){
  return x>=room.x && y>=room.y && x<room.x+room.width && y<room.y+room.height;
}

export function recoverySpot(layout:Record<string,unknown>,x:number,y:number,elevation=0){
  if(elevation)return null;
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

// The bin sits against the far edge of the pad, facing its service door.
// All positions are half-metre cells. Only the apron in front is reachable.
export function dumpsterTarget(room:Room){
  const {edge}=room.door;
  const dx=Number(edge==="east")-Number(edge==="west"),dy=Number(edge==="south")-Number(edge==="north");
  const [stand]=padBounds(room);
  return {x:room.x+room.width/2+dx*1.244,y:room.y+room.height/2+dy*1.244,dx,dy,stand};
}

export function atDumpster(worker:{position_x:unknown;position_y:unknown;elevation?:unknown},layout:Record<string,unknown>){
  const room=layout.dumpster as Room|undefined;
  if(!room || Number(worker.elevation??0)!==0 || !Number.isFinite(worker.position_x) || !Number.isFinite(worker.position_y))return false;
  const [left,top,right,bottom]=padBounds(room)[0];
  const x=Number(worker.position_x),y=Number(worker.position_y);
  return x>=left && x<=right && y>=top && y<=bottom;
}

function apron(plan:Plan,access:Access){
  if(plan.site){
    const {width,height}=plan;
    const clear=new Uint8Array(width*height).fill(1);
    avoidGroundFixtures(clear,width,plan);
    for(const c of plan.cells)clear[c.y*width+c.x]=0;
    for(const door of exteriorDoors(plan)){
      const {x,y,edge}=door;
      if(!access.reached[access.index(Math.floor(x),Math.floor(y))])continue;
      // Keep the bin against the actual door of an inset or detached
      // building. Never project through another wing or a parking space.
      const left=edge==="east"?x+.5:edge==="west"?x-4.5:Math.max(0,Math.min(width-4,Math.floor(x)-2));
      const top=edge==="south"?y+.5:edge==="north"?y-4.5:Math.max(0,Math.min(height-4,Math.floor(y)-2));
      let possible=true;
      for(let row=top;row<top+4;row++)for(let col=left;col<left+4;col++){
        if(row>=0&&col>=0&&row<height&&col<width&&!clear[row*width+col])possible=false;
      }
      if(possible)return {x:left,y:top,width:4,height:4,door};
    }
    return null;
  }
  const exit=exteriorDoors(plan).find(d=>access.reached[access.index(Math.floor(d.x),Math.floor(d.y))]);
  if(!exit)return null;
  const {x,y,edge}=exit;
  return {
    x:edge==="east"?plan.width:edge==="west"?-4:Math.max(0,Math.min(plan.width-4,x-2)),
    y:edge==="south"?plan.height:edge==="north"?-4:Math.max(0,Math.min(plan.height-4,y-2)),
    width:4,height:4,door:{x,y,edge},
  };
}

// The large plans put cold storage opposite a continuous receiving bank.
// Require that bank as well as the shell dimensions. An earlier plan in an
// active shift must keep its compact walk-in until the kitchen is refitted.
function receivingBay(plan:Plan){
  const {width:w,height:h}=plan;
  const width=w===68 && h===46?12:w===52 && h===38?9:w===40 && h===30?6:0;
  if(!width || !plan.objects.some(o=>o.definitionId==="dry-storage-rack" && o.x===w-6 && !o.y)
    || !plan.objects.some(o=>o.definitionId==="walkin-rack" && o.x===w-9 && !o.y))return;
  return {x:w-width,y:3,width,height:width===12?9:width===9?7:6};
}

// Reserve only unoccupied kitchen tiles. Reject a footprint if enclosing
// it would sever even one existing aisle outside the room.
function cooler(plan:Plan,access:Access):Room|null{
  const {width,height,index,reached,reachable,blocked,room}=access;
  const available=new Set(reachable.filter(n=>room[n]==="kitchen" || room[n]==="storage"));
  if(plan.site)for(const n of stairFootprint(plan,width))available.delete(n);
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
  const bay=receivingBay(plan);
  const sizes:[number,number][]=[[3,3],[3,2],[2,3],[2,2]];
  if(bay)sizes.unshift([bay.width,bay.height]);
  for(const [w,h] of sizes){
    const fixed=w>=5 && bay;
    for(const n of fixed?[index(fixed.x,fixed.y)]:available){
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
        if(fixed && dy!==-1)continue;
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

// Keep the dispenser on its own two half-metre cells. The service side
// needs two open places, for the ice hatch and the bucket tap. Never cover
// another station's controls or turn a through aisle into a dead end.
function dispenser(walls:Wall[],cold:Room|null,access:Access,plan:Plan):IceMachine|null{
  const {width,index,reached,reachable,blocked,room,fixtures,interactionPoints}=access;
  const available=new Set(reachable.filter(n=>(room[n]==="kitchen" || room[n]==="storage") &&
    !(cold && within(cold,n%width,Math.floor(n/width)))));
  if(plan.site)for(const n of stairFootprint(plan,width))available.delete(n);
  const traffic=new Set(Object.values(interactionPoints).flat().map(p=>index(Math.floor(p.x),Math.floor(p.y))));
  for(const w of walls){
    if(!["door","arch","service-door"].includes(w.openingType))continue;
    const offset=sides[edges.indexOf(w.edge as typeof edges[number])];
    available.delete(index(w.x,w.y));
    if(offset)available.delete(index(w.x+offset[0],w.y+offset[1]));
  }
  const service=fixtures.find(f=>f.def.id==="bar-well")??fixtures.find(f=>f.def.id==="service-station");
  const choices:{unit:IceMachine;score:number;a:number;b:number}[]=[];
  for(const a of available){
    if(traffic.has(a))continue;
    const x=a%width,y=Math.floor(a/width);
    for(const [side,[dx,dy]] of sides.entries()){
      const across=side%2,b=index(x+across,y+1-across);
      if(!available.has(b) || traffic.has(b) || (blocked[a]! & (across?1:2)))continue;
      const points=[a,b].map(n=>index(n%width+dx,Math.floor(n/width)+dy));
      if(points.some(n=>!available.has(n)) || (blocked[a]!|blocked[b]!) & (1<<side))continue;
      const rear=1<<((side+2)%4);
      const wall=Number(!!(blocked[a]! & rear))+Number(!!(blocked[b]! & rear));
      const distance=service?Math.hypot(x-service.x,y-service.y):0;
      const clear=points.filter(n=>!traffic.has(n)).length;
      const front=points.map(n=>({x:n%width+.5,y:Math.floor(n/width)+.5}));
      choices.push({a,b,score:wall*12+clear*8-distance,
        unit:{id:"kitchen-ice",x,y,width:1+across,height:2-across,rotation:(side+3)%4*90,front}});
    }
  }
  for(const {unit,a,b} of choices.sort((p,q)=>q.score-p.score)){
    const seen=Uint8Array.from(reached);
    seen[a]=seen[b]=0;
    const start=reachable.find(n=>seen[n])!;
    const queue=[start];
    seen[start]=0;
    for(const n of queue)for(const [side,[dx,dy]] of sides.entries()){
      if(blocked[n]! & (1<<side))continue;
      const next=index(n%width+dx,Math.floor(n/width)+dy);
      if(seen[next]){seen[next]=0;queue.push(next);}
    }
    if(queue.length===reachable.length-2)return unit;
  }
  return null;
}

// Generate once per physical shell. Temporary table slides, occupancy, and
// cosmetic wear never move a cooler around a player mid-shift.
export function recoveryLayout(layout:Record<string,unknown>,content:ContentRegistry){
  const building=layout as Plan;
  const needsIce=building.objects.some(o=>content.furnitureById.get(o.definitionId)?.category==="Kitchen" ||
    o.definitionId==="bar-well" || o.definitionId==="service-station");
  // These built-ins are ground-floor amenities. The aisle checks below
  // compare ground tile counts and must never project upstairs furniture
  // onto the kitchen, or shift the cooler when a dining room is added.
  const plan=building.site?.upper?.length?{...building,objects:building.objects.filter(o=>!o.level),
    site:{...building.site,upper:[],stairs:building.site.stairs.filter(s=>!s.level)}}:building;
  const key=JSON.stringify([plan.width,plan.height,plan.entrance,needsIce,
    plan.site?.stairs,plan.site&&plan.lot?.obstacles,plan.site&&plan.parking,plan.site&&plan.outside,
    plan.cells.map(c=>[c.x,c.y,c.roomTag,c.walkable]),plan.objects.map(o=>[o.definitionId,o.x,o.y,o.rotation,o.rank??1]),
    plan.walls.map(w=>[w.x,w.y,w.edge,w.openingType])]);
  let places=cache.get(key);
  if(!places){
    const access=floorAccess({...plan,tableSlides:[]},content.furnitureById);
    const walkIn=access && cooler(plan,access);
    const dumpster=access && apron(plan,access);
    const walls=walkIn?partitions(plan,walkIn):[];
    const floor={...plan,tableSlides:[],walkToWork:true,walls:plan.walls.concat(walls)};
    const service=needsIce?floorAccess(floor,content.furnitureById):null;
    places={walkIn,dumpster,walls,iceMachine:service && dispenser(floor.walls,walkIn,service,plan)};
    if(cache.size>=128)cache.delete(cache.keys().next().value!);
    cache.set(key,places);
  }
  const bin=places.dumpster;
  // The large north-entry rooms have full-depth shelving on the sides
  // and back. Player collision, NPC routing and interaction all read cells.
  const cold=places.walkIn;
  const cells=cold && cold.width>=5 && cold.height>=5?plan.cells.map(c=>
    within(cold,c.x,c.y) && (c.x===cold.x || c.x===cold.x+cold.width-1 || c.y===cold.y+cold.height-1)
      ?{...c,walkable:0}:c):plan.cells;
  return {walkIn:cold,dumpster:bin && {...bin,target:dumpsterTarget(bin)},iceMachine:places.iceMachine,
    walls:plan.walls.concat(places.walls),cells};
}
