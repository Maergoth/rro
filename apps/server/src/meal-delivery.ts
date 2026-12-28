import {newId} from "./database.js";
import type {CookFinish} from "./grill-cooking.js";
import {orderStakes} from "./guest-experience.js";
import {courseDish} from "./menu.js";
import {lampPenalty,mealTargetMs,needsRefire,originalCookMs,recipeTime} from "./plate-timing.js";
import {availableMains} from "./protein-stock.js";
import type {Board} from "./menu-board.js";
import type {Database} from "./types.js";

type Context=Record<string,unknown>;
interface Ticket {id:string;party_id:string;service_shift_id:string;activity_id:string}

// The promise starts when the kitchen receives a course. Do not use the
// party's seating time, the reorder call or an individual worker's deadline.
export function startMeal(menuId:unknown,course:unknown,orderedAt:number,tomato?:unknown){
  return {orderedAt,targetSeconds:mealTargetMs(menuId,course,tomato)/1000};
}

export function mealGraceMs(targetMs:number){
  return Math.max(60_000,Math.round(targetMs/10));
}

// One service deadline travels from the cutting board to the guest.
// Timed inputs, paid challenges and heat still use their own action rules.
export function mealDeadline(c:Context){
  if(c.practice || c.guestChallenge || typeof c.orderedAt!=="number" ||
     typeof c.targetSeconds!=="number" || c.targetSeconds<=0)return undefined;
  const target=c.targetSeconds*1000;
  return c.orderedAt+target+mealGraceMs(target);
}

// At double the target, the slope changes sharply. For legacy short dishes
// whose grace could swallow the ramp, keep up to one minute of gradual loss.
export function mealWait(elapsedMs:number,targetMs:number,cents=0,previous=0){
  const late=Math.max(0,elapsedMs-targetMs);
  const grace=mealGraceMs(targetMs);
  const ramp=Math.max(targetMs-grace,Math.min(targetMs,60_000));
  const beyond=Math.max(0,late-grace);
  const fraction=beyond/ramp;
  const base=fraction<=1 ? 12*fraction*fraction : 12+140*(beyond-ramp)/targetMs;
  const total=Math.min(40,Math.ceil(base*orderStakes(cents)));
  return {
    mealLateSeconds:Math.floor(late/1000),
    mealInGrace:Number(late>0 && late<=grace),
    mealWaitPenalty:Math.max(0,total-previous)
  };
}

export function carryMeal(c:Context){
  if(typeof c.orderedAt!=="number")return {};
  return {orderedAt:c.orderedAt,targetSeconds:c.targetSeconds,
    ...(typeof c.originalOrderedAt==="number"?{originalOrderedAt:c.originalOrderedAt}:{}),
    ...(c.sourceDinnerTray?{sourceDinnerTray:c.sourceDinnerTray}:{}),
    ...(typeof c.drinkOrderedAt==="number"?{drinkOrderedAt:c.drinkOrderedAt}:{}),
    ...(c.pairedStarter?{pairedStarter:c.pairedStarter}:{}),
    ...(c.dinnerTray?{dinnerTray:c.dinnerTray,dinnerTrays:c.dinnerTrays}:{}),
    ...(c.recook?{recook:true,recookAt:c.recookAt,replacing:c.replacing,priorWaitPenalty:c.priorWaitPenalty,
      ...(c.returnSeats?{returnSeats:c.returnSeats,returnSides:c.returnSides}:{})}:{})};
}

export function recordHeat(db:Database,task:Ticket,context:Context){
  const duration=originalCookMs({...task,owner_role_id:"cook",phase_index:0},context);
  db.prepare("UPDATE service_tasks SET context_json=json_set(context_json,'$.originalCookMs',?) WHERE id=?")
    .run(duration,task.id);
}

