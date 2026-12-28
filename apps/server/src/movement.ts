import {prepareOnce} from "./statements.js";
import type {ContentRegistry} from "./content.js";
import {ranked} from "./equipment-ranks.js";
import {diningCollision} from "./dining-tables.js";
import {canPositions} from "./trash-cans.js";
import {amenities} from "./facilities.js";
import {padBounds,type Bounds} from "./recovery-spots.js";
import {physicalPlan,serviceShell} from "./floor-shell.js";
import {ApiError,type Database} from "./types.js";
import {condition,settleVitals,FAST_DRAIN} from "./vitals.js";
import {commercialSite,type CommercialSite} from "./commercial-site-record.js";
import {groundItem,lotProps,lotSize,parking} from "./parking.js";
import {elevationAt,groundBoxes,parkingBoxes,STOREY,type CommercialGround,type Flight} from "./commercial-walk.js";
// A frame is 1/60 s in both movement.gd and here. The client sends durations
// and input vectors only. World coordinates and solids always come from the host.
export const INPUT_HZ=60;
const MAX_FRAMES=75;
const WALL:Record<string,number>={north:1,east:2,south:4,west:8};
export type Body={id:string,x:number,y:number,elevation?:number};
export type Impact={with:string,fall:boolean,force:number,until:number,wet:boolean,
  x:number,y:number,heardUntil:number,dropped?:"tray"|"drink"};
export interface Collision {
  people?:Body[];
  elevation?:number;
  stairs?:Flight[];
  noService?:number[][];
  upper?:Collision[];
  pad?:[Bounds,Bounds];
  width:number; height:number; speed:number; cells:number[]; boxes:number[][];
}

// Live furniture can move temporarily. The builder keeps the permanent
// positions while admission, navigation and both movement peers use these.
export function servicePositions<T extends {id?:string,x:number,y:number}>(objects:T[],slides:unknown):T[]{
  if(!Array.isArray(slides) || !slides.length)return objects;
  const at=new Map(slides.map(row=>[row.id,row]));
  return objects.map(o=>at.has(o.id)?{...o,...at.get(o.id)}:o);
}

// The shell is immutable, but a table can slide or a station can change rank
// on any floor without altering a single tile.
const upperMaps=new WeakMap<CommercialSite,{content:ContentRegistry;key:string;levels:Collision[]}>();

// The service shell freezes tiles and walls for one saved revision. Share
// only that mask. Chairs, slides and bins still have per-snapshot collision.
const masks=new WeakMap<object,{width:number;height:number;open:boolean;walls:unknown;cells:number[]}>();
function floorMask(layout:Record<string,unknown>,width:number,height:number,open:boolean){
  const tiles=layout.cells as object;
  const reusable=Object.isFrozen(tiles)&&Object.isFrozen(layout.walls);
  const prior=reusable?masks.get(tiles):undefined;
  if(prior && prior.width===width && prior.height===height && prior.open===open && prior.walls===layout.walls)return prior.cells;
  const cells:number[]=Array(width*height).fill(open?0:16);
  for (const c of layout.cells as any[]) cells[c.y*width+c.x]=c.walkable?0:16;
  for (const w of layout.walls as any[]) if (!["door","service-door","arch"].includes(w.openingType)) {
    const i=w.y*width+w.x;
    cells[i]=cells[i]! | (WALL[w.edge]??0);
  }
  if(reusable){
    Object.freeze(cells);
    masks.set(tiles,{width,height,open,walls:layout.walls,cells});
  }
  return cells;
}

