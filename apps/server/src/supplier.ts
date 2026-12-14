import { parkedDrivers, reserve } from "./parking.js";
import { vehicleTerms } from "./vehicle-terms.js";
import {requireFit} from "./vitals.js";
import type { ContentRegistry, SupplierItem } from "./content.js";
import { transaction } from "./database.js";
import { ApiError, type AuthenticatedAccount, type Database } from "./types.js";

// Function determines eligibility and return time. The route sets the fee.
export const routes = [
  {id:"lunch",name:"Neighbourhood lunch",required:1,seconds:120,fee:2700},
  {id:"office",name:"Office lunch",required:4,seconds:210,fee:6200},
  {id:"event",name:"Wedding reception",required:7,seconds:360,fee:14500},
  {id:"cold",name:"Chilled desserts",required:10,seconds:450,fee:19400}
];

export function bay(item: SupplierItem) {
  return item.bay;
}

function resolveSku(reg: ContentRegistry, sku: string, personal=false) {
  for (const item of reg.supplies) {
    const variant=item.variants.find(v=>v.key===sku);
    if (variant && bay(item) && (item.bay==="personal")===personal) return {...variant,bay:bay(item)};
  }
  throw new ApiError(400,"This item is only available for preview.");
}

export function frontage(db: Database, restaurant: string) {
  const rows = db.prepare(`SELECT s.bay,s.sku FROM restaurant_supplies s LEFT JOIN restaurant_dispatch d ON s.restaurant_id=d.restaurant_id
    WHERE s.restaurant_id=? AND s.bay IN ('display','sign','fleet') AND (d.vehicle IS NULL OR d.vehicle<>s.sku)`).all(restaurant);
  return Object.fromEntries(rows.concat(parkedDrivers(db,restaurant)).map(row=>[row.bay,row.sku]));
}

function offers(db:Database,reg:ContentRegistry,id:string) {
  // Only storefront advertising affects route fees. Commuters and fleet
  // vehicles never alter anyone's payout, whether parked or out on a job.
  let bonus=0;
  for (const {sku} of db.prepare("SELECT sku FROM restaurant_supplies WHERE restaurant_id=? AND bay IN ('sign','display')").all(id)) {
    const stats=resolveSku(reg,String(sku)).stats;
    bonus+=stats.form??stats.walkIns??0;
  }
  return routes.map(route=>{
    const gross=Math.round(route.fee*(100+Math.min(35,bonus))/100);
    return {...route,payout:gross,merchant:0};
  });
}

function dispatch(jobs:ReturnType<typeof offers>,route:unknown,stats:Record<string,number>,now:number) {
  const score=stats.function!;
  const job=jobs.find(r=>r.id===route);
  if (!job||!Number.isInteger(score)||score<job.required)throw new ApiError(409,"Choose a vehicle with enough Function for this delivery.");
  return {...job,returnsAt:now+Math.round(job.seconds*(105-score*5)/100)*1000};
}

const SHIPPING_MS=60*60*1000;

function supplierAccess(db:Database,id:string,worker:string,now:number,view:boolean){
  const shop=db.prepare(`SELECT r.name,r.owner_character_id,
    NOT EXISTS(SELECT 1 FROM service_shifts s WHERE s.restaurant_id=r.id AND s.state<>'crew-call') AS initial
    FROM restaurants r WHERE r.id=? AND r.status='active' AND r.is_npc=0`).get(id);
  if(!shop)throw new ApiError(403,"Choose an active player restaurant.");
  const owner=worker===shop.owner_character_id;
  if(shop.initial){
    if(!owner)throw new ApiError(403,"Only the owner can stock a new restaurant before its first shift.");
  }else{
    const presence=db.prepare(`SELECT p.role_id,s.id FROM shift_presences p JOIN service_shifts s ON s.id=p.service_shift_id
      WHERE s.restaurant_id=? AND s.state='open' AND s.opened_at<=? AND s.closes_at>?
      AND p.character_id=? AND p.kind='employee' AND p.left_at IS NULL`).get(id,now,now,worker);
    if(!presence||(!owner&&presence.role_id!=="manager"))
      throw new ApiError(403,"Restaurant Supply is available to this restaurant’s owner or manager while on duty.");
    if(!view)requireFit(db,String(presence.id),worker,now);
  }
  return {name:String(shop.name),initialSetup:Boolean(shop.initial),shippingMs:shop.initial?0:SHIPPING_MS};
}

