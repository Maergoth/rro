import type {ContentRegistry} from "./content.js";
import {transaction} from "./database.js";
import {createHash} from "node:crypto";
import {ApiError,type Database} from "./types.js";

// Offer age is a fixed condition grade, independent of real-world calendar age.
// Newer vehicles cost more up front. Their quoted monthly rate stays with the car.
const offers=[
  {sku:"puddlejumper-city-car-01",priceCents:180_000,age:15},
  {sku:"boardwalk-surf-wagon-00",priceCents:255_000,age:13},
  {sku:"nightshift-street-coupe-00",priceCents:320_000,age:11},
  {sku:"redline-muscle-coupe-00",priceCents:390_000,age:9},
  {sku:"switchback-rally-hatch-00",priceCents:450_000,age:6},
  {sku:"highpass-trail-suv-00",priceCents:500_000,age:5},
  {sku:"riviera-open-speedster-00",priceCents:550_000,age:4},
  {sku:"stardust-finned-cruiser-00",priceCents:675_000,age:3},
  {sku:"comet-electric-fastback-00",priceCents:800_000,age:2},
  {sku:"meridian-grand-tourer-00",priceCents:965_000,age:1},
  {sku:"vesper-wedge-supercar-01",priceCents:1_280_000,age:0},
  {sku:"zenith-track-special-01",priceCents:1_850_000,age:0}
];

function firstSeed(db:Database,id:string) {
  return id+":"+String(db.prepare("SELECT generation FROM careers WHERE character_id=?").get(id)?.generation??1);
}

export function offerStartingCar(db:Database,id:string,seed?:string):void {
  const result=db.prepare(`INSERT INTO starting_car_offers(character_id)
    SELECT id FROM characters WHERE id=?
    AND NOT EXISTS(SELECT 1 FROM personal_vehicles WHERE character_id=characters.id)`).run(id);
  if(result.changes) db.prepare(`INSERT INTO starting_car_terms(character_id,seed,balance_cents)
    SELECT id,?,cash_cents FROM characters WHERE id=?`).run(seed??firstSeed(db,id),id);
}

export function pendingCar(db:Database,id:string):boolean {
  return !!db.prepare("SELECT 1 FROM starting_car_offers WHERE character_id=? AND sku IS NULL").get(id);
}

export function requireStartingCar(db:Database,id:string):void {
  if(pendingCar(db,id))throw new ApiError(409,"Choose a car or walk to work before continuing.");
}

export function previewNewCars(reg:ContentRegistry,cash:number,seed:string) {
  // The database supplies the seed. Reopening the same draft never rerolls it.
  const picks=offers.map(o=>({...o,roll:createHash("sha256").update(seed+"/"+o.sku).digest().readUInt32BE()}))
    .sort((a,b)=>a.roll-b.roll);
  const selected=new Set<typeof picks[number]>();
  const draw=(count:number,eligible:(o:typeof picks[number])=>boolean)=>{
    for(const row of picks.filter(o=>!selected.has(o) && eligible(o)).slice(0,count))selected.add(row);
  };
  // Include two realistic purchases, an aspirational model and three wildcards.
  // On a depleted wallet, include every affordable model up to two.
  draw(2,o=>o.priceCents<=Math.min(cash,450_000));
  draw(2-selected.size,o=>o.priceCents<=450_000);
  draw(1,o=>o.priceCents>1_000_000);
  draw(6-selected.size,o=>o.priceCents<=1_000_000);
  return Array.from(selected).sort((a,b)=>a.priceCents-b.priceCents).map(({sku,age,priceCents})=>{
    for(const item of reg.supplies){
      if(item.bay!=="personal")continue;
      const v=item.variants.find(variant=>variant.key===sku);
      if(v)return {sku,age,priceCents,label:item.name,form:v.stats.form!,function:v.stats.function!,
        listCents:v.priceCents,monthlyCents:1000+age*1100,deliveryCents:v.stats.upkeepCents!};
    }
    throw new Error("Missing personal vehicle "+sku);
  });
}

export function previewCars(db:Database,reg:ContentRegistry,id:string) {
  const eligible=db.prepare(`SELECT cash_cents FROM characters WHERE id=?
    AND NOT EXISTS(SELECT 1 FROM personal_vehicles WHERE character_id=characters.id)
    AND NOT EXISTS(SELECT 1 FROM starting_builds WHERE character_id=characters.id)`).get(id);
  return eligible ? previewNewCars(reg,Number(eligible.cash_cents),firstSeed(db,id)) : [];
}

export function startingCar(db:Database,reg:ContentRegistry,id:string) {
  const pending=pendingCar(db,id);
  if (!pending) return {pending,choices:[]};
  const terms=db.prepare("SELECT seed,balance_cents FROM starting_car_terms WHERE character_id=?").get(id);
  return {pending,choices:previewNewCars(reg,Number(terms?.balance_cents??1_000_000),String(terms?.seed??firstSeed(db,id)))};
}

export function buyStartingCar(db:Database,reg:ContentRegistry,id:string,body:Record<string,unknown>) {
  return transaction(db,()=>{
    const offer=startingCar(db,reg,id);
    if(!offer.pending)throw new ApiError(409,"No first car offer is available.");
    if(body.walk===true){
      if(body.sku!==undefined)throw new ApiError(400,"Choose either a vehicle or walking.");
      db.prepare("UPDATE starting_car_offers SET sku='walk',price_cents=0 WHERE character_id=?").run(id);
      return {walk:true};
    }
    const car=offer.choices.find(c=>c.sku===body.sku);
    if(!car)throw new ApiError(400,"Choose a car from the starter lineup.");
    const debit=db.prepare("UPDATE characters SET cash_cents=cash_cents-? WHERE id=? AND cash_cents>=?")
      .run(car.priceCents,id,car.priceCents);
    if(!debit.changes)throw new ApiError(409,"You don't have enough cash for this car.");
    db.prepare("INSERT INTO personal_vehicles(character_id,sku,selected) VALUES(?,?,1)").run(id,car.sku);
    db.prepare("UPDATE starting_car_offers SET sku=?,price_cents=? WHERE character_id=?").run(car.sku,car.priceCents,id);
    db.prepare(`INSERT INTO starting_car_terms(character_id,seed,balance_cents,monthly_cents,age_years)
      VALUES(?,?,0,?,?) ON CONFLICT(character_id) DO UPDATE SET monthly_cents=excluded.monthly_cents,age_years=excluded.age_years`)
      .run(id,firstSeed(db,id),car.monthlyCents,car.age);
    return car;
  });
}