export function collisionMap(layout:Record<string,unknown>,content:ContentRegistry,bins:readonly {x:number,y:number,elevation?:number}[]=[],level=0):Collision {
  const width=Number(layout.width), height=Number(layout.height);
  const site=layout.site as CommercialSite|undefined;
  const cells=floorMask(layout,width,height,!!site);
  const boxes:number[][]=[];
  const ice=layout.iceMachine as {x:number;y:number;width:number;height:number}|null;
  if(ice)boxes.push([ice.x-.2,ice.y-.2,ice.x+ice.width+.2,ice.y+ice.height+.2]);
  const objects=servicePositions(layout.objects as any[],layout.tableSlides);
  for (const o of objects) {
    if((o.level??0)!==level)continue;
    const item=ranked(content.furnitureById.get(o.definitionId),o.rank);
    if (!item) continue;
    const side=o.rotation===90 || o.rotation===270;
    const box=[o.x-.2,o.y-.2,o.x+(side?item.height:item.width)+.2,o.y+(side?item.width:item.height)+.2];
    diningCollision(box,o.definitionId,o.rotation);
    boxes.push(box);
  }
  // Bin radius plus body clearance in half-metre cells, independent of fill.
  for(const {x,y,elevation=0} of bins)if(elevation===level*STOREY)boxes.push([x-.64,y-.64,x+.64,y+.64]);
  const dump=layout.dumpster as Parameters<typeof padBounds>[0]|undefined;
  const map:Collision={width,height,speed:content.walkCellsPerSecond,cells,boxes,...(dump?{pad:padBounds(dump)}:{})};
  if(site){
    for(const b of groundBoxes(layout as CommercialGround,sku=>groundItem(content,sku).span)){
      boxes.push([b[0]!-.32,b[1]!-.32,b[2]!+.32,b[3]!+.32]);
    }
    const reserved=parkingBoxes(site.bays);
    if(reserved.length)map.noService=reserved;
    if(site.stairs.length){
      map.stairs=site.stairs;
      const key=JSON.stringify([objects.filter(o=>o.level).map(o=>[o.definitionId,o.rank,o.level,o.x,o.y,o.rotation]),bins.filter(b=>b.elevation)]);
      const cached=upperMaps.get(site);
      const first=cached?.levels[0];
      if(cached && cached.key===key && cached.content===content && first?.width===width && first.height===height && first.speed===map.speed){
        map.upper=cached.levels;
        return map;
      }
      map.upper=site.upper.map((upper,i)=>collisionMap({...upper,width,height,
        objects:[...objects,...upper.objects.map(o=>({...o,level:i+1}))]},content,bins,i+1));
      for(const flight of site.stairs){
        const ceiling=map.upper[flight.level]!;
        if(Object.isFrozen(ceiling.cells))ceiling.cells=ceiling.cells.slice();
        // The cutout is traversable only from a landing, even if the
        // upstairs tile was removed when the opening was made.
        for(let y=1;y<7;y++)for(let x=0;x<3;x++){
          const i=(flight.y+y)*width+flight.x+x;
          ceiling.cells[i]=ceiling.cells[i]! & 15;
        }
      }
      if(Object.isFrozen(site)){
        for(const upper of map.upper)Object.freeze(upper.cells);
        upperMaps.set(site,{content,key,levels:map.upper});
      }
    }
  }
  return map;
}

const fixtureStamp=prepareOnce(`SELECT build_width width,build_height height,
    (SELECT stamp FROM temp.fixture_revision WHERE house=r.id) stamp
  FROM restaurants r WHERE r.id=?`);
const slides=prepareOnce("SELECT object_id AS id,x,y FROM active_table_slides WHERE restaurant_id=? ORDER BY object_id");
type CachedMap={key:string;map:Collision};
function readMap(db:Database,content:ContentRegistry,id:string,solidBins:boolean,cache:WeakMap<object,CachedMap>) {
  const shell=serviceShell(db,id);
  // The immutable shell changes on tile edits and out-of-process commits.
  // Slides are a view of current parties and can disappear on departure,
  // even without a geometry edit. Re-read these before trusting any solids.
  const extent=shell.revision?fixtureStamp(db).get(id):
    db.prepare("SELECT build_width AS width, build_height AS height FROM restaurants WHERE id=?").get(id);
  const tableSlides=slides(db).all(id);
  const key=JSON.stringify([extent,tableSlides,content.walkCellsPerSecond]);
  const cached=cache.get(shell);
  if(cached?.key===key)return cached.map;
  const site=commercialSite(db,id);
  const layout={width:extent?.width,height:extent?.height,
    ...(site?{site,lot:lotSize(db,id),parking:parking(db,id),outside:lotProps(db,id).map(o=>({...o,span:groundItem(content,o.sku).span}))}:{}),
    entrance:site?.entrance??db.prepare(`SELECT grid_x+0.5 x,grid_y+0.5 y,edge FROM wall_edges WHERE restaurant_id=?
      AND opening_type IN ('door','arch','service-door') AND ((edge='north' AND grid_y=0) OR (edge='west' AND grid_x=0)
        OR (edge='south' AND grid_y=?) OR (edge='east' AND grid_x=?))
      ORDER BY CASE opening_type WHEN 'door' THEN 0 WHEN 'arch' THEN 1 ELSE 2 END,grid_y,grid_x LIMIT 1`)
      .get(id,Number(extent?.height)-1,Number(extent?.width)-1)??{},
    cells:shell.cells,walls:shell.walls,tableSlides,
    objects:db.prepare("SELECT id,level,grid_x AS x,grid_y AS y,rotation,definition_id AS definitionId,equipment_rank AS rank,state,wear FROM object_instances WHERE restaurant_id=? ORDER BY placed_at").all(id)
  };
  const plan={...layout,...physicalPlan(shell,content,layout)};
  const map=collisionMap(plan,content,solidBins?canPositions({...plan,...amenities(layout,content)},content):[]);
  cache.set(shell,{key,map});
  return map;
}

