import {prepareOnce} from "./statements.js";
import type {Database} from "./types.js";

const currentRest=prepareOnce("SELECT remaining FROM rested_xp WHERE character_id=?");
const bankedTraining=prepareOnce("SELECT 1 FROM training_rewards WHERE character_id=? AND shift_id=?");

// Only ordinary ticket XP uses this pool. Skill XP is awarded separately.
// Keep redemptions across reconnects, including a return to an earlier shift.
export const RESTED_XP_LIMIT=1000;
export function restedXp(db:Database,id:string){
  return Number(currentRest(db).get(id)?.remaining??0);
}

export function restedClaimed(db:Database,id:string,shift:string){
  return !!bankedTraining(db).get(id,shift);
}

// Runs inside the transaction that grades the exercise. Banking a full
// pool still uses this shift's refill, so repeat drills can't top it up.
export function rewardTraining(db:Database,id:string,shift:string){
  if(!db.prepare(`INSERT INTO training_rewards(character_id,shift_id) VALUES(?,?)
    ON CONFLICT DO NOTHING`).run(id,shift).changes)return 0;
  const added=RESTED_XP_LIMIT-restedXp(db,id);
  db.prepare(`INSERT INTO rested_xp(character_id,remaining) VALUES(?,?)
    ON CONFLICT(character_id) DO UPDATE SET remaining=excluded.remaining`).run(id,RESTED_XP_LIMIT);
  return added;
}

// Runs inside human task settlement, before applying commute and rivalry bonuses.
export function useRestedXp(db:Database,id:string,base:number){
  const bonus=Math.min(base,restedXp(db,id));
  if(bonus>0)db.prepare("UPDATE rested_xp SET remaining=remaining-? WHERE character_id=?").run(bonus,id);
  return bonus;
}
