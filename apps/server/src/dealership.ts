import type {ContentRegistry} from "./content.js";
import {seed,carShop,dealerSites,openWater} from "./district-lots.js";
import {towHome} from "./commute.js";
import {energyState} from "./vehicle-energy.js";
import {condition,spend} from "./vitals.js";
import {leaveStreet,streetPlayer} from "./street-presence.js";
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
    payoffCents,paymentCents,damage,...(damage?{repairAt:Number(row.last_impact)}:{}),rarity:editions[edition],maxMph:variant.stats.maxMph!,
    xpPercent:variant.stats.xpPercent!+boost[edition]!};
}

export function commuteRate(db:Database,id:string,sku:string,base:number){
  const row=db.prepare("SELECT edition FROM vehicle_contracts WHERE character_id=? AND sku=?").get(id,sku);
  return base+boost[Number(row?.edition??0)]!;
}

function flood(db:Database,id:string,sku:string,length:number,body:Record<string,unknown>,now:number){
  const {regionId,x,z,entryX,entryZ}=body;
  if(typeof regionId!=="string"||typeof x!=="number"||typeof z!=="number"||typeof entryX!=="number"||typeof entryZ!=="number"||
      !openWater(regionId,x,z)||!openWater(regionId,entryX,entryZ))
    throw new ApiError(400,"The car must be in open water.");
  // Two samples are sufficient. The client checks every intervening physics
  // step and can overshoot by one step. Never accept a client-supplied length.
  const distance=Math.hypot(x-entryX,z-entryZ);
  if(distance<length-.001||distance>length+1)
    throw new ApiError(400,"The car must be a full car length into the water.");
  const driver=streetPlayer(db,id,now);
  if(!driver){
    // A response can be lost after the tow committed. Acknowledge the
    // actual, unchanged recovery without damaging or moving anything again.
    const saved=db.prepare(`SELECT p.* FROM street_parking p JOIN vehicle_contracts c USING(character_id,sku)
      JOIN district_returns d USING(character_id,region_id) WHERE p.character_id=? AND p.sku=? AND c.damage=100
      AND d.kind='street' AND d.x IS NULL AND d.site_id=coalesce(p.garage_id,'')`).get(id,sku);
    if(saved)return {regionId:String(saved.region_id),parking:{kind:saved.garage_id?"garage":"street",placeId:saved.garage_id??"",
      x:saved.x,z:saved.z,yaw:saved.yaw},replayed:true};
  }
  if(!driver||driver.regionId!==regionId||driver.mode!=="car"||driver.preview||driver.vehicle!==sku||
      Math.hypot(x-driver.x,z-driver.z)>90||
      !db.prepare(`SELECT 1 FROM district_returns WHERE character_id=? AND kind='street' AND region_id=?
        AND NOT EXISTS(SELECT 1 FROM shift_presences WHERE character_id=? AND left_at IS NULL)
        AND NOT EXISTS(SELECT 1 FROM home_visitors WHERE character_id=? AND expires_at>?)`).get(id,regionId,id,id,now))
    throw new ApiError(409,"Only the current driver can recover this car.");
  // Drain any dirty return point before installing the new one. The next
  // presence report will be a pedestrian at the destination.
  leaveStreet(db,id);
  return {...towHome(db,id,regionId,sku),replayed:false};
}

// The shop's map point is 10 m from the curb. Its drive-in lift is 28.5 m
// from that curb, between both showroom rows. Match dealer_lot.gd.
function checkServiceBay(db:Database,id:string,sku:string,region:string,shop:ReturnType<typeof carShop>,now:number,session:string){
  const driver=streetPlayer(db,id,now);
  if(!driver||driver.session!==session||driver.regionId!==region||driver.mode!=="car"||driver.vehicle!==sku||
      driver.preview||!driver.stationary||Math.abs(driver.x-shop.x)>1.5||Math.abs(driver.z-shop.z-18.5)>1.25||
      Math.abs(Math.sin(driver.yaw))>.35||
      !db.prepare(`SELECT 1 FROM district_returns WHERE character_id=? AND kind='street' AND region_id=?
        AND NOT EXISTS(SELECT 1 FROM home_visitors WHERE character_id=? AND expires_at>?)`).get(id,region,id,now))
    throw new ApiError(409,"Stop your car between the guide lines in this shop’s repair bay.");
}

