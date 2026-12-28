import type { Database } from "./types.js";
import type {CookFinish} from "./grill-cooking.js";
import type {ServingDetails} from "./table-conversation.js";
import { courseDish, sides } from "./menu.js";
import {customize,recipeItem,type Board} from "./menu-board.js";
import {courseItem} from "./meal-sequence.js";
import { lampCurve, recipeTime } from "./plate-timing.js";

type Finish={cookFinish?:CookFinish};
type ServedDish=(ServingDetails | {menuId:string;side:string;omitTomato?:true}) & Finish;
type GlassArt={glass?:string;color?:string;garnish?:string;iceScoops?:number};
type Drink=Pick<ServingDetails,"id"|"slot"|"temperature"|"modifiers"> & GlassArt;
export type ServedDrink=Drink & {servedAt:number;emptyAt:number};
type Ticket=Record<string,unknown>;

// A course may span several runners, trays, and even stations. Start the
// grace period at the first saved placement, never at pickup or order time.
// Only charge once for the whole course, even if the last few plates lag.
export function splitDelay(db:Database,party:string,id:string,c:Ticket,at:number){
  if(c.guestChallenge || c.practice || c.recook || c.reorderStage || c.barExtra || c.withEntree)return 0;
  let first=Number(c.firstHandoffAt??at);
  if(c.dinnerTrays || c.openingRound || c.part==="refill"){
    const kind=c.drinkOnly?(c.part==="refill"?"refill":"opening"):"main";
    const row=db.prepare(`SELECT MIN(coalesce(t.context_json->>'firstHandoffAt',t.completed_at)) first,
        MAX(t.context_json->>'splitDelayMs') charged FROM service_tasks t
      WHERE t.party_id=? AND t.id<>? AND t.activity_id='server-delivery-seat-match'
        AND (t.state='completed' OR t.context_json->>'firstHandoffAt' IS NOT NULL)
        AND t.context_json->>'recook' IS NOT 1 AND t.context_json->>'barExtra' IS NOT 1
        AND CASE ? WHEN 'opening' THEN t.context_json->>'openingRound'=1
          WHEN 'refill' THEN t.context_json->>'part'='refill' AND t.context_json->>'drinkOrderedAt'=?
          ELSE t.context_json->>'dinnerTray' IS NOT NULL AND coalesce(t.context_json->>'course',1)=? END`)
      .get(party,id,kind,Number(c.drinkOrderedAt??0),Number(c.course??1));
    if(row?.charged)return 0;
    if(row?.first)first=Math.min(first,Number(row.first));
  }
  if(at-first<=60_000)return 0;
  return db.prepare("UPDATE service_tasks SET context_json=json_set(context_json,'$.splitDelayMs',?) WHERE id=? AND context_json->>'splitDelayMs' IS NULL")
    .run(at-first,id).changes?at-first:0;
}

