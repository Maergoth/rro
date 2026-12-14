import { ApiError, type Database, type FurnitureDefinition } from "./types.js";
import type { ContentRegistry } from "./content.js";
import { EGG_TIMER_ID } from "./work-gear.js";

type OccupiedBurner = {
  slot:number; taskId:string; workerId:string; workerName:string; label:string;
  applianceId:string; position:number;
};
export type KitchenStatus = {
  capacity:number; occupied:number; available:number; disabled:number;
  timerSource:"built-in"|"house"|null;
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
  let builtIn=false;
  for (const row of rows) {
    const definition=registry.furnitureById.get(String(row.definitionId));
    const count=definition?.burners ?? 0;
    if (!count) continue;
    if (canHeat(String(row.state),Number(row.wear))) {
      appliances.push({id:String(row.id),count});
      capacity+=count;
      if(definition?.tier==="premium" || definition?.tier==="iconic")builtIn=true;
    } else disabled+=count;
  }
  return {appliances,capacity,disabled,builtIn};
}

export function timerSource(db:Database,registry:ContentRegistry,restaurant:string,
  builtIn=equipment(db,registry,restaurant).builtIn):KitchenStatus["timerSource"]{
  if(builtIn)return "built-in";
  return db.prepare("SELECT 1 FROM house_stock WHERE restaurant_id=? AND item_id=? LIMIT 1")
    .get(restaurant,EGG_TIMER_ID)?"house":null;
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
  return db.prepare(`SELECT t.id AS taskId, COALESCE(t.claimed_by_character_id,'npc:'||t.id) AS workerId,
      COALESCE(c.name,'NPC cook') AS workerName,
      json_extract(t.context_json,'$.panLabel') AS label, json_extract(t.context_json,'$.burner') AS slot,
      json_extract(t.context_json,'$.burnerObjectId') AS applianceId, json_extract(t.context_json,'$.burnerPosition') AS position
    FROM service_tasks t LEFT JOIN characters c ON c.id=t.claimed_by_character_id
    WHERE t.service_shift_id=? AND t.state='claimed' AND t.owner_role_id='cook'
      AND (t.claimed_by_character_id IS NOT NULL OR json_extract(t.context_json,'$.npcPan')=1)
      AND json_extract(t.context_json,'$.panAt') IS NOT NULL ORDER BY slot`).all(shift) as OccupiedBurner[];
}

export function kitchenStatus(db:Database,registry:ContentRegistry,shift:string,restaurant:string):KitchenStatus {
  const {capacity,disabled,builtIn,appliances}=equipment(db,registry,restaurant);
  const burners=occupiedBurners(db,shift);
  return {capacity,disabled,appliances,burners,occupied:burners.length,available:Math.max(0,capacity-burners.length),
    timerSource:timerSource(db,registry,restaurant,builtIn)};
}

// Number positions from one within the chosen appliance, independently
// of the shared pan label. Legacy callers may omit the whole selection.
export function freeBurner(db:Database,registry:ContentRegistry,shift:string,
    request:{applianceId?:unknown;position?:unknown;reachable?:Set<string>|undefined}={}) {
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
        if (!occupied.has(position)) return {burner,burnerObjectId:appliance.id,burnerPosition:position};
      }
    }
  }
  if(requested!==undefined)throw new ApiError(409,"That burner is already in use. Choose another.");
  if(used.length<capacity)throw new ApiError(409,"No free burners here. Walk to another grill.");
  throw new ApiError(409,"All "+capacity+" burners are in use. Wait for a pan to come off.");
}

export function assertApplianceIdle(db:Database,restaurant:string,object:string,definition?:FurnitureDefinition) {
  if (!definition?.burners) return;
  const busy=db.prepare(`SELECT 1 FROM service_shifts s JOIN service_tasks t ON s.id=t.service_shift_id
    WHERE s.restaurant_id=? AND s.state IN ('crew-call','open') AND t.state='claimed'
      AND json_extract(t.context_json,'$.burnerObjectId')=? LIMIT 1`).get(restaurant,object);
  if (busy) throw new ApiError(409,"Finish the pans on this appliance before moving or selling it.");
}
