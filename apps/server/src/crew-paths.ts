import {stairLanes,stairSteps,STOREY,type FloorPoint} from "./commercial-walk.js";
import {servicePositions,type Collision} from "./movement.js";
import {near} from "./floor-work.js";
import {passCounters} from "./equipment-ranks.js";
import {activeDishMachine,dishPitModel} from "./dish-machine.js";
import type {recoveryLayout} from "./recovery-spots.js";
import {CrewRounds,type RoundsOptions,type Round} from "./crew-rounds.js";
import {crewTables as tables,counterId} from "./dining-tables.js";

type Point=FloorPoint;
type CrewPosition=Point & {id:string,round?:Round};
type Slot={id:string,roleId:string,slotIndex:number,staffing:string,
  npc?:{roleId?:string,activityId?:string|null,tableObjectId?:string|null,leadingPartyId?:string,pickup?:string,returnTo?:string,
    workSpot?:Point & {reach:number,objectId?:string,standOff?:number},stop?:string,applianceId?:string,visitApproach?:Point}|null};
type ObjectSite=Point & {id:string,definitionId:string,rotation:number,level?:number};
type Floor={site?:{upper:{walls:unknown}[]},objects?:ObjectSite[],tableSlides?:unknown,collision?:Collision,entrance?:Partial<Point>,walls?:unknown,
  interactionPoints?:Record<string,Point[]>,
  walkIn?:ReturnType<typeof recoveryLayout>["walkIn"],
  iceMachine?:ReturnType<typeof recoveryLayout>["iceMachine"],
  dumpster?:ReturnType<typeof recoveryLayout>["dumpster"]};
type Node=Point & {edges:number[]};
type State={key:string,upper?:Collision[],mask?:number[],walls?:unknown,graph:Map<number,Node>,entry:number,cells:Map<string,number>,stops:Map<string,string>,lastStep:number,
  approaches:Map<string,Map<number,number>>,rounds?:CrewRounds,mode?:string};
const jobs:Record<string,string>={
  "cook-knife-prep":"prep","cook-heat-control":"range","chef-plate-inspection":"pass",
  "kitchen.side-prep":"prep","kitchen.side-heat":"range",
  "server-beverage-discovery":"service-station","host-busser-arrival-dialogue":"host-stand",
};
const homes:Record<string,string[]>={
  bartender:["bar-well"],
  "host-busser":["host-stand","dining"],server:["service-station","pass"],manager:["dining"],
  dishwasher:["dish-machine"],chef:["pass"],cook:["range","prep"],
};
const counters=new Set(["host-stand","service-station","range","prep","prep-table-refrigerated","convection-oven",...passCounters,"dish-machine"]);
const offset=(map:Collision,p:Point)=>Math.round((p.elevation??0)/STOREY)*map.width*map.height;
const apronIndex=(map:Collision)=>map.width*map.height*(1+(map.upper?.length??0));
const solids=(map:Collision,level=0)=>level?map.upper?.[level-1]?.boxes??[]:map.boxes;
const gap=(a:Point,b:Point)=>(a.x-b.x)**2+(a.y-b.y)**2;

