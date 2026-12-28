import {plateSettings,queuePiece} from "./dishware.js";
import {dirtyHands,servedExposure} from "./hygiene.js";
import {addWaste} from "./trash-cans.js";
import {ApiError,type Database} from "./types.js";

type Delivery={
  id:string;service_shift_id:string;party_id:string|null;activity_id:string;
  context_json:string;created_at:number;
};

// A tray may disappear between handoffs, either at a can or when an order
// times out. Settle only the physical items that have already left it.
export function recordPartial(db:Database,task:Delivery,at:number){
  const {party_id:party,service_shift_id:shift}=task;
  const c=JSON.parse(task.context_json);
  const count=c.drinkOnly?0:Number(c.quantity??1);
  const drinks=c.drinkOnly?Number(c.drinkTray??1):Number(!!c.includeDrink);
  const given:number[]=party?c.handedOut??[]:[];
  const places:number[]=[],plates:number[]=[],glasses:number[]=[];
  for(let i=0;i<count;i++){
    if(given[i])places.push(i+1);
    else plates.push(c.replacing?.[i]??i+1);
  }
  // A server may take the last glass first. For interchangeable drinks,
  // the remaining seats are determined by the guests, not the tray slots.
  const received=given.slice(count);
  for(let i=0;i<drinks;i++){
    if(received[i])places.push(count+i+1);
    const seat=c.drinkSeats?.[i]??c.seatPlan?.targets?.[count+i]??i+1;
    if(!received.includes(seat))glasses.push(seat);
  }
  // Correct wrong-seat handoffs as in the completed serving activity.
  for(let i=0;i<received.length;i++){
    if(received[i] && !c.seatPlan?.targets?.slice(count).includes(received[i]) && glasses.length)
      given[count+i]=glasses.shift()!;
  }
  if(party && places.length && db.prepare(`UPDATE service_tasks SET context_json=json_set(context_json,
      '$.partialDelivery',1,'$.servedAt',?,'$.servedPlaces',json(?),'$.handedOut',json(?))
      WHERE id=? AND json_extract(context_json,'$.partialDelivery') IS NOT 1`)
    .run(at,JSON.stringify(places),JSON.stringify(given),task.id).changes){
    servedExposure(db,{...task,party_id:party},c);
    if(count>plates.length){
      db.prepare("UPDATE parties SET unbussed_covers=unbussed_covers+? WHERE id=?").run(count-plates.length,party);
      plateSettings(db,shift,party,{...c,partialDelivery:true,servedPlaces:places},count,task.created_at,false,[],task.id);
    }
  }
  return {plates,glasses,served:places.length};
}

// The caller checks the physical can and schedules any replacement work
// in this same transaction. No scoring, sales or XP for discarded items.
export function discardTray(db:Database,shift:string,worker:string,id:string,can:Parameters<typeof addWaste>[3],at:number){
  const task=db.prepare(`SELECT * FROM service_tasks WHERE service_shift_id=? AND claimed_by_character_id=? AND id=?
    AND state='claimed' AND activity_id='server-delivery-seat-match'
    AND (phase_index>0 OR json_extract(context_json,'$.drinkCarried')=1)
    AND json_extract(context_json,'$.practice') IS NOT 1 AND json_extract(context_json,'$.guestChallenge') IS NOT 1`)
    .get(shift,worker,id) as Delivery|undefined;
  if(!task)throw new ApiError(409,"Pick up a tray first.");
  const c=JSON.parse(task.context_json),party=task.party_id;
  const {plates,glasses,served}=recordPartial(db,task,at);
  const discarded=plates.length+glasses.length;
  if(!discarded)throw new ApiError(409,"The tray is already empty.");
  db.prepare(`UPDATE service_tasks SET state='expired',claimed_by_character_id=NULL,updated_at=?,
    context_json=json_set(context_json,'$.discarded',1,'$.drinkCarried',0) WHERE id=?`).run(at,id);
  if(party && !served)servedExposure(db,{...task,party_id:party},c,true);
  if(party && plates.length){
    const places=plates.map(n=>c.replacing?c.replacing.indexOf(n)+1:n);
    plateSettings(db,shift,party,{...c,includeDrink:false,partialDelivery:true,servedPlaces:places},
      Number(c.quantity??1),task.created_at,true);
  }
  for(const _ of glasses)queuePiece(db,shift,"light",task.created_at);
  db.prepare("UPDATE shift_cleanup SET dishes=dishes+?,trash=trash+? WHERE shift_id=?").run(discarded,discarded,shift);
  addWaste(db,shift,discarded,can);
  if(can)dirtyHands(db,shift,worker,"Trash",at);
  if(c.freePour && c.pourId){
    // The real request remains open until the last glass is delivered.
    // Discard only the uncredited pour and shrink its reservation.
    db.prepare("UPDATE service_tasks SET state='expired',updated_at=? WHERE id=? AND service_shift_id=? AND state='poured'")
      .run(at,c.pourId,shift);
    if(party && served)db.prepare(`UPDATE service_tasks SET context_json=json_set(context_json,'$.drinkSeats',json(?))
      WHERE id=? AND party_id=? AND service_shift_id=? AND state='open'`).run(JSON.stringify(glasses),c.roundId,party,shift);
  }
  return {task,c,plates,glasses,discarded};
}
