import type {ContentRegistry} from "./content.js";
import {transaction} from "./database.js";
import {vehicleMonthlyCents} from "./ratings.js";
import {ApiError,type Database} from "./types.js";

// The discount applies to one purchase only. Garage prices and running costs
// always come from the original vehicle variant.
const offers=[
  {sku:"switchback-rally-hatch-00",priceCents:450_000},
  {sku:"highpass-trail-suv-00",priceCents:500_000},
  {sku:"riviera-open-speedster-00",priceCents:550_000}
];
export const startingCarReserve=Math.min(...offers.map(o=>o.priceCents));

export function offerStartingCar(db:Database,id:string):void {
  // Only new builds enroll. Do not trap an older save that already owns a car
  // or has spent its budget before assigning its first five skills.
  db.prepare(`INSERT INTO starting_car_offers(character_id)
    SELECT id FROM characters WHERE id=? AND cash_cents>=?
    AND NOT EXISTS(SELECT 1 FROM personal_vehicles WHERE character_id=characters.id)`)
    .run(id,startingCarReserve);
}

export function pendingCar(db:Database,id:string):boolean {
  return !!db.prepare("SELECT 1 FROM starting_car_offers WHERE character_id=? AND sku IS NULL").get(id);
}

export function requireStartingCar(db:Database,id:string):void {
  if(pendingCar(db,id))throw new ApiError(409,"Choose your first car before continuing.");
}

export function startingCar(db:Database,reg:ContentRegistry,id:string) {
  const pending=pendingCar(db,id);
  const choices=pending?offers.map(offer=>{
    for(const item of reg.supplies){
      if(item.bay!=="personal")continue;
      const v=item.variants.find(variant=>variant.key===offer.sku);
      if(v)return {...offer,label:item.name,form:v.stats.form!,function:v.stats.function!,
        listCents:v.priceCents,monthlyCents:vehicleMonthlyCents(v.priceCents),deliveryCents:v.stats.upkeepCents!};
    }
    throw new Error("Missing personal vehicle "+offer.sku);
  }):[];
  return {pending,choices};
}

export function buyStartingCar(db:Database,reg:ContentRegistry,id:string,body:Record<string,unknown>) {
  return transaction(db,()=>{
    const offer=startingCar(db,reg,id);
    if(!offer.pending)throw new ApiError(409,"No first car offer is available.");
    const car=offer.choices.find(c=>c.sku===body.sku);
    if(!car)throw new ApiError(400,"Choose a car from the starter lineup.");
    const debit=db.prepare("UPDATE characters SET cash_cents=cash_cents-? WHERE id=? AND cash_cents>=?")
      .run(car.priceCents,id,car.priceCents);
    if(!debit.changes)throw new ApiError(409,"You don't have enough cash for this car.");
    db.prepare("INSERT INTO personal_vehicles(character_id,sku,selected) VALUES(?,?,1)").run(id,car.sku);
    db.prepare("UPDATE starting_car_offers SET sku=?,price_cents=? WHERE character_id=?").run(car.sku,car.priceCents,id);
    return car;
  });
}
