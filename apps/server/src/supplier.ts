import type { ContentRegistry, SupplierItem } from "./content.js";
import { transaction } from "./database.js";
import { ApiError, type AuthenticatedAccount, type Database } from "./types.js";

// Delivery orders are fixed server offers. Capacity is measured in sealed bags.
export const routes = [
  {id:"lunch",name:"Neighbourhood lunch",bags:2,km:2,fee:2700,cold:false},
  {id:"office",name:"Office lunch",bags:6,km:6,fee:6200,cold:false},
  {id:"event",name:"Wedding reception",bags:13,km:12,fee:14500,cold:false},
  {id:"cold",name:"Chilled desserts",bags:15,km:18,fee:19400,cold:true}
];
export function bay(item: SupplierItem) {
  return item.bay;
}

function resolveSku(reg: ContentRegistry, sku: string) {
  for (const item of reg.supplies) {
    const variant=item.variants.find(v=>v.key===sku);
    if (variant && bay(item)) return {...variant,bay:bay(item)};
  }
  throw new ApiError(400,"This item is only available for preview.");
}

export function frontage(db: Database, restaurant: string) {
  const rows = db.prepare(`SELECT s.bay,s.sku FROM restaurant_supplies s LEFT JOIN restaurant_dispatch d ON s.restaurant_id=d.restaurant_id
    WHERE s.restaurant_id=? AND s.bay IN ('display','sign','fleet') AND (d.vehicle IS NULL OR d.vehicle<>s.sku)`).all(restaurant);
  return Object.fromEntries(rows.map(row=>[row.bay,row.sku]));
}

export function supplier(db: Database, reg: ContentRegistry, account: AuthenticatedAccount, body: Record<string,unknown>, now=Date.now()) {
  return transaction(db,()=>{
    const id=String(body.restaurantId);
    const owner=db.prepare("SELECT treasury_cents FROM restaurants WHERE id=? AND owner_character_id=? AND status='active'").get(id,account.characterId);
    if (!owner) throw new ApiError(403,"Select an active restaurant you own.");
    const state=()=>db.prepare("SELECT vehicle, route, returns_at AS returnsAt, payout_cents AS payoutCents, clean_after AS cleanAfter FROM restaurant_dispatch WHERE restaurant_id=?").get(id);
    const supplies=()=>db.prepare("SELECT sku,bay FROM restaurant_supplies WHERE restaurant_id=? ORDER BY sku").all(id);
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
        if (variant.bay==="fleet" && order?.vehicle) throw new ApiError(409,"Complete your delivery first.");
        if (action==="buy") {
          if (owned) throw new ApiError(409,"Already owned by this restaurant.");
          charge(variant.priceCents);
          db.prepare("INSERT INTO restaurant_supplies(restaurant_id,sku) VALUES(?,?)").run(id,sku);
        } else if (!owned) throw new ApiError(409,"Buy this item first.");
        db.prepare("UPDATE restaurant_supplies SET bay=NULL WHERE restaurant_id=? AND bay=?").run(id,variant.bay);
        db.prepare("UPDATE restaurant_supplies SET bay=? WHERE restaurant_id=? AND sku=?").run(variant.bay,id,sku);
      } else if (action==="clean" && owned?.bay==="clean") {
        if (Number(order?.cleanAfter)>now) throw new ApiError(409,"The cleaning crew is still busy.");
        if (!db.prepare("UPDATE restaurants SET sanitation=MIN(100,sanitation+?) WHERE id=? AND sanitation<100").run(variant.stats.sanitation??variant.stats.washSpeed??1,id).changes)
          throw new ApiError(409,"The restaurant is already spotless.");
        charge(200);
        db.prepare(`INSERT INTO restaurant_dispatch(restaurant_id,clean_after) VALUES(?,?)
          ON CONFLICT(restaurant_id) DO UPDATE SET clean_after=excluded.clean_after`).run(id,now+15000*(1+(variant.stats.fatigue??variant.stats.waterUse??1)));
      } else if (action==="send" && owned?.bay==="fleet") {
        if (order?.vehicle) throw new ApiError(409,"A delivery is already active.");
        const route=routes.find(r=>r.id===body.route);
        const v=variant.stats;
        if (!route || (v.deliveryCapacity??0)<route.bags || (v.rangeKm??0)<route.km || (route.cold && !v.coldChain)) throw new ApiError(409,"Vehicle does not meet the route requirements.");
        const extra=supplies().filter(i=>i.bay==="display"||i.bay==="sign").reduce((n,i)=>{
          const stats=resolveSku(reg,String(i.sku)).stats;
          return n+(stats.curbAppeal??stats.walkIns??0);
        },0);
        if (!v.tripCostCents || !v.minutesPerKm) throw new ApiError(409,"Missing delivery rates.");
        charge(v.tripCostCents);
        const payout=Math.round(route.fee*(1+extra*.01));
        db.prepare(`INSERT INTO restaurant_dispatch(restaurant_id,vehicle,route,returns_at,payout_cents) VALUES(?,?,?,?,?)
          ON CONFLICT(restaurant_id) DO UPDATE SET vehicle=excluded.vehicle,route=excluded.route,returns_at=excluded.returns_at,payout_cents=excluded.payout_cents`)
          .run(id,sku,route.id,now+route.km*v.minutesPerKm*15000,payout);
      } else throw new ApiError(400,"Choose an active item for this task.");
    }
    const balance=db.prepare("SELECT treasury_cents AS cash, sanitation FROM restaurants WHERE id=?").get(id);
    return {...balance,items:supplies(),order:state()??null,routes,now};
  });
}
