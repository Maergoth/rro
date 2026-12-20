import {prepareOnce} from "./statements.js";
import {newId,transaction} from "./database.js";
import {deliverySeating} from "./kitchen-tickets.js";
import {recipeItem} from "./menu-board.js";
import {clearHeld} from "./held-mains.js";
import {finishWork} from "./cleanup.js";
import {plateSettings,queuePiece} from "./dishware.js";
import {recordPartial} from "./tray-discard.js";
import {addWaste} from "./trash-cans.js";
import {creditRefusedOrder,refreshPayment} from "./pos-checks.js";
import type {Database} from "./types.js";

export const ITEM_WAIT_MS=30*60_000;
const pour="server-beverage-discovery",deliver="server-delivery-seat-match";
const isDrink=(r:Row,c:Context)=>r.activity_id===pour || r.activity_id==="server-contextual-greeting" ||
  c.part==="refill" || !!c.drinkOnly;
type Row={
  id:string;party_id:string;service_shift_id:string;activity_id:string;state:string;phase_index:number;
  size:number;party_kind:string;special_guest:string;guest_voice:string;claimed_by_character_id:string|null;
  context_json:string;created_at:number;start:number;cover:number;
};
type Context=Record<string,any>;
type Hooks={
  pan:(shift:string,worker:string,id:string)=>void;
  release:(shift:string,id:string)=>void;
  resume:(row:Row,c:Context)=>void;
};

// Keep the other guests' ordinary satisfaction intact. Each refused seat
// contributes zero even if the party earns more praise later in the visit.
export function refundNotes(db:Database,shift:string){
  const result=new Map<string,{seats:Set<number>,notes:string[]}>();
  for(const r of db.prepare(`SELECT f.party_id,f.seat,f.label FROM order_refusals f
    JOIN parties p ON p.id=f.party_id WHERE p.service_shift_id=? AND p.departed_at IS NULL
    ORDER BY f.refused_at,f.rowid`).all(shift)){
    const party=String(r.party_id);
    const group=result.get(party)??{seats:new Set<number>(),notes:[] as string[]};
    group.seats.add(Number(r.seat));
    group.notes.push("Seat "+r.seat+" refused "+r.label+" after 30 min · Refunded");
    result.set(party,group);
  }
  return result;
}

// The base meal is billed per cover. Supplements are posted at the grill
// or bar, while an unserved cold extra has never been added to the bill.
// Reverse only a posted line and leave its ingredient cost in the ledger.
function refund(db:Database,row:Row,c:Context,i:number,drink:boolean,missing:number){
  const main=!drink && !c.extra && !c.tomato && !["starter","dessert"].includes(c.part) && (!c.reorderStage || c.requestSeat);
  if(!drink && !main && !c.tomato && !c.reorderStage)return 0;
  const plate=c.replacing?.[i]??i+1;
  const charge=db.prepare(`SELECT id,json_extract(context_json,'$.orderCents') cents,
      json_array_length(context_json,'$.drinkSeats') AS glasses FROM service_tasks
    WHERE party_id=? AND state='completed' AND json_extract(context_json,'$.servedOrder')=1
      AND activity_id=? AND coalesce(json_extract(context_json,'$.recook'),0)=0
      AND (? OR (coalesce(json_extract(context_json,'$.plate'),1)=?
        AND json_extract(context_json,'$.dinnerTray') IS ? AND json_extract(context_json,'$.calledAt') IS ?
        AND coalesce(json_extract(context_json,'$.course'),1)=?))
      AND (?=0 OR json_extract(context_json,'$.drinkOrderedAt')=?)
      AND (? IS NULL OR json_extract(context_json,'$.refillSeat')=?)
      AND (? IS NULL OR (json_extract(context_json,'$.openingRound')=1
        AND ? IN (SELECT value FROM json_each(context_json,'$.drinkSeats'))))
    ORDER BY rowid DESC LIMIT 1`).get(row.party_id,drink?pour:"cook-heat-control",Number(drink),plate,
      c.sourceDinnerTray??c.dinnerTray??null,c.requestSeat?null:c.calledAt??null,c.course??1,Number(drink),row.start,
      c.refillSeat??null,c.refillSeat??null,c.openingRound?1:null,c.drinkSeats?.[0]??null);
  if(charge){
    // A discarded partial round is reissued only for the missing glasses.
    // The bar charged for the original full round, not just the new tray.
    const count=c.openingRound?Number(charge.glasses):c.part==="refill" || c.refillSeat!=null || c.mealHandoff?1:row.size;
    const amount=drink?Math.round(Number(charge.cents)*Math.min(1,missing/count)):Number(charge.cents);
    db.prepare(`UPDATE service_tasks SET context_json=json_set(context_json,'$.servedOrder',?,
      '$.orderCents',?,'$.menuSupplyCents',coalesce(json_extract(context_json,'$.menuSupplyCents'),?))
      WHERE id=?`).run(Number(Number(charge.cents)>amount),Number(charge.cents)-amount,.8*Number(charge.cents),charge.id!);
  }
  // A paid visitor's own main is already removed from the cover count
  // by diningHandoff when it returns their real wallet payment.
  return main && !(row.party_kind==="player" && Number(c.dinnerTray??1)===1)?row.cover:0;
}

