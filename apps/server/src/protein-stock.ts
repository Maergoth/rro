import { randomInt } from "node:crypto";
import { newId, transaction } from "./database.js";
import { isTomato,mains,restaurantMenu } from "./menu.js";
import {forecast,audience} from "./menu-demand.js";
import {PREP_MS,seatingNow} from "./shift-prep.js";
import type {ContentRegistry} from "./content.js";
import {expirePrep,pantry,produce,storeIngredient,meatDates,pullIngredients} from "./pantry.js";
import {shelf} from "./freshness.js";
import {requireFit} from "./vitals.js";
import { ApiError, type Database } from "./types.js";

const cuts = [
  {protein:"patty",menuId:"house",unitCents:125,wholeLabel:"Ground beef roll",wholeCents:500},
  {protein:"steak",menuId:"special",unitCents:350,wholeLabel:"Strip loin",wholeCents:1400},
  {protein:"medallion",menuId:"tasting",unitCents:550,wholeLabel:"Tenderloin",wholeCents:2200},
] as const;
export type Protein = typeof cuts[number]["protein"];
const yieldCount=5;
const catalog = cuts.map(cut=>{
  const main=mains.find(dish=>dish.id===cut.menuId)!;
  return {...cut,yieldCount,label:main.label,standardSeconds:main.heatSeconds[0]!};
});
const shipping = [
  {id:"standard",hours:24,feeCents:0},
  {id:"express",hours:4,feeCents:1500},
  {id:"rush",hours:1,feeCents:3500},
];
const bins = [0,-12,-6,6,12];
const distribution = [-12,-6,-6,0,0,0,0,6,6,12];
const npcCapacity:Record<Protein,number> = {patty:500,steak:200,medallion:100};
const npcWhole:Record<Protein,number> = {patty:5,steak:3,medallion:2};
type OrderLine = ({protein:Protein,ingredient?:never}|{ingredient:string,protein?:never}) & {unitCents:number} & (
  {portions:number,whole?:never} | {whole:number,portions?:never}
);
type StockRow = {protein:Protein,thickness:number,portions:number};
type WholeRow = {protein:Protein,units:number};
type OrderRow = {id:string,items_json:string,shipping:string,ordered_at:number,due_at:number,
  shipping_cents:number,subtotal_cents:number};

export function proteinFor(menuId:unknown,course:unknown=1,tomato?:unknown):Protein|null {
  if(isTomato(menuId,course,tomato))return null;
  return cuts.find(cut=>cut.menuId===menuId)?.protein??null;
}

function receipt(row:OrderRow){
  return {id:row.id,items:JSON.parse(row.items_json) as OrderLine[],orderedAt:row.ordered_at,
    dueAt:row.due_at,instant:row.due_at===row.ordered_at,shipping:row.shipping,
    shippingCents:row.shipping_cents,subtotalCents:row.subtotal_cents,totalCents:row.subtotal_cents+row.shipping_cents};
}

// Only ready portions arrive sorted by thickness. Whole packages go to
// separate storage and never count toward a menu promise until prepped.
function unpack(db:Database,house:string,orderId:string|null,items:OrderLine[],arrived=Date.now()){
  const insert=db.prepare(`INSERT INTO protein_lots(restaurant_id,order_id,protein,thickness,portions,unit_cents,expires_at)
    VALUES(?,?,?,?,?,?,?)`);
  const store=db.prepare(`INSERT INTO protein_whole_lots(restaurant_id,order_id,protein,units,whole_cents,expires_at)
    VALUES(?,?,?,?,?,?)`);
  for(const {protein,ingredient,portions,whole,unitCents} of items){
    if(ingredient!==undefined){
      storeIngredient(db,house,orderId,produce.find(i=>i.ingredient===ingredient)!,whole??0,portions??0,arrived);
      continue;
    }
    if(whole!==undefined){
      if(whole>0)store.run(house,orderId,protein,whole,unitCents,shelf(protein).discardAt(arrived,true));
      continue;
    }
    const counts=new Map<number,number>();
    const guaranteed=portions>=bins.length?bins.length:1;
    for(let index=0;index<portions;index++){
      const thickness=index<guaranteed?bins[index]!:distribution[randomInt(distribution.length)]!;
      counts.set(thickness,(counts.get(thickness)??0)+1);
    }
    for(const [thickness,count] of counts)insert.run(house,orderId,protein,thickness,count,unitCents,shelf(protein).discardAt(arrived));
  }
}

