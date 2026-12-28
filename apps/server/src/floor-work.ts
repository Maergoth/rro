import {ApiError,type Database} from "./types.js";
import type {ContentRegistry} from "./content.js";
import {servicePositions} from "./movement.js";
import {activeDishMachine} from "./dish-machine.js";
import {canHeat} from "./burners.js";
import {prepCounters,passCounters,ranked} from "./equipment-ranks.js";
import {floorAccess,INTERACTION_RADIUS} from "./floor-visits.js";
import {wallFixtures,type wallSwitch} from "./room-lighting.js";
import {counterId} from "./dining-tables.js";
import {prepareOnce} from "./statements.js";

type Point={x:number,y:number,elevation?:number,level?:number};
type Stop=Point & {label:string,reach:number,objectId?:string,objectIds?:string[]};
const labels:Record<string,string>={mop:"Mop bucket",broom:"Broom",vacuum:"Vacuum"};
export function toolsOnFloor(db:Database,shift:string){
  return db.prepare("SELECT tool,worker FROM floor_tools WHERE shift_id=? ORDER BY tool").all(shift);
}

// Build from the server's live positions and walls, never from input coordinates.
export function markWorkPoints(layout:Record<string,unknown>,reg:ContentRegistry){
  if(layout.interactionPoints)return;
  layout.walkToWork=true;
  layout.interactionRadius=INTERACTION_RADIUS;
  const floor=floorAccess(layout,reg.furnitureById);
  layout.interactionPoints=floor?.interactionPoints??{};
  if(floor && Object.keys(floor.counterWells).length)layout.counterWells=floor.counterWells;
  Object.assign(layout,wallFixtures(layout,floor));
}

export function setLighting(db:Database,registry:ContentRegistry,house:string,worker:any,layout:Record<string,unknown>,level:unknown){
  if(worker.kind!=="employee")throw new ApiError(403,"Staff only.");
  if(level!==0 && level!==1 && level!==2)throw new ApiError(400,"Select a light level.");
  markWorkPoints(layout,registry);
  const p=layout.lightSwitch as ReturnType<typeof wallSwitch>;
  if(!p || (worker.position_x-p.x)*p.dx+(worker.position_y-p.y)*p.dy<=0 ||
     !near(worker,{...p,label:"Light switch",reach:3},layout))throw new ApiError(409,"Move closer to the light switch.");
  db.prepare("UPDATE restaurants SET light_level=? WHERE id=?").run(level,house);
  return {lightLevel:level};
}

function clearLine(x:number,y:number,place:Point,layout:any){
  // Test the segment against the wall edge in either direction. A player
  // can reach across a worktop but cannot work through a partition.
  const left=Math.min(x,place.x)-1,right=Math.max(x,place.x);
  const top=Math.min(y,place.y)-1,bottom=Math.max(y,place.y);
  for(const wall of layout.walls){
    if(wall.x<left || wall.x>right || wall.y<top || wall.y>bottom)continue;
    if(wall.openingType==="door" || wall.openingType==="arch" || wall.openingType==="service-door")continue;
    const vertical=wall.edge==="east" || wall.edge==="west";
    const edge=(vertical?wall.x:wall.y)+Number(wall.edge==="east"||wall.edge==="south");
    const t=vertical?(edge-x)/(place.x-x):(edge-y)/(place.y-y);
    if(!(t>0 && t<1))continue;
    const offset=vertical?y+t*(place.y-y)-wall.y:x+t*(place.x-x)-wall.x;
    if(offset>=0 && offset<=1)return false;
  }
  return true;
}

export function near(worker:any,place:Stop,layout:any){
  const points:Point[]|undefined=place.objectId?layout.interactionPoints?.[place.objectId]:undefined;
  const elevation=place.elevation??(place.level!==undefined?place.level*3:points?.[0]?.elevation??0);
  if(Math.abs(Number(worker.elevation??0)-elevation)>.01)return false;
  if(elevation){
    const floor=layout.site?.upper?.[elevation/3-1];
    if(!floor)return false;
    layout={...layout,walls:floor.walls};
  }
  const x=Number(worker.position_x),y=Number(worker.position_y);
  if(Math.hypot(x-place.x,y-place.y)>place.reach || !clearLine(x,y,place,layout))return false;
  if(!place.objectId || !layout.interactionPoints)return true;
  return (points??[]).some(p=>(p.elevation??0)===elevation && Math.hypot(x-p.x,y-p.y)<=INTERACTION_RADIUS && clearLine(x,y,p,layout));
}

