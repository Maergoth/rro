import {transaction} from "./database.js";
import {cuts} from "./protein-cuts.js";
import {dirtyHands} from "./hygiene.js";
import {earn} from "./mastery.js";
import {dutyBonus} from "./duty-xp.js";
import {diningXp} from "./dining-xp.js";
import {courseDish,ingredients} from "./menu.js";
import {batchChallenge,judgeSlicing} from "./visual-tasks.js";
import {ApiError,type Database} from "./types.js";
import {afterSlicing,shelf} from "./freshness.js";
import {dateLabel} from "./calendar.js";
import {serviceDay} from "./regional-time.js";
import {hasDrawers,stockPrepared} from "./drawers.js";
import {addWaste} from "./trash-cans.js";

// Menu garnish IDs also select the artwork used by the existing prep game.
// Prices and shelf lives are balance values, measured in cents and real minutes.
export const produce=[
  {ingredient:"tomato",unitCents:25},
  {ingredient:"basil",unitCents:15},
  {ingredient:"onion",unitCents:30},
  {ingredient:"cheese",unitCents:45},
].map(item=>({...item,label:ingredients.find(name=>name.toLowerCase()===item.ingredient)!,
  qualityDays:shelf(item.ingredient).days,lifeMinutes:shelf(item.ingredient).lifeMinutes,
  yieldCount:5,wholeCents:item.unitCents*4}));
type Produce=typeof produce[number];

function kitchenRegion(db:Database,house:string){
  return String(db.prepare("SELECT region_id FROM restaurants WHERE id=?").get(house)!.region_id);
}

function dates(region:string,day:number,expiresAt:number){
  return {date:dateLabel(day),expiresAt,expiresOn:dateLabel(serviceDay(region,expiresAt))};
}

// There is one dated pan per ingredient. Keep separate purchase costs only
// for accounting, with the earliest discard time applying to the whole pan.
function fillPan(db:Database,house:string,item:Produce,at:number,portions:number,expires:number,order:string|null,cost:number){
  const region=kitchenRegion(db,house),day=serviceDay(region,at);
  const args=[house,item.ingredient,day] as const;
  const earliest=db.prepare(`SELECT MIN(expires_at) AS first FROM ingredient_lots
    WHERE restaurant_id=? AND ingredient=? AND prep_day=? AND whole=0 AND expires_at>?`).get(...args,at)!.first;
  const expiresAt=Math.min(Number(earliest??expires),expires);
  if(earliest && expiresAt<Number(earliest))
    db.prepare(`UPDATE ingredient_lots SET expires_at=? WHERE restaurant_id=? AND ingredient=? AND prep_day=? AND whole=0 AND expires_at>?`)
      .run(expiresAt,...args,at);
  const merged=db.prepare(`UPDATE ingredient_lots SET quantity=quantity+? WHERE id=(
    SELECT id FROM ingredient_lots WHERE restaurant_id=? AND ingredient=? AND prep_day=? AND whole=0
      AND order_id IS ? AND unit_cents=? AND expires_at=? LIMIT 1) RETURNING id`).get(portions,...args,order,cost,expiresAt);
  const id=merged?.id??db.prepare(`INSERT INTO ingredient_lots(restaurant_id,ingredient,prep_day,quantity,expires_at,order_id,unit_cents)
    VALUES(?,?,?,?,?,?,?)`).run(...args,portions,expiresAt,order,cost).lastInsertRowid;
  return {id:Number(id),...dates(region,day,expiresAt)};
}

export function storeIngredient(db:Database,house:string,order:string|null,item:Produce,whole:number,portions:number,at:number){
  const life=shelf(item.ingredient);
  if(whole)db.prepare(`INSERT INTO ingredient_lots(restaurant_id,order_id,ingredient,quantity,whole,expires_at,unit_cents)
    VALUES(?,?,?,?,1,?,?)`).run(house,order,item.ingredient,whole,life.discardAt(at,true),order?item.wholeCents:0);
  if(portions)fillPan(db,house,item,at,portions,life.discardAt(at),order,order?item.unitCents:0);
}

