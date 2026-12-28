import type { Database, FurnitureDefinition, Snapshot } from "./types.js";
import {passCounters,prepCounters,ranked} from "./equipment-ranks.js";
import {avoidGroundFixtures,stairLanes,stairSteps,STOREY,type CommercialGround} from "./commercial-walk.js";
import {servicePositions} from "./movement.js";
import { canHeat } from "./burners.js";
import {readFileSync} from "node:fs";
import {dishPitModel} from "./dish-machine.js";
import {barSections,counterId,expandStools,diningApproach} from "./dining-tables.js";
import {blockedTables} from "./table-blocks.js";
import type {IceMachine} from "./recovery-spots.js";

type Point = { x: number; y: number; elevation?:number };
export interface CheckSpot extends Point {
  id: string;
  label: string;
  kind: "table" | "kitchen";
  markerX: number;
  markerY: number;
  reach?: number;
  tableObjectId?: string;
}

const directions = [[1, 0], [0, 1], [-1, 0], [0, -1]] as const;
const edges = ["east", "south", "west", "north"];
const openings = ["door", "service-door", "arch"];
const tableSides:Record<string,string[]>=JSON.parse(readFileSync("packages/game-data/core/table-service.json","utf8"));
const counters=new Set(["host-stand","service-station","pos-terminal","office-desk","manager-console",...passCounters,...prepCounters,"convection-oven","three-comp-sink","espresso","dry-storage-rack","mop-bucket","broom","vacuum","bain-marie",
  "walkin-rack","mop-sink","chemical-cabinet","recycling","glass-rack-system","linen-storage","bar-well"]);
export const INTERACTION_RADIUS=.85;

const stationModel=(def:FurnitureDefinition)=>!!(def.burners || counters.has(def.id) || dishPitModel(def.id));
function canServe(id:string,side:number,offset:number){
  const sides=tableSides[id];
  if(!sides)return diningApproach(id,side,Math.abs(offset));
  // A seat centered on every side leaves only the gaps near the corners.
  return sides.length?sides.includes(edges[side]!):offset<0 || offset>=1;
}

// Builder metadata only. The edge masks are in unrotated model space,
// east/south/west/north. Each bit is one usable tile along that face.
export function serviceEdges(def:FurnitureDefinition){
  if(def.id==="bar-well")return "well";
  if(barSections.has(def.id))return "stools";
  if(stationModel(def))return passCounters.includes(def.id)?"pass":"front";
  if(def.category!=="Dining" || def.id.includes("chair") || !def.stats.seats)return;
  return edges.map((_,side)=>{
    const n=side%2?def.width:def.height;
    let mask=0;
    for(let i=0;i<n;i++)if(canServe(def.id,side,i+.5-n/2))mask|=1<<i;
    return mask;
  });
}

function center(cell: number, width: number): Point {
  return { x: cell % width + 0.5, y: Math.floor(cell / width) + 0.5 };
}

// Return the waypoints after the current position. Keep the first and last
// partial tiles on the route so a manual stop between cell centers is safe.
export function walkPath(
  from: Point, to: Point, width: number, height: number,
  canTraverse: (fromX: number, fromY: number, toX: number, toY: number) => boolean,
): Point[] | null {
  const inside = (p: Point) => p.x >= 0 && p.y >= 0 && p.x < width && p.y < height;
  if (!Number.isInteger(width) || !Number.isInteger(height) || !inside(from) || !inside(to)) return null;
  const start = Math.floor(from.y) * width + Math.floor(from.x);
  const goal = Math.floor(to.y) * width + Math.floor(to.x);
  const first = center(start, width), last = center(goal, width);
  if (!canTraverse(from.x, from.y, from.x, from.y)) return null;
  if (start === goal) {
    if (from.x === to.x && from.y === to.y) return [];
    return canTraverse(from.x, from.y, to.x, to.y) ? [{ x: to.x, y: to.y }] : null;
  }
  if (!canTraverse(from.x, from.y, first.x, first.y) || !canTraverse(last.x, last.y, to.x, to.y)) return null;

  // A* on cell centers. A cardinal edge crosses exactly one boundary; going
  // diagonally between cells could skip either wall bordering the corner.
  const count = width * height;
  const cost = new Float64Array(count).fill(Infinity);
  const estimate = new Float64Array(count);
  const via = new Int32Array(count);
  const open = new Set([start]);
  cost[start] = 0;
  while (open.size) {
    let current = -1;
    for (const cell of open) {
      if (current < 0 || estimate[cell]! < estimate[current]! ||
          (estimate[cell] === estimate[current] && cost[cell]! > cost[current]!)) current = cell;
    }
    if (current === goal) {
      const path: Point[] = [];
      if (last.x !== to.x || last.y !== to.y) path.push({ x: to.x, y: to.y });
      for (let cell = goal; cell !== start; cell = via[cell]!) path.push(center(cell, width));
      if (first.x !== from.x || first.y !== from.y) path.push(first);
      return path.reverse();
    }
    open.delete(current);
    const { x, y } = center(current, width);
    const steps = cost[current]! + 1;
    for (const [dx, dy] of directions) {
      const nx = x + dx, ny = y + dy;
      if (nx < 0 || ny < 0 || nx >= width || ny >= height) continue;
      const next = current + dx + dy * width;
      if (steps >= cost[next]! || !canTraverse(x, y, nx, ny)) continue;
      cost[next] = steps;
      estimate[next] = steps + Math.abs(nx - last.x) + Math.abs(ny - last.y);
      via[next] = current;
      open.add(next);
    }
  }
  return null;
}

