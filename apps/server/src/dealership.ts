import type {ContentRegistry} from "./content.js";
import {seed,carShop,dealerSites} from "./district-lots.js";
import {ApiError,type Database} from "./types.js";
import {chargeVehicle,paintSeed,purchaseVehicle,vehicleTerms} from "./vehicle-terms.js";
import {discountPercent,retail} from "./attributes.js";

const SIX_HOURS=21600000;
const editions=["Standard","Rare","Epic","Legendary"];
const boost=[0,1,2,4];

export function lineup(reg:ContentRegistry,now:number,discount:number){
  // Shared delivery schedule. Opening the menu, changing characters and
  // logging in on a second client cannot roll a new selection.
  const revision=Math.floor(now/SIX_HOURS);
  const offers=reg.supplies.filter(i=>i.bay==="personal").map(item=>{
    const draw=seed("auction/"+revision+"/"+item.id);
    const n=draw%1000;
    const edition=n<8?3:n<40?2:n<160?1:0;
    const v=item.variants[edition===3?5:edition===2?4:edition===1?2+(draw>>>12)%2:(draw>>>12)%2]!;
    const bonus=boost[edition]!;
    const monthlyCents=Math.round(v.stats.monthlyCents!*[1,.95,.85,.70][edition]!);
    return {sku:v.key,paintSeed:paintSeed("lot/"+revision+"/"+item.id),priceCents:retail(v.priceCents,discount),monthlyCents,rarity:editions[edition],
      maxMph:v.stats.maxMph!,xpPercent:v.stats.xpPercent!+bonus,
      perk:bonus?"+"+bonus+"% commute XP · "+[0,5,15,30][edition]+"% less upkeep":""};
  });
  return {offers,revision,refreshAt:(revision+1)*SIX_HOURS};
}

export function appraisal(db:Database,reg:ContentRegistry,id:string,sku:string){
  const row=db.prepare(`SELECT v.selected,v.paint_seed,c.*,o.price_cents AS starter FROM personal_vehicles v
    LEFT JOIN vehicle_contracts c USING(character_id,sku)
    LEFT JOIN starting_car_offers o USING(character_id,sku) WHERE v.character_id=? AND v.sku=?`).get(id,sku);
  if(!row)throw new ApiError(409,"This car isn't in your garage.");
  const variant=reg.supplies.find(i=>i.bay==="personal"&&i.variants.some(v=>v.key===sku))!.variants.find(v=>v.key===sku)!;
  const edition=Number(row.edition??0);
  const price=Number(row.price??row.starter??variant.priceCents);
  const baseCents=vehicleTerms(db,reg,id,sku)!.monthlyCents;
  const damage=Number(row.damage??0);
  const wearCents=Math.round(baseCents*damage/100);
  const repairCents=Math.round(price*damage/500);
  const payoffCents=Number(row.balance??0),paymentCents=Math.min(payoffCents,Number(row.payment??0));
  return {sku,paintSeed:Number(row.paint_seed),bay:row.selected?"personal":null,monthlyCents:baseCents+wearCents+paymentCents,
    baseCents,wearCents,repairCents,tradeCents:Math.floor(price*.6)-repairCents-payoffCents,
    payoffCents,paymentCents,damage,rarity:editions[edition],maxMph:variant.stats.maxMph!,
    xpPercent:variant.stats.xpPercent!+boost[edition]!};
}

export function commuteRate(db:Database,id:string,sku:string,base:number){
  const row=db.prepare("SELECT edition FROM vehicle_contracts WHERE character_id=? AND sku=?").get(id,sku);
  return base+boost[Number(row?.edition??0)]!;
}

