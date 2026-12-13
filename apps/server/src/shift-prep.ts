import {worldDate} from "./calendar.js";
import {transaction} from "./database.js";
import {ApiError,type Database} from "./types.js";

export const PREP_MS=5*60_000;
type Shift={id:string;restaurant_id:string;state:string;opened_at:number;closes_at:number;service_mode:string};

// Calendar allowance follows the shift's start, even if prep spans midnight.
export function prepState(db:Database,shift:Shift){
  const prep=shift.state==="open" && shift.service_mode==="prep";
  const closedTraining=shift.service_mode==="training";
  const trainingAvailable=prep && shift.closes_at-shift.opened_at===3_600_000 &&
    !db.prepare("SELECT 1 FROM training_months WHERE restaurant_id=? AND period=?")
      .get(shift.restaurant_id,worldDate(shift.opened_at).period);
  return {prepUntil:prep?shift.opened_at+PREP_MS:null,closedTraining,trainingAvailable};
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