type Layout = {
  width: number; height: number;
  entrance?: Partial<Point>;
  cells: (Point & { walkable: number; roomTag: string })[];
  walls: (Point & { edge: string; openingType: string })[];
  objects: (Point & { level?:number; id?: string; definitionId: string; rotation: number; rank?:number; state?:string; wear?:number })[];
};
type Anchor = { level:number; elevation?:number; markerX: number; markerY: number; approaches: number[]; reach:number; tableObjectId?: string };
type Table = Anchor & { seats: number };

// A live room shares its immutable walls and cells. Reuse the same traversal
// for work positions, crew, and host tables until slides or equipment change.
// Editors and proposed placements may change any tile and bypass this path.
const routes=new WeakMap<Layout["walls"],{cells:Layout["cells"],furniture:ReadonlyMap<string,FurnitureDefinition>,
  key:string,site:unknown,access:ReturnType<typeof traceFloor>}>();
export function floorAccess(layout: Snapshot["layout"], furnitureById: ReadonlyMap<string, FurnitureDefinition>) {
  const {width,height,cells,walls,objects,entrance}=layout as Layout;
  if(!cells || !walls || !Object.isFrozen(cells) || !Object.isFrozen(walls))return traceFloor(layout,furnitureById);
  const key=JSON.stringify([width,height,entrance,(layout.site as CommercialGround["site"])?.stairs,layout.site?layout.outside:undefined,layout.site?layout.parking:undefined,layout.walkToWork,layout.tableSlides,layout.iceMachine,
    objects.map(o=>[o.id,o.definitionId,o.rank,o.level,o.x,o.y,o.rotation,canHeat(o.state??"operational",o.wear??0)])]);
  const prior=routes.get(walls);
  if(prior && prior.site===layout.site && prior.cells===cells && prior.furniture===furnitureById && prior.key===key)return prior.access;
  const access=traceFloor(layout,furnitureById);
  routes.set(walls,{cells,site:layout.site,furniture:furnitureById,key,access});
  return access;
}