// Build only the reachable aisle network. A static furniture or wall change
// invalidates it, whereas moving employees and additional snapshots do not.
function aisles(map:Collision,entry:Partial<Point>,pad:Floor["dumpster"]){
  const {width,height}=map;
  const area=width*height;
  const graph=new Map<number,Node>();
  const floors=[map,...map.upper??[]];
  for(const [level,{cells,boxes}] of floors.entries()){
    const base=level*area;
    const blocked=new Uint8Array(area);
    // The cutout has no lateral aisle. Add the inclined lanes only after
    // linking the level floor on both sides of each landing.
    for(const f of map.stairs??[])if(level===f.level||level===f.level+1)for(let row=1;row<7;row++){
      const start=(f.y+row)*width+f.x;
      blocked.fill(1,start,start+3);
    }
    for(const b of !level&&map.noService?boxes.concat(map.noService):boxes){
      const left=Math.max(0,Math.floor(b[0]!+.5)),right=Math.min(width,Math.ceil(b[2]!-.5));
      const top=Math.max(0,Math.floor(b[1]!+.5)),bottom=Math.min(height,Math.ceil(b[3]!-.5));
      if(right<=left)continue;
      for(let y=top;y<bottom;y++)blocked.fill(1,y*width+left,y*width+right);
    }
    for(let i=0;i<area;i++){
      if((cells[i]!&16)||blocked[i])continue;
      graph.set(base+i,{x:i%width+.5,y:Math.floor(i/width)+.5,...(level?{elevation:level*STOREY}:{}),edges:[]});
    }
    for(let i=0;i<area;i++){
      const p=graph.get(base+i);
      if(!p)continue;
      const link=(j:number,out:number,back:number)=>{
        const to=graph.get(base+j);
        if(!to || (cells[i]!&out) || (cells[j]!&back))return;
        p.edges.push(base+j);
        to.edges.push(base+i);
      };
      if(p.x+1<width)link(i+1,2,8);
      if(i+width<area)link(i+width,4,1);
    }
  }
  for(const [bottom,top] of stairLanes(map.stairs??[],width,height)){
    if(bottom>top||!graph.has(bottom)||!graph.has(top))continue;
    let prior=bottom;
    for(const {id,...point} of stairSteps(bottom,width,height)){
      graph.set(id,{...point,edges:[prior]});
      graph.get(prior)!.edges.push(id);
      prior=id;
    }
    graph.get(prior)!.edges.push(top);
    graph.get(top)!.edges.push(prior);
  }
  let start=Math.floor(entry.x??0)+width*Math.floor(entry.y??0);
  if(!graph.has(start))start=graph.keys().next().value??-1;
  const seen=new Set<number>([start]);
  for(const i of seen)for(const j of graph.get(i)?.edges??[])seen.add(j);
  for(const i of graph.keys())if(!seen.has(i))graph.delete(i);
  // Two more steps through the service door. Keep exterior nodes outside
  // the grid's index range so a west/east door cannot wrap to another row.
  if(pad){
    const {door,target:{dx,dy}}=pad;
    let previous=Math.floor(door.x)+width*Math.floor(door.y);
    for(let n=1;n<=2 && graph.has(previous);n++){
      const id=apronIndex(map)+n;
      graph.get(previous)!.edges.push(id);
      graph.set(id,{x:door.x+n*dx,y:door.y+n*dy,edges:[previous]});
      previous=id;
    }
  }
  return {graph,start};
}

// The sign faces local -Z. Staff stand on +Z, behind the sign and on the
// control side of each appliance. Runners collect food opposite the chef.
function workingSide(item:ObjectSite|undefined,role:string,box:number[]|undefined){
  if(!item || !(counters.has(item.definitionId) || dishPitModel(item.definitionId)))return;
  const sign=passCounters.includes(item.definitionId) && (role==="server" || role==="bartender")?-1:1;
  const angle=(item.rotation??0)*Math.PI/180;
  const dx=-Math.round(Math.sin(angle))*sign,dy=Math.round(Math.cos(angle))*sign;
  const edge=box?(dx?box[2]!-box[0]!:box[3]!-box[1]!)/2:.5;
  return {dx,dy,edge};
}

// Furniture starts on whole tiles, including temporary joins. Booth rails
// need more clearance than ordinary furniture, always under half a tile.
function atOrigin(box:number[],item:ObjectSite){
  return Math.round(box[0]!)===item.x && Math.round(box[1]!)===item.y;
}

