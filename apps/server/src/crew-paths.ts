import {servicePositions,type Collision} from "./movement.js";
import {near} from "./floor-work.js";
import {activeDishMachine,dishPitModel} from "./dish-machine.js";
import {exteriorDoors} from "./trash-bags.js";

type Point={x:number,y:number};
type CrewPosition=Point & {id:string};
type Slot={id:string,roleId:string,slotIndex:number,staffing:string,
  npc?:{roleId?:string,activityId?:string|null,tableObjectId?:string|null,leadingPartyId?:string,pickup?:string,returnTo?:string,
    workSpot?:Point & {reach:number},stop?:string,applianceId?:string}|null};
type ObjectSite=Point & {id:string,definitionId:string,rotation:number};
type Floor={objects?:ObjectSite[],tableSlides?:unknown,collision?:Collision,entrance?:Partial<Point>,walls?:unknown};
type Node=Point & {edges:number[]};
type State={key:string,graph:Map<number,Node>,entry:number,cells:Map<string,number>,stops:Map<string,string>,lastStep:number};
const jobs:Record<string,string>={
  "cook-knife-prep":"prep","cook-heat-control":"range","chef-plate-inspection":"pass",
  "server-beverage-discovery":"service-station","host-busser-arrival-dialogue":"host-stand",
};
const homes:Record<string,string[]>={
  "host-busser":["host-stand","dining"],server:["service-station","pass"],manager:["dining"],
  dishwasher:["dish-machine"],chef:["pass"],cook:["range","prep"],
};
const tables=new Set(["table-two","table-four","booth","banquette"]);
const counters=new Set(["host-stand","service-station","range","prep","pass","dish-machine"]);
const gap=(a:Point,b:Point)=>(a.x-b.x)**2+(a.y-b.y)**2;

// Build only the reachable aisle network. A static furniture or wall change
// invalidates it, whereas moving employees and additional snapshots do not.
function aisles(map:Collision,entry:Partial<Point>){
  const {width,height,cells,boxes}=map;
  const graph=new Map<number,Node>();
  for(let i=0;i<width*height;i++){
    const x=i%width+.5,y=Math.floor(i/width)+.5;
    if((cells[i]!&16) || boxes.some(b=>x>b[0]! && x<b[2]! && y>b[1]! && y<b[3]!))continue;
    graph.set(i,{x,y,edges:[]});
  }
  for(const [i,p] of graph){
    const link=(j:number,out:number,back:number)=>{
      const to=graph.get(j);
      if(!to || (cells[i]!&out) || (cells[j]!&back))return;
      p.edges.push(j);
      to.edges.push(i);
    };
    if(p.x+1<width)link(i+1,2,8);
    link(i+width,4,1);
  }
  let start=Math.floor(entry.x??0)+width*Math.floor(entry.y??0);
  if(!graph.has(start))start=graph.keys().next().value??-1;
  const seen=new Set<number>([start]);
  for(const i of seen)for(const j of graph.get(i)?.edges??[])seen.add(j);
  for(const i of graph.keys())if(!seen.has(i))graph.delete(i);
  return {graph,start};
}

// The sign faces local -Z. Staff stand on +Z, behind the sign and on the
// control side of each appliance. Runners collect food opposite the chef.
function workingSide(item:ObjectSite|undefined,role:string,box:number[]|undefined){
  if(!item || !(counters.has(item.definitionId) || dishPitModel(item.definitionId)))return;
  const sign=item.definitionId==="pass" && role==="server"?-1:1;
  const angle=(item.rotation??0)*Math.PI/180;
  const dx=-Math.round(Math.sin(angle))*sign,dy=Math.round(Math.cos(angle))*sign;
  const edge=box?(dx?box[2]!-box[0]!:box[3]!-box[1]!)/2:.5;
  return {dx,dy,edge};
}

function station(slot:Slot,objects:ObjectSite[],map:Collision,layout:Floor,state:State){
  const role=slot.npc?.roleId??slot.roleId;
  const spot=slot.npc?.workSpot;
  if(spot && slot.npc?.stop){
    // Cleaning uses a coordinate stop. Keep its task id and reach but face
    // the fixture when the stop is exactly at its center.
    const box=map.boxes.find(b=>Math.abs((b[0]!+b[2]!)/2-spot.x)<.001 && Math.abs((b[1]!+b[3]!)/2-spot.y)<.001);
    const item=box && objects.find(o=>Math.abs(box[0]!+.2-o.x)<.001 && Math.abs(box[1]!+.2-o.y)<.001);
    return {...spot,side:workingSide(item,role,box),stop:slot.npc.stop};
  }
  const job=slot.npc?.returnTo??slot.npc?.pickup??(slot.npc?.leadingPartyId?undefined:jobs[slot.npc?.activityId??""]);
  if(job==="trash-exit"){
    // Prefer a back door. If a remodel cut its aisle off, a reachable
    // front entrance is preferable to disposing through an interior wall.
    const exits=exteriorDoors({width:map.width,height:map.height,walls:layout.walls});
    const door=exits.find(p=>state.graph.has(Math.floor(p.x)+map.width*Math.floor(p.y)));
    if(door)return {...door,stop:job,side:undefined};
    return {x:map.width/2,y:map.height/2,side:undefined,stop:"",reach:0};
  }
  const table=!job && ["host-busser","server","manager"].includes(role) && slot.npc?.tableObjectId;
  const bases=homes[role]??["host-stand"];
  const type=job??bases[slot.slotIndex%bases.length];
  const choices=type==="dish-machine"?[]:objects.filter(o=>type==="dining"?tables.has(o.definitionId):o.definitionId===type);
  const index=type==="dining" && role==="host-busser"?Math.floor(choices.length/2):slot.slotIndex;
  // A missing target must never count as reaching that table at a home station.
  const item=table?objects.find(o=>o.id===table):
    (slot.npc?.applianceId && objects.find(o=>o.id===slot.npc?.applianceId)) ||
    (type==="dish-machine"?activeDishMachine(objects):choices[index%choices.length]) ||
    (role==="server" && type!=="dish-machine" && objects.find(o=>["service-station","pass"].includes(o.definitionId)));
  const stop=slot.npc?.applianceId||table||type||"";
  if(!item)return {x:map.width/2,y:map.height/2,side:undefined,stop:"",reach:0};
  // Object coordinates are the upper left. The collision box includes equal
  // padding around each side and follows rotated and temporarily slid tables.
  const box=map.boxes.find(b=>Math.abs(b[0]!+.2-item.x)<.001 && Math.abs(b[1]!+.2-item.y)<.001);
  return {x:box?(box[0]!+box[2]!)/2:item.x+.5,y:box?(box[1]!+box[3]!)/2:item.y+.5,
    side:workingSide(item,role,box),stop,
    reach:box?Math.max(box[2]!-box[0]!,box[3]!-box[1]!)/2+1.4:2};
}