export function waste(db:Database,house:string,item:string,count:number,cost:number,shift?:string){
  db.prepare(`INSERT INTO prep_waste(restaurant_id,item,portions,cost_cents) VALUES(?,?,?,?)
    ON CONFLICT(restaurant_id,item) DO UPDATE SET
      portions=portions+excluded.portions, cost_cents=cost_cents+excluded.cost_cents`).run(house,item,count,cost);
  // Only cuttings left on a real prep board fill a can. A spoilage sweep
  // may cover many days offline and must never fill the next shift's pit.
  if(shift && db.prepare("UPDATE shift_cleanup SET trash=trash+? WHERE shift_id=?").run(count,shift).changes)
    addWaste(db,shift,count,"prep");
}

// Age from scheduled arrival, including offline time. Expiration records the
// original cost once for feedback. Only checkout actually debits the account.
export function expirePrep(db:Database,house:string,now:number,holds:()=>Map<string,{units:number,until:number}>){
  if(!db.prepare(`SELECT 1 FROM ingredient_lots WHERE restaurant_id=? AND expires_at<=?
    UNION ALL SELECT 1 FROM protein_whole_lots WHERE restaurant_id=? AND expires_at<=?
    UNION ALL SELECT 1 FROM protein_lots WHERE restaurant_id=? AND expires_at<=? LIMIT 1`).get(house,now,house,now,house,now))return;
  transaction(db,()=>{
    for(const row of db.prepare(`DELETE FROM ingredient_lots WHERE restaurant_id=? AND expires_at<=?
        RETURNING ingredient,quantity,whole,unit_cents`).all(house,now))
      waste(db,house,String(row.ingredient),Number(row.quantity)*(row.whole?5:1),Number(row.quantity)*Number(row.unit_cents));
    for(const row of db.prepare(`DELETE FROM protein_whole_lots WHERE restaurant_id=? AND expires_at<=?
        RETURNING protein,units,whole_cents`).all(house,now))
      waste(db,house,String(row.protein),Number(row.units)*5,Number(row.units)*Number(row.whole_cents));
    const due=db.prepare(`SELECT * FROM protein_lots WHERE restaurant_id=? AND expires_at<=?
      ORDER BY ABS(thickness),id`).all(house,now);
    if(due.length){
      const reserved=holds();
      for(const row of due){
        const hold=reserved.get(String(row.protein));
        const kept=Math.min(hold?.units??0,Number(row.portions));
        if(hold && kept){
          db.prepare("DELETE FROM stock_carries WHERE protein_lot=?").run(row.id!);
          db.prepare("UPDATE protein_lots SET portions=?,drawer_qty=MIN(drawer_qty,?),reserved=1,expires_at=? WHERE id=?")
            .run(kept,kept,Math.min(hold.until,now+3_600_000),row.id!);
          hold.units-=kept;
        }else db.prepare("DELETE FROM protein_lots WHERE id=?").run(row.id!);
        const lost=Number(row.portions)-kept;
        if(lost)waste(db,house,String(row.protein),lost,Math.round(lost*Number(row.unit_cents)*(row.hand_cut?.8:1)));
      }
    }
    db.prepare("UPDATE service_shifts SET version=version+1 WHERE restaurant_id=? AND state='open'").run(house);
  });
}

export function pantry(db:Database,house:string,includeReserve=false){
  const region=kitchenRegion(db,house),today=serviceDay(region,Date.now());
  const qty=!includeReserve && hasDrawers(db,house)?"CASE WHEN whole THEN quantity ELSE drawer_qty END":"quantity";
  const lots=db.prepare(`SELECT ingredient,whole,prep_day,expires_at,SUM(${qty}) units FROM ingredient_lots WHERE restaurant_id=?
    GROUP BY ingredient,whole,prep_day,expires_at HAVING SUM(${qty})>0 ORDER BY expires_at,prep_day`).all(house);
  const losses=db.prepare("SELECT item,portions,cost_cents FROM prep_waste WHERE restaurant_id=?").all(house);
  const rows=produce.map(item=>{
    const rows=lots.filter(l=>l.ingredient===item.ingredient);
    const next=rows.find(l=>!l.whole);
    const pack=rows.find(l=>l.whole);
    const lost=losses.find(l=>l.item===item.ingredient);
    const batches=rows.filter(l=>!l.whole).map(l=>{
      const day=Number(l.prep_day??serviceDay(region,Number(l.expires_at)-item.lifeMinutes*60000));
      return {...dates(region,day,Number(l.expires_at)),quantity:Number(l.units),today:day===today};
    });
    return {...item,whole:rows.reduce((n,l)=>n+(l.whole?Number(l.units):0),0),
      batches,portions:batches.reduce((n,b)=>n+b.quantity,0),
      wholeExpiresAt:pack?Number(pack.expires_at):null,wholeExpiring:Number(pack?.units??0),
      expiresAt:next?Number(next.expires_at):null,expiring:Number(next?.units??0),
      wasted:Number(lost?.portions??0),wastedCents:Number(lost?.cost_cents??0)};
  });
  return rows;
}