// Resolve physical props from the ticket's frozen recipes. A menu edit in
// the meantime cannot change a tray, a side, or a drink already on a table.
function measuredFinish(c:Ticket,i:number):Finish{
  const cookFinish=(c.cookFinishes as (CookFinish|null)[]|undefined)?.[i];
  return cookFinish?{cookFinish}:{};
}
function plate(c:Ticket,i:number):(ServingDetails & Finish)|undefined{
  const board=c.board as Board|undefined;
  const details=c.servingDetails as ServingDetails|undefined;
  // The companion plate on a double has its own side. When only that
  // plate returns it occupies tray position one on the replacement run.
  const source=(c.replacing as number[]|undefined)?.[i]??i+1;
  const actual=details?.course!=="drink"?details:undefined;
  const dish=courseDish(c.menuId,c.course,c.tomato);
  const slot=actual?.slot??String(c.extra??(c.tomato || (dish && !dish.protein)?"tomato":c.menuId));
  const item=recipeItem(slot,board);
  if(!item && !actual)return;
  const course=actual?.course??(item?.kind==="dessert"?"dessert":item?.kind==="starter"?"starter":"main");
  const second=i===1 && c.secondSide && c.secondSide!==c.orderSide;
  const label=(c.seatPlan as {sides?:string[]}|undefined)?.sides?.[i] || (second?c.secondSide:c.orderSide) || dish?.side;
  const sideSlot=course!=="main"?"":source===1 && actual?actual.sideSlot:
    sides.find(s=>s.id===label || customize(s,board).label===label || s.label===label)?.id??"";
  const sameSide=source===1 && actual && sideSlot===actual.sideSlot;
  return {course,slot,id:actual?.id??item!.id,temperature:actual?.temperature??String(c.orderedTemperature??item?.defaultTemperatureId??""),...measuredFinish(c,i),
    modifiers:source===1?actual?.modifiers??(c.omitTomato?["no-tomato"]:[]):[],sideSlot,
    side:sameSide?actual.side:recipeItem(sideSlot,board)?.id??"",sideModifiers:sameSide?actual.sideModifiers:[]};
}
export function glass(c:Ticket,defaultSlot?:string):Drink|undefined{
  const details=c.servingDetails as (ServingDetails & GlassArt)|undefined;
  if(details?.course==="drink"){
    const {slot,id,temperature,modifiers=[],glass,color,garnish,iceScoops}=details;
    // Open pours already have a physical glass before they have a bar ticket.
    return {slot,id,temperature,modifiers,...(glass && color?{glass,color,garnish,iceScoops}:{})};
  }
  const slot=String(c.drinkId??defaultSlot??"");
  const item=recipeItem(slot,c.board as Board|undefined);
  if(!item || item.kind!=="drink")return;
  return {slot,id:item.id,temperature:item.defaultTemperatureId??"",modifiers:[]};
}
export function trayContents(c:Ticket,guests=1){
  const meals=c.drinkOnly?[]:Array.from({length:c.quantity===2?2:1},(_,i)=>plate(c,i)).filter(p=>p!==undefined);
  const drink=(c.drinkOnly || c.includeDrink)?glass(c):undefined;
  const count=c.drinkOnly && c.part!=="refill" && c.refillSeat===undefined?Number(c.drinkTray??guests):1;
  return {meals,drinks:drink?Array<Drink>(count).fill(drink):[]};
}

// Timelines are stable across snapshots and reconnects. The client animates
// locally between the two instants. The server checks that same timeline.
function filled(drink:Drink,seat:number,servedAt:number):ServedDrink{
  const volume=recipeItem(drink.id)?.ml??300;
  const pace=(Math.imul(servedAt,2654435761)+Math.imul(seat,1640531513))>>>0;
  const ms=Math.round((Math.min(400,volume)*1200+120_000)*(.74+.65*pace/4294967296));
  return {...drink,servedAt,emptyAt:servedAt+ms};
}
export function servedDrinks(db:Database,shiftId:string,onlyParty?:string){
  const tables=new Map<string,(ServedDrink|null)[]>();
  // One indexed read for the whole floor. A completed pour that still has
  // a pickup ticket isn't a handoff. The opening round fills the table,
  // then each individual refill replaces only its own seat's glass.
  const rows=db.prepare(`SELECT p.id,p.size,s.context_json,COALESCE(s.completed_at,json_extract(s.context_json,'$.servedAt')) AS completed_at,o.drink_id
    FROM parties p JOIN service_tasks s ON s.party_id=p.id LEFT JOIN party_orders o ON o.party_id=p.id
    WHERE p.service_shift_id=? ${onlyParty?"AND p.id=?":""} AND p.departed_at IS NULL AND p.state<>'walked-out'
      AND (s.state IN ('completed','served-with-food') OR
        (s.state='expired' AND json_extract(s.context_json,'$.partialDelivery')=1)) AND (
        (s.activity_id='server-beverage-discovery' AND
          (s.state='served-with-food' OR json_extract(s.context_json,'$.deliverGlass') IS NOT 1))
        OR (s.activity_id='server-delivery-seat-match' AND
          (json_extract(s.context_json,'$.drinkOnly')=1 OR json_extract(s.context_json,'$.includeDrink')=1)))
    ORDER BY completed_at,s.rowid`).all(shiftId,...(onlyParty?[onlyParty]:[]));
  for(const row of rows){
    const c=JSON.parse(String(row.context_json));
    if(c.spilled || c.practice || c.guestChallenge || row.completed_at==null)continue;
    const drink=glass(c,String(row.drink_id??"water"));
    if(!drink)continue;
    const party=String(row.id),size=Number(row.size),at=Number(row.completed_at);
    const seats=tables.get(party)??Array<ServedDrink|null>(size).fill(null);
    if(c.partialDelivery || c.drinkSeats){
      // Replacing the rest of a round must not top up earlier handoffs.
      const places=c.partialDelivery?c.handedOut.slice(c.drinkOnly?0:Number(c.quantity??1)):c.drinkSeats;
      for(const place of places)if(place>0 && place<=size)seats[place-1]=filled(drink,place-1,at);
    }else if(c.refillSeat!==undefined || c.part==="refill" || c.reorderStage){
      const seat=Number(c.refillSeat??(Number(c.seatPlan?.targets?.[0]??1)-1));
      if(Number.isInteger(seat) && seat>=0 && seat<size)seats[seat]=filled(drink,seat,at);
    }else for(let i=0;i<size;i++)seats[i]=filled(drink,i,at);
    tables.set(party,seats);
  }
  return tables;
}