// Admissions and floor visits must agree on which table can actually be served.
function traceFloor(layout: Snapshot["layout"], furnitureById: ReadonlyMap<string, FurnitureDefinition>) {
  const { width, height, cells, walls, objects, entrance:door } = layout as Layout;
  if (!width || !height) return null;
  const site=layout.site as import("./commercial-site-record.js").CommercialSite|undefined;
  const levels=[{cells,walls},...site?.upper??[]];
  const area=width*height;
  const count=area*levels.length;
  const index=(x:number,y:number,level=0)=>x>=0&&x<width&&y>=0&&y<height&&level>=0&&level<levels.length
    ?level*area+y*width+x:-1;
  const point=(n:number):Point=>{
    const level=Math.floor(n/area);
    return {...center(n%area,width),...(level?{elevation:level*STOREY}:{})};
  };
  const free=new Uint8Array(count);
  const room:string[]=[];
  if(site){
    free.fill(1,0,area);
    room.length=count;
    room.fill("outdoor",0,area);
  }
  for(const [level,layer] of levels.entries())for(const cell of layer.cells){
    const n=index(cell.x,cell.y,level);
    free[n]=cell.walkable?1:0;
    room[n]=cell.roomTag;
  }
  const stairs=site?.stairs??[];
  const lanes=stairLanes(stairs,width,height);
  if(site)avoidGroundFixtures(free.subarray(0,area),width,layout as CommercialGround);
  for(const f of stairs)for(const level of [f.level,f.level+1])for(let dy=1;dy<=6;dy++){
    const start=index(f.x,f.y+dy,level);
    if(start>=0)free.fill(0,start,start+3);
  }
  const ice=layout.iceMachine as IceMachine|null;
  if(ice)for(let y=ice.y;y<ice.y+ice.height;y++)for(let x=ice.x;x<ice.x+ice.width;x++)free[index(x,y)]=0;
  const fixtures = servicePositions(objects,layout.tableSlides).flatMap(obj => {
    const def = ranked(furnitureById.get(obj.definitionId),obj.rank);
    if (!def) return [];
    const turned = obj.rotation === 90 || obj.rotation === 270;
    const w = turned ? def.height : def.width, h = turned ? def.width : def.height;
    for (let y = obj.y; y < obj.y + h; y++) {
      for (let x = obj.x; x < obj.x + w; x++) free[index(x, y,obj.level)] = 0;
    }
    return [{ id:obj.id, level:obj.level??0, x: obj.x, y: obj.y, w, h, turn:obj.rotation/90, def, working:canHeat(obj.state??"operational",obj.wear??0) }];
  });

  // Treat one-sided wall records as blocking both ways, like live movement.
  const blocked = new Uint8Array(count);
  let entrance = -1, priority = Infinity;
  for (const [level,layer] of levels.entries())for(const wall of layer.walls){
    const n = index(wall.x,wall.y,level);
    const opening = openings.indexOf(wall.openingType);
    if (opening >= 0) {
      if (!level && free[n] && opening < priority) { entrance = n; priority = opening; }
      continue;
    }
    const side = edges.indexOf(wall.edge);
    const dir = directions[side];
    if (!dir) continue;
    blocked[n] = blocked[n]! | (1 << side);
    const neighbor = index(wall.x + dir[0], wall.y + dir[1],level);
    if (neighbor >= 0) blocked[neighbor] = blocked[neighbor]! | (1 << ((side + 2) % 4));
  }
  // Only exterior openings count for admission. Use the same public entry
  // as the guest actors, even when the owner adds internal doorways.
  if(door){
    const entry=index(Math.floor(door.x??-1),Math.floor(door.y??-1));
    entrance=free[entry]?entry:-1;
  }
  const reached=new Uint8Array(count);
  function adjacent(n:number,offer:(next:number)=>void){
    for(let side=0;side<4;side++){
      if(blocked[n]!&(1<<side))continue;
      const [dx,dy]=directions[side]!;
      const next=index(n%width+dx,Math.floor(n/width)%height+dy,Math.floor(n/area));
      if(free[next])offer(next);
    }
    const other=lanes.get(n);
    if(other!==undefined && free[other])offer(other);
  }
  function component(start:number){
    const group=[start];
    reached[start]=1;
    const visit=(next:number)=>{if(!reached[next]){reached[next]=1;group.push(next)}};
    for(const n of group)adjacent(n,visit);
    return group;
  }
  // A changed destination can arrive while the actor is between landings.
  // Enter the route at the next landing in the direction of travel.
  function route(from:Point,to:Point):Point[]|null{
    const at=(p:Point)=>index(Math.floor(p.x),Math.floor(p.y),Math.round((p.elevation??0)/STOREY));
    const path:Point[]=[];
    let start=at(from);
    const goal=at(to);
    if(!reached[goal])return null;
    if(!reached[start] && from.elevation){
      const f=stairs.find(s=>from.x>s.x&&from.x<s.x+3&&from.y>s.y+1&&from.y<s.y+7&&
        Math.abs(from.elevation!-(s.level+(s.y+7-from.y)/6)*STOREY)<.05);
      if(!f)return null;
      const down=(to.elevation??0)<=f.level*STOREY;
      const bottom=index(Math.floor(from.x),f.y+7,f.level);
      if(!lanes.has(bottom))return null;
      const ramp=stairSteps(bottom,width,height);
      for(const {x,y,elevation} of down?ramp.reverse():ramp){
        if(down?y>from.y:y<from.y)path.push({x,y,elevation:elevation!});
      }
      start=down?bottom:lanes.get(bottom)!;
    }
    if(!reached[start])return null;
    const prev=new Map<number,number>([[start,start]]);
    for(const n of prev.keys()){
      if(n===goal)break;
      adjacent(n,next=>{if(!prev.has(next))prev.set(next,n)});
    }
    if(!prev.has(goal))return null;
    const steps=[goal];
    while(steps.at(-1)!==start)steps.push(prev.get(steps.at(-1)!)!);
    let last=start;
    for(const n of steps.reverse()){
      if(lanes.get(last)===n){
        const upward=n>last;
        const ramp=stairSteps(upward?last:n,width,height);
        for(const {x,y,elevation} of upward?ramp:ramp.reverse())path.push({x,y,elevation:elevation!});
      }
      const p=point(n);
      if(n!==start||p.x!==from.x||p.y!==from.y)path.push(p);
      last=n;
    }
    const end=path.at(-1)??from;
    if(end.x!==to.x||end.y!==to.y)path.push({...to});
    return path;
  }
  // A shell without a usable door may have an isolated corner. Use the
  // largest connected floor area instead of stacking all parties there.
  let reachable: number[] = [];
  if (entrance >= 0) reachable = component(entrance);
  else {
    for (let n = 0; n < free.length; n++) {
      if (!free[n] || reached[n]) continue;
      const group = component(n);
      if (group.length > reachable.length) reachable = group;
    }
    reached.fill(0);
    for (const n of reachable) reached[n] = 1;
  }
  if (!reachable.length) return null;

  // Counter modules share a two-cell end with a well or the next section.
  // Resolve runs once per layout, even if the player built them right to left.
  // A broken blender does not remove seated guests or split the counter.
  const bars=fixtures.filter(o=>o.def.id==="bar-well" || barSections.has(o.def.id));
  const attached=new Set<string>();
  const counterWells:Record<string,string[]>={};
  if(bars.some(o=>o.def.id!=="bar-well")){
    const joints=new Map<string,typeof bars[number]>();
    for(const o of bars)joints.set([o.level,o.turn,o.x,o.y].join(),o);
    const queue=bars.filter(o=>o.def.id==="bar-well");
    const links=new Map<typeof bars[number],typeof bars>();
    for(const o of bars){
      const vertical=o.turn%2!==0;
      const x=o.x+(vertical?0:o.w),y=o.y+(vertical?o.h:0);
      const next=joints.get([o.level,o.turn,x,y].join());
      if(!next)continue;
      const divider=vertical?8:4;
      if([0,1].some(d=>blocked[index(x+(vertical?d:0),y+(vertical?0:d),o.level)]! & divider))continue;
      links.set(o,[...links.get(o)??[],next]);
      links.set(next,[...links.get(next)??[],o]);
    }
    for(const well of queue){
      if(!well.id || attached.has(well.id))continue;
      const component=[well],wellIds:string[]=[];
      for(const o of component){
        if(!o.id || attached.has(o.id))continue;
        attached.add(o.id);
        if(o.def.id==="bar-well")wellIds.push(o.id);
        else counterWells[o.id]=wellIds;
        component.push(...links.get(o)??[]);
      }
    }
  }
  // A worker stands at an open edge of a rotated footprint. Prefer the
  // middle of that edge and leave other sides free for adjacent tables.
  const tables: Table[] = [];
  const stations: (Anchor & { rank: number })[] = [];
  const interactionPoints:Record<string,Point[]>={};
  if(ice && layout.walkToWork)interactionPoints[ice.id]=ice.front.filter(p=>reached[index(Math.floor(p.x),Math.floor(p.y))]);
  for (const { id, level, x, y, w, h, turn, def, working } of fixtures) {
    const storey={level,...(level?{elevation:level*STOREY}:{})};
    const dining = def.category === "Dining" && !def.id.includes("chair") && (def.stats.seats ?? 0) > 0;
    const station=!!layout.walkToWork && stationModel(def);
    if (!dining && def.category !== "Kitchen" && !station) continue;
    const markerX = x + w / 2, markerY = y + h / 2;
    const approaches: number[] = [];
    const rail:Point[]|undefined=station && def.id==="bar-well"?[]:undefined;
    const stools=barSections.has(def.id);
    let stoolAccess=0;
    function add(cx: number, cy: number, toward: number) {
      const n = index(cx,cy,level);
      if(!reached[n] || (blocked[n]! & (1 << toward)))return;
      // Rotate the standing side into model space. Controls face +Z. A
      // pass has two working faces for cooks and runners, never its ends.
      const side=(toward+2-turn+4)%4;
      // The numbered rail faces the runners. Keep its approach separate from
      // the bottle side even on a rotated well or beside a solid divider.
      if(stools && side===3)stoolAccess++;
      if(stools && side!==1)return;
      if(rail && side===3){rail.push(point(n));return;}
      if(station && side!==1 && !(passCounters.includes(def.id) && side===3))return;
      if(dining && layout.walkToWork && !canServe(def.id,side,toward%2?cx+.5-markerX:cy+.5-markerY))return;
      approaches.push(n);
    }
    for (let i = 0; i < w; i++) { add(x + i, y + h, 3); add(x + i, y - 1, 1); }
    for (let j = 0; j < h; j++) { add(x + w, y + j, 2); add(x - 1, y + j, 0); }
    const distance = (n: number) => (n % width + 0.5 - markerX) ** 2 + (Math.floor(n / width)%height + 0.5 - markerY) ** 2;
    if(stools && (!id || !attached.has(id) || stoolAccess<def.width))approaches.length=0;
    approaches.sort((a, b) => distance(a) - distance(b));
    if(id && layout.walkToWork && (dining || station))interactionPoints[id]=approaches.map(n=>point(n));
    if(id && rail)interactionPoints[id+":pickup"]=rail.sort((a,b)=>
      Math.hypot(a.x-markerX,a.y-markerY)-Math.hypot(b.x-markerX,b.y-markerY));
    if(!approaches.length || (!dining && def.category!=="Kitchen"))continue;
    if (!working) continue;
    if (dining && door && entrance<0) continue;
    const reach=Math.max(w,h)/2+1.85;
    if(def.id==="bar-pair" && id){
      for(const side of [-1,1]){
        const tableObjectId=side===1?id+"/2":id;
        const dx=[1,0,-1,0][turn]!*side*.75,dy=[0,1,0,-1][turn]!*side*.75;
        const close=approaches.slice().sort((a,b)=>{
          const dist=(n:number)=>Math.hypot(point(n).x-markerX-dx,point(n).y-markerY-dy);
          return dist(a)-dist(b);
        });
        if(layout.walkToWork)interactionPoints[tableObjectId]=close.map(n=>point(n));
        tables.push({...storey,markerX:markerX+dx,markerY:markerY+dy,approaches:close,reach,tableObjectId,seats:1});
      }
    }else if (dining) tables.push({...storey, markerX, markerY, approaches, reach, ...(id?{tableObjectId:id}:{}), seats:def.stats.seats! });
    else stations.push({...storey, markerX, markerY, approaches, reach, rank: def.burners ? 0 : def.id.includes("prep") ? 1 : 2 });
  }
  stations.sort((a, b) => a.rank - b.rank);
  tables.sort((a,b)=>a.level-b.level || a.markerY-b.markerY || a.markerX-b.markerX);
  return {width,height,room,index,point,route,reached,reachable,tables:tables as readonly Table[],stations,fixtures,blocked,interactionPoints,counterWells};
}