export function meatDates(db:Database,house:string){
  const dates=db.prepare(`SELECT protein,expires_at AS expiresAt,SUM(portions) expiring FROM protein_lots
    WHERE restaurant_id=? AND expires_at IS NOT NULL GROUP BY protein,expires_at ORDER BY expires_at`).all(house);
  const packs=db.prepare(`SELECT protein,expires_at AS wholeExpiresAt,SUM(units) wholeExpiring FROM protein_whole_lots
    WHERE restaurant_id=? GROUP BY protein,expires_at ORDER BY expires_at`).all(house);
  const losses=db.prepare("SELECT item,portions FROM prep_waste WHERE restaurant_id=?").all(house);
  const meat=shelf("meat");
  return cuts.map(({protein})=>({protein,qualityDays:meat.days,lifeMinutes:meat.lifeMinutes,
    ...packs.find(d=>d.protein===protein),
    ...dates.find(d=>d.protein===protein),wasted:Number(losses.find(l=>l.item===protein)?.portions??0)}));
}

function spend(db:Database,id:number,take:number,available:number,fromDrawer=0){
  if(take===available)db.prepare("DELETE FROM ingredient_lots WHERE id=?").run(id);
  else db.prepare("UPDATE ingredient_lots SET quantity=quantity-?,drawer_qty=drawer_qty-? WHERE id=?").run(take,fromDrawer,id);
}

function cutPack(db:Database,house:string,item:Produce,at:number,quality:number,shift?:string){
  const lot=db.prepare(`SELECT * FROM ingredient_lots WHERE restaurant_id=? AND ingredient=?
    AND whole=1 AND expires_at>? ORDER BY expires_at,id LIMIT 1`).get(house,item.ingredient,at);
  if(!lot)return;
  const portions=quality>=85?5:quality>=65?4:3;
  const trim=item.yieldCount-portions;
  spend(db,Number(lot.id),1,Number(lot.quantity));
  const cost=Number(lot.unit_cents)/item.yieldCount;
  if(trim)waste(db,house,item.ingredient,trim,trim*cost,shift);
  const expiresAt=afterSlicing(item.ingredient,Number(lot.expires_at),at);
  const {id,...pan}=fillPan(db,house,item,at,portions,expiresAt,lot.order_id as string|null,cost);
  const ready=stockPrepared(db,house,"produce",id,portions);
  return {batch:{ingredient:item.ingredient,label:item.label,portions,trim,overflow:portions-ready,...pan},fresh:{id,overflow:portions-ready}};
}

// The opening cook uses the same dated pack, trim, waste and drawer space as
// a player. No player prep run or character rewards are involved.
export function prepOpeningPack(db:Database,house:string,shift:string,worker:string,ingredient:string,at:number,level:number){
  const item=produce.find(p=>p.ingredient===ingredient);
  if(!item)return;
  return transaction(db,()=>{
    const batch=cutPack(db,house,item,at,70+level*5,shift)?.batch;
    if(batch)dirtyHands(db,shift,worker,"Produce prep",at,12);
    return batch;
  });
}

// Actual batches grant prep skill XP and a small personal award. Do not
// create fake customer reviews, tips, loot rolls or service tickets.
export function prepRewards(db:Database,shift:string,worker:string,accuracy:number,edition:number){
  const quality=Math.min(100,accuracy+edition);
  const base=Math.round(quality/10);
  const bonus=dutyBonus(db,shift,worker,"cook",base);
  const personalXp=base+bonus+diningXp(db,worker,base,Date.now());
  db.prepare("UPDATE characters SET xp=xp+? WHERE id=?").run(personalXp,worker);
  return {personalXp,dutyBonus:bonus,quality,edition,growth:earn(db,worker,"cook-knife-prep",false)};
}

