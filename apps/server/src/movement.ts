import type {ContentRegistry} from "./content.js";
import {ApiError,type Database} from "./types.js";
import {condition,settleVitals,STANDING_RECOVERY,WALKING_RECOVERY,FAST_DRAIN} from "./vitals.js";

// A frame is 1/60 s in both movement.gd and here. The client sends durations
// and input vectors only. World coordinates and solids always come from the host.
export const INPUT_HZ=60;
const MAX_FRAMES=75;
const WALL:Record<string,number>={north:1,east:2,south:4,west:8};
export type Body={id:string,x:number,y:number};
export type Impact={with:string,fall:boolean,force:number,until:number,wet:boolean,
  x:number,y:number,heardUntil:number,dropped?:"tray"|"drink"};
export interface Collision {
  people?:Body[];
  width:number; height:number; speed:number; cells:number[]; boxes:number[][];
}

// Live furniture can move temporarily. The builder keeps the permanent
// positions while admission, navigation and both movement peers use these.
export function servicePositions<T extends {id?:string,x:number,y:number}>(objects:T[],slides:unknown):T[]{
  if(!Array.isArray(slides) || !slides.length)return objects;
  const at=new Map(slides.map(row=>[row.id,row]));
  return objects.map(o=>at.has(o.id)?{...o,...at.get(o.id)}:o);
}

export function collisionMap(layout:Record<string,unknown>,content:ContentRegistry):Collision {
  const width=Number(layout.width), height=Number(layout.height);
  const cells:number[]=Array(width*height).fill(16);
  for (const c of layout.cells as any[]) if (c.walkable) cells[c.y*width+c.x]=0;
  for (const w of layout.walls as any[]) if (!["door","service-door","arch"].includes(w.openingType)) {
    const i=w.y*width+w.x;
    cells[i]=cells[i]! | (WALL[w.edge]??0);
  }
  const boxes:number[][]=[];
  for (const o of servicePositions(layout.objects as any[],layout.tableSlides)) {
    const item=content.furnitureById.get(o.definitionId);
    if (!item) continue;
    const side=o.rotation===90 || o.rotation===270;
    boxes.push([o.x-.2,o.y-.2,o.x+(side?item.height:item.width)+.2,o.y+(side?item.width:item.height)+.2]);
  }
  return {width,height,speed:content.walkCellsPerSecond,cells,boxes};
}

function readMap(db:Database,content:ContentRegistry,id:string) {
  const extent=db.prepare("SELECT build_width AS width, build_height AS height FROM restaurants WHERE id=?").get(id);
  return collisionMap({...extent,
    cells:db.prepare("SELECT grid_x AS x, grid_y AS y,walkable FROM floor_cells WHERE restaurant_id=?").all(id),
    walls:db.prepare("SELECT grid_x AS x,grid_y AS y,edge,opening_type AS openingType FROM wall_edges WHERE restaurant_id=?").all(id),
    tableSlides:db.prepare("SELECT object_id AS id,x,y FROM active_table_slides WHERE restaurant_id=?").all(id),
    objects:db.prepare("SELECT id,grid_x AS x,grid_y AS y,rotation,definition_id AS definitionId FROM object_instances WHERE restaurant_id=?").all(id)
  },content);
}

