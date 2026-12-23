import type {ContentRegistry} from "./content.js";
import {seed} from "./district-lots.js";
import {vehicleMonthlyCents} from "./ratings.js";
import {ApiError,type Database} from "./types.js";

// A separate draw keeps paint independent of trim, rarity and discounts.
// Only the small stable seed travels with the car. Zero means original artwork.
export function paintSeed(key:string){
  return 1+seed("paint/"+key)%65535;
}

export function vehicleAppearance(db:Database,id:string,sku:string){
  const car=db.prepare(`SELECT paint_seed,damage FROM personal_vehicles LEFT JOIN vehicle_contracts USING(character_id,sku)
    WHERE character_id=? AND sku=?`).get(id,sku);
  return {paintSeed:Number(car?.paint_seed??0),damage:Number(car?.damage??0)};
}

export function chargeVehicle(db:Database,id:string,cents:number){
  if(!db.prepare("UPDATE characters SET cash_cents=cash_cents-? WHERE id=? AND cash_cents>=?")
    .run(cents,id,Math.max(0,cents)).changes)throw new ApiError(409,"Insufficient shared funds.");
}

// Call inside the purchase transaction with a server-validated offer and
// appraisal. Trade equity changes the amount financed, never the car's value.
export function purchaseVehicle(db:Database,id:string,offer:{sku:string,priceCents:number,monthlyCents:number,paintSeed:number},
    financing:unknown,net=offer.priceCents,edition=0){
  if(financing!=="loan"&&financing!=="cash")throw new ApiError(400,"Choose cash or a loan.");
  if(financing==="loan"&&net<=0)throw new ApiError(409,"Your trade covers the purchase. Choose cash.");
  const down=financing==="loan"?Math.ceil(net/10):net;
  const payment=Math.ceil((net-down)*108/2400);
  chargeVehicle(db,id,down);
  db.prepare("INSERT INTO personal_vehicles(character_id,sku,monthly_cents,paint_seed) VALUES(?,?,?,?)")
    .run(id,offer.sku,offer.monthlyCents,offer.paintSeed);
  db.prepare(`INSERT INTO vehicle_contracts(character_id,sku,edition,price,payment,balance,start_period)
    VALUES(?,?,?,?,?,?,(SELECT period FROM careers WHERE character_id=?))`)
    .run(id,offer.sku,edition,offer.priceCents,payment,payment*24,id);
}

// Preserve existing purchases when upgrading a garage that computed its
// monthly bill from the old list price. A starter's signed quote takes priority.
export function migrateVehicleTerms(db:Database,reg:ContentRegistry) {
  if(!db.prepare("SELECT 1 FROM pragma_table_info('personal_vehicles') WHERE name='paint_seed'").get()){
    db.exec("ALTER TABLE personal_vehicles ADD COLUMN paint_seed INTEGER NOT NULL DEFAULT 0 CHECK(paint_seed BETWEEN 0 AND 65535)");
    const assign=db.prepare("UPDATE personal_vehicles SET paint_seed=? WHERE character_id=? AND sku=?");
    for(const row of db.prepare("SELECT character_id,sku FROM personal_vehicles").all())
      assign.run(paintSeed("garage/"+row.character_id+"/"+row.sku),row.character_id!,row.sku!);
  }
  // A used bike replaces the old free commute. Leave balances and cars alone.
  db.exec("UPDATE starting_car_offers SET sku='bike' WHERE sku='walk'");
  // Retire legacy personal trips in the same transaction as the credits.
  // Existing drivers keep their promised pay even if a trip was still running.
  for(const trip of db.prepare("SELECT * FROM personal_trips").all()){
    db.prepare("UPDATE characters SET cash_cents=cash_cents+? WHERE id=?").run(trip.payout_cents!,trip.character_id!);
    db.prepare("UPDATE restaurants SET treasury_cents=treasury_cents+? WHERE id=?").run(trip.merchant_cents!,trip.restaurant_id!);
  }
  db.exec(`DELETE FROM personal_trips;
    DELETE FROM parking_reservations WHERE occupant LIKE 'driver:%';
    UPDATE personal_vehicles SET parked_at=NULL WHERE parked_at IS NOT NULL;`);
  if(db.prepare("SELECT 1 FROM pragma_table_info('personal_vehicles') WHERE name='monthly_cents'").get())return;
  db.exec("ALTER TABLE personal_vehicles ADD COLUMN monthly_cents INTEGER CHECK(monthly_cents>=0)");
  const oldBase:Record<string,number>={
    wedge:16900,gt:13300,speedster:9200,muscle:8450,hyper:24500,rally:7600,
    tuner:6800,comet:11500,mini:1650,woody:4950,trail:8650,tailfin:10750
  };
  const owned=new Set(db.prepare("SELECT DISTINCT sku FROM personal_vehicles").all().map(row=>String(row.sku)));
  const lock=db.prepare(`UPDATE personal_vehicles SET monthly_cents=COALESCE((
    SELECT t.monthly_cents FROM starting_car_offers o JOIN starting_car_terms t ON t.character_id=o.character_id
    WHERE o.character_id=personal_vehicles.character_id AND o.sku=personal_vehicles.sku),?) WHERE sku=?`);
  for(const item of reg.supplies){
    if(item.bay!=="personal"||!oldBase[item.recipe])continue;
    for(const variant of item.variants){
      if(!owned.has(variant.key))continue;
      const tier=Number(variant.key.at(-2)),arc=variant.key.endsWith("1");
      const oldPrice=Math.round(oldBase[item.recipe]!* [1,1.85,3.8][tier]!*(arc?1.14:1)*100);
      lock.run(vehicleMonthlyCents(oldPrice),variant.key);
    }
  }
}

export function vehicleTerms(db:Database,reg:ContentRegistry,id:string,sku:string) {
  const row=db.prepare(`SELECT COALESCE(v.monthly_cents,t.monthly_cents) AS monthly_cents,t.age_years
    FROM personal_vehicles v LEFT JOIN starting_car_offers o ON o.character_id=v.character_id AND o.sku=v.sku
    LEFT JOIN starting_car_terms t ON t.character_id=o.character_id
    WHERE v.character_id=? AND v.sku=?`).get(id,sku);
  for(const item of reg.supplies){
    if(item.bay!=="personal")continue;
    const variant=item.variants.find(v=>v.key===sku);
    if(!variant)continue;
    const age=row?.age_years;
    const condition=age==null?variant.tier+" "+variant.style:age===0?"New":age+" yr";
    return {label:item.name+" · "+condition,monthlyCents:Number(row?.monthly_cents??variant.stats.monthlyCents)};
  }
  return null;
}
