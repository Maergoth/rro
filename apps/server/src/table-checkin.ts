import type {ContentRegistry} from "./content.js";
import {transaction} from "./database.js";
import {near,workStop} from "./floor-work.js";
import {tipRecipient,tipRecipients} from "./server-tips.js";
import {ApiError,type Database,type Snapshot} from "./types.js";
import {checkInPlate,requestAtTable,requestInfo} from "./checkin-requests.js";
import {mealDeadline} from "./meal-delivery.js";
import {restroomTrips} from "./guest-restroom.js";
import {servedDrinks,servedMeals} from "./service-pass.js";
import type {StaffRows} from "./perception.js";

// One visit per seated party, even if the host joined several tables. Use
// the review evidence itself as the durable receipt across reconnects.
const visits=`SELECT p.id,p.table_label,pt.object_id, e.id IS NOT NULL AS checked,
  q.worker,q.kind,q.dish,q.seat,q.credit_cents
  FROM parties p JOIN party_tables pt ON pt.party_id=p.id
  LEFT JOIN review_evidence e ON e.id='table-checkin:'||p.id
  LEFT JOIN checkin_requests q ON q.party_id=p.id AND q.resolved_at IS NULL
  WHERE p.service_shift_id=? AND p.departed_at IS NULL
    AND p.state NOT IN ('waiting','departed','walked-out')
    AND p.service_phase NOT IN ('host-busser-arrival-dialogue','server-contextual-greeting',
      'host-busser-reset-sequence','departed')
    AND NOT EXISTS(SELECT 1 FROM restaurant_reviews WHERE party_id=p.id)`;

type Visit={checkedIn:boolean,recipient:string|undefined,request?:ReturnType<typeof requestInfo>};
const byFrame=new WeakMap<Snapshot,Map<string,Visit>>();

// Respond only on a visit. Do not publish the kitchen ticket, hidden standards
// or another employee's unresolved requests in the regular table snapshot.
export function guestFeedback(db:Database,shift:string,partyId:string,now:number,worker?:string):{
  guestReply?:{partyId:string,seat:number,text:string},checkInRequest?:ReturnType<typeof requestAtTable>
}{
  const party=db.prepare("SELECT size,service_phase,satisfaction FROM parties WHERE id=? AND service_shift_id=? AND party_kind='npc'")
    .get(partyId,shift);
  if(!party)return {};
  const away=new Set(restroomTrips(db,shift,now).filter(v=>v.partyId===partyId).map(v=>v.seat));
  const seats=Array.from({length:Number(party.size)},(_,i)=>i+1).filter(seat=>!away.has(seat-1));
  const first=seats[0];
  if(!first)return {};
  function say(seat:number,text:string,checkInRequest?:ReturnType<typeof requestAtTable>){
    return {guestReply:{partyId,seat,text},...(checkInRequest?{checkInRequest}:{})};
  }
  const plate=checkInPlate(db,shift,partyId,away);
  const request=worker && plate?requestAtTable(db,shift,partyId,worker,undefined,undefined,plate):undefined;
  if(plate && (plate.missed || request)){
    const {seat,finish,c}=plate;
    let problem="I should have ordered something else.";
    if(finish==="overdone")problem="This is overcooked.";
    else if(finish==="underdone")problem="This is too rare for me.";
    else if(c.freshnessLoss || c.lampLoss)problem="My food came out cold.";
    else if(c.mealWaitPenalty)problem="We waited a long time for this.";
    else if(request?.kind==="remake")problem="This doesn't taste quite right.";
    return say(seat,problem+(request?.kind==="remake"?" Could you have them make it again?":
      request?.kind==="credit"?" Could you take it off the check?":""),request);
  }
  const meals=servedMeals(db,shift,partyId).get(partyId);
  const tasks=db.prepare(`SELECT activity_id,context_json,due_at FROM service_tasks WHERE party_id=?
    AND state IN ('open','claimed','dining') ORDER BY due_at`).all(partyId);
  let waiting:number|undefined;
  for(const task of tasks){
    const c=JSON.parse(String(task.context_json));
    if(c.drinkOnly || !["cook-heat-control","chef-plate-inspection","server-delivery-seat-match",
      "cook-knife-prep"].includes(String(task.activity_id)))continue;
    const due=mealDeadline(c);
    if(due===undefined)continue;
    const targets:number[]=c.requestSeat?[c.requestSeat]:(c.seatPlan?.targets??seats);
    const seat=targets.find((s,i)=>seats.includes(s) && !c.servedPlaces?.includes(i+1) &&
      (!meals?.[s-1] || c.reorderStage || c.replacing || c.recook));
    if(!seat)continue;
    if(now>due)return say(seat,c.recook?"Is my replacement nearly ready?":"Where's my food? I've been waiting a while.");
    waiting=seat;
  }
  if(party.service_phase==="server-split-payment")return say(first,"Could we get the check, please?");
  const drinks=servedDrinks(db,shift,partyId).get(partyId);
  const empty=seats.find(s=>Number(drinks?.[s-1]?.emptyAt)<=now);
  if(empty)return say(empty,"Could I get some water? My glass is empty.");
  if(waiting)return say(waiting,"We're just waiting on the kitchen, thanks.");
  const served=seats.find(s=>meals?.[s-1]);
  if(served){
    if(plate?.c.freshnessLoss || plate?.c.lampLoss)return say(plate.seat,"My food could've been hotter.");
    if(plate?.c.mealWaitPenalty)return say(plate.seat,"I'm glad it's here. That took a while.");
    if(Number(party.satisfaction)<60)return say(served,"It's been a bit of a rough meal, honestly.");
    return say(served,plate?.finish==="on-target"?"They cooked this just how I like it.":"Everything tastes good, thanks for asking.");
  }
  if(party.service_phase==="server-seat-order")return say(first,"We're ready to order when you are.");
  const drink=seats.find(s=>drinks?.[s-1]);
  if(drink)return say(drink,"I'm enjoying my drink, thanks.");
  return say(first,"We're doing all right, thanks for asking.");
}

