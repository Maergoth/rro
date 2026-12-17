import { randomInt } from "node:crypto";
import { newId, transaction } from "./database.js";
import { ingredients,isTomato,mains,restaurantMenu } from "./menu.js";
import {recipeItem,type Board} from "./menu-board.js";
import {cuts,recipeProtein,type Protein} from "./protein-cuts.js";
import {prepTargets} from "./prep-targets.js";
export type {Protein} from "./protein-cuts.js";
import {forecast,audience} from "./menu-demand.js";
import {PREP_MS,seatingNow} from "./shift-prep.js";
import type {ContentRegistry} from "./content.js";
import {expirePrep,pantry,produce,storeIngredient,meatDates,pullIngredients} from "./pantry.js";
import {shelf} from "./freshness.js";
import {requireFit} from "./vitals.js";
import { ApiError, type Database } from "./types.js";
import {hasDrawers} from "./drawers.js";
import {venueFormat} from "./npc-venues.js";
import {signatureIds} from "./house-menu.js";

const yieldCount=5;
export function proteinCatalog(board:Board & {mains:string[]}){
  const byCut=new Map<Protein,typeof mains>();
  for(const dish of mains){
    if(!board.mains.includes(dish.id))continue;
    const cut=recipeProtein(dish.id,board);
    if(!cut)continue;
    if(!byCut.has(cut))byCut.set(cut,[]);
    byCut.get(cut)!.push(dish);
  }
  return cuts.map(cut=>{
    const uses=byCut.get(cut.protein)??[];
    const main=uses[0];
    return {...cut,menuId:main?.id??"",dishes:[...new Set(uses.map(d=>recipeItem(d.id,board)?.label??d.label))],
      standardSeconds:main?recipeItem(main.id,board)?.stageSeconds[0]??main.heatSeconds[0]:0};
  });
}
const shipping = [
  {id:"standard",hours:24,feeCents:0},
  {id:"express",hours:4,feeCents:1500},
  {id:"rush",hours:1,feeCents:3500},
];
const bins = [0,-12,-6,6,12];
const distribution = [-12,-6,-6,0,0,0,0,6,6,12];
const npcCapacity:Partial<Record<Protein,number>> = {patty:500,steak:200,medallion:100};
const npcWhole:Partial<Record<Protein,number>> = {patty:5,steak:3,medallion:2};
type OrderLine = ({protein:Protein,ingredient?:never}|{ingredient:string,protein?:never}) & {unitCents:number} & (
  {portions:number,whole?:never} | {whole:number,portions?:never}
);
type StockRow = {protein:Protein,thickness:number,portions:number,handCut?:boolean};
type WholeRow = {protein:Protein,units:number};
type OrderRow = {id:string,items_json:string,shipping:string,ordered_at:number,due_at:number,
  shipping_cents:number,subtotal_cents:number};

