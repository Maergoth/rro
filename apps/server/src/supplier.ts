import { commute, depart, parkedDrivers, reserve } from "./parking.js";
import type { ContentRegistry, SupplierItem } from "./content.js";
import { transaction } from "./database.js";
import { ApiError, type AuthenticatedAccount, type Database } from "./types.js";

// Function is the sole dispatch requirement. Form belongs to vehicles left on site.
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

export function displayUpkeep(db:Database,reg:ContentRegistry,id:string) {
  const item=db.prepare("SELECT sku FROM restaurant_supplies WHERE restaurant_id=? AND bay='display'").get(id);
  return item?resolveSku(reg,String(item.sku)).stats.upkeepCents??0:0;
}

export function frontage(db: Database, restaurant: string) {
  const rows = db.prepare(`SELECT s.bay,s.sku FROM restaurant_supplies s LEFT JOIN restaurant_dispatch d ON s.restaurant_id=d.restaurant_id
    WHERE s.restaurant_id=? AND s.bay IN ('display','sign','fleet') AND (d.vehicle IS NULL OR d.vehicle<>s.sku)`).all(restaurant);
  return Object.fromEntries(rows.concat(parkedDrivers(db,restaurant)).map(row=>[row.bay,row.sku]));
}

function offers(db:Database,reg:ContentRegistry,id:string,personal:boolean,driver?:string) {
  // Exclude the departing car by its reservation, even with duplicate models on the lot.
  const exclude=personal ? db.prepare("SELECT 'driver'||bay_index AS slot FROM parking_reservations WHERE restaurant_id=? AND occupant=?").get(id,"driver:"+driver)?.slot : "fleet";
  let bonus=0;
  for (const [slot,sku] of Object.entries(frontage(db,id))) {
    if(slot===exclude)continue;
    const stats=resolveSku(reg,String(sku),slot.startsWith("driver")).stats;
    bonus+=stats.form??stats.walkIns??0;
  }
  return routes.map(route=>{
    const gross=Math.round(route.fee*(100+Math.min(35,bonus))/100);
    const payout=personal?Math.round(gross*.7):gross;
    return {...route,payout,merchant:gross-payout};
  });
}

function dispatch(jobs:ReturnType<typeof offers>,route:unknown,stats:Record<string,number>,now:number) {
  const score=stats.function!;
  const job=jobs.find(r=>r.id===route);
  if (!job||!Number.isInteger(score)||score<job.required)throw new ApiError(409,"Choose a vehicle with enough Function for this delivery.");
  const payout=job.payout-stats.upkeepCents!;
  if(!Number.isSafeInteger(payout)||payout<0)throw new ApiError(409,"This job does not cover upkeep.");
  return {...job,payout,returnsAt:now+Math.round(job.seconds*(105-score*5)/100)*1000};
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
        if (variant.bay==="fleet"||variant.bay==="display") reserve(db,id,variant.bay);
        if (action==="buy") {
          if (owned) throw new ApiError(409,"Already owned by this restaurant.");
          charge(variant.priceCents);
          db.prepare("INSERT INTO restaurant_supplies(restaurant_id,sku) VALUES(?,?)").run(id,sku);
        } else if (!owned) throw new ApiError(409,"Buy this item first.");
        db.prepare("UPDATE restaurant_supplies SET bay=NULL WHERE restaurant_id=? AND bay=?").run(id,variant.bay);
        db.prepare("UPDATE restaurant_supplies SET bay=? WHERE restaurant_id=? AND sku=?").run(variant.bay,id,sku);
      } else if (action==="store" && (owned?.bay==="fleet" || owned?.bay==="display")) {
        if (owned.bay==="fleet" && order?.vehicle) throw new ApiError(409,"Complete your delivery first.");
        db.prepare("DELETE FROM parking_reservations WHERE restaurant_id=? AND occupant=?").run(id,owned.bay);
        db.prepare("UPDATE restaurant_supplies SET bay=NULL WHERE restaurant_id=? AND sku=?").run(id,sku);
      } else if (action==="clean" && owned?.bay==="clean") {
        if (Number(order?.cleanAfter)>now) throw new ApiError(409,"The cleaning crew is still busy.");
        if (!db.prepare("UPDATE restaurants SET sanitation=MIN(100,sanitation+?) WHERE id=? AND sanitation<100").run(variant.stats.sanitation??variant.stats.washSpeed??1,id).changes)
          throw new ApiError(409,"The restaurant is already spotless.");
        charge(200);
        db.prepare(`INSERT INTO restaurant_dispatch(restaurant_id,clean_after) VALUES(?,?)
          ON CONFLICT(restaurant_id) DO UPDATE SET clean_after=excluded.clean_after`).run(id,now+15000*(1+(variant.stats.fatigue??variant.stats.waterUse??1)));
      } else if (action==="send" && owned?.bay==="fleet") {
        if (order?.vehicle) throw new ApiError(409,"A delivery is already active.");
        const job=dispatch(offers(db,reg,id,false),body.route,variant.stats,now);
        db.prepare(`INSERT INTO restaurant_dispatch(restaurant_id,vehicle,route,returns_at,payout_cents) VALUES(?,?,?,?,?)
          ON CONFLICT(restaurant_id) DO UPDATE SET vehicle=excluded.vehicle,route=excluded.route,returns_at=excluded.returns_at,payout_cents=excluded.payout_cents`)
          .run(id,sku,job.id,job.returnsAt,job.payout);
      } else throw new ApiError(400,"Choose an active item for this task.");
    }
    const balance=db.prepare("SELECT treasury_cents AS cash, sanitation FROM restaurants WHERE id=?").get(id);
    return {...balance,items:supplies(),order:state()??null,routes:offers(db,reg,id,false),now};
  });
}