// The introductory meal serves the whole table in a single challenge.
// Later trays, replacements and extra orders serve only the listed covers.
export function servedCovers(c:Record<string,unknown>,size:number){
  return c.dinnerTray || c.recook || c.reorderStage || (c.board && (c.part==="starter" || c.part==="dessert")) || Number(c.course)>1 ||
    (size>=5 && (c.tomato || c.extra)) ? Number(c.quantity??1) : size;
}

// Rebuild only the physical contents on occupied tables, newest first.
// A stored old bill or the next course being ordered must never replace
// the dish in front of a diner. Never send the original seat plan.
export function servedMeals(db:Database,shiftId:string,onlyParty?:string,partialCounts?:Map<string,number>){
  const tables=new Map<string,(ServedDish|null)[]>();
  const returnedSeats=new Map<string,Set<number>>();
  const rows=db.prepare(`SELECT p.id,p.size,p.unbussed_covers,s.context_json,s.state,
      COALESCE(s.completed_at,json_extract(s.context_json,'$.servedAt')) AS served_at
    FROM parties p JOIN service_tasks s ON s.party_id=p.id
    WHERE p.service_shift_id=? ${onlyParty?"AND p.id=?":""} AND p.departed_at IS NULL
      AND s.activity_id='server-delivery-seat-match' AND (
        (p.unbussed_covers>0 AND (s.state='completed' OR (s.state='expired' AND s.context_json->>'partialDelivery'=1)))
        OR (s.state IN ('open','claimed') AND s.context_json->>'handedOut' IS NOT NULL AND s.context_json->>'drinkOnly' IS NOT 1))
    ORDER BY served_at DESC,s.rowid DESC`).all(shiftId,...(onlyParty?[onlyParty]:[]));
  for(const row of rows){
    const party=String(row.id),size=Number(row.size);
    const seats=tables.get(party)??Array<ServedDish|null>(size).fill(null);
    if(row.state==="open" || row.state==="claimed"){
      // Plates already set down are visible to all observers even when
      // their view omits the active task. Keep costs and clearing deferred
      // until the round completes or the remaining load is discarded.
      const c=JSON.parse(String(row.context_json));
      if(c.guestChallenge || c.practice || c.spilled)continue;
      const {meals}=trayContents(c);
      for(const [i,meal] of meals.entries()){
        const seat=Number(c.handedOut?.[i])-1;
        if(!Number.isInteger(seat) || seat<0 || seat>=size)continue;
        seats[seat]=meal;
        tables.set(party,seats);
        partialCounts?.set(party,(partialCounts.get(party)??0)+1);
      }
      continue;
    }
    let capacity=Math.min(Number(row.unbussed_covers),size)-seats.filter(Boolean).length;
    if(capacity<=0)continue;
    const c=JSON.parse(String(row.context_json));
    if(c.sentBack || c.spilled)tables.set(party,seats);
    if(c.drinkOnly || c.guestChallenge || c.spilled || (c.sentBack && !c.returnedIndices) || c.practice)continue;
    const detail=c.servingDetails as ServingDetails|undefined;
    const recipe=courseDish(c.menuId,c.course,c.tomato);
    const menuId=c.extra??(c.tomato || (recipe && !recipe.protein)?"tomato":c.menuId);
    if(!menuId && !detail)continue;
    const quantity=c.partialDelivery?Number(c.quantity??1):servedCovers(c,size);
    const vacant=returnedSeats.get(party)??new Set<number>();
    for(let i=0;i<quantity && capacity>0;i++){
      if(c.partialDelivery && !c.servedPlaces?.includes(i+1))continue;
      const target=i<Number(c.quantity??1)?Number(c.seatPlan?.targets?.[i])-1:-1;
      const index=target>=0 && target<size?target:seats.findIndex((v,n)=>!v && !vacant.has(n));
      if(index<0 || seats[index] || vacant.has(index))continue;
      if(c.returnedIndices?.includes(c.replacing?.[i]??i+1)){
        vacant.add(index);
        returnedSeats.set(party,vacant);
        continue;
      }
      const side=i===1 && c.secondSide?c.secondSide:c.orderSide??recipe?.side??"";
      const exact=detail || c.board?plate(c,i):undefined;
      seats[index]=exact??{menuId,side:c.extra || menuId==="tomato"?"":side,...measuredFinish(c,i),...(c.omitTomato?{omitTomato:true}:{})};
      capacity--;
    }
    tables.set(party,seats);
  }
  return tables;
}