// A table's pending POS entry stays assigned until sent. It doesn't occupy
// the server's hands while walking, washing up or taking out equipment.
export function handsBusy(db:Database,shift:string,worker:string){
  return !!db.prepare(`SELECT 1 FROM service_tasks WHERE service_shift_id=? AND state='claimed' AND claimed_by_character_id=?
    AND NOT COALESCE(json_extract(context_json,'$.deferredOrder'),0)
    AND (json_extract(context_json,'$.panAt') IS NULL OR json_extract(context_json,'$.panAttended')=1) LIMIT 1`).get(shift,worker);
}

// Consult the same working bay and pickup points as the player. The
// installed bucket may have been moved or broken since the last route.
export function mopStation(db:Database,reg:ContentRegistry,shift:string,layout:Record<string,unknown>){
  if(db.prepare("SELECT 1 FROM floor_tools WHERE shift_id=? AND tool='mop'").get(shift))return;
  const bay=(layout.toolBays as {mop?:{x:number,y:number,objectId?:string}}|undefined)?.mop;
  if(!bay)return;
  if(bay.objectId){
    markWorkPoints(layout,reg);
    if(!(layout.interactionPoints as Record<string,Point[]>)[bay.objectId]?.length)return;
  }
  return {...bay,reach:2.55};
}

export function handleTool(db:Database,worker:any,layout:any,tool:unknown,operation:unknown,mopInUse=false){
  if(worker.kind!=="employee")throw new ApiError(403,"Staff only.");
  if(typeof tool!=="string" || !Object.hasOwn(labels,tool) || (operation!=="take" && operation!=="return"))
    throw new ApiError(400,"Select equipment at the cleaning station.");
  const {service_shift_id:id,character_id:person}=worker;
  const bay=layout.toolBays?layout.toolBays[tool]:layout.janitorDock;
  if(!bay)throw new ApiError(409,"This restaurant needs a working "+labels[tool]!.toLowerCase()+".");
  if(!near(worker,{...bay,reach:2.55},layout))
    throw new ApiError(409,"Walk to the cleaning station.");
  if(handsBusy(db,id,person))
    throw new ApiError(409,"Finish or release your task first.");
  if(operation==="return"){
    const changed=db.prepare("DELETE FROM floor_tools WHERE shift_id=? AND worker=? AND tool=?").run(id,person,tool);
    if(!changed.changes)throw new ApiError(409,"You aren't using that tool.");
  }else{
    if(tool==="mop" && mopInUse)throw new ApiError(409,"A coworker is using the mop.");
    const changed=db.prepare("INSERT OR IGNORE INTO floor_tools(shift_id,worker,tool) VALUES(?,?,?)").run(id,person,tool);
    if(!changed.changes)throw new ApiError(409,"That tool is in use or your hands are full.");
  }
  return {equipment:tool,operation};
}

function cookingSurface(obj:any,reg:ContentRegistry){
  return !!reg.furnitureById.get(obj.definitionId)?.burners && canHeat(obj.state,obj.wear);
}

export function atPass(reg:ContentRegistry,worker:any,layout:any,objectId:unknown){
  markWorkPoints(layout,reg);
  return layout.objects.some((o:any)=>o.id===objectId && passCounters.includes(o.definitionId)
    && canHeat(o.state??"operational",o.wear??0) && near(worker,furnitureStop(o,reg,"the pass"),layout));
}