function advance(state:State,slot:Slot,target:ReturnType<typeof station>,occupied:Set<number>,clearance:Map<number,number>,layout:Floor){
  const {graph,cells,entry}=state;
  state.stops.delete(slot.id);
  const start=cells.get(slot.id);
  if(start!==undefined)occupied.delete(start);
  const via=new Map<number,number>();
  if(start!==undefined)via.set(start,start);
  let best=-1,cost=Infinity,canReach=false;
  // Initial placement can use any connected free square. Once in the room a
  // worker must walk one cardinal edge at a time, including while yielding.
  for(const i of start===undefined?graph.keys():via.keys()){
    const p=graph.get(i)!;
    const d=clearance.get(i)??Infinity;
    if(occupied.has(i) || (d<.9**2 && i!==start))continue;
    const wrongSide=target.side && (p.x-target.x)*target.side.dx+(p.y-target.y)*target.side.dy<target.side.edge;
    const distance=gap(p,target);
    const inRange=distance<=target.reach**2;
    const blocked=inRange && layout.walls &&
      !near({position_x:p.x,position_y:p.y},{...target,label:target.stop},layout);
    // A free side of the counter is better than a tile outside working
    // range on the preferred side. A nearby person still has right of way.
    const value=distance+(!inRange || blocked?1000:0)+(wrongSide?12:0)+(i===entry?18:0)+(d<1.4**2?2000*(2-d):0);
    if(value<cost){best=i;cost=value;canReach=inRange && !blocked}
    if(start!==undefined)for(const j of p.edges)if(!via.has(j))via.set(j,i);
  }
  if(best<0)return;
  const destination=best;
  if(start!==undefined)while(via.get(best)!==start)best=via.get(best)!;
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
      const {x,y}=state.graph.get(i)!;
      return {id,x,y};
    });
  }
  update(shift:string,layout:Floor,slots:Slot[],workers:{x?:number,y?:number,position_x?:number,position_y?:number}[],now:number):CrewPosition[]{
    const map=layout.collision;
    const roster=slots.filter(s=>s.staffing==="npc" && s.npc);
    if(!map || !roster.length){this.clear(shift);return []}
    const key=JSON.stringify([map.width,map.height,map.cells,map.boxes,layout.entrance]);
    let state=this.shifts.get(shift);
    if(!state || state.key!==key){
      const {graph,start}=aisles(map,layout.entrance??{});
      const cells=new Map(state?.cells);
      for(const [id,i] of cells)if(!graph.has(i))cells.delete(id);
      state={key,graph,entry:start,cells,stops:new Map(),lastStep:now};
      this.shifts.set(shift,state);
    }
    for(const id of state.cells.keys())if(!roster.some(s=>s.id===id)){state.cells.delete(id);state.stops.delete(id)}
    const ms=1000/Math.max(.5,Math.min(3,map.speed||2));
    const steps=Math.floor((now-state.lastStep)/ms);
    if(steps<1 && roster.length===state.cells.size)return this.get(shift);
    // No burst of catch-up movement after a reconnect. More frequent view
    // requests and per-client fanout must never accelerate a coworker.
    if(steps>0)state.lastStep+=steps*ms;
    const objects=servicePositions(layout.objects??[],layout.tableSlides);
    const targets=roster.map(slot=>station(slot,objects,map,layout,state));
    const occupied=new Set(state.cells.values());
    const clearance=new Map<number,number>();
    for(const w of workers){
      const x=w.x??w.position_x,y=w.y??w.position_y;
      if(x==null || y==null)continue;
      const a=Math.floor(x),b=Math.floor(y),source=map.cells[b*map.width+a]!;
      for(let j=b-1;j<=b+1;j++)for(let i=a-1;i<=a+1;i++){
        if(i<0 || i>=map.width)continue;
        const k=j*map.width+i,p=state.graph.get(k);
        if(!p)continue;
        // No yielding to a passerby on the other side of a closed wall.
        const dest=map.cells[k]!;
        if((i>a && ((source&2)||(dest&8))) || (i<a && ((source&8)||(dest&2))) ||
          (j>b && ((source&4)||(dest&1))) || (j<b && ((source&1)||(dest&4))))continue;
        clearance.set(k,Math.min(clearance.get(k)??Infinity,gap(p,{x,y})));
      }
    }
    for(let n=0;n<Math.max(1,Math.min(3,steps));n++){
      for(const [i,slot] of roster.entries()){
        if(steps<1 && state.cells.has(slot.id))continue;
        advance(state,slot,targets[i]!,occupied,clearance,layout);
      }
    }
    return this.get(shift);
  }
}
