import {prepareOnce} from "./statements.js";
import {trading} from "./service-bonus.js";
import {worldDate} from "./calendar.js";
import {transaction} from "./database.js";
import {ApiError,type Database} from "./types.js";

export const PREP_MS=5*60_000;
const FINAL_SERVICE_MINUTES=30;

// Derive the cutoff from the booking itself. This protects the interval
// between ticks and survives a restart without another timer or cron job.
export function seatingNow(shift:Record<string,unknown>,now=Date.now()){
  if(shift.manual_close){
    const locked=!!shift.door_locked;
    return {manualClose:true,doorLocked:locked,seatingLimit:locked?0:Number(shift.seating_limit),
      lastSeatingMinutes:0,seatingLeadMinutes:0,lastSeatingReached:locked,seatingLocked:locked};
  }
  // Live bookings run for whole hours. Short rehearsals keep their own pace.
  // The saved 0/2/5 choice adds an optional cushion to the final service.
  const close=Number(shift.closes_at);
  const seatingLeadMinutes=close-Number(shift.opened_at)>=3_600_000 ? FINAL_SERVICE_MINUTES : 0;
  const lastSeatingMinutes=Number(shift.last_seating_minutes??0);
  const lead=seatingLeadMinutes+lastSeatingMinutes;
  const lastSeatingReached=lead>0 && now>=close-lead*60_000;
  const seatingLocked=seatingLeadMinutes>0 && now>=close-seatingLeadMinutes*60_000;
  return {seatingLimit:lastSeatingReached?0:Number(shift.seating_limit),lastSeatingMinutes,seatingLeadMinutes,lastSeatingReached,seatingLocked};
}

export function changeSeating(db:Database,shift:Record<string,unknown>,payload:Record<string,unknown>,at:number){
  const {limit,lastSeatingMinutes:stop}=payload;
  const current=seatingNow(shift,at);
  if(shift.manual_close && stop)throw new ApiError(409,"Lock the door when you want to stop new arrivals.");
  if(limit===undefined && stop===undefined || limit!==undefined && limit!==0 && limit!==3 && limit!==8)
    throw new ApiError(400,"Choose open, paced or paused seating.");
  if(stop!==undefined && stop!==0 && stop!==2 && stop!==5)
    throw new ApiError(400,"Use the standard last seating or stop two or five minutes earlier.");
  if(current.seatingLocked)throw new ApiError(409,"Last seating has passed. Finish the tables already here.");
  // Clearing the schedule after it fires leaves the doors paused until
  // the lead explicitly reopens them. Only the optional cushion can be cancelled.
  const cap=limit??current.seatingLimit;
  const minutes=stop??(current.lastSeatingReached && cap>0?0:current.lastSeatingMinutes);
  db.prepare("UPDATE service_shifts SET seating_limit=?,last_seating_minutes=?,version=version+1 WHERE id=?")
    .run(cap,minutes,String(shift.id));
  const result=seatingNow({...shift,seating_limit:cap,last_seating_minutes:minutes},at);
  return {...result,scheduled:stop!==undefined};
}
type Shift={id:string;restaurant_id:string;state:string;opened_at:number;closes_at:number;service_mode:string;manual_close?:number;door_locked?:number};

// Calendar allowance follows the shift's start, even if prep spans midnight.
export function prepState(db:Database,shift:Shift){
  const prep=shift.state==="open" && shift.service_mode==="prep";
  const closedTraining=shift.service_mode==="training";
  const trainingAvailable=prep && (!!shift.manual_close || shift.closes_at-shift.opened_at===3_600_000) &&
    !db.prepare("SELECT 1 FROM restaurants WHERE id=? AND is_npc=1").get(shift.restaurant_id) &&
    !db.prepare("SELECT 1 FROM training_months WHERE restaurant_id=? AND period=?")
      .get(shift.restaurant_id,worldDate(shift.opened_at).period);
  const openingQueue=shift.state==="open" && !closedTraining && !shift.door_locked ? db.prepare(`SELECT id,size,arrived_at arrivedAt FROM opening_line
    WHERE shift_id=? AND admitted_at IS NULL AND arrived_at<=? AND admit_at+60000>?
    ORDER BY arrived_at`).all(shift.id,Date.now(),Date.now()):[];
  return {prepUntil:prep?shift.opened_at+PREP_MS:null,closedTraining,trainingAvailable,openingQueue};
}

