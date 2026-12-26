import { ApiError, type Database, type FurnitureDefinition } from "./types.js";
import type { ContentRegistry } from "./content.js";
import {recipeItem} from "./menu-board.js";

type OccupiedBurner = {
  slot:number; taskId:string; workerId:string; workerName:string; label:string;
  applianceId:string; position:number; attended:boolean;
  sideId?:string;
};
export type KitchenStatus = Partial<ReturnType<typeof import("./side-batches.js").sideStatus>> & {
  tickets?:ReturnType<typeof import("./kitchen-tickets.js").kitchenTickets>;
  heldMains?:ReturnType<typeof import("./held-mains.js").heldMains>;
  capacity:number; occupied:number; available:number; disabled:number;
  timers?:ReturnType<typeof import("./egg-timer.js").stationTimers>;
  appliances:{id:string;count:number}[];
  burners:OccupiedBurner[];
};

export function canHeat(state:string, wear:number) {
  // Fresh purchases use operational, ordinary shift settlement uses placed.
  return (state==="operational" || state==="placed" || state==="worn") && wear<100;
}

// Only installed, functioning sear surfaces supply space. Capacity stats on
// unrelated appliances (ovens, fry stations, dish machines) have other uses.
function equipment(db:Database, registry:ContentRegistry, restaurant:string) {
  const rows = db.prepare(`SELECT id,definition_id AS definitionId,state,wear FROM object_instances
    WHERE restaurant_id=? ORDER BY placed_at,id`).all(restaurant);
  const appliances:{id:string, count:number}[]=[];
  let capacity=0, disabled=0;
  for (const row of rows) {
    const definition=registry.furnitureById.get(String(row.definitionId));
    const count=definition?.burners ?? 0;
    if (!count) continue;
    if (canHeat(String(row.state),Number(row.wear))) {
      appliances.push({id:String(row.id),count});
      capacity+=count;
    } else disabled+=count;
  }
  return {appliances,capacity,disabled};
}

export function kitchenCapacity(db:Database,registry:ContentRegistry,restaurant:string) {
  const {capacity,disabled}=equipment(db,registry,restaurant);
  return {capacity,disabled};
}

function occupiedBurners(db:Database, shift:string):OccupiedBurner[] {
  // A restaurant has one active shift. Every worker, including off-role
  // cover, competes for this same set of appliance positions.
  // An NPC pan has a persisted ticket but no character or account. Use the
  // same display identity as publicTask so the grill can show its occupant.
  const mains=db.prepare(`SELECT t.id AS taskId, COALESCE(t.claimed_by_character_id,'npc:'||t.id) AS workerId,
      COALESCE(c.name,'NPC cook') AS workerName,json_extract(t.context_json,'$.panAttended') AS attended,
      json_extract(t.context_json,'$.panLabel') AS label, json_extract(t.context_json,'$.burner') AS slot,
      json_extract(t.context_json,'$.burnerObjectId') AS applianceId, json_extract(t.context_json,'$.burnerPosition') AS position
    FROM service_tasks t LEFT JOIN characters c ON c.id=t.claimed_by_character_id
    WHERE t.service_shift_id=? AND t.state='claimed' AND t.owner_role_id='cook'
      AND (t.claimed_by_character_id IS NOT NULL OR json_extract(t.context_json,'$.npcPan')=1)
      AND json_extract(t.context_json,'$.panAt') IS NOT NULL ORDER BY slot`).all(shift)
    .map(row=>({...row,attended:!!row.attended})) as OccupiedBurner[];
  const sides=db.prepare(`SELECT b.id AS taskId,b.worker_id AS workerId,COALESCE(c.name,'Cook') AS workerName,
    b.side_id AS sideId,b.burner AS slot,b.grill_id AS applianceId,b.position
    FROM side_batches b LEFT JOIN characters c ON c.id=b.worker_id
    WHERE b.shift_id=? AND b.held_at IS NULL AND NOT EXISTS (
      SELECT 1 FROM object_instances o WHERE o.id=b.grill_id AND o.definition_id='convection-oven')`).all(shift)
    .map(row=>({...row,attended:false,label:recipeItem(row.sideId)?.label??"Side"})) as OccupiedBurner[];
  return sides.length?[...mains,...sides].sort((a,b)=>a.slot-b.slot):mains;
}

// A parked pan occupies a burner. Only active attention reserves the
// controls of the entire appliance. Other grills remain independent.
export function grillOperators(db:Database,shift:string){
  return new Map(occupiedBurners(db,shift).filter(p=>p.attended).map(p=>[p.applianceId,p.workerId]));
}

export function checkOperator(db:Database,shift:string,grill:string,worker:string){
  const operator=grillOperators(db,shift).get(grill);
  if(operator && operator!==worker)throw new ApiError(409,"This grill is already in use by another cook.");
}