export function accessibleStalls(layout:Snapshot["layout"], furnitureById:ReadonlyMap<string,FurnitureDefinition>) {
  const room=layout.restroom as {x:number;y:number;stalls?:Point[]}|undefined;
  if(!room)return [];
  const floor=floorAccess(layout,furnitureById);
  if(!floor)return [];
  if(room.stalls)return room.stalls.flatMap((s,i)=>floor.reached[floor.index(s.x,s.y)]?[i]:[]);
  return [1,2].every(y=>floor.reached[floor.index(room.x+1,room.y+y)])?[0]:[];
}

export function restroomAccessible(layout:Snapshot["layout"], furnitureById:ReadonlyMap<string,FurnitureDefinition>) {
  return accessibleStalls(layout,furnitureById).length>0;
}

export function diningTables(layout:Snapshot["layout"], furnitureById:ReadonlyMap<string,FurnitureDefinition>) {
  const result=floorAccess(layout,furnitureById);
  return result?.tables.flatMap(({tableObjectId,seats,level},i)=>tableObjectId?[{tableObjectId,seats,...(level?{level}:{}),label:"T"+(i+1)}]:[])??[];
}

// A joined table may have slid past a neighbour. Keep every assigned number
// first, then assign the free tables in the same order the host offers them.
function numberTables(all:ReturnType<typeof diningTables>,occupied:Map<string,string|null>){
  const free=all.filter(t=>!occupied.has(t.tableObjectId)).sort((a,b)=>a.seats-b.seats);
  const used=new Set(occupied.values());
  for(const table of [...free,...all.filter(t=>occupied.has(t.tableObjectId))]){
    const fixed=occupied.get(table.tableObjectId);
    if(fixed){table.label=fixed;continue;}
    let i=1;
    while(used.has(table.label))table.label="T"+(i++);
    used.add(table.label);
  }
  return free;
}