function onHand(db:Database,house:string){
  return db.prepare(`SELECT protein,thickness,SUM(portions) portions FROM protein_lots
    WHERE restaurant_id=? GROUP BY protein,thickness ORDER BY protein,thickness`).all(house) as StockRow[];
}

function storedWhole(db:Database,house:string){
  return db.prepare(`SELECT protein,SUM(units) units FROM protein_whole_lots
    WHERE restaurant_id=? GROUP BY protein ORDER BY protein`).all(house) as WholeRow[];
}

// Snapshots should normally only read the two small indexes. Only the first
// reader after a delivery takes a write lock. Recheck inside the transaction.
export function receive(db:Database,house:string,now:number){
  expirePrep(db,house,now,()=>committedCuts(db,house,now));
  const day=Math.floor(now/86_400_000);
  const due=db.prepare(`SELECT 1 FROM protein_orders WHERE restaurant_id=? AND delivered_at IS NULL AND due_at<=?
    UNION ALL SELECT 1 FROM restaurants r LEFT JOIN npc_protein_deliveries n ON n.restaurant_id=r.id
    WHERE r.id=? AND r.status='active' AND r.is_npc=1 AND r.owner_character_id IS NULL
      AND (n.day IS NULL OR n.day<? OR n.whole_seeded=0 OR n.ingredients_seeded=0)
    LIMIT 1`).get(house,now,house,day);
  if(!due)return;
  transaction(db,()=>{
    const restock=db.prepare(`INSERT INTO npc_protein_deliveries(restaurant_id,day,whole_seeded,ingredients_seeded)
      SELECT id,?,1,1 FROM restaurants WHERE id=? AND status='active' AND is_npc=1 AND owner_character_id IS NULL
      ON CONFLICT(restaurant_id) DO UPDATE SET day=excluded.day,whole_seeded=1,ingredients_seeded=1 WHERE day<excluded.day`).run(day,house);
    if(restock.changes){
      const stock=onHand(db,house);
      unpack(db,house,null,cuts.map(({protein})=>{
        const remaining=stock.reduce((sum,row)=>sum+(row.protein===protein?row.portions:0),0);
        return {protein,portions:Math.max(0,npcCapacity[protein]-remaining),unitCents:0};
      }),now);
    }
    // Existing saves may already have today's ready delivery. Add only the
    // new packages in that case so upgrading never refills spent cuts.
    const refillWhole=restock.changes || db.prepare(`UPDATE npc_protein_deliveries SET whole_seeded=1
      WHERE restaurant_id=? AND whole_seeded=0 AND restaurant_id IN
        (SELECT id FROM restaurants WHERE id=? AND status='active' AND is_npc=1 AND owner_character_id IS NULL)`)
      .run(house,house).changes;
    const refillIngredients=restock.changes || db.prepare(`UPDATE npc_protein_deliveries SET ingredients_seeded=1
      WHERE restaurant_id=? AND ingredients_seeded=0 AND restaurant_id IN
        (SELECT id FROM restaurants WHERE id=? AND status='active' AND is_npc=1 AND owner_character_id IS NULL)`)
      .run(house,house).changes;
    if(refillIngredients){
      for(const item of pantry(db,house))
        storeIngredient(db,house,null,item,Math.max(0,4-item.whole),0,now);
    }
    if(refillWhole){
      const stock=storedWhole(db,house);
      unpack(db,house,null,cuts.map(({protein})=>{
        const remaining=stock.find(row=>row.protein===protein)?.units??0;
        return {protein,whole:Math.max(0,npcWhole[protein]-remaining),unitCents:0};
      }),now);
    }
    const deliveries=db.prepare(`SELECT id,items_json,due_at FROM protein_orders
      WHERE restaurant_id=? AND delivered_at IS NULL AND due_at<=? ORDER BY due_at,rowid`).all(house,now);
    for(const order of deliveries){
      unpack(db,house,String(order.id),JSON.parse(String(order.items_json)),Number(order.due_at));
      db.prepare("UPDATE protein_orders SET delivered_at=? WHERE id=?").run(now,order.id!);
    }
    if(deliveries.length)expirePrep(db,house,now,()=>committedCuts(db,house,now));
    if(refillWhole || refillIngredients || deliveries.length)db.prepare(`UPDATE service_shifts SET version=version+1
      WHERE restaurant_id=? AND state IN ('crew-call','open','closing')`).run(house);
  });
}