export function labelCheckIns(db:Database,frame:Snapshot,view:Snapshot,worker:string,rows?:StaffRows){
  if(view.shift.state!=="open" || view.shift.serviceMode!=="open")return;
  let live=byFrame.get(frame);
  if(!live){
    live=new Map();
    const recipients=tipRecipients(db,frame);
    for(const row of db.prepare(visits).all(String(frame.shift.id))){
      const id=String(row.id);
      live.set(id,{checkedIn:!!row.checked,recipient:row.checked?String(row.worker):recipients.get(id)?.workerId,
        ...(row.worker?{request:requestInfo(id,row)}:{})});
    }
    byFrame.set(frame,live);
  }
  // Only identical redacted rows for non-recipients can share annotations.
  // The worker owning even one visit receives their own projection.
  const shared=rows?.redacted===view.parties && !Array.from(live.values()).some(v=>v.recipient===worker)?rows:undefined;
  view.parties=shared?.checked??view.parties.map(p=>{
    const visit=live.get(String(p.id));
    return {...p,checkedIn:!!visit?.checkedIn,canCheckIn:!!visit?.recipient && !visit.checkedIn && visit.recipient!==worker,
      ...(visit?.request && visit.recipient===worker?{checkInRequest:visit.request}:{})};
  });
  if(shared)shared.checked=view.parties;
}

export function checkIn(db:Database,registry:ContentRegistry,layout:Record<string,unknown>,
    worker:{service_shift_id:string,character_id:string,position_x:number,position_y:number},partyId:string,at:number){
  const {service_shift_id:shift,character_id:id}=worker;
  return transaction(db,()=>{
    const row=db.prepare(visits+" AND p.id=?").get(shift,partyId);
    if(!row)throw new ApiError(409,"This table is no longer dining.");
    if(row.checked)throw new ApiError(409,"Someone already checked in with this party.");
    const recipient=tipRecipient(db,partyId);
    if(!recipient)throw new ApiError(409,"Wait for the server to greet the table.");
    if(recipient.workerId===id)throw new ApiError(403,"A teammate needs to check in with your table.");
    const tables=[row.object_id,...db.prepare("SELECT object_id FROM party_group_tables WHERE party_id=?")
      .all(partyId).map(t=>t.object_id)];
    if(!tables.some(table=>{
      const spot=workStop(layout,registry,"",{},0,String(table));
      return spot && near(worker,spot,layout);
    }))throw new ApiError(409,"Move closer to the table.");
    const reply=guestFeedback(db,shift,partyId,at,id);
    db.prepare(`INSERT INTO review_evidence(id,service_shift_id,party_id,dimension,delta,fact,created_at)
      VALUES(?,?,?,'service',5,'A teammate checked in during the meal',?)`).run("table-checkin:"+partyId,shift,partyId,at);
    db.prepare("UPDATE parties SET satisfaction=MIN(100,satisfaction+5) WHERE id=?").run(partyId);
    db.prepare("UPDATE host_rotation SET last_visit_at=? WHERE party_id=?").run(at,partyId);
    return {partyId,checkedIn:true,...reply,message:reply.guestReply?
      "Seat "+reply.guestReply.seat+" · "+reply.guestReply.text:"Checked in with the table."};
  });
}