// An additional order has its own debit, separate from the dining menu.
// Its original call is the receipt, even when the kitchen has fired it again.
function refundCall(db:Database,row:Row,c:Context,now:number){
  const debit=db.prepare(`SELECT l.* FROM ledger_entries l JOIN service_tasks t ON t.id=l.reference_id
    WHERE t.party_id=? AND t.activity_id='server-seat-order' AND l.category='guest-reorder'
      AND json_extract(t.context_json,'$.calledAt')=? AND NOT EXISTS (
        SELECT 1 FROM ledger_entries r WHERE r.reference_id=l.reference_id AND r.category='meal-refund')
    ORDER BY t.rowid LIMIT 1`).get(row.party_id,c.calledAt);
  if(!debit)return;
  const amount=-Number(debit.amount_cents);
  db.prepare("UPDATE characters SET cash_cents=cash_cents+? WHERE id=?").run(amount,debit.character_id!);
  db.prepare(`INSERT INTO ledger_entries(id,restaurant_id,character_id,category,amount_cents,reference_type,reference_id,created_at)
    VALUES(?,?,?,'meal-refund',?,'service-task',?,?)`).run(newId("ledger"),debit.restaurant_id!,debit.character_id!,amount,debit.reference_id!,now);
}

// Drink Forgiveness bundles one glass with a later meal. The two items
// keep separate clocks even after the runner has picked up that tray.
function detachDeferredGlass(db:Database,party:string){
  const tray=db.prepare(`SELECT id,context_json FROM service_tasks WHERE party_id=?
    AND state IN ('open','claimed') AND activity_id='server-delivery-seat-match'
    AND json_extract(context_json,'$.includeDrink')=1`).get(party);
  if(tray){
    const load=JSON.parse(String(tray.context_json));
    const plates=Number(load.quantity??1);
    if(load.handedOut?.[plates])return {served:true};
    const seat=load.seatPlan?.targets?.[plates];
    if(load.seatPlan)load.seatPlan.targets=load.seatPlan.targets.slice(0,plates);
    if(load.handedOut)load.handedOut=load.handedOut.slice(0,plates);
    delete load.includeDrink;
    delete load.orderCents;
    delete load.menuSupplyCents;
    db.prepare("UPDATE service_tasks SET context_json=? WHERE id=?").run(JSON.stringify(load),tray.id!);
    return {served:false,seat};
  }
  return {served:false};
}