export function garage(db:Database,reg:ContentRegistry,id:string,body:Record<string,unknown>,now:number){
  const action=body.action,sku=String(body.sku);
  if(action==="impact"){
    // Damage may only be added to the driver's own active car. Cap the
    // magnitude and debounce a continuing contact, including retried sends.
    const rate=body.mph;
    if(typeof rate!=="number"||!Number.isFinite(rate)||rate<4||rate>81)
      throw new ApiError(400,"Invalid impact speed.");
    const active=db.prepare("SELECT 1 FROM personal_vehicles WHERE character_id=? AND sku=? AND selected=1").get(id,sku);
    if(!active)throw new ApiError(409,"Your selected vehicle changed.");
    const added=Math.min(40,Math.ceil(rate*rate/150));
    const price=reg.supplies.find(i=>i.variants.some(v=>v.key===sku))?.variants.find(v=>v.key===sku)?.priceCents;
    if(!price)throw new ApiError(404,"Unknown vehicle.");
    db.prepare(`INSERT INTO vehicle_contracts(character_id,sku,price,damage,last_impact)
      VALUES(?,?,COALESCE((SELECT price_cents FROM starting_car_offers WHERE character_id=? AND sku=?),?),?,?)
      ON CONFLICT(character_id,sku) DO UPDATE SET damage=min(100,damage+excluded.damage),last_impact=excluded.last_impact
      WHERE last_impact<=?`).run(id,sku,id,sku,price,added,now,now-1800);
    return appraisal(db,reg,id,sku);
  }
  const stock=lineup(reg,now,discountPercent(db,id));
  let pickup:{x:number,z:number,yaw:number,kind:string,placeId:string}|undefined;
  if(action!=="view"){
    if(action!=="buy"&&action!=="select"&&action!=="repair")throw new ApiError(400,"Choose a vehicle action.");
    if(!reg.supplies.some(i=>i.bay==="personal"&&i.variants.some(v=>v.key===sku)))throw new ApiError(400,"Unknown car.");
    const owned=!!db.prepare("SELECT 1 FROM personal_vehicles WHERE character_id=? AND sku=?").get(id,sku);
    if(body.pickupRegion!==undefined &&
      db.prepare("SELECT 1 FROM shift_presences WHERE character_id=? AND left_at IS NULL").get(id))
      throw new ApiError(409,"Leave the restaurant before collecting a car.");
    const region=body.pickupRegion;
    if(body.pickupShop!==undefined&&region===undefined)throw new ApiError(400,"Choose a district for this car shop.");
    if(region!==undefined){
      if(typeof region!=="string")throw new ApiError(400,"Choose a district.");
      const city=db.prepare("SELECT capacity FROM regions WHERE id=?").get(region);
      if(!city)throw new ApiError(404,"Unknown district.");
      // Legacy requests without a branch still collect from Motor Row.
      const shopId=body.pickupShop===undefined?"car-shop":body.pickupShop;
      const shop=dealerSites(db,region,Number(city.capacity)).map(carShop).find(s=>s.id===shopId);
      if(!shop)throw new ApiError(409,"Choose an available car shop in this district.");
      pickup={x:shop.x+6,z:shop.z-10+2.8,yaw:-Math.PI/2,kind:"street",placeId:""};
    }
    const broughtIn=(key:string)=>{
      const old=appraisal(db,reg,id,key);
      const place=db.prepare("SELECT x,z,region_id FROM street_parking WHERE character_id=? AND sku=?").get(id,key);
      if(!old.bay||!pickup||!place||place.region_id!==region||Math.hypot(Number(place.x)-pickup.x,Number(place.z)-pickup.z)>36)
        throw new ApiError(409,"Bring your current car to this dealership first.");
      return old;
    };
    if(action==="repair"){
      const old=broughtIn(sku);
      if(!old.damage||old.repairCents!==body.repairCents)throw new ApiError(409,"Refresh the repair quote.");
      chargeVehicle(db,id,old.repairCents);
      db.prepare("UPDATE vehicle_contracts SET damage=0 WHERE character_id=? AND sku=?").run(id,sku);
      pickup=undefined;
    }else{
      if(action==="buy"){
        if(owned)throw new ApiError(409,"Already in your garage.");
        const offer=stock.offers.find(o=>o.sku===sku);
        if(!offer||body.revision!==stock.revision||body.priceCents!==offer.priceCents||body.monthlyCents!==offer.monthlyCents)
          throw new ApiError(409,"The selection changed. Reopen the car shop.");
        let net=offer.priceCents;
        if(body.tradeSku){
          const trade=broughtIn(String(body.tradeSku));
          if(trade.tradeCents!==body.tradeCents)throw new ApiError(409,"Refresh your trade-in quote.");
          net-=trade.tradeCents;
          db.prepare("DELETE FROM personal_vehicles WHERE character_id=? AND sku=?").run(id,trade.sku);
          // The contract is gone. Stamp its signed rate on both ownership
          // events so the monthly close can still prorate this interval,
          // even if the player later buys the same SKU at another rate.
          db.prepare(`UPDATE personal_ownership SET monthly_cents=?
            WHERE character_id=? AND source='vehicle' AND item_id=? AND monthly_cents IS NULL`)
            .run(trade.baseCents,id,trade.sku);
        }
        purchaseVehicle(db,id,offer,body.financing,net,editions.indexOf(offer.rarity!));
      }else if(!owned)throw new ApiError(409,"Buy this vehicle first.");
      if(pickup&&typeof region==="string"){
        db.prepare(`INSERT INTO street_parking(character_id,sku,region_id,x,z,yaw) VALUES(?,?,?,?,?,?)
          ON CONFLICT(character_id,sku) DO UPDATE SET region_id=excluded.region_id,x=excluded.x,z=excluded.z,
          yaw=excluded.yaw,garage_id=NULL`).run(id,sku,region,pickup.x,pickup.z,pickup.yaw);
      }
      db.prepare("UPDATE personal_vehicles SET selected=0 WHERE character_id=?").run(id);
      db.prepare("UPDATE personal_vehicles SET selected=1 WHERE character_id=? AND sku=?").run(id,sku);
    }
  }
  const items=db.prepare("SELECT sku FROM personal_vehicles WHERE character_id=? ORDER BY sku").all(id)
    .map(row=>appraisal(db,reg,id,String(row.sku)));
  return {...db.prepare("SELECT cash_cents AS cash FROM characters WHERE id=?").get(id),...stock,items,...(pickup?{pickup}:{})};
}