function station(slot:Slot,objects:ObjectSite[],map:Collision,layout:Floor,state:State){
  const role=slot.npc?.roleId??slot.roleId;
  const spot=slot.npc?.workSpot;
  // A runner approaches the opposite side. Never count standing behind a
  // bartender, on the other side of the counter, as a successful pickup.
  const explicit=slot.npc?.returnTo??slot.npc?.stop??slot.npc?.pickup??slot.npc?.applianceId;
  const well=explicit?(role==="bartender" || explicit.endsWith(":pickup")) && objects.find(o=>o.definitionId==="bar-well" &&
    (o.id===explicit || o.id+":pickup"===explicit)):
    role==="bartender" && !spot && !slot.npc?.tableObjectId?objects.filter(o=>o.definitionId==="bar-well")[slot.slotIndex]:undefined;
  if(well || (layout.iceMachine && explicit===layout.iceMachine.id)){
    const station=well || layout.iceMachine!;
    const stop=explicit??station.id;
    const positions=layout.interactionPoints?.[stop]??[];
    const approach=positions.find(p=>state.graph.has(offset(map,p)+Math.floor(p.y)*map.width+Math.floor(p.x)));
    if(approach)return {...approach,reach:.7,side:undefined,stop};
    return {x:station.x,y:station.y,reach:0,side:undefined,stop:""};
  }
  if(spot && slot.npc?.stop){
    // Cleaning uses a coordinate stop. Keep its task id and reach but face
    // the fixture when the stop is exactly at its center.
    const level=Math.round((spot.elevation??0)/STOREY);
    const box=solids(map,level).find(b=>Math.abs((b[0]!+b[2]!)/2-spot.x)<.001 && Math.abs((b[1]!+b[3]!)/2-spot.y)<.001);
    const item=box && objects.find(o=>(o.level??0)===level && atOrigin(box,o));
    return {...spot,side:workingSide(item,role,box),stop:slot.npc.stop};
  }
  const job=slot.npc?.returnTo??slot.npc?.pickup??(slot.npc?.leadingPartyId?undefined:jobs[slot.npc?.activityId??""]);
  if(job==="walkIn"){
    const room=layout.walkIn;
    // Even-sized rooms have the center between tiles. Only the four
    // inside tiles touch this radius. A stop outside the door never counts.
    if(room)return {x:room.x+room.width/2,y:room.y+room.height/2,stop:job,side:undefined,reach:.8};
    return {x:map.width/2,y:map.height/2,side:undefined,stop:"",reach:0};
  }
  if(job==="trash-exit"){
    const apron=state.graph.get(apronIndex(map)+2);
    if(apron)return {x:apron.x,y:apron.y,stop:job,side:undefined,reach:.1};
    return {x:map.width/2,y:map.height/2,side:undefined,stop:"",reach:0};
  }
  const table=!job && ["host-busser","server","manager","bartender"].includes(role) && slot.npc?.tableObjectId;
  const bases=homes[role]??["host-stand"];
  const type=job??bases[slot.slotIndex%bases.length];
  const choices=type==="dish-machine"?[]:objects.filter(o=>type==="dining"?tables.has(o.definitionId):
    type==="pass"?passCounters.includes(o.definitionId):
    o.definitionId===type || type==="prep" && o.definitionId==="prep-table-refrigerated");
  // Favor the pickup nearest the party. Idle staff alternate between two
  // jobs and should still cover both ends of a large dining room.
  const destination=job && slot.npc?.tableObjectId && (type==="pass" || type==="service-station")
    ?objects.find(o=>o.id===counterId(slot.npc!.tableObjectId!)):undefined;
  const index=destination && choices.length?choices.reduce((i,o,j)=>gap(o,destination)<gap(choices[i]!,destination)?j:i,0):
    type==="dining" && role==="host-busser"?Math.floor(choices.length/2):
    !job && role==="server"?Math.floor(slot.slotIndex/bases.length):slot.slotIndex;
  // A missing target must never count as reaching that table at a home station.
  const item=table?objects.find(o=>o.id===counterId(table)):
    (slot.npc?.applianceId && objects.find(o=>o.id===slot.npc?.applianceId)) ||
    (type==="dish-machine"?activeDishMachine(objects):choices[index%choices.length]) ||
    (role==="server" && type!=="dish-machine" && objects.find(o=>["service-station","pass"].includes(o.definitionId)));
  const stop=slot.npc?.returnTo||slot.npc?.applianceId||table||type||"";
  if(!item)return {x:map.width/2,y:map.height/2,side:undefined,stop:"",reach:0};
  // Object coordinates are the upper left. The collision box includes equal
  // padding around each side and follows rotated and temporarily slid tables.
  const box=solids(map,item.level).find(b=>atOrigin(b,item));
  return {x:box?(box[0]!+box[2]!)/2:item.x+.5,y:box?(box[1]!+box[3]!)/2:item.y+.5,
    ...(item.level?{elevation:item.level*STOREY}:{}),
    preferred:table?slot.npc?.visitApproach:undefined,
    side:workingSide(item,role,box),stop,
    reach:box?Math.max(box[2]!-box[0]!,box[3]!-box[1]!)/2+1.4:2};
}

type Target=ReturnType<typeof station> & Point & {objectId?:string,standOff?:number,preferred?:Point|undefined};
function stationCost(p:Point,target:Target,i:number,entry:number){
  const wrongSide=target.side && (p.x-target.x)*target.side.dx+(p.y-target.y)*target.side.dy<target.side.edge;
  // Prefer the end visible from the visiting chair, but never bypass
  // reach, wall checks or a colleague standing at that end.
  const visitor=target.preferred?Math.min(45,3*gap(p,target.preferred)):0;
  const distance=gap(p,target);
  // Leave room for the mop head to sweep the wet tile in front of us.
  const approach=target.standOff?(Math.sqrt(distance)-target.standOff)**2:distance;
  return approach+visitor+(wrongSide?12:0)+(i===entry?18:0);
}