// Keep the measured grill result separate from the guest's request. A
// replacement for original plate 2 is physical plate 1 on its new tray.
export function setCookFinishes(db:Database,party:string,c:Context){
  const rows=db.prepare(`SELECT context_json->>'plate' plate,context_json->>'cookFinish' finish
    FROM service_tasks WHERE party_id=? AND activity_id='cook-heat-control' AND state='completed'
      AND context_json->>'guestChallenge' IS NULL AND context_json->>'calledAt' IS ?
      AND context_json->>'dinnerTray' IS ? AND coalesce(context_json->>'course',1)=?
      AND coalesce(context_json->>'recook',0)=? ORDER BY rowid`)
    .all(party,c.calledAt==null?null:Number(c.calledAt),Number(c.dinnerTray)||null,Number(c.course??1),Number(!!c.recook));
  const finishes=Array<CookFinish|null>(c.quantity===2?2:1).fill(null);
  for(const row of rows){
    const index=Number(row.plate??1)-1;
    if(index>=0 && index<finishes.length)finishes[index]=row.finish as CookFinish|null;
  }
  if(finishes.some(Boolean))c.cookFinishes=finishes;
}

type CookedPlate={plate:number;readyAt:number|null;cookMs:number;holdingClock:boolean;
  execution:number;freshness:number;thicknessPct:number};
type Batch={plates:CookedPlate[];platedAt:number|undefined};

// The kitchen records stay with their original sale. Only when runners
// exchange matching batches do we need a snapshot of the physical food.
export function cookedBatch(db:Database,party:string,context:Context):Batch{
  if(context.exchangedBatch)return context.exchangedBatch as Batch;
  const course=Number(context.course??1);
  const remade=context.recook===true;
  const rows=db.prepare(`SELECT activity_id,completed_at,context_json,score_total,action_count FROM service_tasks
    WHERE party_id=? AND activity_id IN ('cook-heat-control','chef-plate-inspection') AND state='completed'
      AND json_extract(context_json,'$.guestChallenge') IS NULL
      AND json_extract(context_json,'$.calledAt') IS ?
      AND json_extract(context_json,'$.dinnerTray') IS ?
      AND COALESCE(json_extract(context_json,'$.course'),1)=?
      AND COALESCE(json_extract(context_json,'$.recook'),0)=?
    ORDER BY rowid`).all(party,context.calledAt==null?null:Number(context.calledAt),Number(context.dinnerTray)||null,course,Number(remade));
  const latest=new Map<number,(typeof rows)[number]>();
  let inspection:number|undefined;
  let platedAt:number|undefined;
  for(const row of rows){
    if(row.activity_id==="chef-plate-inspection"){
      if(context.extra && row.completed_at!=null && JSON.parse(String(row.context_json)).extra===context.extra)
        platedAt=Number(row.completed_at);
      if(row.action_count)inspection=Number(row.score_total)/Number(row.action_count);
    }else latest.set(Number(JSON.parse(String(row.context_json)).plate??1),row);
  }
  const plates:CookedPlate[]=[];
  for(const [plate,row] of latest){
    const c=JSON.parse(String(row.context_json));
    plates.push({plate,readyAt:row.completed_at==null?null:Number(row.completed_at),
      cookMs:Number(c.originalCookMs??recipeTime(context.menuId,course,context.tomato).cookMs),
      holdingClock:!!c.holdingClock,execution:inspection!==undefined && row.action_count
        ? Math.round((inspection+Number(row.score_total)/Number(row.action_count))/2) : 90,
      freshness:Number(c.freshness??100),thicknessPct:Number(c.thicknessPct??0)});
  }
  return {plates,platedAt};
}