// Empty trays can be returned at either station. A loaded one occupies the landing
// shelf until its carrier comes back. The orders never change hands here.
export function handleServingTray(db:Database,reg:ContentRegistry,worker:any,layout:any,payload:Record<string,unknown>){
  const {objectId,operation,size}=payload;
  const {service_shift_id:shift,character_id:person,serving_tray:tray,tray_at:parked}=worker;
  if(typeof objectId!=="string" || typeof operation!=="string" || !["take","return","lift"].includes(operation))
    throw new ApiError(400,"Choose a tray at the pass or drinks station.");
  markWorkPoints(layout,reg);
  const station=layout.objects.find((o:any)=>o.id===objectId && (passCounters.includes(o.definitionId) || o.definitionId==="service-station"));
  if(!station || !near(worker,furnitureStop(station,reg,"the tray stack"),layout))
    throw new ApiError(409,"Walk up to the tray stack at the pass or drinks station.");
  if(db.prepare("SELECT 1 FROM floor_tools WHERE shift_id=? AND worker=?").get(shift,person))
    throw new ApiError(409,"Return the cleaning tool before taking a tray.");
  const orders=db.prepare(`SELECT activity_id,phase_index,json_extract(context_json,'$.drinkCarried') drinks
    FROM service_tasks WHERE service_shift_id=? AND claimed_by_character_id=? AND state='claimed'
    AND NOT COALESCE(json_extract(context_json,'$.deferredOrder'),0)
    AND (json_extract(context_json,'$.panAt') IS NULL OR json_extract(context_json,'$.panAttended')=1)`).all(shift,person);
  if(orders.some(o=>o.activity_id!=="server-delivery-seat-match" || (!o.drinks && !o.phase_index)))
    throw new ApiError(409,"Finish or release the current task first.");
  let held=tray,at=null,message="";
  if(operation==="take"){
    if(size!=="small" && size!=="large")throw new ApiError(400,"Choose a small or large tray.");
    if(tray || orders.length)throw new ApiError(409,"Put down what you're carrying first.");
    held=station.definitionId==="service-station"?"small":"large";
    if(size!==held)throw new ApiError(409,"Take a small tray at the drinks station or a large tray at the kitchen pass.");
    if(db.prepare("SELECT 1 FROM shift_presences WHERE service_shift_id=? AND left_at IS NULL AND tray_at=?")
        .get(shift,objectId))throw new ApiError(409,"Another server's tray is on that stack.");
    message=held==="small"?"Small tray · 4 drinks or 2 plates.":"Large tray · 8 drinks or 4 plates.";
  }else if(operation==="return"){
    if(!tray || parked)throw new ApiError(409,"You aren't holding a tray.");
    if(orders.length){
      if(db.prepare("SELECT 1 FROM shift_presences WHERE service_shift_id=? AND left_at IS NULL AND tray_at=?").get(shift,objectId))
        throw new ApiError(409,"Another tray is on that shelf.");
      at=objectId;
      message="Tray set down. Pick it back up here to serve.";
    }else{
      held=null;
      message="Tray returned to the stack.";
    }
  }else{
    if(!tray || parked!==objectId)throw new ApiError(409,"Only the server who set down this tray can take it.");
    message="Tray picked up.";
  }
  db.prepare("UPDATE shift_presences SET serving_tray=?,tray_at=? WHERE service_shift_id=? AND character_id=?")
    .run(held,at,shift,person);
  return {traySize:held,trayAt:at,message};
}

function furnitureStop(obj:any,reg:ContentRegistry,label:string){
  const def=obj.width && obj.height?obj:ranked(reg.furnitureById.get(obj.definitionId),obj.rank);
  const side=obj.rotation%180!==0;
  const width=(side?def?.height:def?.width)??1,height=(side?def?.width:def?.height)??1;
  return {x:obj.x+width/2,y:obj.y+height/2,...(obj.level?{elevation:obj.level*3}:{}),reach:Math.max(width,height)/2+1.85,label,objectId:obj.id};
}

// A restaurant may have several griddles with no starter range at all.
// Use the center of each rotated appliance, including the wall check.
export function burnersInReach(reg:ContentRegistry,worker:any,layout:any){
  markWorkPoints(layout,reg);
  const result=new Set<string>();
  for(const obj of layout.objects)if(cookingSurface(obj,reg) && near(worker,furnitureStop(obj,reg,"the grill"),layout))
    result.add(obj.id);
  return result;
}

// The printed copy belongs to the party. Use the existing receipt record so
// a correction, a disconnect or another server taking over can't leave a
// stale "ready" flag on the ticket. Tablets can present the current bill.
const printedCheck=prepareOnce("SELECT 1 FROM pos_checks WHERE party_id=? AND printed_at IS NOT NULL AND printed_cents=?");
export function needsCheckPrint(db:Database,layout:any,context:any,party:unknown){
  return context.checkCents!=null && !context.practice && !context.guestChallenge && !layout.pos?.tablets &&
    !printedCheck(db).get(String(party),context.checkCents);
}