const trainingAccess=prepareOnce(`SELECT 1 FROM shift_presences p
    JOIN service_shifts s ON s.id=p.service_shift_id JOIN restaurants r ON r.id=s.restaurant_id
    WHERE s.id=? AND p.character_id=? AND p.kind='employee' AND p.left_at IS NULL
      AND r.is_npc=0 AND r.status='active' AND (p.role_id='manager' OR r.owner_character_id=p.character_id)`);
const closeAccess=prepareOnce(`SELECT 1 FROM shift_presences p
    JOIN service_shifts s ON p.service_shift_id=s.id JOIN restaurants r ON s.restaurant_id=r.id
    WHERE s.id=? AND p.character_id=? AND s.state='open' AND s.manual_close=1
    AND p.left_at IS NULL AND p.kind='employee' AND
    (r.is_npc=1 OR p.character_id=r.owner_character_id OR p.role_id='manager' OR NOT EXISTS(
      SELECT 1 FROM shift_presences other WHERE other.service_shift_id=s.id AND other.kind='employee'
        AND other.left_at IS NULL AND (other.role_id='manager' OR other.character_id=r.owner_character_id)))`);

export function trainingLead(db:Database,shift:string,id:string){
  return !!trainingAccess(db).get(shift,id);
}

// Authority follows the titleholder even when working a floor job. With
// no attending lead the remaining staff must be able to close the house.
export function canCloseStore(db:Database,shift:string,worker:string){
  return !!closeAccess(db).get(shift,worker);
}

export function storeDoor(db:Database,shift:string,locked:unknown){
  if(typeof locked!=="boolean")throw new ApiError(400,"Choose lock or unlock.");
  transaction(db,()=>{
    db.prepare(`UPDATE service_shifts SET door_locked=?,version=version+1,
      seating_limit=CASE WHEN ?=0 AND seating_limit=0 THEN 8 ELSE seating_limit END WHERE id=?`)
      .run(Number(locked),Number(locked),shift);
    trading(db,shift,!locked);
    // People waiting outside never acquired a seat or spent regional
    // demand. Send them on their way instead of admitting a burst on unlock.
    if(locked)db.prepare("DELETE FROM opening_line WHERE shift_id=? AND admitted_at IS NULL").run(shift);
  });
  return {doorLocked:locked};
}

// The door and the monthly allowance change together. No client timestamps.
export function declareTraining(db:Database,shiftId:string,id:string){
  return transaction(db,()=>{
    const shift=db.prepare("SELECT * FROM service_shifts WHERE id=?").get(shiftId) as Shift|undefined;
    if(!shift || !trainingLead(db,shiftId,id))
      throw new ApiError(403,"Only the owner or a manager on duty can close for training.");
    const now=Date.now();
    if(shift.state!=="open" || now<shift.opened_at || now>=shift.closes_at)
      throw new ApiError(409,"This shift is no longer available.");
    if(shift.service_mode==="training")return false; // Same declaration, even after a reconnect.
    if(shift.service_mode!=="prep" || now>=shift.opened_at+PREP_MS)
      throw new ApiError(409,"Choose training during the first five minutes, before guests arrive.");
    if(!shift.manual_close && shift.closes_at-shift.opened_at!==3_600_000)
      throw new ApiError(409,"Choose a one-hour shift to close for training.");
    const saved=db.prepare(`INSERT INTO training_months(restaurant_id,period,shift_id,declared_by,declared_at)
      VALUES(?,?,?,?,?) ON CONFLICT DO NOTHING`)
      .run(shift.restaurant_id,worldDate(shift.opened_at).period,shiftId,id,now);
    if(!saved.changes)throw new ApiError(409,"This restaurant already used its training shift this month.");
    db.prepare(`UPDATE service_shifts SET service_mode='training', manual_close=0, door_locked=0,
      closes_at=opened_at+3600000,version=version+1 WHERE id=?`).run(shiftId);
    return true;
  });
}