export function supplier(db: Database, reg: ContentRegistry, account: AuthenticatedAccount, body: Record<string,unknown>, now=Date.now()) {
  return transaction(db,()=>{
    const id=String(body.restaurantId);
    const access=supplierAccess(db,id,account.characterId,now,body.action==="view");
    // Ownership, upkeep and the purchase debit begin together. A shipment
    // stays in storage, never displacing the active item or claiming a bay.
    db.prepare("DELETE FROM supply_shipments WHERE restaurant_id=? AND arrives_at<=?").run(id,now);
    const state=()=>db.prepare("SELECT vehicle, route, returns_at AS returnsAt, payout_cents AS payoutCents, clean_after AS cleanAfter FROM restaurant_dispatch WHERE restaurant_id=?").get(id);
    const supplies=()=>db.prepare(`SELECT sku,bay,arrives_at AS arrivesAt FROM restaurant_supplies
      LEFT JOIN supply_shipments USING(restaurant_id,sku) WHERE restaurant_id=? ORDER BY sku`).all(id);
    const charge=(cents:number)=>{
      if (!db.prepare("UPDATE restaurants SET treasury_cents=treasury_cents-? WHERE id=? AND treasury_cents>=?").run(cents,id,cents).changes)
        throw new ApiError(409,"Insufficient restaurant funds.");
    };
    const order=state();
    const action=String(body.action);
    if (action==="collect") {
      if (!order?.vehicle || Number(order.returnsAt)>now) throw new ApiError(409,"No completed delivery.");
      db.prepare("UPDATE restaurants SET treasury_cents=treasury_cents+? WHERE id=?").run(Number(order.payoutCents),id);
      db.prepare("UPDATE restaurant_dispatch SET vehicle=NULL,route=NULL,returns_at=NULL,payout_cents=NULL WHERE restaurant_id=?").run(id);
    } else if (action!=="view") {
      const sku=String(body.sku);
      const variant=resolveSku(reg,sku);
      const owned=supplies().find(s=>s.sku===sku);
      if (action==="buy" || action==="select") {
        if(owned?.arrivesAt!=null)throw new ApiError(409,"This item is already on the way.");
        const shipping=action==="buy"&&access.shippingMs>0;
        if (action==="buy") {
          if(body.initialSetup!==undefined&&body.initialSetup!==access.initialSetup)
            throw new ApiError(409,"The restaurant has opened. Reopen Restaurant Supply to see shipping times.");
          if (owned) throw new ApiError(409,"Already owned by this restaurant.");
          charge(variant.priceCents);
          db.prepare("INSERT INTO restaurant_supplies(restaurant_id,sku) VALUES(?,?)").run(id,sku);
        } else if (!owned) throw new ApiError(409,"Buy this item first.");
        if(shipping){
          db.prepare("INSERT INTO supply_shipments(restaurant_id,sku,arrives_at) VALUES(?,?,?)").run(id,sku,now+access.shippingMs);
        }else{
          if (variant.bay==="fleet" && order?.vehicle) throw new ApiError(409,"Complete your delivery first.");
          if (variant.bay==="fleet"||variant.bay==="display") reserve(db,id,variant.bay);
          db.prepare("UPDATE restaurant_supplies SET bay=NULL WHERE restaurant_id=? AND bay=?").run(id,variant.bay);
          db.prepare("UPDATE restaurant_supplies SET bay=? WHERE restaurant_id=? AND sku=?").run(variant.bay,id,sku);
        }
      } else if (action==="store" && (owned?.bay==="fleet" || owned?.bay==="display")) {
        if (owned.bay==="fleet" && order?.vehicle) throw new ApiError(409,"Complete your delivery first.");
        db.prepare("DELETE FROM parking_reservations WHERE restaurant_id=? AND occupant=?").run(id,owned.bay);
        db.prepare("UPDATE restaurant_supplies SET bay=NULL WHERE restaurant_id=? AND sku=?").run(id,sku);
      } else if (action==="clean" && owned?.bay==="clean") {
        if (Number(order?.cleanAfter)>now) throw new ApiError(409,"The cleaning crew is still busy.");
        if (!db.prepare("UPDATE restaurants SET sanitation=MIN(100,sanitation+?) WHERE id=? AND sanitation<100").run(variant.stats.sanitation??variant.stats.washSpeed??1,id).changes)
          throw new ApiError(409,"The restaurant is already spotless.");
        db.prepare(`INSERT INTO restaurant_dispatch(restaurant_id,clean_after) VALUES(?,?)
          ON CONFLICT(restaurant_id) DO UPDATE SET clean_after=excluded.clean_after`).run(id,now+15000*(1+(variant.stats.fatigue??variant.stats.waterUse??1)));
      } else if (action==="send" && owned?.bay==="fleet") {
        if (order?.vehicle) throw new ApiError(409,"A delivery is already active.");
        const job=dispatch(offers(db,reg,id),body.route,variant.stats,now);
        db.prepare(`INSERT INTO restaurant_dispatch(restaurant_id,vehicle,route,returns_at,payout_cents) VALUES(?,?,?,?,?)
          ON CONFLICT(restaurant_id) DO UPDATE SET vehicle=excluded.vehicle,route=excluded.route,returns_at=excluded.returns_at,payout_cents=excluded.payout_cents`)
          .run(id,sku,job.id,job.returnsAt,job.payout);
      } else throw new ApiError(400,"Choose an active item for this task.");
    }
    const balance=db.prepare("SELECT treasury_cents AS cash, sanitation FROM restaurants WHERE id=?").get(id);
    return {...access,...balance,items:supplies(),order:state()??null,routes:offers(db,reg,id),now};
  });
}