// Radius 20 cm per actor. A shared spawn or a routing correction can
// overlap two bodies. Always let them separate and slide along each other.
export function contact(map:Collision,x:number,y:number,nx:number,ny:number) {
  return map.people?.find(p=>{
    const d=(p.x-nx)**2+(p.y-ny)**2;
    if(d>=.8**2 || d>=(p.x-x)**2+(p.y-y)**2-1e-9)return false;
    const a=Math.floor(x),b=Math.floor(y),c=Math.floor(p.x),e=Math.floor(p.y);
    const u=map.cells[b*map.width+a]!,v=map.cells[e*map.width+c]!;
    return !((c>a && ((u&2)||(v&8))) || (c<a && ((u&8)||(v&2))) ||
      (e>b && ((u&4)||(v&1))) || (e<b && ((u&1)||(v&4))));
  });
}
function allowed(map:Collision,x:number,y:number,nx:number,ny:number) {
  if(contact(map,x,y,nx,ny))return false;
  const a=Math.floor(x), b=Math.floor(y), c=Math.floor(nx), d=Math.floor(ny);
  const source=map.cells[b*map.width+a]!, dest=map.cells[d*map.width+c]!;
  if ((dest&16) ||
      (c>a && ((source&2)||(dest&8))) || (c<a && ((source&8)||(dest&2))) ||
      (d>b && ((source&4)||(dest&1))) || (d<b && ((source&1)||(dest&4)))) return false;
  // A departing party can restore a table around a player. Permit a
  // step toward an edge from inside it, never a new entry.
  return !map.boxes.some(r=>{
    const depth=(px:number,py:number)=>Math.min(px-r[0]!,py-r[1]!,r[2]!-px,r[3]!-py);
    return depth(nx,ny)>0 && depth(nx,ny)>depth(x,y);
  });
}

// Sliding one axis at a time checks both faces even on diagonal corner cuts.
export function walk(map:Collision,x:number,y:number,dx:number,dy:number,frames:number) {
  const scale=map.speed/INPUT_HZ/Math.max(1,Math.hypot(dx,dy));
  for (let i=0;i<frames;i++) {
    const nx=Math.max(.35,Math.min(map.width-.35,x+dx*scale));
    const ny=Math.max(.35,Math.min(map.height-.35,y+dy*scale));
    if (nx!==x && allowed(map,x,y,nx,y)) x=nx;
    if (ny!==y && allowed(map,x,y,x,ny)) y=ny;
  }
  return {x,y};
}

type Progress={seq:number;remaining:number;at:number;momentum:number;hit?:Impact};
export class Movement {
  private progress=new Map<string,Progress>();
  constructor(private db:Database,private content:ContentRegistry) {}
  seq(shift:string,id:string){return this.progress.get(shift+":"+id)?.seq??0;}
  leave(shift:string,id:string){this.progress.delete(shift+":"+id);}
  close(shift:string){for(const key of this.progress.keys())if(key.startsWith(shift+":"))this.progress.delete(key);}

