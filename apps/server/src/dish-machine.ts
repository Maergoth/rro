import type {ContentRegistry} from "./content.js";
import {rackSize,ranked} from "./equipment-ranks.js";
import type {Database} from "./types.js";

// Matches the catalog's clean rack capacity. The starter pit predates that
// field. A receiving bench has room for three racks waiting to be washed.
const racks=new Map<string,number>([
  ["dish-machine",6],
  ["essential-dish-machine",7],["reclaimed-dish-machine",7],
  ["endurance-dish-machine",8],["hospitality-dish-machine",8],["craftsman-dish-machine",8],
  ["precision-dish-machine",10],["dish-machine-high-temp",12],
]);

export function dishPitModel(id:string,rank=1){
  const base=racks.get(id);
  if(base){
    const cleanCapacity=rackSize(base,rank);
    return {dirtyCapacity:3*cleanCapacity,cleanCapacity};
  }
}

type Machine={id:string;definitionId:string;state:string;wear:number;rank:number};
const models=[...racks.keys()];
const installed=`SELECT o.id,o.definition_id AS definitionId,o.state,o.wear,o.equipment_rank AS rank
  FROM service_shifts s JOIN object_instances o ON o.restaurant_id=s.restaurant_id
  WHERE s.id=? AND o.definition_id IN (${models.map(()=>"?").join(",")})`;

// The same counter must be selected by floor navigation and wear. Prefer
// working machines and larger racks. Keep equal-capacity stations stable.
export function activeDishMachine<T extends {id:string;definitionId:string;state?:string;wear?:number;rank?:number}>(rows:readonly T[]){
  let active:T|undefined,capacity=0;
  for(const row of rows){
    const tier=racks.get(row.definitionId);
    if(!tier)continue;
    const score=rackSize(tier,row.rank)+(broken(row)?0:24);
    if(score>capacity || (score===capacity && active && row.id<active.id)){
      capacity=score;
      active=row;
    }
  }
  return active;
}

export function selectedDishMachine(db:Database,shiftId:string){
  const machine=activeDishMachine(db.prepare(installed).all(shiftId,...models) as Machine[]);
  if(machine)return {...machine,...dishPitModel(machine.definitionId,machine.rank)!};
}

export function dishPitCapacity(db:Database,shiftId:string){
  const machine=selectedDishMachine(db,shiftId);
  // Retain the standard staging limits in older or unfurnished rooms.
  return dishPitModel(machine?.definitionId??"dish-machine",machine?.rank)!;
}

const worn=60;
const broken=(machine:{state?:string;wear?:number})=>machine.state==="broken" || Number(machine.wear)>=100;
const rounded=(value:number)=>Math.round(value*1000)/1000;

// Check once when opening a shift. New work during a shift is signaled by
// the wear transition below, never on every wash of a clogged machine.
export function wornDishMachine(db:Database,shiftId:string){
  const machine=selectedDishMachine(db,shiftId);
  if(machine && machine.wear>=worn && !broken(machine))return machine.id;
}

export function dishMachineWear(db:Database,shiftId:string,machineHp:number,markCount:number,
  now=Date.now(),pieces=1,registry?:ContentRegistry){
  if(!Number.isFinite(machineHp) || machineHp<0 || !Number.isSafeInteger(markCount) || markCount<1 ||
     !Number.isSafeInteger(pieces) || pieces<1 || pieces>markCount)return;
  const machine=selectedDishMachine(db,shiftId);
  if(!machine || broken(machine))return;
  // One pass, including rewashes. Use HP per original mark so switching
  // between a detailed plate and a compact rack cannot avoid filter load.
  // At 100 HP removed per mark, about 86 dishes clog a fresh stock filter.
  // At 15 HP it takes over 500. Even a spotless rinse runs the pump.
  const soil=Math.min(400,machineHp/markCount);
  const durability=ranked(registry?.furnitureById.get(machine.definitionId),machine.rank)?.durability??75;
  const load=.065+.9*soil**2/(soil**2+65**2);
  const wear=Math.min(100,rounded(machine.wear+pieces*load*75/Math.max(1,durability)));
  const state=wear>=100?"broken":wear>=worn?"worn":machine.state;
  db.prepare("UPDATE object_instances SET wear=?,state=?,updated_at=? WHERE id=?")
    .run(wear,state,now,machine.id);
  return {id:machine.id,wear,state,added:rounded(wear-machine.wear),
    needsService:machine.wear<worn && state==="worn"};
}

// Cleaning the filter relieves the accumulated load but leaves residual
// wear and any neglect after the warning. A breakdown requires paid repair.
export function serviceDishMachine(db:Database,shiftId:string,id:string,now=Date.now()){
  const machine=db.prepare(installed+" AND o.id=?").get(shiftId,...models,id) as Machine|undefined;
  if(!machine || broken(machine) || machine.wear<worn)return false;
  db.prepare("UPDATE object_instances SET wear=?,state='operational',updated_at=? WHERE id=?")
    .run(rounded(machine.wear-55),now,id);
  return true;
}
