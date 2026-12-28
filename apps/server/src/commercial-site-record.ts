import type {Database} from "./types.js";
import {prepareOnce} from "./statements.js";

export type CommercialCell={x:number;y:number;surfaceId:string;roomTag:string;walkable:number};
export type CommercialWall={id:string;x:number;y:number;edge:string;openingType:string;wallStyleId:string;rotation:number};
export type UpperDecoration={id:string;definitionId:string;x:number;y:number;width:number;height:number;rotation:number;rank:number;state:string;wear:number;costCents:number};
export type CommercialFloor={cells:CommercialCell[];walls:CommercialWall[];objects:UpperDecoration[]};
export type StairFlight={x:number;y:number;level:number};
export type CommercialBay={index:number;x:number;y:number;rotation:number;space:string;front:string;side:string};
export type CommercialSite={
  upper:CommercialFloor[];stairs:StairFlight[];bays:CommercialBay[];
  entrance:{x:number;y:number;edge:string};
};

// A flight reserves its run and both landings on the two floors it joins.
// Return local tile indices for placement tools on the requested level.
export function stairFootprint(plan:{site?:unknown},width:number,level=0){
  const reserved=new Set<number>();
  for(const s of (plan.site as CommercialSite|undefined)?.stairs??[]){
    if(s.level!==level && s.level+1!==level)continue;
    for(let y=s.y;y<s.y+8;y++)for(let x=s.x;x<s.x+3;x++)reserved.add(y*width+x);
  }
  return reserved;
}

const revision=prepareOnce("SELECT revision FROM commercial_sites WHERE restaurant_id=?");
const latest=prepareOnce("SELECT revision,plan_json FROM commercial_sites WHERE restaurant_id=?");
const cache=new WeakMap<Database,Map<string,{stamp:string;plan:CommercialSite}>>();

// Compare an immutable, transaction-scoped revision before decoding large floors.
// A rolled-back save or another connection's commit never reuses an old stamp.
export function commercialSite(db:Database,id:string):CommercialSite|undefined {
  const stamp=revision(db).get(id)?.revision;
  if(!stamp)return;
  let plans=cache.get(db);
  if(!plans)cache.set(db,plans=new Map());
  const prior=plans.get(id);
  if(prior?.stamp===stamp)return prior.plan;
  const row=latest(db).get(id);
  if(!row)return;
  const plan=JSON.parse(String(row.plan_json)) as CommercialSite;
  for(const f of plan.upper){
    for(const rows of [f.cells,f.walls,f.objects]){
      for(const row of rows)Object.freeze(row);
      Object.freeze(rows);
    }
    Object.freeze(f);
  }
  for(const row of [...plan.stairs,...plan.bays])Object.freeze(row);
  Object.freeze(plan.stairs);
  Object.freeze(plan.bays);
  Object.freeze(plan.upper);
  Object.freeze(plan.entrance);
  Object.freeze(plan);
  if(plans.size>=16)plans.delete(plans.keys().next().value!);
  plans.set(id,{stamp:String(row.revision),plan});
  return plan;
}