export function prepIngredient(db:Database,house:string,shift:string,worker:string,payload:Record<string,unknown>,at:number,edition=0){
  const {ingredient,runId,inputs}=payload;
  const item=produce.find(p=>p.ingredient===ingredient);
  if(!item || typeof runId!=="string" || !runId.trim() || runId.length>100)
    throw new ApiError(400,"Select an ingredient and a fresh batch.");
  return transaction(db,()=>{
    const old=db.prepare("SELECT * FROM ingredient_prep_runs WHERE id=?").get(runId);
    if(old){
      if(old.character_id!==worker || old.shift_id!==shift || old.ingredient!==ingredient)
        throw new ApiError(409,"That batch belongs to a different order.");
      return JSON.parse(String(old.result_json)) as Record<string,unknown>;
    }
    const board=batchChallenge(shift,item.label);
    const hit=judgeSlicing(board,inputs,0,0);
    const accuracy=Math.round(hit.accuracy*hit.coverage/100);
    if(hit.coverage<75 || accuracy<40)throw new ApiError(400,"Swipe all the way across each guide. The pack is still whole.");
    const rewards=prepRewards(db,shift,worker,accuracy,edition);
    const batch=cutPack(db,house,item,at,rewards.quality,shift)?.batch;
    if(!batch)throw new ApiError(409,"No whole packs left. Check Kitchen stock.");
    dirtyHands(db,shift,worker,"Produce prep",at,12);
    const result={runId,accuracy,...batch,...rewards};
    db.prepare(`INSERT INTO ingredient_prep_runs(id,restaurant_id,shift_id,character_id,ingredient,result_json,created_at)
      VALUES(?,?,?,?,?,?,?)`).run(runId,house,shift,worker,item.ingredient,JSON.stringify(result),at);
    return result;
  });
}

// Serve from the earliest dated pan. If a ticket was only partially covered,
// resume at the first missing plate, including extra slices on a second pass.
function useReady(db:Database,house:string,item:Produce,count:number,now:number,credits:number[],quality:number[],
    fresh?:{id:number,overflow:number}){
  let served=0;
  const physical=hasDrawers(db,house);
  const lots=db.prepare(`SELECT id,order_id,quantity,drawer_qty,expires_at FROM ingredient_lots WHERE restaurant_id=? AND
    ingredient=? AND whole=0 AND expires_at>? ORDER BY expires_at,prep_day,id`).all(house,item.ingredient,now);
  for(const lot of lots){
    // A cook slicing to order can use the pieces still on their board
    // even with a full drawer. Older portions in the walk-in stay put.
    const local=physical?Number(lot.drawer_qty):Number(lot.quantity);
    const direct=fresh && fresh.id===lot.id?fresh.overflow:0;
    const take=Math.min(count-served,local+direct);
    if(!take)continue;
    const freshness=shelf(item.ingredient).quality(Number(lot.expires_at),now);
    spend(db,Number(lot.id),take,Number(lot.quantity),physical?Math.max(0,take-direct):0);
    for(let i=0;i<take;i++){
      const plate=(credits.length-(count-served)%credits.length)%credits.length;
      if(lot.order_id)credits[plate]!+=item.unitCents;
      quality[plate]=Math.min(quality[plate]!,freshness);
      served++;
    }
    if(served===count)break;
  }
  return served;
}

// A side batch draws from the same prepared lots and dated packs as a
// main. Other ingredients are bought under the ordinary supply allowance.
// Record the split now so no later step can reserve these servings again.
export function reserveSideIngredients(db:Database,house:string,shift:string,needs:Map<string,number>,now:number){
  const credits=[0],quality=[100],supplies:string[]=[];
  for(const [name,count] of needs){
    const item=produce.find(p=>p.ingredient===name);
    if(!item)continue;
    let used=useReady(db,house,item,count,now,credits,quality);
    while(used<count){
      const cut=cutPack(db,house,item,now,100,shift);
      if(!cut)break;
      const drawn=useReady(db,house,item,count-used,now,credits,quality,cut.fresh);
      if(!drawn)break;
      used+=drawn;
    }
    if(used)supplies.push(item.label+" ×"+used+" from "+(hasDrawers(db,house)?"prep drawer":"pantry"));
    if(used<count)supplies.push(item.label+" ×"+(count-used)+" on house supply");
  }
  return {prepaid:credits[0]!,quality:quality[0]!,supplies:supplies.join(" · ")};
}

