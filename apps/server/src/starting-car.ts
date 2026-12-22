import type {ContentRegistry} from "./content.js";
import {transaction} from "./database.js";
import {createHash} from "node:crypto";
import {ApiError,type Database} from "./types.js";
import {paintSeed,purchaseVehicle} from "./vehicle-terms.js";

export const CHARACTER_CREATION_CENTS=100_000;

// The fee belongs to the additional character, independent of career resets.
export function setupFee(db:Database,id:string){
  return db.prepare("SELECT 1 FROM pending_character_fees WHERE character_id=?").get(id)
    ? CHARACTER_CREATION_CENTS : 0;
}

// Call inside the one-time setup transaction. A failed purchase or an
// invalid later draft choice rolls back the fee along with the commute.
export function paySetupFee(db:Database,id:string){
  const fee=setupFee(db,id);
  if(!fee)return;
  const debit=db.prepare("UPDATE characters SET cash_cents=cash_cents-? WHERE id=? AND cash_cents>=?")
    .run(fee,id,fee);
  if(!debit.changes)throw new ApiError(409,"You need $1,000 in your account to create a character.");
  db.prepare("DELETE FROM pending_character_fees WHERE character_id=?").run(id);
}

// The introductory discount affects only the purchase price. Condition and
// monthly maintenance come from the same variant as in the regular garage.
const offers=[
  {sku:"puddlejumper-city-car-00",priceCents:40_000},
  {sku:"boardwalk-surf-wagon-00",priceCents:50_000},
  {sku:"highpass-trail-suv-00",priceCents:64_000},
  {sku:"stardust-finned-cruiser-00",priceCents:80_000},
  {sku:"comet-electric-fastback-00",priceCents:97_000},
  {sku:"redline-muscle-coupe-00",priceCents:135_000},
  {sku:"nightshift-street-coupe-00",priceCents:165_000},
  {sku:"switchback-rally-hatch-00",priceCents:195_000},
  {sku:"riviera-open-speedster-00",priceCents:230_000},
  {sku:"meridian-grand-tourer-00",priceCents:300_000},
  {sku:"vesper-wedge-supercar-01",priceCents:650_000},
  {sku:"zenith-track-special-01",priceCents:1_050_000}
];

function firstSeed(db:Database,id:string) {
  return id+":"+String(db.prepare("SELECT generation FROM careers WHERE character_id=?").get(id)?.generation??1);
}

export function offerStartingCar(db:Database,id:string,seed?:string):boolean {
  const result=db.prepare(`INSERT INTO starting_car_offers(character_id)
    SELECT id FROM characters WHERE id=?
    AND NOT EXISTS(SELECT 1 FROM personal_vehicles WHERE character_id=characters.id)`).run(id);
  if(result.changes) db.prepare(`INSERT INTO starting_car_terms(character_id,seed,balance_cents)
    SELECT id,?,cash_cents-? FROM characters WHERE id=?`).run(seed??firstSeed(db,id),setupFee(db,id),id);
  return !!result.changes;
}

export function pendingCar(db:Database,id:string):boolean {
  // A pre-existing garage takes precedence over an unfinished legacy offer.
  return !!db.prepare(`SELECT 1 FROM starting_car_offers s WHERE character_id=? AND sku IS NULL
    AND NOT EXISTS(SELECT 1 FROM personal_vehicles WHERE character_id=s.character_id)`).get(id);
}

export function requireStartingCar(db:Database,id:string):void {
  if(pendingCar(db,id))throw new ApiError(409,"Choose a car or a bike before continuing.");
}