export function garage(db:Database,reg:ContentRegistry,id:string,body:Record<string,unknown>,now:number,session=""){
  const action=body.action,sku=String(body.sku);
  if(action==="impact"||action==="flood"){
    // Damage may only be added to the driver's own active car. Cap the
    // magnitude and debounce a continuing contact, including retried sends.
    const active=db.prepare("SELECT 1 FROM personal_vehicles WHERE character_id=? AND sku=? AND selected=1").get(id,sku);
    if(!active)throw new ApiError(409,"Your selected vehicle changed.");
    const car=reg.supplies.find(i=>i.bay==="personal"&&i.variants.some(v=>v.key===sku));
    if(!car)throw new ApiError(404,"Unknown vehicle.");
    const price=car.variants.find(v=>v.key===sku)!.priceCents;
    const tow=action==="flood"?flood(db,id,sku,car.metres,body,now):null;
    if(tow?.replayed)return {...appraisal(db,reg,id,sku),...tow,vitals:condition(db,"",id,now)};
    const rate=body.mph;
    if(!tow&&(typeof rate!=="number"||!Number.isFinite(rate)||rate<4||rate>81))
      throw new ApiError(400,"Invalid impact speed.");
    const added=tow?100:Math.min(40,Math.ceil(Number(rate)**2/150));
    const applied=db.prepare(`INSERT INTO vehicle_contracts(character_id,sku,price,damage,last_impact)
      VALUES(?,?,COALESCE((SELECT price_cents FROM starting_car_offers WHERE character_id=? AND sku=?),?),?,?)
      ON CONFLICT(character_id,sku) DO UPDATE SET damage=min(100,damage+excluded.damage),last_impact=excluded.last_impact
      WHERE excluded.damage=100 OR last_impact<=?`).run(id,sku,id,sku,price,added,now,now-1800);
    // Charge the same accepted impact once, even if the client retries it.
    if(applied.changes)spend(db,"",id,now,Math.ceil(added*.3),Math.ceil(added*.2));
    const result=appraisal(db,reg,id,sku);
    const driver=streetPlayer(db,id,now);
    if(driver?.vehicle===sku&&!driver.preview)driver.damage=result.damage;
    return {...result,...tow,vitals:condition(db,"",id,now)};
  }
  const stock=lineup(reg,now,discountPercent(db,id));
  let pickup:{x:number,z:number,yaw:number,kind:string,placeId:string}|undefined;
  if(action!=="view"){
    if(action!=="buy"&&action!=="select"&&action!=="repair"&&action!=="service")throw new ApiError(400,"Choose a vehicle action.");
    if(!reg.supplies.some(i=>i.bay==="personal"&&i.variants.some(v=>v.key===sku)))throw new ApiError(400,"Unknown car.");
    const owned=!!db.prepare("SELECT 1 FROM personal_vehicles WHERE character_id=? AND sku=?").get(id,sku);
    if(body.pickupRegion!==undefined &&
      db.prepare("SELECT 1 FROM shift_presences WHERE character_id=? AND left_at IS NULL").get(id))
      throw new ApiError(409,"Leave the restaurant before collecting a car.");
    const region=body.pickupRegion;
    if(action==="service"&&(typeof region!=="string"||typeof body.pickupShop!=="string"))
      throw new ApiError(400,"Choose a repair bay.");
    if(body.pickupShop!==undefined&&region===undefined)throw new ApiError(400,"Choose a district for this car shop.");
    if(region!==undefined){
      if(typeof region!=="string")throw new ApiError(400,"Choose a district.");
      const city=db.prepare("SELECT capacity FROM regions WHERE id=?").get(region);
      if(!city)throw new ApiError(404,"Unknown district.");
      // Legacy requests without a branch still collect from Motor Row.
      const shopId=body.pickupShop===undefined?"car-shop":body.pickupShop;
      const shop=dealerSites(db,region,Number(city.capacity)).map(carShop).find(s=>s.id===shopId);
      if(!shop)throw new ApiError(409,"Choose an available car shop in this district.");
      if(action==="service")checkServiceBay(db,id,sku,region,shop,now,session);
      pickup={x:shop.x+6,z:shop.z-10+2.8,yaw:-Math.PI/2,kind:"street",placeId:""};
    }
    const broughtIn=(key:string)=>{
      const old=appraisal(db,reg,id,key);
      const place=db.prepare("SELECT x,z,region_id FROM street_parking WHERE character_id=? AND sku=?").get(id,key);
      if(!old.bay||!pickup||!place||place.region_id!==region||Math.hypot(Number(place.x)-pickup.x,Number(place.z)-pickup.z)>36)
        throw new ApiError(409,"Bring your current car to this dealership first.");
      return old;
    };
    if(action==="repair"||action==="service"){
      // A driver has not parked. Keep their return point, keys and parking
      // unchanged. Reject replay even after a later collision of equal cost.
      const old=action==="service"?appraisal(db,reg,id,sku):broughtIn(sku);
      if(!old.bay||!old.damage||old.repairCents!==body.repairCents||
          (action==="service"&&body.repairAt!==old.repairAt))throw new ApiError(409,"Refresh the repair quote.");
      chargeVehicle(db,id,old.repairCents);
      db.prepare("UPDATE vehicle_contracts SET damage=0 WHERE character_id=? AND sku=?").run(id,sku);
      const driver=streetPlayer(db,id,now);
      if(driver?.vehicle===sku&&!driver.preview)driver.damage=0;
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
          yaw=excluded.yaw,garage_id=NULL,lot_id=NULL,bay=NULL,tow_at=NULL,towed_at=NULL`).run(id,sku,region,pickup.x,pickup.z,pickup.yaw);
      }
      db.prepare("UPDATE personal_vehicles SET selected=0 WHERE character_id=?").run(id);
      db.prepare("UPDATE personal_vehicles SET selected=1 WHERE character_id=? AND sku=?").run(id,sku);
    }
  }
  const items=db.prepare("SELECT sku FROM personal_vehicles WHERE character_id=? ORDER BY sku").all(id)
    .map(row=>appraisal(db,reg,id,String(row.sku)));
  return {...db.prepare("SELECT cash_cents AS cash FROM characters WHERE id=?").get(id),...stock,items,
    ...(pickup?{pickup,energy:energyState(db,id,sku,now)}:{})};
}