// Exterior coordinates must never wrap to a different row of the indoor
// grid. Only the pad rectangle and its single wall threshold are walkable.
function cell(map:Collision,x:number,y:number){
  return x>=0 && x<map.width && y>=0 && y<map.height?map.cells[y*map.width+x]!:0;
}

// Radius 20 cm per actor. A shared spawn or a routing correction can
// overlap two bodies. Always let them separate and slide along each other.
export function contact(map:Collision,x:number,y:number,nx:number,ny:number) {
  return map.people?.find(p=>{
    if(Math.abs((p.elevation??0)-(map.elevation??0))>.7)return false;
    const d=(p.x-nx)**2+(p.y-ny)**2;
    if(d>=.8**2 || d>=(p.x-x)**2+(p.y-y)**2-1e-9)return false;
    const a=Math.floor(x),b=Math.floor(y),c=Math.floor(p.x),e=Math.floor(p.y);
    const u=cell(map,a,b),v=cell(map,c,e);
    return !((c>a && ((u&2)||(v&8))) || (c<a && ((u&8)||(v&2))) ||
      (e>b && ((u&4)||(v&1))) || (e<b && ((u&1)||(v&4))));
  });
}
// Half-metre cells. Keep the camera and shoulders clear of the panel and
// its trim. Check the ends too, including a wall stored on the far tile.
const wallRadius=.4;
function wallContact(map:Collision,x:number,y:number,nx:number,ny:number){
  const closer=(a:number,b:number,c:number,d:number)=>{
    const gap=a*a+b*b;
    // Let someone caught against a rebuilt wall slide clear.
    return gap<wallRadius**2-1e-5 && gap<c*c+d*d-1e-9;
  };
  for(let j=Math.floor(ny-wallRadius);j<=ny+wallRadius;j++){
    for(let i=Math.floor(nx-wallRadius);i<=nx+wallRadius;i++){
      const mask=cell(map,i,j)&15;
      if(!mask)continue;
      const dx=Math.max(0,i-nx,nx-i-1),dy=Math.max(0,j-ny,ny-j-1);
      const ox=Math.max(0,i-x,x-i-1),oy=Math.max(0,j-y,y-j-1);
      if(((mask&1) && closer(dx,ny-j,ox,y-j)) || ((mask&2) && closer(nx-i-1,dy,x-i-1,oy)) ||
         ((mask&4) && closer(dx,ny-j-1,ox,y-j-1)) || ((mask&8) && closer(nx-i,dy,x-i,oy)))return true;
    }
  }
  return false;
}

// Select geometry using the authoritative height. The horizontal position
// alone cannot distinguish two people standing on different storeys.
function floorMap(map:Collision,height:number){
  const level=Math.round(height/STOREY);
  if(!level)return map;
  const upper=map.upper?.[level-1];
  return upper?{...upper,...(map.people?{people:map.people}:{}),elevation:height}:undefined;
}

// Signed overlap against a rectangle with rounded clearance. The tabletop
// takes the body radius. Chair backs keep the normal furniture allowance.
function roundedDepth(dx:number,dy:number,clearance:number){
  return clearance-(dx>0 && dy>0?Math.hypot(dx,dy):Math.max(dx,dy));
}
function tableDepth(box:number[],px:number,py:number){
  const x=px-(box[0]!+box[2]!)/2,y=py-(box[1]!+box[3]!)/2;
  if(box.length===5){
    const corner=box[4]!;
    return roundedDepth(Math.abs(x)-(box[2]!-box[0]!)/2+corner,Math.abs(y)-(box[3]!-box[1]!)/2+corner,corner);
  }
  const top=box[4]!;
  let depth=top<0?wallRadius-top-Math.hypot(x,y):roundedDepth(Math.abs(x)-top,Math.abs(y)-top,wallRadius);
  for(let i=6;i<box.length;i+=3){
    const u=box[i]!,v=box[i+1]!,along=x*u+y*v;
    if(along<=0)continue;
    const across=Math.abs(x*v-y*u);
    depth=Math.max(depth,roundedDepth(along-box[5]!,across-box[i+2]!,.2));
  }
  return depth;
}