function refuse(db:Database,rows:Row[],now:number,hooks:Hooks){
  // One round can have a pour request and a separately claimed tray.
  // Two pans for the same ticket are also a single delivery obligation.
  const round=rows.find(t=>t.activity_id===pour && JSON.parse(t.context_json).barRound);
  const row=round??rows.find(t=>t.activity_id===deliver)??rows[0]!;
  const {service_shift_id:shift,party_id:party}=row;
  const c:Context=JSON.parse(row.context_json);
  const drink=isDrink(row,c);
  if(round){
    // A round may span several trips. Never refund a glass already handed over.
    for(const tray of rows.filter(t=>t.activity_id===deliver)){
      if(!JSON.parse(tray.context_json).handedOut?.some(Boolean))continue;
      const partial=recordPartial(db,tray,now);
      db.prepare(`UPDATE bar_glasses SET status='served',served_at=?,slot=NULL
        WHERE tray=? AND status='carried' AND seat NOT IN (SELECT value FROM json_each(?))`)
        .run(now,tray.id,JSON.stringify(partial.glasses));
    }
    const remaining=db.prepare(`UPDATE bar_glasses SET status='void',slot=NULL
        WHERE source=? AND status NOT IN ('served','void') RETURNING seat,recipe,tray`).all(round.id);
    c.drinkSeats=remaining.map(g=>Number(g.seat));
    if(remaining[0])c.item=JSON.parse(String(remaining[0].recipe)).id;
    for(const glass of remaining)if(glass.tray)queuePiece(db,shift,"light",row.start);
    const waste=remaining.filter(g=>g.tray).length;
    if(waste){
      addWaste(db,shift,waste);
      db.prepare("UPDATE shift_cleanup SET dishes=dishes+?,trash=trash+? WHERE shift_id=?").run(waste,waste,shift);
    }
  }
  if(row.state==="deferred"){
    const glass=detachDeferredGlass(db,party);
    if(glass.served)return;
    if(glass.seat)c.drinkSeats=[glass.seat];
    db.prepare("UPDATE drink_orders SET served=1 WHERE party_id=?").run(party);
    db.prepare(`UPDATE service_tasks SET context_json=json_remove(context_json,'$.includeDrink')
      WHERE party_id=? AND state IN ('open','claimed') AND json_extract(context_json,'$.includeDrink')=1`).run(party);
  }
  const plan=deliverySeating(c,row.guest_voice,party,row.size);
  const seats:number[]=drink
    ? c.drinkSeats??(c.refillSeat!=null?[Number(c.refillSeat)+1]:c.part==="refill"?[plan.targets[0]]:
      Array.from({length:row.size},(_,i)=>i+1))
    : Array.from({length:Number(c.quantity??1)},(_,i)=>c.requestSeat??c.returnSeats?.[i]??plan.targets[i]??i+1);
  const partial=c.handedOut?.some(Boolean)?recordPartial(db,row,now):null;
  const missing=seats.map((seat,i)=>({seat,i})).filter(({i,seat})=>drink && partial
    ?partial.glasses.includes(seat):!c.handedOut?.[i]);
  const label=recipeItem(drink?c.item??c.drinkId:c.extra??c.item??(c.tomato?"tomato":c.menuId),c.board)?.label
    ??(drink?"a drink":"a plate");
  if(missing.length && row.party_kind==="player" && c.reorderStage && !c.requestSeat)refundCall(db,row,c,now);
  if(missing.length && !c.barExtra)creditRefusedOrder(db,party,c,drink,missing.map(m=>m.seat));
  for(const [j,{seat,i}] of missing.entries()){
    const credit=c.barExtra || (drink && j>0)?0:refund(db,row,c,i,drink,missing.length);
    db.prepare(`INSERT INTO order_refusals(party_id,task_id,item_index,seat,label,ordered_at,refused_at,credit_cents)
      VALUES (?,?,?,?,?,?,?,?)`).run(party,row.id,i,seat,label,row.start,now,credit);
  }
  if(!drink)clearHeld(db,shift,now,party,c);
  if(row.special_guest!=="friend" && missing.length && (row.activity_id===deliver || row.state==="completed")){
    const n=missing.length;
    if(!drink)plateSettings(db,shift,party,{...c,servedPlaces:missing.map(m=>m.i+1)},seats.length,row.created_at,true);
    else for(const _ of missing)queuePiece(db,shift,"light",row.created_at);
    db.prepare("UPDATE shift_cleanup SET dishes=dishes+?,trash=trash+? WHERE shift_id=?").run(n,n,shift);
    addWaste(db,shift,n);
  }
  for(const r of rows){
    const task=JSON.parse(r.context_json);
    if(r.activity_id==="cook-heat-control" && (task.panAt!=null || task.proteinUsed!=null || r.phase_index>0)){
      if(r.claimed_by_character_id)hooks.pan(shift,r.claimed_by_character_id,r.id);
      if(row.special_guest!=="friend")finishWork(db,shift,"cook-heat-control",null,0,undefined,1,r.id,now);
    }
    db.prepare(`UPDATE service_tasks SET state='expired',claimed_by_character_id=NULL,updated_at=?,
      context_json=json_set(json_remove(context_json,'$.waitingForPair','$.panAt','$.burner',
        '$.burnerObjectId','$.panAttended','$.npcPan','$.npcSlot','$.drinkCarried'),'$.refused',1)
      WHERE id=?`).run(now,r.id);
    hooks.release(shift,r.id);
  }
  refreshPayment(db,party);
  if(row.state!=="deferred")hooks.resume(row,{...c,drinkOnly:drink,deliverGlass:false,refused:true,droppedWithoutReplacement:true});
}

