import {transaction} from "./database.js";
import {dirtyHands} from "./hygiene.js";
import {earn} from "./mastery.js";
import {dutyBonus} from "./duty-xp.js";
import {courseDish,ingredients} from "./menu.js";
import {batchChallenge,judgeSlicing} from "./visual-tasks.js";
import {ApiError,type Database} from "./types.js";
import {afterSlicing,shelf} from "./freshness.js";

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

export function storeIngredient(db:Database,house:string,order:string|null,item:Produce,whole:number,portions:number,at:number){
  if(!whole && !portions)return;
  db.prepare(`INSERT INTO ingredient_lots(restaurant_id,order_id,ingredient,quantity,whole,expires_at,unit_cents)
    VALUES(?,?,?,?,?,?,?)`).run(house,order,item.ingredient,whole||portions,Number(!!whole),shelf(item.ingredient).discardAt(at,!!whole),
      order?(whole?item.wholeCents:item.unitCents):0);
}

function waste(db:Database,house:string,item:string,count:number,cost:number){
  db.prepare(`INSERT INTO prep_waste(restaurant_id,item,portions,cost_cents) VALUES(?,?,?,?)
    ON CONFLICT(restaurant_id,item) DO UPDATE SET
      portions=portions+excluded.portions, cost_cents=cost_cents+excluded.cost_cents`).run(house,item,count,cost);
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
          db.prepare("UPDATE protein_lots SET portions=?,reserved=1,expires_at=? WHERE id=?")
            .run(kept,Math.min(hold.until,now+3_600_000),row.id!);
          hold.units-=kept;
        }else db.prepare("DELETE FROM protein_lots WHERE id=?").run(row.id!);
        const lost=Number(row.portions)-kept;
        if(lost)waste(db,house,String(row.protein),lost,Math.round(lost*Number(row.unit_cents)*(row.hand_cut?.8:1)));
      }
    }
    db.prepare("UPDATE service_shifts SET version=version+1 WHERE restaurant_id=? AND state='open'").run(house);
  });
}