function allowed(map:Collision,x:number,y:number,nx:number,ny:number) {
  if(map.pad && (nx<.35 || nx>map.width-.35 || ny<.35 || ny>map.height-.35)
      && !map.pad.some(([l,t,r,b])=>nx>=l && ny>=t && nx<=r && ny<=b))return false;
  if(wallContact(map,x,y,nx,ny) || contact(map,x,y,nx,ny))return false;
  const a=Math.floor(x), b=Math.floor(y), c=Math.floor(nx), d=Math.floor(ny);
  const source=cell(map,a,b), dest=cell(map,c,d);
  if ((dest&16) ||
      (c>a && ((source&2)||(dest&8))) || (c<a && ((source&8)||(dest&2))) ||
      (d>b && ((source&4)||(dest&1))) || (d<b && ((source&1)||(dest&4)))) return false;
  // A departing party can restore a table around a player. Permit a
  // step toward an edge from inside it, never a new entry.
  return !map.boxes.some(r=>{
    if(nx<=r[0]! || ny<=r[1]! || nx>=r[2]! || ny>=r[3]!)return false;
    if(r.length>4){
      const depth=tableDepth(r,nx,ny);
      // A batch of client Vector2 steps can accumulate sub-millimetre drift.
      return depth>.0005 && depth>tableDepth(r,x,y);
    }
    const depth=(px:number,py:number)=>Math.min(px-r[0]!,py-r[1]!,r[2]!-px,r[3]!-py);
    return depth(nx,ny)>depth(x,y);
  });
}

// Sliding one axis at a time checks both faces even on diagonal corner cuts.
export function walk(map:Collision,x:number,y:number,dx:number,dy:number,frames:number) {
  const scale=map.speed/INPUT_HZ/Math.max(1,Math.hypot(dx,dy));
  let h=map.elevation??0;
  const accept=(nx:number,ny:number)=>{
    if(!map.stairs)return allowed(map,x,y,nx,ny);
    const next=elevationAt(map.stairs,nx,ny,h);
    if(!Number.isFinite(next))return false;
    if(next>0 && (nx<.35 || nx>map.width-.35 || ny<.35 || ny>map.height-.35))return false;
    const floor=floorMap(map,next);
    if(!floor || !allowed(floor,x,y,nx,ny))return false;
    h=next;
    return true;
  };
  for (let i=0;i<frames;i++) {
    const nx=map.pad?x+dx*scale:Math.max(.35,Math.min(map.width-.35,x+dx*scale));
    const ny=map.pad?y+dy*scale:Math.max(.35,Math.min(map.height-.35,y+dy*scale));
    if (nx!==x && accept(nx,y)) x=nx;
    if (ny!==y && accept(x,ny)) y=ny;
  }
  return {x,y,...(map.stairs?{elevation:h}:{})};
}

const activeSpills=prepareOnce("SELECT position_x AS x,position_y AS y,json_extract(cause_json,'$.elevation') AS elevation FROM incidents WHERE service_shift_id=? AND incident_type='spill' AND state='active'");
const saveStep=prepareOnce("UPDATE shift_presences SET position_x=?,position_y=?,elevation=?,direction_x=?,direction_y=?,last_seen_at=? WHERE service_shift_id=? AND character_id=? AND left_at IS NULL");