export function proteinFor(menuId:unknown,course:unknown=1,tomato?:unknown,board?:Board):Protein|null {
  if(isTomato(menuId,course,tomato))return null;
  return recipeProtein(String(menuId),board);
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

export function totalCuts(db:Database,house:string){
  return db.prepare(`SELECT protein,thickness,SUM(portions) portions FROM protein_lots
    WHERE restaurant_id=? GROUP BY protein,thickness ORDER BY protein,thickness`).all(house) as unknown as StockRow[];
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
      AND (n.day IS NULL OR n.day<? OR n.whole_seeded=0 OR n.ingredients_seeded=0 OR n.menu_seeded<2)
    LIMIT 1`).get(house,now,house,day);
  if(!due)return;
  transaction(db,()=>{
    const restock=db.prepare(`INSERT INTO npc_protein_deliveries(restaurant_id,day,whole_seeded,ingredients_seeded,menu_seeded)
      SELECT id,?,1,1,2 FROM restaurants WHERE id=? AND status='active' AND is_npc=1 AND owner_character_id IS NULL
      ON CONFLICT(restaurant_id) DO UPDATE SET day=excluded.day,whole_seeded=1,ingredients_seeded=1,menu_seeded=2 WHERE day<excluded.day`).run(day,house);
    // Version one already delivered the original three recipes today.
    // Only include proteins introduced by the expanded board on that day.
    const expanded=!restock.changes && db.prepare("SELECT 1 FROM npc_protein_deliveries WHERE restaurant_id=? AND menu_seeded=1").get(house);
    const newCuts=db.prepare(`UPDATE npc_protein_deliveries SET menu_seeded=2
      WHERE restaurant_id=? AND menu_seeded<2 AND restaurant_id IN
        (SELECT id FROM restaurants WHERE id=? AND status='active' AND is_npc=1 AND owner_character_id IS NULL)`)
      .run(house,house).changes;
    const width=db.prepare("SELECT build_width FROM restaurants WHERE id=? AND is_npc=1 AND owner_character_id IS NULL").get(house);
    const format=width?venueFormat(house,Number(width.build_width)):undefined;
    // Destination venues buy for their own projected sales. Count a cut
    // once even when two different recipes share the same ingredient.
    const demand=new Map<Protein,number>();
    const produceDemand=new Map<string,number>();
    const menu=restock.changes || newCuts || format?restaurantMenu(db,house):undefined;
    if(format && menu)for(const main of mains){
      if(!menu.mains.includes(main.id))continue;
      const cut=recipeProtein(main.id,menu);
      const count=menu.dailySales[main.id]??0;
      if(cut)demand.set(cut,(demand.get(cut)??0)+count);
      for(const index of main.garnish){
        const item=ingredients[index]!.toLowerCase();
        produceDemand.set(item,(produceDemand.get(item)??0)+count);
      }
    }
    if(format && menu?.starters.includes("tomato"))produceDemand.set("tomato",
      (produceDemand.get("tomato")??0)+(menu.dailySales.tomato??0)+(menu.mains.includes("tasting")?menu.dailySales.tasting??0:0));
    const prior=expanded && menu?new Set(signatureIds.map(id=>recipeProtein(id,menu))):undefined;
    const houseCuts=(restock.changes || newCuts) && menu?proteinCatalog(menu).filter(c=>
      !prior?.has(c.protein) && (format?demand.has(c.protein):npcCapacity[c.protein]?restock.changes:c.menuId)):[];
    if(houseCuts.length){
      const stock=totalCuts(db,house);
      unpack(db,house,null,houseCuts.map(({protein})=>{
        const remaining=stock.reduce((sum,row)=>sum+(row.protein===protein?row.portions:0),0);
        return {protein,portions:Math.max(0,(demand.get(protein)??npcCapacity[protein]??200)-remaining),unitCents:0};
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
      for(const item of pantry(db,house,true)){
        const portions=produceDemand.get(item.ingredient)??0;
        const prepared=Math.ceil(portions*.25);
        storeIngredient(db,house,null,item,Math.max(0,(format?Math.ceil((portions-prepared)/item.yieldCount):4)-item.whole),
          Math.max(0,prepared-item.portions),now);
      }
    }
    if(refillWhole || newCuts){
      const stock=storedWhole(db,house);
      const wholeCuts=refillWhole && !restock.changes?proteinCatalog(menu??restaurantMenu(db,house))
        .filter(c=>format?demand.has(c.protein):c.menuId || npcWhole[c.protein]):houseCuts;
      unpack(db,house,null,wholeCuts.map(({protein})=>{
        const remaining=stock.find(row=>row.protein===protein)?.units??0;
        const packs=format?Math.ceil(demand.get(protein)!*.2/yieldCount):npcWhole[protein]??3;
        return {protein,whole:Math.max(0,packs-remaining),unitCents:0};
      }),now);
    }
    const deliveries=db.prepare(`SELECT id,items_json,due_at FROM protein_orders
      WHERE restaurant_id=? AND delivered_at IS NULL AND due_at<=? ORDER BY due_at,rowid`).all(house,now);
    for(const order of deliveries){
      unpack(db,house,String(order.id),JSON.parse(String(order.items_json)),Number(order.due_at));
      db.prepare("UPDATE protein_orders SET delivered_at=? WHERE id=?").run(now,order.id!);
    }
    if(deliveries.length)expirePrep(db,house,now,()=>committedCuts(db,house,now));
    if(refillWhole || refillIngredients || newCuts || deliveries.length)db.prepare(`UPDATE service_shifts SET version=version+1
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
  const qty=hasDrawers(db,restaurantId)?"drawer_qty":"portions";
  return db.prepare(`SELECT protein,thickness,SUM(${qty}) portions,hand_cut AS handCut FROM protein_lots
    WHERE restaurant_id=? AND ${qty}>0 GROUP BY protein,thickness,hand_cut ORDER BY protein,thickness,hand_cut`).all(restaurantId)
    .map(row=>({...row,handCut:!!row.handCut})) as StockRow[];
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
export function availableMains(db:Database,house:string,shift:string,liveService=false,board?:Board){
  // Untimed rehearsals can use a practice order. A live table always needs
  // an available cut, including during the first instant delivery window.
  if(!liveService && firstOrder(db,house))return null;
  receive(db,house,Date.now());
  return unreservedMains(db,shift,totalCuts(db,house),board??restaurantMenu(db,house));
}

export function unreservedMains(db:Database,shift:string,drawer:StockRow[],board:Board){
  const counts=new Map<string,number>();
  for(const {protein,portions} of drawer){
    counts.set(protein,(counts.get(protein)??0)+portions);
  }
  for(const [id,need] of promises(db,shift))counts.set(id,Math.max(0,(counts.get(id)??0)-need));
  return new Map(mains.map(({id})=>[id,counts.get(recipeProtein(id,board)!)??0]));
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
  ) SELECT o.menu_id,o.quantity,json_extract(po.guest_voice,'$.board') AS board,(
    SELECT COUNT(*) FROM service_tasks t WHERE t.party_id=o.party_id
      AND t.activity_id='cook-heat-control'
      AND COALESCE(json_extract(t.context_json,'$.menuId'),o.menu_id)=o.menu_id
      AND json_extract(t.context_json,'$.proteinUsed') IS NOT NULL
      AND json_extract(t.context_json,'$.guestChallenge') IS NULL
      AND json_extract(t.context_json,'$.recook') IS NULL
      AND json_extract(t.context_json,'$.reorderStage') IS NULL) AS started
    FROM promised o JOIN party_orders po ON po.party_id=o.party_id`).all(shift,shift))
    reserve(recipeProtein(String(order.menu_id),order.board?JSON.parse(String(order.board)):undefined)!,
      Math.max(0,Number(order.quantity)-Number(order.started)));
  // Reorders have a single call or prep ticket followed by a ticket per plate.
  for(const task of db.prepare(`SELECT context_json,activity_id FROM service_tasks WHERE service_shift_id=?
    AND state IN ('open','claimed') AND json_extract(context_json,'$.proteinUsed') IS NULL
    AND (json_extract(context_json,'$.reorderStage') IN ('call','prep','cook')
      OR (json_extract(context_json,'$.recook')=1 AND activity_id IN ('cook-knife-prep','cook-heat-control')
          AND COALESCE(json_extract(context_json,'$.tomato'),json_extract(context_json,'$.course')=2,0)=0)
      OR (activity_id='cook-heat-control' AND json_extract(context_json,'$.guestChallenge') IS NOT NULL))`).all(shift)){
    const c=JSON.parse(String(task.context_json));
    reserve(recipeProtein(c.menuId,c.board)!,task.activity_id==="cook-knife-prep" || c.reorderStage==="call"?Number(c.quantity??1):1);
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
  for(const cut of cuts.filter(c=>promised.has(c.protein))){
    const supply=db.prepare(`SELECT COALESCE(SUM(portions),0) n FROM protein_lots WHERE restaurant_id=?
      AND protein=? AND (expires_at IS NULL OR expires_at>?)`).get(house,cut.protein,now)!;
    const units=(promised.get(cut.protein)??0)-Number(supply.n);
    if(units>0)holds.set(cut.protein,{units,until:Number(shift.closes_at)});
  }
  return holds;
}

function access(db:Database,house:string,character?:string,purchasing=false){
  const row=db.prepare(`SELECT r.treasury_cents, r.owner_character_id=? OR
    EXISTS(SELECT 1 FROM employments e WHERE e.restaurant_id=r.id AND e.character_id=?
      AND e.role_id='chef' AND e.status='active') OR
    EXISTS(SELECT 1 FROM shift_presences p JOIN service_shifts s ON s.id=p.service_shift_id
      WHERE s.restaurant_id=r.id AND s.state IN ('crew-call','open','closing') AND p.character_id=?
      AND p.kind='employee' AND p.role_id='chef' AND p.left_at IS NULL) eligible
    FROM restaurants r WHERE r.id=? AND r.status='active'`).get(character??null,character??null,character??null,house);
  if(!row)throw new ApiError(404,"Restaurant not found.");
  const eligible=Boolean(row.eligible)||purchasing;
  return {eligible,treasuryCents:eligible?Number(row.treasury_cents):null};
}

function firstOrder(db:Database,house:string){
  return !db.prepare("SELECT 1 FROM protein_orders WHERE restaurant_id=? LIMIT 1").get(house);
}

export function stockAlert(db:Database,house:string,shift:string,character:string,drawer:StockRow[],whole:WholeRow[]){
  const menu=restaurantMenu(db,house),active=menu.mains;
  const canUse=new Map(active.map(id=>[recipeProtein(id,menu),id]));
  const available=unreservedMains(db,shift,hasDrawers(db,house)?totalCuts(db,house):drawer,menu);
  const free=[...canUse.values()].reduce((n,id)=>n+(available.get(id)??0),0);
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
  if(lead)for(const {id:menuId,label} of menu.choices){
    const portions=available.get(menuId)??0;
    if(!active.includes(menuId) && portions>(alternative?.portions??0))alternative={menuId,label,portions};
  }
  return {free,canOrder,minutesLeft,instant:firstOrder(db,house),...(alternative?{alternative}:{}),
    canPrep:whole.some(row=>row.units>0 && canUse.has(row.protein))};
}

// Distribute sealed portions in packs of five using the restaurant's real
// menu forecast. Reserve one pack per enabled dish before rounding. No
// supplies are ordered by this preview, and changing the cart is always free.
export function starterBasket(db:Database,reg:ContentRegistry,house:string){
  const menu=restaurantMenu(db,house);
  const plan=forecast(menu,audience(db,house,reg)).plans.find(p=>p.id===menu.pricing)!;
  const enabled=cuts.filter(c=>menu.mains.some(id=>recipeProtein(id,menu)===c.protein));
  const packs=5;
  const shares=enabled.map(c=>menu.mains.reduce((n,id)=>n+(recipeProtein(id,menu)===c.protein?plan.shares[id]??0:0),0));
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

export function proteinStock(db:Database,restaurantId:string,characterId?:string,purchasing=false){
  const permissions=access(db,restaurantId,characterId,purchasing);
  const serverTime=Date.now();
  receive(db,restaurantId,serverTime);
  const pending=permissions.eligible?db.prepare(`SELECT * FROM protein_orders
    WHERE restaurant_id=? AND delivered_at IS NULL ORDER BY due_at,rowid`).all(restaurantId) as OrderRow[]:[];
  const menu=restaurantMenu(db,restaurantId),stock=totalCuts(db,restaurantId),supplies=pantry(db,restaurantId,true);
  return {restaurantId,...permissions,firstOrder:firstOrder(db,restaurantId),catalog:proteinCatalog(menu),shipping,
    ingredients:produce,pantry:supplies,meatDates:meatDates(db,restaurantId),
    prepTargets:prepTargets(db,restaurantId,menu,stock,supplies,serverTime),
    stock,wholeStock:storedWhole(db,restaurantId),pending:pending.map(receipt),serverTime};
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

export function orderProteins(db:Database,restaurantId:string,characterId:string,body:Record<string,unknown>,purchasing=false){
  return transaction(db,()=>{
    if(!access(db,restaurantId,characterId,purchasing).eligible)throw new ApiError(403,"Kitchen orders need chef, owner or company purchasing access.");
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
      return {...proteinStock(db,restaurantId,characterId,purchasing),receipt:original};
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
    return {...proteinStock(db,restaurantId,characterId,purchasing),receipt:receipt(order)};
  });
}

// Consume one portion when a fresh pan starts, inside the caller's command
// transaction. An exact selection never silently switches to another bin.
export function consumeProtein(db:Database,restaurantId:string,protein:Protein,thickness?:number,handCut?:boolean,explicit=false){
  if(!cuts.some(cut=>cut.protein===protein) || (thickness!==undefined && !bins.includes(thickness)))
    throw new ApiError(400,"Choose an available cut and thickness.");
  return transaction(db,()=>{
    const now=Date.now();
    receive(db,restaurantId,now);
    const drawer=hasDrawers(db,restaurantId);
    const local=drawer?"AND drawer_qty>0":"";
    if(explicit && handCut===undefined && db.prepare(`SELECT 1 FROM protein_lots
      WHERE restaurant_id=? AND protein=? AND thickness=? ${local} GROUP BY protein HAVING COUNT(DISTINCT hand_cut)>1`)
      .get(restaurantId,protein,thickness??null))throw new ApiError(400,"Choose hand-cut or pre-sliced.");
    const lot=db.prepare(`SELECT id,thickness,portions,unit_cents,expires_at,reserved FROM protein_lots
      WHERE restaurant_id=? AND protein=? AND (? IS NULL OR thickness=?) AND (? IS NULL OR hand_cut=?) ${local}
      ORDER BY expires_at IS NULL,expires_at,ABS(thickness),id LIMIT 1`).get(restaurantId,protein,thickness??null,thickness??null,
        handCut===undefined?null:Number(handCut),Number(handCut??false));
    if(!lot && drawer && db.prepare("SELECT 1 FROM protein_lots WHERE restaurant_id=? AND protein=? AND portions>drawer_qty").get(restaurantId,protein))
      throw new ApiError(409,"Check the drawer or restock from the walk-in.");
    if(!lot)throw new ApiError(409,"Out of stock. Choose another thickness or order more protein.");
    if(lot.portions===1)db.prepare("DELETE FROM protein_lots WHERE id=?").run(lot.id!);
    else db.prepare("UPDATE protein_lots SET portions=portions-1,drawer_qty=drawer_qty-? WHERE id=?").run(Number(drawer),lot.id!);
    const quality=lot.reserved?0:shelf(protein).quality(lot.expires_at==null?null:Number(lot.expires_at),now);
    return {protein,thickness:Number(lot.thickness),portions:1,costCents:Number(lot.unit_cents),quality};
  });
}
