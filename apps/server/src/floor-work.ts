import {ApiError,type Database} from "./types.js";
import type {ContentRegistry} from "./content.js";
import {servicePositions} from "./movement.js";
import {activeDishMachine} from "./dish-machine.js";
import {canHeat} from "./burners.js";

type Point={x:number,y:number};
type Stop=Point & {label:string,reach:number};
const labels:Record<string,string>={mop:"Mop bucket",broom:"Broom",vacuum:"Vacuum"};
export function toolsOnFloor(db:Database,shift:string){
  return db.prepare("SELECT tool,worker FROM floor_tools WHERE shift_id=? ORDER BY tool").all(shift);
}

export function near(worker:any,place:Stop,layout:any){
  const x=Number(worker.position_x),y=Number(worker.position_y);
  if(Math.hypot(x-place.x,y-place.y)>place.reach)return false;
  // Test the segment against the wall edge in either direction. A player
  // can reach across a worktop but cannot work through a partition.
  for(const wall of layout.walls){
    if(["door","arch","service-door"].includes(wall.openingType))continue;
    const vertical=wall.edge==="east" || wall.edge==="west";
    const edge=(vertical?wall.x:wall.y)+Number(wall.edge==="east"||wall.edge==="south");
    const t=vertical?(edge-x)/(place.x-x):(edge-y)/(place.y-y);
    if(!(t>0 && t<1))continue;
    const offset=vertical?y+t*(place.y-y)-wall.y:x+t*(place.x-x)-wall.x;
    if(offset>=0 && offset<=1)return false;
  }
  return true;
}

export function handleTool(db:Database,worker:any,layout:any,tool:unknown,operation:unknown){
  if(worker.kind!=="employee")throw new ApiError(403,"Staff only.");
  if(typeof tool!=="string" || !Object.hasOwn(labels,tool) || (operation!=="take" && operation!=="return"))
    throw new ApiError(400,"Select equipment at the cleaning station.");
  const {service_shift_id:id,character_id:person}=worker;
  if(!layout.janitorDock || !near(worker,{...layout.janitorDock,reach:2.55},layout))
    throw new ApiError(409,"Walk to the cleaning station.");
  if(db.prepare(`SELECT 1 FROM service_tasks WHERE service_shift_id=? AND state='claimed' AND claimed_by_character_id=?
    AND (json_extract(context_json,'$.panAt') IS NULL OR json_extract(context_json,'$.panAttended')=1)`).get(id,person))
    throw new ApiError(409,"Finish or release your task first.");
  if(operation==="return"){
    const changed=db.prepare("DELETE FROM floor_tools WHERE shift_id=? AND worker=? AND tool=?").run(id,person,tool);
    if(!changed.changes)throw new ApiError(409,"You aren't using that tool.");
  }else{
    const changed=db.prepare("INSERT OR IGNORE INTO floor_tools(shift_id,worker,tool) VALUES(?,?,?)").run(id,person,tool);
    if(!changed.changes)throw new ApiError(409,"That tool is in use or your hands are full.");
  }
  return {equipment:tool,operation};
}

function cookingSurface(obj:any,reg:ContentRegistry){
  return !!reg.furnitureById.get(obj.definitionId)?.burners && canHeat(obj.state,obj.wear);
}

function furnitureStop(obj:any,reg:ContentRegistry,label:string){
  const def=reg.furnitureById.get(obj.definitionId);
  const side=obj.rotation%180!==0;
  const width=(side?def?.height:def?.width)??1,height=(side?def?.width:def?.height)??1;
  return {x:obj.x+width/2,y:obj.y+height/2,reach:Math.max(width,height)/2+1.85,label};
}

// A restaurant may have several griddles with no starter range at all.
// Use the center of each rotated appliance, including the wall check.
export function burnersInReach(reg:ContentRegistry,worker:any,layout:any){
  const result=new Set<string>();
  for(const obj of layout.objects)if(cookingSurface(obj,reg) && near(worker,furnitureStop(obj,reg,"the grill"),layout))
    result.add(obj.id);
  return result;
}