export function prepForCourse(db:Database,shift:string,menu:unknown,course:unknown,quantity:number,tomato?:unknown,tomatoSlices=1){
  return transaction(db,()=>{
    const house=String(db.prepare("SELECT restaurant_id FROM service_shifts WHERE id=?").get(shift)!.restaurant_id);
    const now=Date.now();
    receive(db,house,now);
    return pullIngredients(db,house,menu,course,quantity,now,tomato,tomatoSlices);
  });
}

export function drawerStock(db:Database,restaurantId:string):StockRow[]{
  receive(db,restaurantId,Date.now());
  return onHand(db,restaurantId);
}

export function wholeStock(db:Database,restaurantId:string):WholeRow[]{
  receive(db,restaurantId,Date.now());
  return storedWhole(db,restaurantId);
}

// A successful prep consumes one package. The caller writes the resulting
// portions and prep receipt in the same transaction. Apply the ready cost
// at settlement so doing prep in house keeps the wholesale savings.
export function takeWhole(db:Database,house:string,protein:Protein){
  const cut=cuts.find(c=>c.protein===protein);
  if(!cut)throw new ApiError(400,"Choose a whole cut to prepare.");
  return transaction(db,()=>{
    receive(db,house,Date.now());
    const lot=db.prepare(`SELECT id,order_id,units,whole_cents,expires_at FROM protein_whole_lots
      WHERE restaurant_id=? AND protein=? ORDER BY expires_at,id LIMIT 1`).get(house,protein);
    if(!lot)throw new ApiError(409,"No whole packages of this cut remain. Check Kitchen stock.");
    if(lot.units===1)db.prepare("DELETE FROM protein_whole_lots WHERE id=?").run(lot.id!);
    else db.prepare("UPDATE protein_whole_lots SET units=units-1 WHERE id=?").run(lot.id!);
    return {protein,orderId:String(lot.order_id??""),wholeCents:Number(lot.whole_cents),
      expiresAt:lot.expires_at==null?null:Number(lot.expires_at),unitCents:lot.order_id?cut.unitCents:0};
  });
}

// A promise reserves the type, not a specific cut. The cook can still
// choose any pile. When the pan starts, physical stock replaces the hold.
export function availableMains(db:Database,house:string,shift:string,liveService=false){
  // Untimed rehearsals can use a practice order. A live table always needs
  // an available cut, including during the first instant delivery window.
  if(!liveService && firstOrder(db,house))return null;
  return unreservedMains(db,shift,drawerStock(db,house));
}

function unreservedMains(db:Database,shift:string,drawer:StockRow[]){
  const counts=new Map<string,number>();
  for(const {protein,portions} of drawer){
    const id=cuts.find(c=>c.protein===protein)!.menuId;
    counts.set(id,(counts.get(id)??0)+portions);
  }
  for(const [id,need] of promises(db,shift))counts.set(id,Math.max(0,(counts.get(id)??0)-need));
  return counts;
}