type Waypoint=[sequence:number,x:number,y:number,elevation?:number];
type Progress={seq:number;remaining:number;at:number;momentum:number;hit?:Impact;path?:Waypoint[]};
export class Movement {
  private progress=new Map<string,Progress>();
  private solids=new WeakMap<object,CachedMap>();
  constructor(private db:Database,private content:ContentRegistry,private solidBins=false) {}
  seq(shift:string,id:string){return this.progress.get(shift+":"+id)?.seq??0;}
  // A spectator needs the actual corners around furniture. The current
  // endpoint is already in the presence, and idle workers need no trail.
  path(shift:string,id:string){
    const state=this.progress.get(shift+":"+id);
    if(!state?.path || state.path.length<2 || Date.now()-state.at>1800)return;
    return state.path.slice(0,-1);
  }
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
  apply(p:any,house:string,payload:Record<string,unknown>,inputAt=Date.now(),people?:Body[],floors?:Map<string,Collision>) {
    const {runs,seq}=payload;
    const key=p.service_shift_id+":"+p.character_id;
    const now=Date.now();
    const prev:Progress=this.progress.get(key)??{seq:0,remaining:3,at:Number(p.joined_at),momentum:0};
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
    // Reuse only static geometry during an uninterrupted run of moves.
    // Read actors and personal speed after every preceding command resolves.
    let baseMap=floors?.get(house);
    if(!baseMap){
      baseMap=readMap(this.db,this.content,house,this.solidBins,this.solids);
      floors?.set(house,baseMap);
    }
    const map:Collision={...baseMap};
    const height=Number(p.elevation??0);
    if(map.stairs && floorMap(map,height))map.elevation=height;
    if(people)map.people=people;
    const worker=p.kind==="employee";
    const puddles=people && worker?activeSpills(this.db).all(p.service_shift_id):[];
    let momentum=at-prev.at>1600?0:prev.momentum,hit:Impact|undefined;
    const v=worker?condition(this.db,p.service_shift_id,p.character_id,at):null;
    const base=map.speed*(v?.speed??1);
    let cost=0,energy=v?.physical??100,frame=0;
    const path=prev.path && at-prev.at<1800?prev.path.filter(([n])=>n>seq-2*INPUT_HZ):[];
    let stepX=0,stepY=0;
    const waypoint=(n:number)=>{
      const point:Waypoint=[n,Math.round(x*10000)/10000,Math.round(y*10000)/10000];
      if(map.stairs)point.push(map.elevation??0);
      path.push(point);
    };
    for(const [dx,dy,n,fast] of runs) {
      const take=Math.min(n,Math.floor(credit));
      credit-=take;
      for(let i=0;i<take;i++){
        frame++;
        if(hit || (prev.hit?.until??0)>at)continue;
        const quick=v && !v.exhausted && fast && energy>0;
        map.speed=base*(quick?1.55:1);
        const next=walk(map,x,y,dx,dy,1);
        const travel=Math.hypot(next.x-x,next.y-y);
        if(quick && (dx || dy)){
          const scale=map.speed/INPUT_HZ/Math.max(1,Math.hypot(dx,dy));
          const floor=floorMap(map,map.elevation??0)??map;
          const body=contact(floor,x,y,x+dx*scale,y+dy*scale);
          const wet=puddles.some(q=>Math.abs(Number(q.elevation??0)-(map.elevation??0))<.32 && Math.hypot(Number(q.x)-x,Number(q.y)-y)<.68);
          const nearWall=(cell(floor,Math.floor(x),Math.floor(y))&15)!==0;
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
        if(quick && travel>0 && !v.zen){
          const drain=Math.min(energy,travel*FAST_DRAIN/map.speed);
          cost+=drain;
          energy=energy-drain<1e-8?0:energy-drain;
        }
        if(next.elevation!==undefined){
          const prior=map.elevation??0;
          if((next.elevation%STOREY===0)!==(prior%STOREY===0))waypoint(prev.seq+frame-1);
          map.elevation=next.elevation;
        }
        // Store a bend only when the accepted movement changes direction
        // materially. This also captures sliding along a blocked axis.
        if(travel>0 && Math.hypot(next.x-x-stepX,next.y-y-stepY)>.004){
          if(stepX || stepY)waypoint(prev.seq+frame-1);
          stepX=next.x-x;
          stepY=next.y-y;
        }
        ({x,y}=next);
      }
    }
    let exhausted=false;
    if(v){
      const injury=hit?(hit.fall?12:4):0;
      exhausted=settleVitals(this.db,p.service_shift_id,p.character_id,at,v,energy-injury,cost+injury,hit?3:0);
    }
    const [dx,dy]=runs.at(-1);
    saveStep(this.db)
      .run(x,y,map.elevation??0,dx,dy,now,p.service_shift_id,p.character_id);
    waypoint(seq);
    this.progress.set(key,{seq,at,remaining:credit,momentum,path:path.slice(-24),...(hit || prev.hit?{hit:hit??prev.hit}:{})});
    return {moveSeq:seq,x,y,...(map.stairs?{elevation:map.elevation??0}:{}),...(hit?{impact:hit}:{}),...(exhausted?{exhausted:true}:{})};
  }
}
