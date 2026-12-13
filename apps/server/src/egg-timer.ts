import {timerSource} from "./burners.js";
import {transaction} from "./database.js";
import {ApiError,type Database} from "./types.js";
import type {ContentRegistry} from "./content.js";

const GRIP_TIMEOUT=30_000;

export function kitchenTimer(db:Database,shift:string,at:number){
  return db.prepare(`SELECT c.name,t.character_id AS worker,t.grip,t.started_at AS windingAt,t.due_at AS dueAt
    FROM egg_timers t JOIN characters c ON c.id=t.character_id
    WHERE shift_id=? AND (t.due_at>? OR (t.due_at IS NULL AND t.started_at>?))`)
    .get(shift,at-5000,at-GRIP_TIMEOUT)??null;
}

// One physical dial per crew. Ordering uses the same accepted click clock as
// ticket claims. A stale mouse-up must never change a coworker's countdown.
export function adjustTimer(db:Database,reg:ContentRegistry,shift:string,id:string,
  action:string,payload:Record<string,unknown>,at:number){
  return transaction(db,()=>{
    const employee=db.prepare(`SELECT s.restaurant_id,p.role_id,r.owner_character_id
      FROM shift_presences p JOIN service_shifts s ON s.id=p.service_shift_id
      JOIN restaurants r ON r.id=s.restaurant_id
      WHERE s.id=? AND p.character_id=? AND p.kind='employee' AND p.left_at IS NULL
        AND s.state='open' AND s.opened_at<=? AND s.closes_at>?`).get(shift,id,at,at);
    if(!employee)throw new ApiError(403,"Clock in to use the kitchen timer.");
    if(!timerSource(db,reg,String(employee.restaurant_id)))
      throw new ApiError(409,"This kitchen needs an egg timer.");
    const timer=kitchenTimer(db,shift,at);
    const grip=payload.grip;
    if(typeof grip!=="string" || !grip || grip.length>80)throw new ApiError(400,"Choose the current timer.");
    if(action==="timer.wind"){
      if(timer && (timer.dueAt==null || Number(timer.dueAt)>at))
        throw new ApiError(409,"The shared timer is in use.");
      db.prepare(`INSERT INTO egg_timers(shift_id,character_id,grip,started_at) VALUES(?,?,?,?)
        ON CONFLICT(shift_id) DO UPDATE SET character_id=excluded.character_id,
        grip=excluded.grip,started_at=excluded.started_at,due_at=NULL`).run(shift,id,grip,at);
    }else{
      if(!timer || timer.grip!==grip)throw new ApiError(409,"The timer changed.");
      if(action==="timer.clear"){
        if(timer.worker!==id && employee.role_id!=="manager" && employee.owner_character_id!==id)
          throw new ApiError(403,"Only the setter, manager or owner can clear this timer.");
        db.prepare("DELETE FROM egg_timers WHERE shift_id=?").run(shift);
      }else{
        if(timer.worker!==id || timer.dueAt!=null)throw new ApiError(409,"The timer is in use.");
        if(at-Number(timer.windingAt)<2000)throw new ApiError(409,"Wind for at least two seconds.");
        if(!Number.isInteger(payload.seconds) || Number(payload.seconds)<1 || Number(payload.seconds)>3600)
          throw new ApiError(400,"Set a timer between one second and one hour.");
        db.prepare("UPDATE egg_timers SET due_at=? WHERE shift_id=?").run(at+1000*Number(payload.seconds),shift);
      }
    }
    db.prepare("UPDATE service_shifts SET version=version+1 WHERE id=?").run(shift);
    return {eggTimer:kitchenTimer(db,shift,at)};
  });
}