// Read the snapshot without making a reservation or changing the rotation.
export function hostFloorTables(state:Snapshot,furnitureById:ReadonlyMap<string,FurnitureDefinition>){
  const all=diningTables({...state.layout,walkToWork:true},furnitureById);
  const occupied=new Map<string,string|null>();
  const parties=new Map<string,string>();
  for(const task of state.tasks){
    const surface=String((task.context as {surface?:string})?.surface);
    if(task.state==="claimed" && /^(chairs|table):/.test(surface))occupied.set(surface.slice(surface.indexOf(":")+1),null);
  }
  for(const table of state.trainingTables){
    occupied.set(table.tableObjectId,table.tableLabel);
    occupied.set(table.tableObjectId+"/2",null);
  }
  for(const party of state.parties){
    const members=Array.isArray(party.tables) && party.tables.length?party.tables:[{tableObjectId:party.tableObjectId,label:party.tableLabel}];
    for(const member of members)if(member.tableObjectId){
      occupied.set(member.tableObjectId,member.label);
      parties.set(member.tableObjectId,String(party.id));
    }
  }
  numberTables(all,occupied);
  return all.map(t=>({...t,held:occupied.has(t.tableObjectId),partyId:parties.get(t.tableObjectId)??null}));
}

// Admissions and training allocate from one pool in a write transaction.
// A trainee holds a physical table without creating a guest, check or cover.
export function freeTables(db:Database,shiftId:string,layout:Snapshot["layout"],furnitureById:ReadonlyMap<string,FurnitureDefinition>){
  const parties=db.prepare(`SELECT p.id,p.size,p.state,p.table_label,t.object_id FROM parties p
    LEFT JOIN party_tables t ON t.party_id=p.id WHERE p.service_shift_id=? AND p.departed_at IS NULL
    AND p.state<>'walked-out' ORDER BY p.size DESC,p.created_at,p.id`).all(shiftId);
  const training=db.prepare("SELECT object_id,table_label FROM training_tables WHERE service_shift_id=?").all(shiftId);
  // Previewing leaves the table available. While someone is actually wiping
  // the seats, neither a training drill nor a new party can sit on them.
  const wiping=db.prepare(`SELECT substr(json_extract(context_json,'$.surface'),instr(json_extract(context_json,'$.surface'),':')+1) object_id, NULL AS table_label
    FROM service_tasks WHERE service_shift_id=? AND state='claimed'
    AND (json_extract(context_json,'$.surface') LIKE 'chairs:%' OR json_extract(context_json,'$.surface') LIKE 'table:%')`).all(shiftId);
  const joined=db.prepare(`SELECT t.party_id,t.object_id,t.table_label,t.seats,t.second_stool FROM party_group_tables t JOIN parties p ON p.id=t.party_id
    WHERE p.service_shift_id=? AND p.departed_at IS NULL AND p.state<>'walked-out'`).all(shiftId);
  const assigned=new Set(joined.map(row=>row.party_id));
  const occupied=new Map<string,string|null>();
  for(const row of [...wiping,...training]){
    occupied.set(String(row.object_id),row.table_label?String(row.table_label):null);
    occupied.set(row.object_id+"/2",null);
  }
  for(const row of parties)if(row.object_id && !assigned.has(row.id)){
    occupied.set(String(row.object_id),String(row.table_label));
    if(Number(row.size)>1)occupied.set(row.object_id+"/2",null);
  }
  for(const row of joined)for(const t of expandStools(String(row.object_id),String(row.table_label),Number(row.seats),!!row.second_stool))
    occupied.set(t.tableObjectId,t.label);
  const tables=numberTables(diningTables({...layout,walkToWork:true},furnitureById),occupied);
  // In a legacy save, seat existing parties before accepting new work.
  let blocked:Set<string>|undefined;
  for(const party of parties){
    if(party.object_id)continue;
    if(party.state==="waiting")blocked??=blockedTables(db,shiftId);
    const fits=(table:typeof tables[number])=>table.seats>=Number(party.size) && counterId(table.tableObjectId)===table.tableObjectId;
    let index=tables.findIndex(table=>fits(table) && (party.state!=="waiting" || !blocked?.has(table.tableObjectId)));
    if(index<0)index=tables.findIndex(fits); // A human can still use a blocked table.
    if(index<0)continue;
    const [table]=tables.splice(index,1);
    db.prepare("INSERT INTO party_tables(party_id,object_id) VALUES(?,?)").run(party.id!,table!.tableObjectId);
    db.prepare("UPDATE parties SET table_label=? WHERE id=?").run(table!.label,party.id!);
  }
  return tables;
}