// A 0.5 m grid. Use actual furniture, including tables moved for a party.
export function workStop(layout:any,reg:ContentRegistry,kind:string,context:any,phase:number,tableId?:string):Stop|undefined{
  if(context.worldPosition)return {...context.worldPosition,label:context.canId?"the trash can":"the spill",reach:2.35};
  if((context.surface==="restroom" || context.surface==="restroom-supplies" || context.cleanup==="maintenance" && !context.damageReport) && layout.restroom)
    return {...layout.restroom.sink,label:"the restroom",reach:2.5};
  const surface=String(context.surface??"");
  const food=kind==="tray" && !context.drinkOnly && phase===0;
  const bySurface:Record<string,string>={drinks:"service-station",host:"host-stand",grill:"range",pass:"pass",
    sink:"dish-machine",prep:"prep",floor:"host-stand"};
  const types:Record<string,string>={sear:"range",prep:"prep",inspect:"pass",pour:"service-station",seat:"host-stand",
    scrub:"dish-machine",rack:"dish-machine",trash:"dish-machine",spill:"pass",maintenance:"dish-machine"};
  const pickDrink=kind==="tray" && context.drinkOnly && !context.drinkCarried;
  const storage=context.cleanLoad && context.cleanCarried;
  const target=context.escort?undefined:storage?(layout.objects.some((o:any)=>o.definitionId==="pass")?"pass":"service-station"):
    bySurface[surface]??(pickDrink?"service-station":food?"pass":types[kind]);
  const id=/^(chairs|table):/.test(surface)?surface.slice(surface.indexOf(":")+1):target?undefined:tableId;
  if(!id && !target)return;
  const objects=servicePositions<any>(layout.objects,layout.tableSlides);
  const obj=target==="dish-machine"?activeDishMachine<any>(objects):
    kind==="sear"?objects.find(o=>cookingSurface(o,reg) && (!context.burnerObjectId || context.burnerObjectId===o.id)):
    objects.find(o=>id?o.id===id:o.definitionId===target);
  if(!obj)return;
  const names:Record<string,string>={"host-stand":"the host stand","dish-machine":"the dish pit",range:"the grill",pass:"the pass",
    prep:"the prep counter","service-station":"the drinks station"};
  return furnitureStop(obj,reg,id?"the table":names[target??""]??"the table");
}

export function requireWorkPosition(db:Database,reg:ContentRegistry,worker:any,layout:any,task:any,context:any,kind:string,allStations:boolean,
    reachable?:Set<string>){
  const held=db.prepare("SELECT tool FROM floor_tools WHERE shift_id=? AND worker=?").get(worker.service_shift_id,worker.character_id)?.tool;
  const wet=context.cleanup==="spills", dry=context.surface==="floor";
  if(held && !(held==="mop"?wet:dry))throw new ApiError(409,"Return the "+labels[String(held)]!.toLowerCase()+" to the cleaning station.");
  if(wet && !held)throw new ApiError(409,"Get the mop bucket from the cleaning station.");
  if(!allStations && !wet && !held)return;
  if(allStations && kind==="sear"){
    const ranges=reachable??burnersInReach(reg,worker,layout);
    if(!ranges.size || context.burnerObjectId && !ranges.has(context.burnerObjectId))
      throw new ApiError(409,"Walk to the grill.");
    return held;
  }
  const table=task.party_id??context.prebus?.party;
  const tableId=table?db.prepare("SELECT object_id FROM party_tables WHERE party_id=?").get(table)?.object_id:undefined;
  const stop=workStop(layout,reg,kind,context,task.phase_index,tableId?String(tableId):undefined);
  if(context.escort && !stop)throw new ApiError(409,"This table is unavailable.");
  if(allStations && context.cleanLoad && !stop)throw new ApiError(409,"Dish storage needs a pass or a service station.");
  if(allStations && kind==="tray" && !stop && !context.practice && !context.guestChallenge){
    if(context.drinkOnly && !context.drinkCarried)throw new ApiError(409,"No drinks station is available.");
    throw new ApiError(409,task.phase_index>0 || context.drinkOnly?"The table is no longer available.":"No pass is available.");
  }
  if(stop && !near(worker,stop,layout))throw new ApiError(409,"Walk to "+stop.label+".");
  return held;
}