function promises(db:Database,shift:string){
  const counts=new Map<string,number>();
  const reserve=(id:string,n:number)=>counts.set(id,(counts.get(id)??0)+n);
  // The main is promised at seating, before the kitchen has a ticket.
  // Group dinners can span several menu items. Sum the frozen plates of
  // each type before subtracting pans already started for that same main.
  for(const order of db.prepare(`WITH promised AS (
    SELECT o.party_id,o.menu_id,o.quantity FROM party_orders o JOIN parties p ON p.id=o.party_id
      WHERE p.service_shift_id=? AND p.departed_at IS NULL AND p.state<>'walked-out'
        AND json_type(o.guest_voice,'$.trays') IS NULL
    UNION ALL
    SELECT o.party_id,json_extract(tray.value,'$.menuId'),SUM(json_array_length(tray.value,'$.places'))
      FROM party_orders o JOIN parties p ON p.id=o.party_id JOIN json_each(o.guest_voice,'$.trays') tray
      WHERE p.service_shift_id=? AND p.departed_at IS NULL AND p.state<>'walked-out'
      GROUP BY o.party_id,json_extract(tray.value,'$.menuId')
  ) SELECT o.menu_id,o.quantity,(
    SELECT COUNT(*) FROM service_tasks t WHERE t.party_id=o.party_id
      AND t.activity_id='cook-heat-control'
      AND COALESCE(json_extract(t.context_json,'$.menuId'),o.menu_id)=o.menu_id
      AND json_extract(t.context_json,'$.proteinUsed') IS NOT NULL
      AND json_extract(t.context_json,'$.guestChallenge') IS NULL
      AND json_extract(t.context_json,'$.recook') IS NULL
      AND json_extract(t.context_json,'$.reorderStage') IS NULL) AS started
    FROM promised o`).all(shift,shift))
    reserve(String(order.menu_id),Math.max(0,Number(order.quantity)-Number(order.started)));
  // Reorders have a single call or prep ticket followed by a ticket per plate.
  for(const task of db.prepare(`SELECT context_json,activity_id FROM service_tasks WHERE service_shift_id=?
    AND state IN ('open','claimed') AND json_extract(context_json,'$.proteinUsed') IS NULL
    AND (json_extract(context_json,'$.reorderStage') IN ('call','prep','cook')
      OR (json_extract(context_json,'$.recook')=1 AND activity_id IN ('cook-knife-prep','cook-heat-control')
          AND COALESCE(json_extract(context_json,'$.tomato'),json_extract(context_json,'$.course')=2,0)=0)
      OR (activity_id='cook-heat-control' AND json_extract(context_json,'$.guestChallenge') IS NOT NULL))`).all(shift)){
    const c=JSON.parse(String(task.context_json));
    reserve(c.menuId,task.activity_id==="cook-knife-prep" || c.reorderStage==="call"?Number(c.quantity??1):1);
  }
  return counts;
}

// A seated party must still be able to finish its order if checkout for
// the last batch coincides with the freshness clock. Only set aside the
// shortfall that existing commitments cannot fill from fresher stock.
function committedCuts(db:Database,house:string,now:number){
  const holds=new Map<string,{units:number,until:number}>();
  const shift=db.prepare("SELECT id,closes_at FROM service_shifts WHERE restaurant_id=? AND state='open' AND closes_at>?").get(house,now);
  if(!shift)return holds;
  const promised=promises(db,String(shift.id));
  for(const cut of cuts){
    const supply=db.prepare(`SELECT COALESCE(SUM(portions),0) n FROM protein_lots WHERE restaurant_id=?
      AND protein=? AND (expires_at IS NULL OR expires_at>?)`).get(house,cut.protein,now)!;
    const units=(promised.get(cut.menuId)??0)-Number(supply.n);
    if(units>0)holds.set(cut.protein,{units,until:Number(shift.closes_at)});
  }
  return holds;
}