export function pantry(db:Database,house:string){
  const lots=db.prepare(`SELECT ingredient,whole,expires_at,SUM(quantity) units FROM ingredient_lots WHERE restaurant_id=?
    GROUP BY ingredient,whole,expires_at ORDER BY expires_at`).all(house);
  const losses=db.prepare("SELECT item,portions,cost_cents FROM prep_waste WHERE restaurant_id=?").all(house);
  const rows=produce.map(item=>{
    const rows=lots.filter(l=>l.ingredient===item.ingredient);
    const next=rows.find(l=>!l.whole);
    const pack=rows.find(l=>l.whole);
    const lost=losses.find(l=>l.item===item.ingredient);
    return {...item,whole:rows.reduce((n,l)=>n+(l.whole?Number(l.units):0),0),
      portions:rows.reduce((n,l)=>n+(l.whole?0:Number(l.units)),0),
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
  return ["steak","medallion","patty"].map(protein=>({protein,qualityDays:meat.days,lifeMinutes:meat.lifeMinutes,
    ...packs.find(d=>d.protein===protein),
    ...dates.find(d=>d.protein===protein),wasted:Number(losses.find(l=>l.item===protein)?.portions??0)}));
}

function spend(db:Database,id:number,take:number,available:number){
  if(take===available)db.prepare("DELETE FROM ingredient_lots WHERE id=?").run(id);
  else db.prepare("UPDATE ingredient_lots SET quantity=quantity-? WHERE id=?").run(take,id);
}

// Actual batches grant prep skill XP and a small personal award. Do not
// create fake customer reviews, tips, loot rolls or service tickets.
export function prepRewards(db:Database,shift:string,worker:string,accuracy:number,edition:number){
  const quality=Math.min(100,accuracy+edition);
  const base=Math.round(quality/10);
  const bonus=dutyBonus(db,shift,worker,"cook",base);
  const personalXp=base+bonus;
  db.prepare("UPDATE characters SET xp=xp+?,level=MIN(100,1+CAST((xp+?)/1000 AS INTEGER)) WHERE id=?")
    .run(personalXp,personalXp,worker);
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
    const lot=db.prepare(`SELECT * FROM ingredient_lots WHERE restaurant_id=? AND ingredient=?
      AND whole=1 AND expires_at>? ORDER BY expires_at,id LIMIT 1`).get(house,item.ingredient,at);
    if(!lot)throw new ApiError(409,"No whole packs left. Check Kitchen stock.");
    const board=batchChallenge(shift,item.label);
    const hit=judgeSlicing(board,inputs,0,0);
    const accuracy=Math.round(hit.accuracy*hit.coverage/100);
    if(hit.coverage<75 || accuracy<40)throw new ApiError(400,"Swipe all the way across each guide. The pack is still whole.");
    const rewards=prepRewards(db,shift,worker,accuracy,edition);
    dirtyHands(db,shift,worker,"Produce prep",at,12);
    const portions=rewards.quality>=85?5:rewards.quality>=65?4:3;
    const trim=item.yieldCount-portions;
    spend(db,Number(lot.id),1,Number(lot.quantity));
    const cost=Number(lot.unit_cents)/item.yieldCount;
    if(trim)waste(db,house,item.ingredient,trim,trim*cost);
    const expiresAt=afterSlicing(item.ingredient,Number(lot.expires_at),at);
    db.prepare(`INSERT INTO ingredient_lots(restaurant_id,order_id,ingredient,quantity,expires_at,unit_cents)
      VALUES(?,?,?,?,?,?)`).run(house,lot.order_id!,item.ingredient,portions,expiresAt,cost);
    const result={ingredient,runId,accuracy,portions,trim,expiresAt,...rewards};
    db.prepare(`INSERT INTO ingredient_prep_runs(id,restaurant_id,shift_id,character_id,ingredient,result_json,created_at)
      VALUES(?,?,?,?,?,?,?)`).run(runId,house,shift,worker,item.ingredient,JSON.stringify(result),at);
    return result;
  });
}

// A course takes one serving per ingredient per plate. Lock these deductions
// when it reaches the kitchen, before a worker can claim or return a ticket.
// A shortfall uses the house's normal made-to-order supplies and prep game.
export function pullIngredients(db:Database,house:string,menuId:unknown,course:unknown,quantity:number,now:number,tomato?:unknown,tomatoSlices=1){
  const needs:number[]=[],credits=Array<number>(quantity).fill(0);
  const recipe=courseDish(menuId,course,tomato);
  let used=0;
  const quality=Array<number>(quantity).fill(100);
  const lots=db.prepare(`SELECT id,order_id,quantity,expires_at FROM ingredient_lots WHERE restaurant_id=? AND
    ingredient=? AND whole=0 AND expires_at>? ORDER BY expires_at,id`);
  for(const index of recipe?.garnish??[]){
    const item=produce.find(p=>p.label===ingredients[index]);
    const required=quantity*(item?.ingredient==="tomato"?tomatoSlices:1);
    if(!required)continue;
    let served=0;
    if(item){
      for(const lot of lots.all(house,item.ingredient,now)){
        const take=Math.min(required-served,Number(lot.quantity));
        const freshness=shelf(item.ingredient).quality(Number(lot.expires_at),now);
        spend(db,Number(lot.id),take,Number(lot.quantity));
        for(let i=0;i<take;i++){
          if(lot.order_id)credits[served%quantity]!+=item.unitCents;
          quality[served%quantity]=Math.min(quality[served%quantity]!,freshness);
          served++;
          used++;
        }
        if(served===required)break;
      }
    }
    if(served<required)needs.push(index);
  }
  return {prepNeeds:needs,ingredientCredits:credits,preparedUsed:used,
    ...(quality.some(q=>q<100)?{ingredientQuality:quality}:{})};
}