// Walls and station faces are static across many steps. Cache only points
// with line of sight and reach. Blockers and player clearance stay live.
function approaches(state:State,target:Target,layout:Floor){
  const host=target.stop==="host-stand";
  const key=JSON.stringify([target.x,target.y,target.elevation,target.reach,target.side,host,target.preferred,target.objectId,target.standOff]);
  const prior=state.approaches.get(key);
  if(prior)return prior;
  const open=new Map<number,number>();
  const {width,height}=layout.collision!;
  const stop={...target,label:target.stop};
  const consider=(i:number)=>{
    const p=state.graph.get(i);
    if(!p || (p.elevation??0)!==(target.elevation??0) || gap(p,target)>target.reach**2)return;
    if(layout.walls && !near({position_x:p.x,position_y:p.y,elevation:p.elevation},stop,layout))return;
    // When the desk backs onto a corner, take the inner post. Parking
    // in the mouth of a one-tile aisle makes both positions inaccessible.
    open.set(i,stationCost(p,target,i,state.entry)+(host?p.edges.length*.01:0));
  };
  // Preserve row-major tie order, including the two service-door steps.
  const left=Math.max(0,Math.floor(target.x-target.reach)),right=Math.min(width-1,Math.floor(target.x+target.reach));
  const top=Math.max(0,Math.floor(target.y-target.reach)),bottom=Math.min(height-1,Math.floor(target.y+target.reach));
  const base=offset(layout.collision!,target);
  for(let y=top;y<=bottom;y++)for(let x=left;x<=right;x++)consider(base+y*width+x);
  if(layout.dumpster&&!base){const outside=apronIndex(layout.collision!);consider(outside+1);consider(outside+2);}
  // Bound cache growth on long shifts with changing spill locations.
  if(state.approaches.size>=256)state.approaches.clear();
  state.approaches.set(key,open);
  return open;
}
function yieldCost(d:number){return d<1.4**2?2000*(2-d):0}

type Passing={posts:Set<number>,clearance:Map<number,number>};
function advance(state:State,slot:Slot,target:Target,occupied:Set<number>,clearance:Map<number,number>,layout:Floor,passing?:Passing){
  const {graph,cells,entry}=state;
  state.stops.delete(slot.id);
  const start=cells.get(slot.id);
  if(start!==undefined)occupied.delete(start);
  const open=approaches(state,target,layout);
  // Any out-of-range cell costs at least 1000. The first cheapest clear
  // approach reached by BFS wins the same tie as a complete room search.
  let minimum=1000;
  for(const [i,score] of open){
    const d=clearance.get(i)??Infinity;
    if(!occupied.has(i) && (d>=.9**2 || i===start))minimum=Math.min(minimum,score+yieldCost(d));
  }
  let via=new Map<number,number>();
  if(start!==undefined)via.set(start,start);
  let best=-1,cost=Infinity,canReach=false;
  // Initial placement can use any connected free square. Once in the room a
  // worker must walk one cardinal edge at a time, including while yielding.
  // A legal post below the out-of-range penalty always beats an aisle.
  // Fall back to the connected floor only when all such posts are busy.
  const initial=minimum<1000?open:graph;
  for(const i of start===undefined?initial.keys():via.keys()){
    const p=graph.get(i)!;
    const d=clearance.get(i)??Infinity;
    if(occupied.has(i) || (d<.9**2 && i!==start))continue;
    const score=open.get(i);
    // A free side of the counter is better than a tile outside working
    // range on the preferred side. A nearby person still has right of way.
    const value=(score??(1000+stationCost(p,target,i,entry)))+yieldCost(d);
    if(value<cost){best=i;cost=value;canReach=score!==undefined}
    if(cost===minimum)break;
    if(start!==undefined)for(const j of p.edges)if(!via.has(j))via.set(j,i);
  }
  if(best<0)return;
  // Only if every normal approach is blocked, find a path that would
  // open if idle staff stepped aside. Never route through another job.
  if(!canReach && start!==undefined && passing?.posts.size && open.size){
    const alternate=new Map([[start,start]]);
    for(const i of alternate.keys()){
      if(open.has(i)){via=alternate;best=i;break}
      for(const j of graph.get(i)!.edges){
        if(alternate.has(j) || (occupied.has(j) && !passing.posts.has(j)) || (clearance.get(j)??Infinity)<.9**2)continue;
        alternate.set(j,i);
      }
    }
  }
  const destination=best;
  if(start!==undefined && best!==start){
    // Reserve the walk ahead for this step only. A waiting coworker
    // uses the same one-tile yield behaviour as for an approaching player.
    const reserve=passing && open.has(destination);
    for(let cell=destination;cell!==start;cell=via.get(cell)!){
      if(reserve)passing.clearance.set(cell,Math.min(1,clearance.get(cell)??Infinity));
      best=cell;
    }
    if(occupied.has(best))best=start;
  }
  occupied.add(best);
  cells.set(slot.id,best);
  // A blocked aisle can make the nearest reachable cell several rooms
  // away. Do not advance a pickup or a handoff from that location.
  if(best===destination && canReach)state.stops.set(slot.id,target.stop);
}