export function garage(db:Database,reg:ContentRegistry,account:AuthenticatedAccount,body:Record<string,unknown>){
  return transaction(db,()=>{
    const driver=account.characterId, action=String(body.action), sku=String(body.sku);
    if(action!=="view"){
      if(action!=="buy" && action!=="select")throw new ApiError(400,"Choose a car to buy or use.");
      const v=resolveSku(reg,sku,true);
      const owned=db.prepare("SELECT 1 FROM personal_vehicles WHERE character_id=? AND sku=?").get(driver,sku);
      if(action==="buy"){
        if(owned)throw new ApiError(409,"Already in your garage.");
        if(!db.prepare("UPDATE characters SET cash_cents=cash_cents-? WHERE id=? AND cash_cents>=?").run(v.priceCents,driver,v.priceCents).changes)
          throw new ApiError(409,"Insufficient personal funds.");
        db.prepare("INSERT INTO personal_vehicles(character_id,sku,monthly_cents) VALUES(?,?,?)").run(driver,sku,v.stats.monthlyCents!);
      }else if(!owned)throw new ApiError(409,"Buy this vehicle first.");
      db.prepare("UPDATE personal_vehicles SET selected=0 WHERE character_id=?").run(driver);
      db.prepare("UPDATE personal_vehicles SET selected=1 WHERE character_id=? AND sku=?").run(driver,sku);
    }
    const items=db.prepare(`SELECT sku,CASE WHEN selected THEN 'personal' END AS bay
      FROM personal_vehicles WHERE character_id=? ORDER BY sku`).all(driver).map(({sku,bay})=>({
      sku,bay,monthlyCents:vehicleTerms(db,reg,driver,String(sku))!.monthlyCents,
      xpPercent:resolveSku(reg,String(sku),true).stats.xpPercent
    }));
    return {...db.prepare("SELECT cash_cents AS cash FROM characters WHERE id=?").get(driver),items};
  });
}