// Reserve available servings when the order reaches the kitchen. Record
// exact deficits so a handoff cannot lose track of a partially filled order.
export function pullIngredients(db:Database,house:string,menuId:unknown,course:unknown,quantity:number,now:number,tomato?:unknown,tomatoSlices=1){
  const needs:number[]=[],missing:number[]=[],credits=Array<number>(quantity).fill(0);
  const recipe=courseDish(menuId,course,tomato);
  let used=0;
  const quality=Array<number>(quantity).fill(100);
  for(const index of recipe?.garnish??[]){
    const item=produce.find(p=>p.label===ingredients[index]);
    const required=quantity*(item?.ingredient==="tomato"?tomatoSlices:1);
    if(!required)continue;
    const served=item?useReady(db,house,item,required,now,credits,quality):0;
    used+=served;
    if(served<required){needs.push(index);missing.push(required-served)}
  }
  return {prepNeeds:needs,ingredientCredits:credits,preparedUsed:used,
    ...(missing.length?{prepMissing:missing}:{}),
    ...(quality.some(q=>q<100)?{ingredientQuality:quality}:{})};
}

// Existing packs can still be cut to order. When the only supply is
// pre-sliced stock in cold storage, wait for its physical handoff.
export function missingProduce(db:Database,house:string,context:Record<string,unknown>):string|null{
  const {prepNeeds,prepMissing}=context;
  if(!Array.isArray(prepNeeds) || !Array.isArray(prepMissing) || context.practice || context.guestChallenge ||
      !hasDrawers(db,house))return null;
  const stock=db.prepare(`SELECT SUM(drawer_qty) ready,SUM(CASE WHEN whole=1 THEN quantity ELSE 0 END) packs,
    SUM(CASE WHEN whole=0 THEN quantity-drawer_qty ELSE 0 END) reserve FROM ingredient_lots
    WHERE restaurant_id=? AND ingredient=? AND expires_at>?`);
  for(const [i,index] of prepNeeds.entries()){
    const item=produce.find(p=>p.label===ingredients[index]);
    if(!item || !prepMissing[i])continue;
    const counts=stock.get(house,item.ingredient,Date.now())!;
    if(Number(counts.reserve)>0 && !counts.packs && Number(counts.ready)<Number(prepMissing[i]))return item.ingredient;
  }
  return null;
}

// Called only inside the transaction that completes a kitchen ticket.
// Re-check the pan first: a coworker may have stocked it during this order.
export function prepToOrder(db:Database,house:string,context:Record<string,unknown>,at:number,accuracy:number,shift?:string){
  const {prepNeeds,prepMissing,ingredientCredits}=context;
  if(!Array.isArray(prepNeeds) || !Array.isArray(prepMissing) || !Array.isArray(ingredientCredits)
    || !ingredientCredits.length || context.practice || context.guestChallenge)return [];
  const blocked=missingProduce(db,house,context);
  if(blocked)throw new ApiError(409,`Restock ${blocked} from the walk-in first.`);
  const quality=Array.isArray(context.ingredientQuality)?context.ingredientQuality:Array<number>(ingredientCredits.length).fill(100);
  const results=[];
  let total=Number(context.preparedUsed??0);
  for(const [i,index] of prepNeeds.entries()){
    const item=produce.find(p=>p.label===ingredients[index]);
    if(!item)continue;
    let missing=Number(prepMissing[i]);
    if(!missing)continue;
    const ready=useReady(db,house,item,missing,at,ingredientCredits,quality);
    total+=ready;
    missing-=ready;
    while(missing>0 && accuracy>=40){
      const cut=cutPack(db,house,item,at,accuracy,shift);
      // The ordinary supply charge still covers made-to-order shortages
      // or a failed prep attempt. Neither creates free surplus or credit.
      if(!cut)break;
      const {batch,fresh}=cut;
      const used=useReady(db,house,item,missing,at,ingredientCredits,quality,fresh);
      total+=used;
      missing-=used;
      results.push({...batch,used,left:batch.portions-used,overflow:Math.max(0,fresh.overflow-used)});
    }
    prepMissing[i]=0;
  }
  context.preparedUsed=total;
  if(quality.some(q=>q<100))context.ingredientQuality=quality;
  return results;
}
