import type {ContentRegistry} from "./content.js";
import {transaction} from "./database.js";
import {near,workStop} from "./floor-work.js";
import {tipRecipient,tipRecipients} from "./server-tips.js";
import {ApiError,type Database,type Snapshot} from "./types.js";
import {requestAtTable,requestInfo} from "./checkin-requests.js";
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
    const request=requestAtTable(db,shift,partyId,id);
    db.prepare(`INSERT INTO review_evidence(id,service_shift_id,party_id,dimension,delta,fact,created_at)
      VALUES(?,?,?,'service',5,'A teammate checked in during the meal',?)`).run("table-checkin:"+partyId,shift,partyId,at);
    db.prepare("UPDATE parties SET satisfaction=MIN(100,satisfaction+5) WHERE id=?").run(partyId);
    db.prepare("UPDATE host_rotation SET last_visit_at=? WHERE party_id=?").run(at,partyId);
    return request?{partyId,checkedIn:true,checkInRequest:request}:{partyId,checkedIn:true,message:"Guests appreciated the check-in."};
  });
}