// One row per active course. A partial double may show a waiting plate but
// never exposes an actionable plating ticket before both pans have finished.
export function servicePass(db:Database,shiftId:string){
  const rows=db.prepare(`SELECT t.id,t.party_id,p.table_label,t.activity_id,t.state,t.completed_at,t.claimed_by_character_id,
    t.context_json FROM service_tasks t JOIN parties p ON p.id=t.party_id
    WHERE t.service_shift_id=? AND p.departed_at IS NULL AND p.state<>'walked-out'
      AND t.activity_id IN ('cook-heat-control','chef-plate-inspection','server-delivery-seat-match')
      AND (t.state IN ('open','claimed','completed') OR
        (t.state='expired' AND json_extract(t.context_json,'$.spilled')=1))
      ORDER BY t.created_at,t.rowid`).all(shiftId);
  type Row={
    taskId:string,partyId:string,table:string,course:number,courses:number,quantity:number,recook:boolean,
    menuId:string,tomato:boolean,omitTomato?:true,servingDetails?:ServingDetails,extra?:string,name:string,cut:string,side:string,drink:string|null,
    stage:"waiting"|"plating"|"ready",claimedByCharacterId:string|null,
    plates:{number:number;ready:boolean;readyAt:number|null;cookMs?:number;holdingClock?:boolean;inPan?:boolean}[]
    meals:ServingDetails[]
  };
  const pending=new Map<string,Row>();
  for(const row of rows){
    const ctx=JSON.parse(String(row.context_json));
    if(ctx.guestChallenge || ctx.drinkOnly)continue;
    const course=Number(ctx.course??1),partyId=String(row.party_id);
    // A partial return is a new, often smaller batch. Never mix plates
    // from the first delivery into the remake or clear both at pickup.
    const recook=ctx.recook===true;
    const key=[partyId,ctx.calledAt??"main",course,recook,ctx.dinnerTray??0].join("/");
    const plating=row.activity_id==="chef-plate-inspection";
    const delivery=row.activity_id==="server-delivery-seat-match";
    if(delivery && (row.state==="completed" || ctx.sentBack || ctx.spilled)){ pending.delete(key);continue; }
    const meal=courseDish(ctx.menuId,course,ctx.tomato);
    if(!meal)continue;
    const extra=courseItem(ctx.extra);
    const selected=recipeItem(extra?.id??(!meal.protein?"tomato":meal.id),ctx.board);
    const item=selected?.original?undefined:selected;
    const quantity=ctx.quantity===2?2:1;
    const order:Row=pending.get(key)??{
      taskId:"",partyId,table:String(row.table_label)+(ctx.requestSeat?" · Seat "+ctx.requestSeat:ctx.dinnerTray?" · "+ctx.dinnerTray+"/"+ctx.dinnerTrays:""),course,courses:Number(ctx.courses??1),quantity,recook,
      menuId:meal.id,tomato:!meal.protein,...(extra?{extra:extra.id}:{}),
      ...(ctx.omitTomato?{omitTomato:true}:{}),...(ctx.servingDetails?{servingDetails:ctx.servingDetails}:{}),
      name:item?.label??extra?.label??(meal.id==="tasting" && ctx.part==="main"?"Onion steak":meal.label),
      cut:item?.label??extra?.label??meal.cut,side:extra || !meal.protein?"":ctx.orderSide??meal.side,
      drink:ctx.includeDrink?recipeItem(ctx.drinkId,ctx.board)?.label??null:null,
      meals:trayContents(ctx).meals,
      stage:"waiting",claimedByCharacterId:null,
      plates:Array.from({length:quantity},(_,i)=>({number:i+1,ready:false,readyAt:null})),
    };
    pending.set(key,order);
    // Cold dishes and desserts never visit a burner. Their clock starts
    // when plated, including time spent waiting for the rest of the course.
    if(extra && plating && row.state==="completed" && row.completed_at!=null){
      order.plates[0]={number:1,ready:true,readyAt:Number(row.completed_at),holdingClock:true};
    }
    if(extra && delivery)order.plates[0]!.ready=true;
    if(delivery && ctx.exchangedBatch){
      for(const plate of order.plates){
        const batch=ctx.exchangedBatch;
        const cooked=batch.plates.find((row:{plate:number})=>row.plate===plate.number);
        plate.readyAt=cooked?.readyAt??batch.platedAt??null;
        plate.cookMs=cooked?.cookMs;
        plate.holdingClock=cooked?.holdingClock??!!batch.platedAt;
      }
    }
    if(plating || delivery){
      if(row.state==="completed")continue;
      order.stage=plating?"plating":"ready";
      order.taskId=String(row.id);
      order.claimedByCharacterId=row.claimed_by_character_id?String(row.claimed_by_character_id):null;
    }else{
      const plate=order.plates[Number(ctx.plate??1)-1];
      if(plate){
        plate.ready=row.state==="completed";
        plate.readyAt=plate.ready && row.completed_at!==null?Number(row.completed_at):null;
        if(ctx.holdingClock){
          plate.holdingClock=true;
          plate.inPan=!!ctx.restingPan;
        }
        if(plate.ready && Number(ctx.originalCookMs)>0)plate.cookMs=Number(ctx.originalCookMs);
        else delete plate.cookMs;
      }
    }
  }
  return [...pending.values()].filter(order=>order.taskId || order.plates.some(p=>p.ready)).map(order=>{
    // A new plating or pickup ticket must never reset a waiting plate's age.
    // Send stable timestamps, not a live timer that invalidates every floor prop.
    const missing=order.plates.filter(p=>!p.ready).map(p=>p.number);
    const times=order.plates.flatMap(p=>p.readyAt===null?[]:[p.readyAt]);
    const plates=order.plates.map(({cookMs,...plate})=>plate.ready
      ? {...plate,lamp:lampCurve(cookMs??recipeTime(order.menuId,order.course,order.tomato).cookMs,!!plate.holdingClock)}
      : plate);
    return {...order,plates,readyCount:order.quantity-missing.length,missing,oldestReadyAt:times.length?Math.min(...times):null};
  });
}