  recent(shift:string,id:string,now:number){
    const hit=this.progress.get(shift+":"+id)?.hit;
    return hit && hit.until>now?hit:undefined;
  }
  // An 800 ms stumble can end before the next one-second snapshot. Keep
  // the event audible through that snapshot without lengthening the stun.
  audible(shift:string,id:string,now:number){
    const hit=this.progress.get(shift+":"+id)?.hit;
    if(!hit || Math.max(hit.until,hit.heardUntil)<=now)return;
    const {fall,until,x,y,wet,dropped}=hit;
    return {id,fall,until,x,y,wet,...(dropped?{dropped}:{})};
  }
  apply(p:any,house:string,payload:Record<string,unknown>,inputAt=Date.now(),people?:Body[]) {
    const {runs,seq}=payload;
    const key=p.service_shift_id+":"+p.character_id;
    const now=Date.now();
    const prev=this.progress.get(key)??{seq:0,remaining:3,at:Number(p.joined_at),momentum:0};
    if(!Array.isArray(runs) || !runs.length || runs.length>MAX_FRAMES || typeof seq!=="number" || !Number.isSafeInteger(seq) || seq<1)
      throw new ApiError(400,"Invalid movement segment.");
    if(seq<=prev.seq)return {moveSeq:prev.seq};
    let count=0;
    for(const run of runs) {
      if(!Array.isArray(run) || !(run.length===3 || (run.length===4 && typeof run[3]==="boolean")) ||
          !Number.isFinite(run[0]) || !Number.isFinite(run[1]) ||
          Math.abs(run[0])>1 || Math.abs(run[1])>1 || !Number.isInteger(run[2]) || run[2]<1)
        throw new ApiError(400,"Invalid movement input.");
      count+=run[2];
    }
    if(count>MAX_FRAMES || seq-prev.seq!==count)throw new ApiError(409,"Movement sequence out of sync.");
    // A delayed segment and its successor can settle on the same tick.
    // Credit each through its accepted end time, never past the host clock.
    // Replays cannot rewind this cursor, and walls still consume travel.
    const at=Math.max(prev.at,Math.min(inputAt,now));
    let credit=Math.min(MAX_FRAMES,prev.remaining+(at-prev.at)*INPUT_HZ/1000);
    let x=Number(p.position_x), y=Number(p.position_y);
    const map=readMap(this.db,this.content,house);
    if(people)map.people=people;
    const worker=p.kind==="employee";
    const puddles=people && worker?this.db.prepare("SELECT position_x AS x,position_y AS y FROM incidents WHERE service_shift_id=? AND incident_type='spill' AND state='active'").all(p.service_shift_id):[];
    let momentum=at-prev.at>1600?0:prev.momentum,hit:Impact|undefined;
    // The packet ends at "at". Only the gap preceding the accepted frames
    // was spent standing. A delayed packet cannot recover the same time twice.
    const start=at-Math.min(count,Math.floor(credit))*1000/INPUT_HZ;
    const v=worker?condition(this.db,p.service_shift_id,p.character_id,at,start):null;
    const base=map.speed*(v?.speed??1);
    let cost=0,energy=v?.physical??100,frame=0;
    for(const [dx,dy,n,fast] of runs) {
      const take=Math.min(n,Math.floor(credit));
      credit-=take;
      for(let i=0;i<take;i++){
        const end=start+(++frame)*1000/INPUT_HZ;
        if(hit || (prev.hit?.until??0)>at)continue;
        const quick=v && fast && energy>=.1;
        map.speed=base*(quick?1.55:1);
        const next=walk(map,x,y,dx,dy,1);
        const travel=Math.hypot(next.x-x,next.y-y);
        if(quick && (dx || dy)){
          const scale=map.speed/INPUT_HZ/Math.max(1,Math.hypot(dx,dy));
          const body=contact(map,x,y,x+dx*scale,y+dy*scale);
          const wet=puddles.some(q=>Math.hypot(Number(q.x)-x,Number(q.y)-y)<.68);
          const nearWall=(map.cells[Math.floor(y)*map.width+Math.floor(x)]!&15)!==0;
          const approach=body?((body.x-x)*dx+(body.y-y)*dy)/(.8*Math.max(1,Math.hypot(dx,dy))):0;
          const force=Math.min(1,momentum/2)*Math.max(0,approach)+(wet?.76:0)+(nearWall?.16:0);
          if((wet || body) && force>=.52 && momentum>.52 && (prev.hit?.until??-5000)+3000<at){
            const fall=force>=.92 || wet;
            hit={with:body?.id??"floor",force,wet,fall,x,y,until:at+(fall?2100:800),heardUntil:now+1800};
            momentum=0;
            break;
          }
          momentum=travel>0?Math.min(2,momentum+travel):0;
        }else momentum=0;
        if(quick && travel>0){
          const drain=travel*FAST_DRAIN/map.speed;
          cost+=drain;
          energy-=drain;
        }else if(v && energy<100){
          const seconds=Math.min(1/INPUT_HZ,Math.max(0,end-v.bodyAt)/1000);
          energy=Math.min(100,energy+seconds*(travel>0?WALKING_RECOVERY:STANDING_RECOVERY));
        }
        ({x,y}=next);
      }
    }
    if(v){
      const injury=hit?(hit.fall?12:4):0;
      settleVitals(this.db,p.service_shift_id,p.character_id,at,v,energy-injury,cost+injury,hit?3:0);
    }
    const [dx,dy]=runs.at(-1);
    this.db.prepare("UPDATE shift_presences SET position_x=?,position_y=?,direction_x=?,direction_y=?,last_seen_at=? WHERE service_shift_id=? AND character_id=? AND left_at IS NULL")
      .run(x,y,dx,dy,now,p.service_shift_id,p.character_id);
    this.progress.set(key,{seq,at,remaining:credit,momentum,...(hit || prev.hit?{hit:hit??prev.hit}:{})});
    return {moveSeq:seq,x,y,...(hit?{impact:hit}:{})};
  }
}