export function kitchenStatus(db:Database,registry:ContentRegistry,shift:string,restaurant:string):KitchenStatus {
  const {capacity,disabled,appliances}=equipment(db,registry,restaurant);
  const burners=occupiedBurners(db,shift);
  return {capacity,disabled,appliances,burners,occupied:burners.length,available:Math.max(0,capacity-burners.length)};
}

// Number positions from one within the chosen appliance, independently
// of the shared pan label. Legacy callers may omit the whole selection.
export function freeBurner(db:Database,registry:ContentRegistry,shift:string,
    request:{applianceId?:unknown;position?:unknown;reachable?:Set<string>|undefined;operator?:string}={}) {
  const restaurant=db.prepare("SELECT restaurant_id FROM service_shifts WHERE id=?").get(shift);
  const {appliances,capacity,disabled}=equipment(db,registry,String(restaurant?.restaurant_id));
  if (!capacity) throw new ApiError(409,disabled
    ? "No working burners. Repair the range or install another cooking surface."
    : "No burners installed. Place a range or griddle in the restaurant.");
  const {applianceId,position:requested,reachable}=request;
  if(applianceId!==undefined || requested!==undefined){
    if(typeof applianceId!=="string" || !Number.isInteger(requested) || Number(requested)<1)
      throw new ApiError(400,"Choose a grill and a burner on it.");
    const choice=appliances.find(a=>a.id===applianceId);
    if(!choice)throw new ApiError(409,"That cooking surface is no longer available.");
    if(Number(requested)>choice.count)throw new ApiError(400,"Choose a burner on this grill.");
    if(reachable && !reachable.has(applianceId))throw new ApiError(409,"Walk to that grill.");
  }
  const used=occupiedBurners(db,shift);
  let busy=false;
  if (used.length<capacity) {
    // The display number stays fixed for the life of a pan. Appliance identity
    // and local position stay fixed even if a different stove is sold.
    const labels=new Set(used.map(p=>p.slot));
    let burner=1;
    while (labels.has(burner)) burner++;
    for (const appliance of appliances) {
      if(reachable && !reachable.has(appliance.id) || applianceId!==undefined && appliance.id!==applianceId)continue;
      const occupied=new Set(used.filter(p=>p.applianceId===appliance.id).map(p=>p.position));
      for (let position=1;position<=appliance.count;position++) {
        if(requested!==undefined && position!==requested)continue;
        if(request.operator && used.some(p=>p.applianceId===appliance.id && p.attended && p.workerId!==request.operator)){
          busy=true;
          break;
        }
        if (!occupied.has(position)) return {burner,burnerObjectId:appliance.id,burnerPosition:position};
      }
    }
  }
  if(busy)throw new ApiError(409,"This grill is already in use by another cook.");
  if(requested!==undefined)throw new ApiError(409,"That burner is already in use. Choose another.");
  if(used.length<capacity)throw new ApiError(409,"No free burners here. Walk to another grill.");
  throw new ApiError(409,"All "+capacity+" burners are in use. Wait for a pan to come off.");
}

export function assertApplianceIdle(db:Database,restaurant:string,object:string,definition?:FurnitureDefinition) {
  if(definition?.id==="bar-well" && db.prepare(`SELECT 1 FROM service_shifts s
    WHERE s.restaurant_id=? AND s.state IN ('crew-call','open','closing') AND (
      EXISTS(SELECT 1 FROM bar_glasses WHERE shift_id=s.id AND well=? AND status IN ('mixing','ready')) OR
      EXISTS(SELECT 1 FROM bar_prepared WHERE shift_id=s.id AND well=?) OR
      EXISTS(SELECT 1 FROM service_tasks WHERE service_shift_id=s.id AND state IN ('open','claimed')
        AND activity_id='server-delivery-seat-match' AND json_extract(context_json,'$.dispenserId')=?
        AND json_extract(context_json,'$.dispensedSlot') IS NOT NULL AND json_extract(context_json,'$.drinkCarried') IS NOT 1))
    LIMIT 1`).get(restaurant,object,object,object))
    throw new ApiError(409,"Finish mixing and clear the pickup rail first.");
  if((definition?.burners || definition?.id==="bain-marie" || definition?.id==="convection-oven") && db.prepare(`SELECT 1 FROM side_batches b
    JOIN service_shifts s ON s.id=b.shift_id WHERE s.restaurant_id=? AND s.state IN ('crew-call','open')
    AND (b.storage_id=? OR (b.grill_id=? AND b.held_at IS NULL)) LIMIT 1`).get(restaurant,object,object))
    throw new ApiError(409,"Empty the side pans on this station first.");
  if (!definition?.burners) return;
  const busy=db.prepare(`SELECT 1 FROM service_shifts s JOIN service_tasks t ON s.id=t.service_shift_id
    WHERE s.restaurant_id=? AND s.state IN ('crew-call','open') AND t.state='claimed'
      AND json_extract(t.context_json,'$.burnerObjectId')=? LIMIT 1`).get(restaurant,object);
  if (busy) throw new ApiError(409,"Finish the pans on this appliance before moving or selling it.");
}