// A 0.5 m grid. Use actual furniture, including tables moved for a party.
export function workStop(layout:any,reg:ContentRegistry,kind:string,context:any,phase:number,tableId?:string):Stop|undefined{
  const ice=layout.iceMachine;
  if(ice && tableId===ice.id)return {x:ice.x+ice.width/2,y:ice.y+ice.height/2,
    reach:2.3,label:"the ice machine",objectId:ice.id};
  if(context.dispenserId && !context.barWell && !context.drinkCarried && phase===0){
    const tap=layout.objects.find((o:any)=>o.id===context.dispenserId &&
        o.definitionId===(context.sodaGun?"bar-well":"service-station") && canHeat(o.state??"operational",o.wear??0));
    if(!tap)throw new ApiError(409,"This dispenser is unavailable.");
    return furnitureStop(tap,reg,context.sodaGun?"the soda gun":"the drinks station");
  }
  if(context.barWell && phase===0 && !context.drinkCarried){
    const well=layout.objects.find((o:any)=>o.id===context.barWell && o.definitionId==="bar-well");
    if(!well)return;
    return {...furnitureStop(well,reg,"bar pickup"),objectId:well.id+":pickup"};
  }
  if((kind==="print-check" || context.deferredOrder) && !context.practice){
    const objectIds:string[]=(layout.pos?.terminalIds??[]).filter((id:string)=>
      !layout.interactionPoints || layout.interactionPoints[id]?.length);
    const terminal=layout.objects.find((o:any)=>o.id===objectIds[0]);
    return terminal?{...furnitureStop(terminal,reg,"a POS terminal"),objectIds}:undefined;
  }
  if(context.worldPosition)return {...context.worldPosition,label:context.canId?"the trash can":"the spill",reach:2.35};
  if((context.surface==="restroom" || context.surface==="restroom-supplies" || context.cleanup==="maintenance" && !context.damageReport) && layout.restroom)
    return {...layout.restroom.sink,label:"the restroom",reach:2.5};
  const surface=String(context.surface??"");
  const food=kind==="tray" && !context.drinkOnly && phase===0;
  const bySurface:Record<string,string>={drinks:"service-station",host:"host-stand",grill:"range",pass:"pass",
    sink:"dish-machine",prep:"prep",floor:"host-stand"};
  const types:Record<string,string>={sear:"range",prep:"prep",inspect:"pass",pour:"service-station",seat:"host-stand",
    scrub:"dish-machine",rack:"dish-machine",trash:"dish-machine",spill:"pass",maintenance:"dish-machine",bake:"convection-oven"};
  if(!tableId && (kind==="staff" || kind==="dispatch"))types[kind]="host-stand";
  const pickDrink=kind==="tray" && context.drinkOnly && !context.drinkCarried;
  const storage=context.cleanLoad && context.cleanCarried;
  // Wiping a tabletop uses the scrub gesture but belongs at that exact
  // table. Never redirect a table or chair job to the dish machine.
  const diningSurface=/^(chairs|table):/.test(surface);
  const target=context.escort || diningSurface?undefined:storage?(layout.objects.some((o:any)=>passCounters.includes(o.definitionId))?"pass":"service-station"):
    bySurface[surface]??(pickDrink?"service-station":food?"pass":types[kind]);
  const id=diningSurface?surface.slice(surface.indexOf(":")+1):target?undefined:tableId;
  if(!id && !target)return;
  const objects=servicePositions<any>(layout.objects,layout.tableSlides);
  if(target==="prep" || target==="pass" || target==="service-station"){
    const skus=target==="prep"?prepCounters:target==="pass"?passCounters:["service-station"];
    const benches=objects.filter(o=>skus.includes(o.definitionId) && canHeat(o.state??"operational",o.wear??0) &&
      (!layout.interactionPoints || layout.interactionPoints[o.id]?.length));
    if(!benches.length)return;
    const first=furnitureStop(benches[0],reg,target==="prep"?"the prep counter":target==="pass"?"the pass":"the drinks station");
    return benches.length===1?first:{...first,objectIds:benches.map(o=>o.id)};
  }
  if(target==="convection-oven"){
    const oven=objects.find(o=>o.definitionId===target && o.id===context.burnerObjectId && canHeat(o.state??"operational",o.wear??0));
    return oven?furnitureStop(oven,reg,"the convection oven"):undefined;
  }
  const obj=target==="dish-machine"?activeDishMachine<any>(objects):
    kind==="sear"?objects.find(o=>cookingSurface(o,reg) && (!context.burnerObjectId || context.burnerObjectId===o.id)):
    objects.find(o=>id?o.id===counterId(id):o.definitionId===target);
  if(!obj)return;
  const names:Record<string,string>={"host-stand":"the host stand","dish-machine":"the dish pit",range:"the grill",pass:"the pass",
    prep:"the prep counter","service-station":"the drinks station"};
  const stop=furnitureStop(obj,reg,id?"the table":names[target??""]??"the table");
  return id && counterId(id)!==id?{...stop,objectId:id}:stop;
}