export function garage(db:Database,reg:ContentRegistry,account:AuthenticatedAccount,body:Record<string,unknown>,now=Date.now()){
  return transaction(db,()=>{
    const driver=account.characterId, id=String(body.restaurantId??"");
    const workplaces=db.prepare(`SELECT id,name FROM restaurants r WHERE r.status='active'
      AND (r.owner_character_id=? OR EXISTS(SELECT 1 FROM employments e WHERE e.restaurant_id=r.id
      AND e.character_id=? AND e.status='active')) ORDER BY name`).all(driver,driver);
    const work=()=>{if(!workplaces.some(w=>w.id===id)) throw new ApiError(403,"Choose a restaurant you own or work for.");};
    const charge=(cost:number)=>{
      if (!db.prepare("UPDATE characters SET cash_cents=cash_cents-? WHERE id=? AND cash_cents>=?").run(cost,driver,cost).changes)
        throw new ApiError(409,"Insufficient personal funds.");
    };
    const trip=()=>db.prepare(`SELECT vehicle,route,restaurant_id AS restaurantId,returns_at AS returnsAt,
      payout_cents AS payoutCents,merchant_cents AS merchantCents FROM personal_trips WHERE character_id=?`).get(driver);
    const order=trip();
    const action=String(body.action), sku=String(body.sku);
    if(action==="collect"){
      if(!order||now<Number(order.returnsAt))throw new ApiError(409,"No completed delivery.");
      db.prepare("UPDATE characters SET cash_cents=cash_cents+? WHERE id=?").run(Number(order.payoutCents),driver);
      db.prepare("UPDATE restaurants SET treasury_cents=treasury_cents+? WHERE id=?").run(Number(order.merchantCents),String(order.restaurantId));
      db.prepare("DELETE FROM personal_trips WHERE character_id=?").run(driver);
      if(!workplaces.some(w=>w.id===order.restaurantId))depart(db,driver);
    } else if(action!=="view"){
      if(order) throw new ApiError(409,"Complete your delivery first.");
      const v=resolveSku(reg,sku,true);
      const owned=db.prepare("SELECT * FROM personal_vehicles WHERE character_id=? AND sku=?").get(driver,sku);
      if(action==="buy"){
        if(owned)throw new ApiError(409,"Already in your garage.");
        charge(v.priceCents);
        db.prepare("INSERT INTO personal_vehicles(character_id,sku) VALUES(?,?)").run(driver,sku);
      } else if(!owned)throw new ApiError(409,"Buy this vehicle first.");
      if(action==="buy"||action==="select"){
        depart(db,driver);
        db.prepare("UPDATE personal_vehicles SET selected=0 WHERE character_id=?").run(driver);
        db.prepare("UPDATE personal_vehicles SET selected=1 WHERE character_id=? AND sku=?").run(driver,sku);
      } else if(!owned?.selected)throw new ApiError(409,"Select this car to drive it.");
      else if(action==="home")depart(db,driver);
      else if(action==="park"){work();commute(db,driver,id);}
      else if(action==="send"){
        work();
        if(owned.parked_at!==id)throw new ApiError(409,"Drive this car to work first.");
        const job=dispatch(offers(db,reg,id,true,driver),body.route,v.stats,now);
        db.prepare("INSERT INTO personal_trips VALUES(?,?,?,?,?,?,?)")
          .run(driver,id,sku,job.id,job.returnsAt,job.payout,job.merchant);
      } else throw new ApiError(400,"Unknown garage action.");
    }
    const items=db.prepare(`SELECT sku,parked_at AS parkedAt,CASE WHEN selected THEN 'personal' END AS bay
      FROM personal_vehicles WHERE character_id=? ORDER BY sku`).all(driver);
    const workplace=workplaces.find(w=>w.id===id)??workplaces[0];
    return {...db.prepare("SELECT cash_cents AS cash FROM characters WHERE id=?").get(driver),items,workplaces,order:trip()??null,routes:offers(db,reg,String(workplace?.id??""),true,driver),now};
  });
}
