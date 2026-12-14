import type {ContentRegistry} from "./content.js";
import {near} from "./floor-work.js";
import {outOfSoap} from "./sanitation.js";
import {ApiError,type Database} from "./types.js";

// Game pacing. A worker staying on dishes can finish the whole backlog
// before washing. Only a switch to handling a guest order creates a risk.
export const CLEAN_MS=20*60_000, WASH_MS=5_000;
export const illnessComplaint="A guest felt sick after the meal.";
const beverage="server-beverage-discovery",tray="server-delivery-seat-match";
const contact=new Set(["cook-knife-prep","cook-heat-control","chef-plate-inspection",beverage,tray]);

export function clockInHands(db:Database,shift:string,worker:string,at:number){
  db.prepare("INSERT OR IGNORE INTO shift_hygiene(shift_id,worker,clean_at) VALUES(?,?,?)").run(shift,worker,at);
}

// A completed wash is a timestamp. No polling writes, personal countdown
// thread or client-side 'done' message. A late snapshot cannot extend it.
export function hands(db:Database,shift:string,worker:string,at:number){
  const row=db.prepare("SELECT * FROM shift_hygiene WHERE shift_id=? AND worker=?").get(shift,worker);
  const until=Number(row?.washing_until??0);
  const washed=until>0 && at>=until;
  // A prep wash keeps the full clean interval from opening.
  const cleanAt=Math.max(washed?until:0,Number(row?.clean_at??at));
  const reason=(!washed && String(row?.reason??"")) || (at-cleanAt>=CLEAN_MS?"Time since last wash":"");
  return {dirty:!!reason,reason,washingUntil:until>at?until:0};
}

export function interruptWash(db:Database,shift:string,worker:string,at:number){
  db.prepare("UPDATE shift_hygiene SET washing_until=0 WHERE shift_id=? AND worker=? AND washing_until>?")
    .run(shift,worker,at);
}

export function dirtyHands(db:Database,shift:string,worker:string,reason:string,at:number){
  db.prepare(`INSERT INTO shift_hygiene(shift_id,worker,clean_at,reason) VALUES(?,?,?,?)
    ON CONFLICT(shift_id,worker) DO UPDATE SET reason=excluded.reason,washing_until=0`).run(shift,worker,at,reason);
}

export function washHands(db:Database,reg:ContentRegistry,worker:any,layout:any,at:number){
  if(worker.kind!=="employee")throw new ApiError(403,"Staff only.");
  const {character_id:id,service_shift_id:shift}=worker;
  const basin=layout.restroom?.sink;
  const pit=layout.objects.some((o:any)=>{
    if(o.definitionId!=="dish-machine")return false;
    const def=reg.furnitureById.get(o.definitionId);
    const turn=o.rotation%180!==0;
    const w=(turn?def?.height:def?.width)??1,h=(turn?def?.width:def?.height)??1;
    return near(worker,{x:o.x+w/2,y:o.y+h/2,reach:Math.max(w,h)/2+1.85,label:"Dish"},layout);
  });
  if(!pit && !(basin && near(worker,{...basin,reach:2.5,label:"Restroom"},layout)))
    throw new ApiError(409,"Walk to the dish station or restroom sink.");
  const status=hands(db,shift,id,at);
  if(status.washingUntil)return status;
  if(!pit && outOfSoap(db,String(db.prepare("SELECT restaurant_id FROM service_shifts WHERE id=?").get(shift)?.restaurant_id)))
    throw new ApiError(409,"No soap. Refill the dispensers or use the dish station.");
  if(db.prepare(`SELECT 1 FROM service_tasks WHERE service_shift_id=? AND state='claimed' AND claimed_by_character_id=?
    AND (json_extract(context_json,'$.panAt') IS NULL OR json_extract(context_json,'$.panAttended')=1)`).get(shift,id))
    throw new ApiError(409,"Finish or release your ticket first.");
  if(db.prepare("SELECT 1 FROM floor_tools WHERE shift_id=? AND worker=?").get(shift,id))
    throw new ApiError(409,"Return your cleaning tool first.");
  // Preserve the last completed wash if a preventive rinse is interrupted.
  db.prepare(`UPDATE shift_hygiene SET clean_at=MAX(clean_at,washing_until),
    reason=CASE WHEN washing_until>0 THEN '' ELSE reason END,
    washing_until=? WHERE shift_id=? AND worker=?`).run(at+WASH_MS,shift,id);
  return {...status,washingUntil:at+WASH_MS};
}

type Work={party_id?:string;activity_id:string;service_shift_id:string};
function orderKey(task:Work,c:Record<string,unknown>){
  if(c.drinkOnly || task.activity_id===beverage)return "drink";
  return c.reorderStage?"extra-"+String(c.calledAt):"course-"+String(c.course??1)+(c.dinnerTray?"-"+String(c.dinnerTray):"");
}

// Record actual accepted handling, even if a different worker finishes.
// Contacts on one order share a single roll at delivery, regardless of
// the number of cooks, steps, plates or changed assignments.
export function handleFood(db:Database,task:Work,c:Record<string,unknown>,worker:string,at:number){
  if(!task.party_id || c.practice || c.guestChallenge || !contact.has(task.activity_id))return;
  if(hands(db,task.service_shift_id,worker,at).dirty)
    db.prepare("INSERT OR IGNORE INTO exposed_orders(party_id,course) VALUES(?,?)").run(task.party_id,orderKey(task,c));
}

export function servedExposure(db:Database,task:Work,c:Record<string,unknown>,at:number,returned=false){
  if(!task.party_id || c.practice || c.guestChallenge ||
    !(task.activity_id===tray || (task.activity_id===beverage && !c.deliverGlass)))return false;
  const exposed=db.prepare("DELETE FROM exposed_orders WHERE party_id=? AND course=?")
    .run(task.party_id,orderKey(task,c)).changes;
  if(!exposed || returned || Math.random()>=.12)return false;
  const saved=db.prepare(`INSERT OR IGNORE INTO review_evidence
    (id,service_shift_id,party_id,dimension,delta,fact,created_at) VALUES(?,?,?,'food',-24,?,?)`)
    .run("illness-"+task.party_id,task.service_shift_id,task.party_id,illnessComplaint,at);
  if(!saved.changes)return false;
  db.prepare("UPDATE parties SET satisfaction=MAX(0,satisfaction-24) WHERE id=?").run(task.party_id);
  return true;
}