export function previewNewCars(reg:ContentRegistry,cash:number,seed:string) {
  // The database supplies the seed. Reopening the same draft never rerolls it.
  const picks=offers.map(o=>({...o,roll:createHash("sha256").update(seed+"/"+o.sku).digest().readUInt32BE()}))
    .sort((a,b)=>a.roll-b.roll);
  const selected=new Set<typeof picks[number]>();
  const draw=(count:number,eligible:(o:typeof picks[number])=>boolean)=>{
    for(const row of picks.filter(o=>!selected.has(o) && eligible(o)).slice(0,count))selected.add(row);
  };
  // Two old daily drivers, two midrange choices and two aspirational models.
  // On a depleted wallet, include every affordable model up to two.
  const budget=reg.startingCashCents/10;
  draw(2,o=>o.priceCents<=Math.min(cash,budget));
  draw(2-selected.size,o=>o.priceCents<=budget);
  draw(2,o=>o.priceCents>budget && o.priceCents<=100_000);
  draw(2,o=>o.priceCents>100_000);
  return Array.from(selected).sort((a,b)=>a.priceCents-b.priceCents).map(({sku,priceCents})=>{
    for(const item of reg.supplies){
      if(item.bay!=="personal")continue;
      const v=item.variants.find(variant=>variant.key===sku);
      if(v)return {sku,paintSeed:paintSeed("first/"+seed+"/"+item.id),age:v.stats.age!,priceCents,label:item.name,xpPercent:v.stats.xpPercent!,
        listCents:v.priceCents,monthlyCents:v.stats.monthlyCents!};
    }
    throw new Error("Missing personal vehicle "+sku);
  });
}

export function previewCars(db:Database,reg:ContentRegistry,id:string) {
  const eligible=db.prepare(`SELECT cash_cents FROM characters WHERE id=?
    AND NOT EXISTS(SELECT 1 FROM personal_vehicles WHERE character_id=characters.id)
    AND NOT EXISTS(SELECT 1 FROM starting_builds WHERE character_id=characters.id)`).get(id);
  return eligible ? previewNewCars(reg,Number(eligible.cash_cents)-setupFee(db,id),firstSeed(db,id)) : [];
}

export function startingCar(db:Database,reg:ContentRegistry,id:string) {
  const pending=pendingCar(db,id);
  if (!pending) return {pending,choices:[]};
  const terms=db.prepare("SELECT seed,balance_cents FROM starting_car_terms WHERE character_id=?").get(id);
  return {pending,choices:previewNewCars(reg,Number(terms?.balance_cents??reg.startingCashCents),String(terms?.seed??firstSeed(db,id)))};
}

export function buyStartingCar(db:Database,reg:ContentRegistry,id:string,body:Record<string,unknown>) {
  return transaction(db,()=>{
    const offer=startingCar(db,reg,id);
    if(!offer.pending)throw new ApiError(409,"No first car offer is available.");
    if(body.walk!==undefined)throw new ApiError(400,"Choose a car or a bike.");
    if(body.tradeSku!==undefined||body.tradeCents!==undefined)throw new ApiError(400,"There is no car to trade in.");
    const financing=body.financing===undefined?"cash":body.financing;
    if(body.bike===true){
      if(body.sku!==undefined)throw new ApiError(400,"Choose either a car or a bike.");
      if(financing!=="cash")throw new ApiError(400,"The bicycle is free.");
      paySetupFee(db,id);
      db.prepare("UPDATE starting_car_offers SET sku='bike',price_cents=0 WHERE character_id=?").run(id);
      return {bike:true};
    }
    const car=offer.choices.find(c=>c.sku===body.sku);
    if(!car)throw new ApiError(400,"Choose a car from the starter lineup.");
    // Older clients sent only a SKU or an untrusted preview price. Always
    // charge the signed starter offer and check modern quotes before debit.
    if(body.financing!==undefined&&((body.priceCents!==undefined&&body.priceCents!==car.priceCents)||
      (body.monthlyCents!==undefined&&body.monthlyCents!==car.monthlyCents)))
      throw new ApiError(409,"Reopen the dealership to refresh your offer.");
    paySetupFee(db,id);
    purchaseVehicle(db,id,car,financing);
    db.prepare("UPDATE personal_vehicles SET selected=1 WHERE character_id=? AND sku=?").run(id,car.sku);
    db.prepare("UPDATE starting_car_offers SET sku=?,price_cents=? WHERE character_id=?").run(car.sku,car.priceCents,id);
    db.prepare(`INSERT INTO starting_car_terms(character_id,seed,balance_cents,monthly_cents,age_years)
      VALUES(?,?,0,?,?) ON CONFLICT(character_id) DO UPDATE SET monthly_cents=excluded.monthly_cents,age_years=excluded.age_years`)
      .run(id,firstSeed(db,id),car.monthlyCents,car.age);
    return car;
  });
}