function access(db:Database,house:string,character?:string){
  const row=db.prepare(`SELECT r.treasury_cents, r.owner_character_id=? OR
    EXISTS(SELECT 1 FROM employments e WHERE e.restaurant_id=r.id AND e.character_id=?
      AND e.role_id='chef' AND e.status='active') OR
    EXISTS(SELECT 1 FROM shift_presences p JOIN service_shifts s ON s.id=p.service_shift_id
      WHERE s.restaurant_id=r.id AND s.state IN ('crew-call','open','closing') AND p.character_id=?
      AND p.kind='employee' AND p.role_id='chef' AND p.left_at IS NULL) eligible
    FROM restaurants r WHERE r.id=? AND r.status='active'`).get(character??null,character??null,character??null,house);
  if(!row)throw new ApiError(404,"Restaurant not found.");
  return {eligible:Boolean(row.eligible),treasuryCents:row.eligible?Number(row.treasury_cents):null};
}

function firstOrder(db:Database,house:string){
  return !db.prepare("SELECT 1 FROM protein_orders WHERE restaurant_id=? LIMIT 1").get(house);
}

export function stockAlert(db:Database,house:string,shift:string,character:string,drawer:StockRow[],whole:WholeRow[]){
  const active=restaurantMenu(db,house).mains;
  const canUse=catalog.filter(row=>active.includes(row.menuId));
  const available=unreservedMains(db,shift,drawer);
  const free=canUse.reduce((n,cut)=>n+(available.get(cut.menuId)??0),0);
  const canOrder=access(db,house,character).eligible;
  const lead=canOrder || !!db.prepare(`SELECT 1 FROM shift_presences WHERE service_shift_id=? AND character_id=?
    AND role_id='manager' AND kind='employee' AND left_at IS NULL`).get(shift,character);
  let minutesLeft:number|undefined;
  if(free>5){
    if(!lead)return undefined;
    const session=db.prepare(`SELECT opened_at,closes_at,seating_limit,last_seating_minutes,manual_close,door_locked FROM service_shifts WHERE id=? AND service_mode='open'
      AND seating_limit>0`).get(shift);
    if(!session)return undefined;
    const now=Date.now();
    const {seatingLimit,seatingLeadMinutes,lastSeatingMinutes}=seatingNow(session,now);
    if(!seatingLimit)return undefined;
    const lookback=Math.min(600000,now-Number(session.opened_at)-PREP_MS);
    if(lookback<180000)return undefined;
    // Count tickets issued to the grill, including extra plates. Whole cuts,
    // inbound deliveries and portions already promised cannot seat new diners.
    const demand=Number(db.prepare(`SELECT COUNT(*) n FROM service_tasks WHERE service_shift_id=?
      AND activity_id='cook-heat-control' AND party_id IS NOT NULL AND created_at>=?`).get(shift,now-lookback)!.n);
    if(demand<3)return undefined;
    minutesLeft=Math.ceil(free*lookback/demand/60000);
    if(!session.manual_close && now+(minutesLeft+3+seatingLeadMinutes+lastSeatingMinutes)*60000>=Number(session.closes_at))return undefined;
  }
  // Suggest one disabled main a new table could actually order. Outstanding
  // deliveries and whole cuts have no portions in the drawer yet.
  let alternative:{menuId:string;label:string;portions:number}|undefined;
  if(lead)for(const {menuId,label} of catalog){
    const portions=available.get(menuId)??0;
    if(!active.includes(menuId) && portions>(alternative?.portions??0))alternative={menuId,label,portions};
  }
  return {free,canOrder,minutesLeft,instant:firstOrder(db,house),...(alternative?{alternative}:{}),
    canPrep:whole.some(row=>row.units>0 && canUse.some(c=>c.protein===row.protein))};
}

