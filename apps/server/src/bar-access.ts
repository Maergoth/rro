import type {ContentRegistry} from "./content.js";
import type {Database} from "./types.js";
import {floorAccess} from "./floor-visits.js";
import {canHeat} from "./burners.js";
import {getLayout} from "./layout-service.js";

type Well={id:string,definitionId:string,x:number,y:number,rotation:number,width:number,height:number,
  rank:number,state:string,wear:number};
type Points=Record<string,{x:number,y:number}[]>;

// A serviceable well needs a working bottle side and a separate pickup rail.
// Reuse the service snapshot when one exists. Avoid building a second graph
// on each tick or loading the entire floor for cafés with no installed well.
export function barWells(layout:Record<string,unknown>,reg:ContentRegistry):Well[]{
  const units=((layout.objects??[]) as Well[]).filter(o=>o.definitionId==="bar-well" &&
    canHeat(o.state??"operational",o.wear??0));
  if(!units.length)return [];
  const points=layout.interactionPoints as Points|undefined ??
    floorAccess({...layout,walkToWork:true},reg.furnitureById)?.interactionPoints;
  return units.filter(o=>points?.[o.id]?.length && points[o.id+":pickup"]?.length);
}

export function houseBarWells(db:Database,reg:ContentRegistry,house:string):Well[]{
  if(!db.prepare("SELECT 1 FROM object_instances WHERE restaurant_id=? AND definition_id='bar-well' LIMIT 1").get(house))
    return [];
  return barWells(getLayout(db,reg,house,false),reg);
}
