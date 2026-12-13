import type {ContentRegistry} from "./content.js";
import {ApiError,type Database} from "./types.js";

// A frame is 1/60 s in both movement.gd and here. The client sends durations
// and input vectors only. World coordinates and solids always come from the host.
export const INPUT_HZ=60;
const MAX_FRAMES=75;
const WALL:Record<string,number>={north:1,east:2,south:4,west:8};
export interface Collision {
  width:number; height:number; speed:number; cells:number[]; boxes:number[][];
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
  for (const o of layout.objects as any[]) {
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
    objects:db.prepare("SELECT grid_x AS x,grid_y AS y,rotation,definition_id AS definitionId FROM object_instances WHERE restaurant_id=?").all(id)
  },content);
}

function allowed(map:Collision,x:number,y:number,nx:number,ny:number) {
  const a=Math.floor(x), b=Math.floor(y), c=Math.floor(nx), d=Math.floor(ny);
  const source=map.cells[b*map.width+a]!, dest=map.cells[d*map.width+c]!;
  if ((dest&16) ||
      (c>a && ((source&2)||(dest&8))) || (c<a && ((source&8)||(dest&2))) ||
      (d>b && ((source&4)||(dest&1))) || (d<b && ((source&1)||(dest&4)))) return false;
  return !map.boxes.some(r=>nx>r[0]! && ny>r[1]! && nx<r[2]! && ny<r[3]!);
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

type Progress={seq:number;remaining:number;at:number};
export class Movement {
  private progress=new Map<string,Progress>();
  constructor(private db:Database,private content:ContentRegistry) {}
  seq(shift:string,id:string){return this.progress.get(shift+":"+id)?.seq??0;}
  leave(shift:string,id:string){this.progress.delete(shift+":"+id);}
  close(shift:string){for(const key of this.progress.keys())if(key.startsWith(shift+":"))this.progress.delete(key);}

  apply(p:any,house:string,payload:Record<string,unknown>,inputAt=Date.now()) {
    const {runs,seq}=payload;
    const key=p.service_shift_id+":"+p.character_id;
    const now=Date.now();
    const prev=this.progress.get(key)??{seq:0,remaining:3,at:Number(p.joined_at)};
    if(!Array.isArray(runs) || !runs.length || runs.length>MAX_FRAMES || typeof seq!=="number" || !Number.isSafeInteger(seq) || seq<1)
      throw new ApiError(400,"Invalid movement segment.");
    if(seq<=prev.seq)return {moveSeq:prev.seq};
    let count=0;
    for(const run of runs) {
      if(!Array.isArray(run) || run.length!==3 || !Number.isFinite(run[0]) || !Number.isFinite(run[1]) ||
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
    for(const [dx,dy,n] of runs) {
      const take=Math.min(n,Math.floor(credit));
      ({x,y}=walk(map,x,y,dx,dy,take));
      credit-=take;
    }
    const [dx,dy]=runs.at(-1);
    this.db.prepare("UPDATE shift_presences SET position_x=?,position_y=?,direction_x=?,direction_y=?,last_seen_at=? WHERE service_shift_id=? AND character_id=? AND left_at IS NULL")
      .run(x,y,dx,dy,now,p.service_shift_id,p.character_id);
    this.progress.set(key,{seq,at,remaining:credit});
    return {moveSeq:seq,x,y};
  }
}