const overdueItems=prepareOnce(`SELECT t.*,p.size,p.party_kind,p.special_guest,o.guest_voice,
    1700+11*r.demand+coalesce(o.price_delta,0) cover,
    coalesce(json_extract(t.context_json,'$.originalOrderedAt'),json_extract(t.context_json,'$.drinkOrderedAt'),
      json_extract(t.context_json,'$.calledAt'),json_extract(t.context_json,'$.orderedAt'),t.created_at) start
    FROM service_tasks t INDEXED BY active_item_clocks JOIN parties p ON p.id=t.party_id
      JOIN service_shifts s ON s.id=t.service_shift_id JOIN restaurants h ON h.id=s.restaurant_id
      JOIN regions r ON r.id=h.region_id LEFT JOIN party_orders o ON o.party_id=p.id
    WHERE t.party_id IS NOT NULL AND (t.state IN ('open','claimed','deferred') OR
      (t.state='completed' AND json_extract(t.context_json,'$.waitingForPair')=1))
      AND start<=? AND s.state='open' AND s.service_mode='open' AND p.departed_at IS NULL
      AND p.state NOT IN ('departed','walked-out') AND (? IS NULL OR t.service_shift_id=?)
      AND t.activity_id IN ('cook-knife-prep','cook-heat-control','chef-plate-inspection',
        'server-delivery-seat-match','server-beverage-discovery','server-seat-order','server-contextual-greeting')
    ORDER BY start,t.rowid`);

// Indexed by the original order clock. An item can outlive many task ids,
// pan operators, and remakes. Never restart its wait at pickup or plating.
export function expireItems(db:Database,now:number,onlyShift:string|undefined,hooks:Hooks){
  const due=overdueItems(db).all(now-ITEM_WAIT_MS,onlyShift??null,onlyShift??null) as unknown as Row[];
  if(!due.length)return;
  const groups=new Map<string,Row[]>();
  for(const r of due){
    const c=JSON.parse(r.context_json);
    const drink=isDrink(r,c);
    if(c.guestChallenge || c.practice ||
      (r.activity_id!==pour && !c.drinkOnly && c.orderedAt==null && c.calledAt==null))continue;
    const key=JSON.stringify(drink?[r.party_id,r.start,"drink",c.roundId??r.id]:
      [r.party_id,r.start,c.extra??"meal",c.dinnerTray,c.calledAt,c.course]);
    const group=groups.get(key)??[];
    group.push(r);
    groups.set(key,group);
  }
  if(groups.size)transaction(db,()=>{
    for(const rows of groups.values())refuse(db,rows,now,hooks);
  });
}