export class CrewPaths{
  private readonly shifts=new Map<string,State>();
  clear(shift:string){this.shifts.delete(shift)}
  at(shift:string,slot:string,stop:string){return this.shifts.get(shift)?.stops.get(slot)===stop}
  get(shift:string):CrewPosition[]{
    const state=this.shifts.get(shift);
    if(!state)return [];
    return Array.from(state.cells,([id,i])=>{
      const {x,y,elevation}=state.graph.get(i)!;
      const round=state.rounds?.get(id);
      return {id,x,y,...(elevation?{elevation}:{}),...(round?{round}:{})};
    });
  }
  update(shift:string,layout:Floor,slots:Slot[],workers:{id?:string,x?:number,y?:number,position_x?:number,position_y?:number,elevation?:number}[],now:number,
    options?:RoundsOptions):CrewPosition[]{
    const map=layout.collision;
    const roster=slots.filter(s=>s.staffing==="npc" && s.npc);
    if(!map || !roster.length){this.clear(shift);return []}
    // Live rooms share a frozen mask and wall list. Compare those by
    // identity, while mutable drafts and tests still compare by value.
    const shared=Object.isFrozen(map.cells) && Object.isFrozen(layout.walls);
    const mask=shared?map.cells:undefined;
    const walls=shared?layout.walls:undefined;
    const key=JSON.stringify([map.width,map.height,shared?null:map.cells,shared?null:map.upper,map.boxes,map.noService,map.stairs,layout.entrance,layout.dumpster?.door,shared?null:layout.walls]);
    let state=this.shifts.get(shift);
    if(!state || state.mask!==mask || (shared&&state.upper!==map.upper) || state.walls!==walls || state.key!==key){
      const {graph,start}=aisles(map,layout.entrance??{},layout.dumpster);
      // The first lot edit widens a legacy building's grid. Old row
      // indices can still exist but now represent a different aisle.
      const cells=new Map<string,number>();
      const area=apronIndex(map);
      if(state)for(const [id,i] of state.cells){
        const at=state.graph.get(i);
        if(!at)continue;
        const tile=Math.floor((at.elevation??0)/STOREY)*map.width*map.height+Math.floor(at.y)*map.width+Math.floor(at.x);
        // The two service-pad nodes live beyond the last row. Compare
        // positions too, since a moved door can reuse both node IDs.
        for(const j of [tile,area+1,area+2]){
          const next=graph.get(j);
          if(next?.x===at.x&&next.y===at.y&&next.elevation===at.elevation){
            cells.set(id,j);
            break;
          }
        }
      }
      state={key,...(map.upper?{upper:map.upper}:{}),...(mask?{mask,walls}:{}),graph,entry:start,cells,stops:new Map(),lastStep:now,approaches:new Map()};
      this.shifts.set(shift,state);
    }
    for(const id of state.cells.keys())if(!roster.some(s=>s.id===id)){
      state.cells.delete(id);state.stops.delete(id);state.rounds?.cancel(id);
    }
    const opening=options?.mode==="prep";
    const mode=options?.mode??"";
    if(mode!==state.mode){
      state.mode=mode;
      delete state.rounds;
      if(opening || mode==="open")state.rounds=new CrewRounds(state.graph,map.width,layout.walls,
        servicePositions(layout.objects??[],layout.tableSlides),layout.interactionPoints??{},state.entry,map.height,layout.site);
    }
    const rounds=state.rounds;
    const idle=new Set<string>();
    const atPost=new Set<string>();
    const coaching=new Map<string,Point & {id:string}>();
    if(rounds)for(const s of roster){
      const npc=s.npc!;
      // A watched pan, escort or pickup can have no active minigame yet.
      const busy=npc.activityId || npc.tableObjectId || npc.applianceId || npc.workSpot ||
        npc.stop || npc.leadingPartyId || npc.pickup || npc.returnTo;
      if(!busy){
        const request=options?.requests?.find(r=>r.slotId===s.id);
        const person=request && workers.find(p=>p.id===request.playerId);
        if(person?.id && person.x!=null && person.y!=null)
          coaching.set(s.id,{id:person.id,x:person.x,y:person.y,...(person.elevation?{elevation:person.elevation}:{})});
        // Keep aisles and single-user stations clear during live service.
        // A concrete request can still draw a free coworker away from home.
        if(opening || coaching.has(s.id))idle.add(s.id);
        else atPost.add(s.id);
      }
      if(busy || rounds.get(s.id)?.intent==="coach" && !coaching.has(s.id))rounds.cancel(s.id);
    }
    const ms=1000/Math.max(.5,Math.min(3,map.speed||2));
    const steps=Math.floor((now-state.lastStep)/ms);
    if(steps<1 && roster.length===state.cells.size)return this.get(shift);
    // No burst of catch-up movement after a reconnect. More frequent view
    // requests and per-client fanout must never accelerate a coworker.
    if(steps>0)state.lastStep+=steps*ms;
    const objects=servicePositions(layout.objects??[],layout.tableSlides);
    const targets=new Map<string,Target>();
    // Workers on a job choose their approach before idle coworkers.
    if(idle.size || atPost.size)roster.sort((a,b)=>
      Number(idle.has(a.id) || atPost.has(a.id))-Number(idle.has(b.id) || atPost.has(b.id)));
    const occupied=new Set(state.cells.values());
    const clearance=new Map<number,number>();
    for(const w of workers){
      const level=Math.floor((w.elevation??0)/STOREY);
      const base=level*map.width*map.height;
      const layer=level?map.upper?.[level-1]:map;
      if(!layer)continue;
      const x=w.x??w.position_x,y=w.y??w.position_y;
      if(x==null || y==null)continue;
      const a=Math.floor(x),b=Math.floor(y),source=layer.cells[b*map.width+a]!;
      if(!level&&layout.dumpster)for(const k of [apronIndex(map)+1,apronIndex(map)+2]){
        const p=state.graph.get(k);
        if(p)clearance.set(k,Math.min(clearance.get(k)??Infinity,gap(p,{x,y})));
      }
      for(let j=b-1;j<=b+1;j++)for(let i=a-1;i<=a+1;i++){
        if(i<0 || i>=map.width||j<0||j>=map.height)continue;
        const k=base+j*map.width+i,p=state.graph.get(k);
        if(!p||Math.abs((w.elevation??0)-(p.elevation??0))>.7)continue;
        // No yielding to a passerby on the other side of a closed wall.
        const dest=layer.cells[k-base]!;
        if((i>a && ((source&2)||(dest&8))) || (i<a && ((source&8)||(dest&2))) ||
          (j>b && ((source&4)||(dest&1))) || (j<b && ((source&1)||(dest&4))))continue;
        clearance.set(k,Math.min(clearance.get(k)??Infinity,gap(p,{x,y})));
      }
    }
    for(let n=0;n<Math.max(1,Math.min(3,steps));n++){
      const passing=atPost.size && atPost.size<roster.length?
        {posts:new Set<number>(),clearance:new Map(clearance)}:undefined;
      if(passing)for(const id of atPost){
        const cell=state.cells.get(id);
        if(cell!==undefined)passing.posts.add(cell);
      }
      for(const slot of roster){
        if(steps<1 && state.cells.has(slot.id))continue;
        if(rounds && idle.has(slot.id) && rounds.step(slot.id,slot.npc!.roleId??slot.roleId,
            now,state.cells,occupied,clearance,coaching.get(slot.id))){
          state.stops.delete(slot.id);
          continue;
        }
        let target=targets.get(slot.id);
        if(!target){target=station(slot,objects,map,layout,state);targets.set(slot.id,target)}
        if(passing && atPost.has(slot.id))advance(state,slot,target,occupied,passing.clearance,layout);
        else advance(state,slot,target,occupied,clearance,layout,passing);
        if(rounds && atPost.has(slot.id)){
          if(state.stops.has(slot.id))rounds.watch(slot.id,slot.npc!.roleId??slot.roleId,now,state.cells);
          else rounds.cancel(slot.id);
        }
      }
    }
    return this.get(shift);
  }
}