// Distribute sealed portions in packs of five using the restaurant's real
// menu forecast. Reserve one pack per enabled dish before rounding. No
// supplies are ordered by this preview, and changing the cart is always free.
export function starterBasket(db:Database,reg:ContentRegistry,house:string){
  const menu=restaurantMenu(db,house);
  const plan=forecast(menu,audience(db,house,reg)).plans.find(p=>p.id===menu.pricing)!;
  const enabled=catalog.filter(p=>menu.mains.includes(p.menuId));
  const packs=5;
  const shares=enabled.map(c=>plan.shares[c.menuId]??0);
  const total=shares.reduce((a,b)=>a+b,0);
  const order=enabled.map((cut,i)=>{
    const share=total?shares[i]!/total:1/enabled.length;
    const exact=share*(packs-enabled.length);
    return {cut,count:1+Math.floor(exact),fraction:exact-Math.floor(exact)};
  });
  const left=packs-order.reduce((n,item)=>n+item.count,0);
  for(const row of [...order].sort((a,b)=>b.fraction-a.fraction).slice(0,left))row.count++;
  return {items:order.map(({cut,count})=>({protein:cut.protein,portions:count*5})),portions:packs*5,
    totalCents:order.reduce((n,{cut,count})=>n+cut.unitCents*count*5,0)};
}

export function proteinStock(db:Database,restaurantId:string,characterId?:string){
  const permissions=access(db,restaurantId,characterId);
  const serverTime=Date.now();
  receive(db,restaurantId,serverTime);
  const pending=permissions.eligible?db.prepare(`SELECT * FROM protein_orders
    WHERE restaurant_id=? AND delivered_at IS NULL ORDER BY due_at,rowid`).all(restaurantId) as OrderRow[]:[];
  return {restaurantId,...permissions,firstOrder:firstOrder(db,restaurantId),catalog,shipping,
    ingredients:produce,pantry:pantry(db,restaurantId),meatDates:meatDates(db,restaurantId),
    stock:onHand(db,restaurantId),wholeStock:storedWhole(db,restaurantId),pending:pending.map(receipt),serverTime};
}

function basket(items:unknown):OrderLine[]{
  if(!Array.isArray(items) || !items.length || items.length>2*(cuts.length+produce.length))
    throw new ApiError(400,"Choose ready portions or whole packages.");
  const lines:OrderLine[]=[];
  for(const item of items){
    const cut=cuts.find(c=>c.protein===item?.protein);
    const veg=produce.find(c=>c.ingredient===item?.ingredient);
    const product=cut??veg;
    const key=item?.whole!==undefined?"whole":"portions";
    if(!product || !Number.isSafeInteger(item[key]) || item[key]<1 ||
       Object.keys(item).some(field=>field!==(cut?"protein":"ingredient") && field!==key) ||
       lines.some(line=>line.protein===cut?.protein && line.ingredient===veg?.ingredient && line[key]!==undefined))
      throw new ApiError(400,"Use one line per cut and format. Enter a positive whole number.");
    const entry=cut?{protein:cut.protein}:{ingredient:veg!.ingredient};
    lines.push(key==="whole"?{...entry,whole:item.whole,unitCents:product.wholeCents}:
      {...entry,portions:item.portions,unitCents:product.unitCents});
  }
  if(lines.reduce((sum,line)=>sum+(line.whole===undefined?line.portions:line.whole*yieldCount),0)>500)
    throw new ApiError(400,"Order up to 500 portions. Each whole package counts as five.");
  return lines.sort((a,b)=>(a.protein??a.ingredient).localeCompare(b.protein??b.ingredient) || Number(!!a.whole)-Number(!!b.whole));
}