export function atRestroomSink(worker:any,layout:any){
  const basins=layout.restroom?.sinks??[layout.restroom?.sink];
  return basins.some((basin:any)=>basin && near(worker,{...basin,reach:2.5,label:"Restroom"},layout));
}

export function requireWorkPosition(db:Database,reg:ContentRegistry,worker:any,layout:any,task:any,context:any,kind:string,allStations:boolean,
    reachable?:Set<string>){
  const held=db.prepare("SELECT tool FROM floor_tools WHERE shift_id=? AND worker=?").get(worker.service_shift_id,worker.character_id)?.tool;
  const wet=context.cleanup==="spills", dry=context.surface==="floor";
  context.floorToolRank=held?layout.toolBays?.[String(held)]?.rank??1:1;
  if(held && !(held==="mop"?wet:dry))throw new ApiError(409,"Return the "+labels[String(held)]!.toLowerCase()+" to the cleaning station.");
  if(wet && !held)throw new ApiError(409,"Get the mop bucket from the cleaning station.");
  if(!allStations && !wet && !held)return;
  if(allStations)markWorkPoints(layout,reg);
  if(allStations && (context.surface==="restroom" || context.surface==="restroom-supplies")){
    if(!atRestroomSink(worker,layout))throw new ApiError(409,"Walk to the restroom sink.");
    return held;
  }
  if(allStations && context.deferredOrder && layout.pos?.tablets)return held;
  const settling=allStations && context.checkCents!=null && !context.practice && !context.guestChallenge;
  if(settling && needsCheckPrint(db,layout,context,task.party_id))
    throw new ApiError(409,"Print the current check at a POS terminal, then take it to the guests.");
  if(allStations && kind==="sear"){
    const ranges=reachable??burnersInReach(reg,worker,layout);
    if(!ranges.size || context.burnerObjectId && !ranges.has(context.burnerObjectId))
      throw new ApiError(409,"Walk to the grill.");
    return held;
  }
  const table=task.party_id??context.prebus?.party;
  const tableId=table?db.prepare("SELECT object_id FROM party_tables WHERE party_id=?").get(table)?.object_id:undefined;
  const stop=workStop(layout,reg,kind,context,task.phase_index,tableId?String(tableId):undefined);
  if(!stop && kind==="bake")throw new ApiError(409,"Choose a working convection oven.");
  if(!stop && kind==="prep")throw new ApiError(409,"No prep counter is available.");
  if(settling && !stop)throw new ApiError(409,"This table is no longer available.");
  if(allStations && context.deferredOrder && !context.practice && !stop)
    throw new ApiError(409,"No POS terminal is available.");
  if(context.escort && !stop)throw new ApiError(409,"This table is unavailable.");
  if(allStations && context.cleanLoad && !stop)throw new ApiError(409,"Dish storage needs a pass or a service station.");
  if(allStations && kind==="tray" && !stop && !context.practice && !context.guestChallenge){
    if(context.drinkOnly && !context.drinkCarried)throw new ApiError(409,"No drinks station is available.");
    throw new ApiError(409,task.phase_index>0 || context.drinkOnly?"The table is no longer available.":"No pass is available.");
  }
  if(stop && !near(worker,stop,layout)){
    if(stop.objectIds?.some(id=>{
      const station=workStop(layout,reg,"",{},0,id);
      return station && near(worker,station,layout);
    }))return held;
    if(table && tableId && stop.objectId===tableId && !context.surface){
      const others=db.prepare("SELECT object_id FROM party_group_tables WHERE party_id=? AND object_id<>?").all(table,tableId);
      if(others.some(o=>{
        const seat=workStop(layout,reg,"",{},0,String(o.object_id));
        return seat && near(worker,seat,layout);
      }))return held;
    }
    throw new ApiError(409,"Walk to "+stop.label+".");
  }
  return held;
}
