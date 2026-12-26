import type {ContentRegistry} from "./content.js";
import type {Database} from "./types.js";
import {floorAccess} from "./floor-visits.js";
import {canHeat} from "./burners.js";
import {getLayout} from "./layout-service.js";
import {dispenser,softDrinkCapacity} from "./soft-drinks.js";
import {prepareOnce} from "./statements.js";

type Well={id:string,definitionId:string,x:number,y:number,rotation:number,width:number,height:number,
  rank:number,state:string,wear:number};
type Points=Record<string,{x:number,y:number}[]>;

function servicePoints(layout:Record<string,unknown>,reg:ContentRegistry){
  return layout.interactionPoints as Points|undefined ??
    floorAccess({...layout,walkToWork:true},reg.furnitureById)?.interactionPoints;
}

// Reuse the worker graph from this snapshot. A larger machine with a
// blocked face (or a blocked pickup rail) cannot expand the guest menu.
export function availableDispensers(layout:Record<string,unknown>,reg:ContentRegistry){
  const points=servicePoints(layout,reg);
  let fountainCapacity=0,gunCapacity=0;
  for(const station of (layout.objects??[]) as Well[]){
    if(!dispenser(station.definitionId) || !canHeat(station.state??"operational",station.wear??0) ||
      !points?.[station.id]?.length)continue;
    const lines=softDrinkCapacity(station.rank);
    if(station.definitionId==="service-station")fountainCapacity=Math.max(fountainCapacity,lines);
    else if(points[station.id+":pickup"]?.length)gunCapacity=Math.max(gunCapacity,lines);
  }
  return {fountainCapacity,gunCapacity,softDrinkCapacity:Math.max(fountainCapacity,gunCapacity)};
}

// The first menu read may precede the starter room's lazy construction.
// Do not materialize a floor inside a menu transaction or a street query.
const hasFloor=prepareOnce("SELECT 1 FROM floor_cells WHERE restaurant_id=? LIMIT 1");
export function houseDispensers(db:Database,reg:ContentRegistry,house:string){
  if(!hasFloor(db).get(house))return;
  return availableDispensers(getLayout(db,reg,house,false),reg);
}

// A serviceable well needs a working bottle side and a separate pickup rail.
// Reuse the service snapshot when one exists. Avoid building a second graph
// on each tick or loading the entire floor for cafés with no installed well.
export function barWells(layout:Record<string,unknown>,reg:ContentRegistry):Well[]{
  const units=((layout.objects??[]) as Well[]).filter(o=>o.definitionId==="bar-well" &&
    canHeat(o.state??"operational",o.wear??0));
  if(!units.length)return [];
  const points=servicePoints(layout,reg);
  return units.filter(o=>points?.[o.id]?.length && points[o.id+":pickup"]?.length);
}

export function houseBarWells(db:Database,reg:ContentRegistry,house:string):Well[]{
  if(!db.prepare("SELECT 1 FROM object_instances WHERE restaurant_id=? AND definition_id='bar-well' LIMIT 1").get(house))
    return [];
  return barWells(getLayout(db,reg,house,false),reg);
}
