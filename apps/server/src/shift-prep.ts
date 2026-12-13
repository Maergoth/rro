import {worldDate} from "./calendar.js";
import {transaction} from "./database.js";
import {ApiError,type Database} from "./types.js";

export const PREP_MS=5*60_000;

// Derive the cutoff from the booking itself. This protects the interval
// between ticks and survives a restart without another timer or cron job.
export function seatingNow(shift:Record<string,unknown>,now=Date.now()){
  const lastSeatingMinutes=Number(shift.last_seating_minutes??0);
  const lastSeatingReached=lastSeatingMinutes>0 && now>=Number(shift.closes_at)-lastSeatingMinutes*60_000;
  return {seatingLimit:lastSeatingReached?0:Number(shift.seating_limit),lastSeatingMinutes,lastSeatingReached};
}

export function changeSeating(db:Database,shift:Record<string,unknown>,payload:Record<string,unknown>,at:number){
  const {limit,lastSeatingMinutes:stop}=payload;
  const current=seatingNow(shift,at);
  if(limit===undefined && stop===undefined || limit!==undefined && limit!==0 && limit!==3 && limit!==8)
    throw new ApiError(400,"Choose open, paced or paused seating.");
  if(stop!==undefined && stop!==0 && stop!==2 && stop!==5)
    throw new ApiError(400,"Stop seating two or five minutes before close, or turn it off.");
  // Clearing the schedule after it fires leaves the doors paused until
  // the lead explicitly reopens them. A manual reopening cancels the cutoff.
  const cap=limit??current.seatingLimit;
  const minutes=stop??(current.lastSeatingReached && cap>0?0:current.lastSeatingMinutes);
  db.prepare("UPDATE service_shifts SET seating_limit=?,last_seating_minutes=?,version=version+1 WHERE id=?")
    .run(cap,minutes,String(shift.id));
  const result=seatingNow({...shift,seating_limit:cap,last_seating_minutes:minutes},at);
  return {...result,scheduled:stop!==undefined};
}
type Shift={id:string;restaurant_id:string;state:string;opened_at:number;closes_at:number;service_mode:string};

// Calendar allowance follows the shift's start, even if prep spans midnight.
export function prepState(db:Database,shift:Shift){
  const prep=shift.state==="open" && shift.service_mode==="prep";
  const closedTraining=shift.service_mode==="training";
  const trainingAvailable=prep && shift.closes_at-shift.opened_at===3_600_000 &&
    !db.prepare("SELECT 1 FROM restaurants WHERE id=? AND is_npc=1").get(shift.restaurant_id) &&
    !db.prepare("SELECT 1 FROM training_months WHERE restaurant_id=? AND period=?")
      .get(shift.restaurant_id,worldDate(shift.opened_at).period);
  const openingQueue=shift.state==="open" && !closedTraining ? db.prepare(`SELECT id,size,arrived_at arrivedAt FROM opening_line
    WHERE shift_id=? AND admitted_at IS NULL AND arrived_at<=? AND admit_at+60000>?
    ORDER BY arrived_at`).all(shift.id,Date.now(),Date.now()):[];
  return {prepUntil:prep?shift.opened_at+PREP_MS:null,closedTraining,trainingAvailable,openingQueue};
}

export function trainingLead(db:Database,shift:string,id:string){
  return !!db.prepare(`SELECT 1 FROM shift_presences p
    JOIN service_shifts s ON s.id=p.service_shift_id JOIN restaurants r ON r.id=s.restaurant_id
    WHERE s.id=? AND p.character_id=? AND p.kind='employee' AND p.left_at IS NULL
      AND r.is_npc=0 AND r.status='active' AND (p.role_id='manager' OR r.owner_character_id=p.character_id)`)
    .get(shift,id);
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
    if(shift.closes_at-shift.opened_at!==3_600_000)
      throw new ApiError(409,"Choose a one-hour shift to close for training.");
    const saved=db.prepare(`INSERT INTO training_months(restaurant_id,period,shift_id,declared_by,declared_at)
      VALUES(?,?,?,?,?) ON CONFLICT DO NOTHING`)
      .run(shift.restaurant_id,worldDate(shift.opened_at).period,shiftId,id,now);
    if(!saved.changes)throw new ApiError(409,"This restaurant already used its training shift this month.");
    db.prepare("UPDATE service_shifts SET service_mode='training', version=version+1 WHERE id=?").run(shiftId);
    return true;
  });
}