export function orderProteins(db:Database,restaurantId:string,characterId:string,body:Record<string,unknown>){
  return transaction(db,()=>{
    if(!access(db,restaurantId,characterId).eligible)throw new ApiError(403,"Only the owner or a chef can order kitchen stock.");
    const {requestId,shipping:method="standard"}=body;
    if(typeof requestId!=="string" || !requestId.trim() || requestId.length>128)
      throw new ApiError(400,"Provide a purchase request ID of up to 128 characters.");
    const option=shipping.find(s=>s.id===method);
    if(!option)throw new ApiError(400,"Choose standard, express or rush delivery.");
    const items=basket(body.items);
    const previous=db.prepare("SELECT * FROM protein_orders WHERE restaurant_id=? AND request_id=?")
      .get(restaurantId,requestId) as OrderRow & {character_id:string}|undefined;
    if(previous){
      const original=receipt(previous);
      if(previous.character_id!==characterId || previous.shipping!==method || original.items.length!==items.length ||
          original.items.some((line,i)=>line.protein!==items[i]!.protein || line.ingredient!==items[i]!.ingredient ||
            line.portions!==items[i]!.portions || line.whole!==items[i]!.whole))
        throw new ApiError(409,"That request ID belongs to another order.");
      return {...proteinStock(db,restaurantId,characterId),receipt:original};
    }
    const duty=db.prepare(`SELECT s.id FROM shift_presences p JOIN service_shifts s ON s.id=p.service_shift_id
      WHERE s.restaurant_id=? AND p.character_id=? AND p.kind='employee' AND p.left_at IS NULL`).get(restaurantId,characterId);
    if(duty)requireFit(db,String(duty.id),characterId);
    const instant=firstOrder(db,restaurantId);
    if(body.firstOrder===true && !instant)
      throw new ApiError(409,"Another employee placed the first order. Choose a delivery speed.");
    const now=Date.now();
    const order:OrderRow={id:newId("protein"),items_json:JSON.stringify(items),shipping:option.id,
      shipping_cents:instant?0:option.feeCents,
      subtotal_cents:items.reduce((sum,line)=>sum+(line.whole===undefined?line.portions:line.whole)*line.unitCents,0),
      ordered_at:now,due_at:now+(instant?0:option.hours*3_600_000)};
    const total=order.subtotal_cents+order.shipping_cents;
    if(!db.prepare("UPDATE restaurants SET treasury_cents=treasury_cents-? WHERE id=? AND treasury_cents>=?")
      .run(total,restaurantId,total).changes)throw new ApiError(409,"Insufficient restaurant funds for this order.");
    db.prepare(`INSERT INTO protein_orders(id,restaurant_id,character_id,request_id,items_json,
      shipping,shipping_cents,subtotal_cents,ordered_at,due_at) VALUES(?,?,?,?,?,?,?,?,?,?)`)
      .run(order.id,restaurantId,characterId,requestId,order.items_json,order.shipping,order.shipping_cents,
        order.subtotal_cents,order.ordered_at,order.due_at);
    db.prepare(`INSERT INTO ledger_entries(id,restaurant_id,character_id,category,amount_cents,reference_type,reference_id,created_at)
      VALUES(?,?,?,'protein-purchase',?,'protein-order',?,?)`).run(newId("ledger"),restaurantId,characterId,-total,order.id,now);
    return {...proteinStock(db,restaurantId,characterId),receipt:receipt(order)};
  });
}

// Consume one portion when a fresh pan starts, inside the caller's command
// transaction. An exact selection never silently switches to another bin.
export function consumeProtein(db:Database,restaurantId:string,protein:Protein,thickness?:number){
  if(!cuts.some(cut=>cut.protein===protein) || (thickness!==undefined && !bins.includes(thickness)))
    throw new ApiError(400,"Choose an available cut and thickness.");
  return transaction(db,()=>{
    const now=Date.now();
    receive(db,restaurantId,now);
    const lot=db.prepare(`SELECT id,thickness,portions,unit_cents,expires_at,reserved FROM protein_lots
      WHERE restaurant_id=? AND protein=? AND (? IS NULL OR thickness=?)
      ORDER BY expires_at IS NULL,expires_at,ABS(thickness),id LIMIT 1`).get(restaurantId,protein,thickness??null,thickness??null);
    if(!lot)throw new ApiError(409,"Out of stock. Choose another thickness or order more protein.");
    if(lot.portions===1)db.prepare("DELETE FROM protein_lots WHERE id=?").run(lot.id!);
    else db.prepare("UPDATE protein_lots SET portions=portions-1 WHERE id=?").run(lot.id!);
    const quality=lot.reserved?0:shelf(protein).quality(lot.expires_at==null?null:Number(lot.expires_at),now);
    return {protein,thickness:Number(lot.thickness),portions:1,costCents:Number(lot.unit_cents),quality};
  });
}
