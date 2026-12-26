import {furnitureRatings} from "./ratings.js";
import {barSections,diningSetIds} from "./dining-tables.js";
import {dispenser,softDrinkCapacity} from "./soft-drinks.js";
import type {FurnitureDefinition} from "./types.js";

// The model and station identity never change. A rank modifies a single
// installed instance, so different editions can coexist on the same floor.
export function rarity(rank:number){
  return rank===10?"legendary":rank>=8?"epic":rank>=5?"rare":rank>=2?"uncommon":"common";
}
export const cleaningBonus=(rank:number)=>Math.max(0,rank-1)*5;
export const tools=new Set(["mop-bucket","vacuum","broom"]);
export const rackSize=(clean:number,rank=1)=>clean+rank-1;
export const drawerSpace=(rank:number)=>80+Math.max(0,rank-1)*6;
export const prepCounters=["prep","prep-table-refrigerated"];
export const drawerKind=(def:FurnitureDefinition)=>def.burners?"protein":prepCounters.includes(def.id)?"produce":null;
export const passCounters=["pass","expo-pass-heated"];
export const ovenRacks=(rank:number)=>2+Math.floor((rank-1)/3);
export const bainCapacity=(rank:number)=>8+2*(rank-1);
export function includesTimer(def:FurnitureDefinition|undefined,rank:number){
  return !!def && (!!def.burners || def.id==="convection-oven") &&
    (rank>=2 || def.tier==="premium" || def.tier==="iconic");
}
const specialties:Record<string,[string,string]>={
  Dining:["comfort","guest comfort"],Service:["turnover","table turnover"],
  Kitchen:["kitchen","kitchen speed"],Utility:["sanitation","sanitation"],
  Storage:["storage","storage"],Decor:["ambience","dining atmosphere"],Office:["organization","organization"]
};
const specialty=(def:FurnitureDefinition)=>specialties[def.category]??["reliability","reliability"] as const;
export function ranked(base:FurnitureDefinition,rank?:number):FurnitureDefinition;
export function ranked(base:FurnitureDefinition|undefined,rank?:number):FurnitureDefinition|undefined;
export function ranked(base:FurnitureDefinition|undefined,rank=1){
  if(!base || rank<=1)return base;
  const step=rank-1,scale=1+.25*step+.035*step*step;
  const key=specialty(base)[0];
  const stats={...base.stats,[key]:(base.stats[key]??0)+step};
  // A better finish or upholstery must not stretch the tabletop, chairs
  // and place settings out of alignment with seated diners.
  const width=diningSetIds.has(base.id) || barSections.has(base.id)?base.width:base.width+(rank>=5?1:0)+(rank>=9 && base.width>1?1:0);
  const height=base.height+(rank>=9 && base.width===1?1:0);
  const wear=base.wearPerShift??100/Math.max(20,base.breakageHorizonShifts??500);
  const pit=base.dishPit?rackSize(base.dishPit.cleanCapacity,rank):0;
  return {...base,width,height,stats,ratings:furnitureRatings(stats),
    costCents:Math.round(base.costCents*scale),upkeepCents:Math.round((base.upkeepCents??0)*(1+.08*step)),
    durability:Math.round((base.durability??75)/(1-.04*step)),wearPerShift:wear*(1-.04*step),
    repairCostCents:Math.round((base.repairCostCents??base.costCents*.22)*scale),
    ...(pit?{dishPit:{cleanCapacity:pit,dirtyCapacity:pit*3}}:{})};
}

// Invoices retain the purchased edition even after the unit has been sold.
export function invoiceDefinition(map:ReadonlyMap<string,FurnitureDefinition>,sku:string){
  const [id,rank]=sku.split("#");
  return ranked(map.get(id!),Number(rank??1));
}

export function details(def:FurnitureDefinition,rank:number){
  const bonuses:string[]=[];
  const lines=dispenser(def.id)?softDrinkCapacity(rank):0;
  if(lines)bonuses.push(def.id==="bar-well"?lines+"-button soda gun":lines+"-nozzle soda fountain");
  if(includesTimer(def,rank))bonuses.push("Built-in egg timer");
  if(def.id==="bar-well")bonuses.push(rank>=2?"Ticket printer and order display":"Ticket printer");
  const step=rank-1;
  if(step){
    if(tools.has(def.id))bonuses.push("+"+cleaningBonus(rank)+"% scrub radius");
    bonuses.push("+"+step+" "+specialty(def)[1],4*step+"% less wear each shift");
  }
  const pit=def.dishPit;
  const drawer=drawerKind(def);
  const capacity=def.id==="bain-marie"?bainCapacity(rank)+" portions in 4 hot or cold wells":
    def.id==="bar-well"?"1 bartender / 4 pickup spots · keep both sides clear":
    pit?pit.dirtyCapacity+" dirty / "+pit.cleanCapacity+" clean dishes":
    drawer?(def.burners?def.burners+" burners / ":"")+drawerSpace(rank)+" "+drawer+" drawer slots":
    def.id==="convection-oven"?ovenRacks(rank)+" racks / 4 portions per baking pan":
    barSections.has(def.id)?"Attach to either end of a bar · match its direction":
    def.stats.seats?def.stats.seats+" seats":
    def.stats.storage?def.stats.storage+" storage points":"";
  return {bonuses,capacity,...(lines?{softDrinkCapacity:lines}:{}),...(drawer?{drawer,drawerSlots:drawerSpace(rank)}:{})};
}