// Run inside the delivery transaction. A return is a decision by the diner
// who received that plate. Only the result of that decision goes on the wire.
export function deliverMeal(db:Database,task:Ticket,context:Context,at:number){
  const {id,party_id:party,service_shift_id:shift}=task;
  const group=db.prepare(`SELECT s.restaurant_id house,p.special_guest kind
    FROM parties p JOIN service_shifts s ON s.id=p.service_shift_id WHERE p.id=?`).get(party)!;
  const course=Number(context.course??1);
  const quantity=Number(context.quantity??1);
  const remade=context.recook===true;
  const target=Number(context.targetSeconds)*1000;
  const wait=mealWait(at-Number(context.orderedAt),target,Number(context.stakesCents??0),Number(context.priorWaitPenalty??0));
  const {plates,platedAt}=cookedBatch(db,party,context);
  const diners=db.prepare("SELECT standards,attention_roll FROM guest_standards WHERE party_id=? ORDER BY seat").all(party);
  const returned:number[]=[];
  const returnedSeats:number[]=[];
  const thinCuts:number[]=[];
  let loss=0,ageLoss=0;
  if(platedAt!=null && !plates.length)loss=lampPenalty(at-platedAt,0,true);
  for(const plate of plates){
    const seat=plate.plate;
    const original=(context.replacing as number[]|undefined)?.[seat-1]??seat;
    // Player visits and legacy tickets without profiles use neutral standards.
    const diner=(context.seatPlan as {targets?:number[]})?.targets?.[seat-1]??original;
    const guest=diners[(diner-1)%Math.max(1,diners.length)];
    const standards=Number(guest?.standards??50);
    const age=Math.max(0,at-(plate.readyAt??at));
    const {cookMs:cook,execution}=plate;
    const quality=Math.round(execution*plate.freshness/100);
    ageLoss+=execution-quality;
    loss+=lampPenalty(age,cook,!!plate.holdingClock);
    if(group.kind!=="friend" && needsRefire(age,cook,standards,quality)){
      returned.push(original);
      returnedSeats.push(diner);
    }
    else if(group.kind!=="friend" && standards>75 && Number(plate.thicknessPct)<0){
      // Reuse this diner's hidden attention roll, so a retry cannot reroll
      // the complaint. A modest shortfall is much easier to overlook.
      const chance=(standards-75)*(Number(plate.thicknessPct)<=-12?1:.4);
      if(Number(guest?.attention_roll??100)<chance)thinCuts.push(diner);
    }
  }
  const lampLoss=Math.round(loss/Math.max(1,quantity));
  const freshnessLoss=Math.round(ageLoss/Math.max(1,quantity));
  // One replacement per plate. Never strand a table on sold-out food or
  // divert a cut already promised to another guest. Tomato needs no meat.
  let capacity=remade?0:returned.length;
  if(capacity && courseDish(context.menuId,course,context.tomato)?.protein){
    const free=availableMains(db,String(group.house),shift,true,context.board as Board|undefined);
    capacity=Math.min(capacity,free?.get(String(context.menuId))??0);
  }
  const replacing=returned.slice(0,capacity);
  const returnedPlates=replacing.length,unavailablePlates=returned.length-returnedPlates;
  const result={lampLoss,...wait,returnedPlates,unavailablePlates,...(freshnessLoss?{freshnessLoss}:{}),
    ...(thinCuts.length?{thinCuts}:{}),...(returnedSeats.length?{returnedSeats}:{})};
  db.prepare(`UPDATE service_tasks SET context_json=json_patch(context_json,?) WHERE id=?`)
    .run(JSON.stringify({...result,sentBack:returnedPlates>0,...(returned.length?{returnedIndices:returned}:{})}),id);
  const damage=Math.max(Math.ceil((lampLoss+freshnessLoss)/2),unavailablePlates?16:0)+4*thinCuts.length;
  if(damage){
    const fact=[lampLoss?"Food sat too long under the lamp":"",
      ...thinCuts.map(seat=>"Seat "+seat+" found the cut too thin"),
      freshnessLoss?"The ingredients tasted stale":"",
      returnedPlates?`${returnedPlates} sent back`:"",unavailablePlates?"Replacement unavailable":""].filter(Boolean).join(" · ");
    db.prepare(`INSERT INTO review_evidence(id,service_shift_id,party_id,dimension,delta,fact,created_at)
      VALUES(?,?,?,'food',?,?,?)`).run(newId("evidence"),shift,party,-damage,fact,at);
    db.prepare("UPDATE parties SET satisfaction=MAX(0,satisfaction-?) WHERE id=?").run(damage,party);
  }
  return {result,replacing,returned};
}