// Work only from the public floor and occupied tables. Calls, deadlines and
// staff knowledge must never change which destinations appear on the map.
export function checkSpots(
  state: Snapshot,
  furnitureById: ReadonlyMap<string, FurnitureDefinition>,
  previous: readonly CheckSpot[] = [],
): CheckSpot[] {
  const result=floorAccess(state.layout,furnitureById);
  if(!result)return [];
  const {width,height,room,index,point:location,reached,reachable,stations}=result;
  // Assigning a check spot consumes a candidate only for this snapshot.
  const tables=[...result.tables];

  const tableAccess = new Set(tables.flatMap(table => table.approaches));
  const occupied = new Set<number>();
  const spots: CheckSpot[] = [];
  const assign = (id: string, label: string, kind: CheckSpot["kind"], n: number, marker?: Anchor) => {
    const point=location(n);
    occupied.add(n);
    spots.push({ id, label, kind, ...point, markerX: marker?.markerX ?? point.x, markerY: marker?.markerY ?? point.y,
      ...(state.layout.walkToWork?{reach:marker?.reach??1.25}:{}),
      ...(marker?.tableObjectId?{tableObjectId:marker.tableObjectId}:{}) });
  };
  // A kitchen check still works in an unfurnished kitchen.
  function kitchenFallback() {
    let best = reachable[0]!, highest = -Infinity;
    for (const n of reachable) {
      const { x, y } = location(n);
      const distance = ((x / width) - .8) ** 2 + (y / height - .45) ** 2;
      const score = (room[n] === "kitchen" ? 4 : 0) - distance - (tableAccess.has(n) ? 25 : 0);
      if (score > highest) { best = n; highest = score; }
    }
    return best;
  }
  const kitchen = stations[0];
  const stationSide = kitchen?.approaches.find(n => !tableAccess.has(n)) ?? kitchen?.approaches[0];
  assign("kitchen", "Kitchen", "kitchen", stationSide ?? kitchenFallback(), kitchen);

  // The service supplies its last assignment. A departure must not move
  // another worker's destination. A customer without a seat gets no marker.
  const waiting = new Map(state.parties.map(p => [String(p.id), p]));
  const fits=(p:Record<string,unknown>,table:Table)=>{
    if(p.tableObjectId!==undefined && p.tableObjectId!==table.tableObjectId)return false;
    const seats=Array.isArray(p.tables) && p.tables[0]?.tableObjectId===table.tableObjectId
      ? p.tables.reduce((n,t)=>n+Number(t.seats),0):table.seats;
    return seats>=Number(p.size??1);
  };
  for (const old of previous) {
    const party = waiting.get(old.id);
    if (!party) continue;
    const n = index(Math.floor(old.x), Math.floor(old.y), Math.round((old.elevation??0)/STOREY));
    if (!reached[n] || occupied.has(n)) continue;
    const i = tables.findIndex(t => fits(party,t) && t.markerX === old.markerX && t.markerY === old.markerY && t.approaches.includes(n));
    if (i < 0) continue;
    assign(old.id, String(party.tableLabel), "table", n, tables.splice(i, 1)[0]);
    waiting.delete(old.id);
  }
  for (const [id, party] of waiting) {
    const i=tables.findIndex(t=>fits(party,t));
    if(i<0)continue;
    const marker=tables.splice(i,1)[0]!;
    const n=marker.approaches.find(cell=>!occupied.has(cell))??marker.approaches[0]!;
    assign(id, String(party.tableLabel), "table", n, marker);
  }
  return spots;
}
