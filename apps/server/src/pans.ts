import { ApiError, type Database } from "./types.js";
import { visualChallenge, type Challenge } from "./visual-tasks.js";

// One rate per recipe, unchanged when the cook steps away. The grill artwork
// and judgeStep both use the same 0–5000 browning scale as the practice game.
const NORMAL_SCALE = 8;
const OVERDONE_WINDOW = 300;
const BURNERS = [1, 2, 3, 4];
export type PanFailure = "Burnt" | "Time expired" | "Abandoned";
export type PanSample = {taskId:string, phase:number, label:string, message:string};
export type PanNotice = {taskId:string, phase:number, at:number, outcome:PanFailure, message:string};

function burnLevel(challenge:Challenge) {
  return challenge.target + challenge.tolerance + OVERDONE_WINDOW;
}

export function panScale(challenge:Challenge) {
  return challenge.timeLimitMs
    ? Math.min(NORMAL_SCALE, challenge.timeLimitMs / burnLevel(challenge))
    : NORMAL_SCALE;
}

export function panHeat(challenge:Challenge, started:number, now:number) {
  return Math.max(0, Math.min(5000, Math.floor((now-started)/panScale(challenge))));
}

// Deadlines start at claim. Waiting to put food on the stove never extends
// a paid order or rival challenge, even if the client disconnects.
export function panFailure(challenge:Challenge, started:number, claimed:number, now:number): PanFailure | null {
  if (challenge.timeLimitMs && now - claimed > challenge.timeLimitMs) return "Time expired";
  return panHeat(challenge, started, now) >= burnLevel(challenge) ? "Burnt" : null;
}

export function panReading(challenge:Challenge, started:number, now:number, manual:boolean) {
  const rank = challenge.senseRank ?? 0;
  if (!manual && (challenge.senseRoll ?? 100) >= [0,45,75,100][rank]!) return "";
  const left = challenge.target - panHeat(challenge, started, now);
  if (left < -challenge.tolerance) return "Overdone";
  if (left <= challenge.tolerance) return "Ready to turn";
  if (left <= challenge.tolerance + (manual ? 400 : 125*rank)) return "Almost ready";
  return manual ? "Still pale" : "";
}

export function freeBurner(db:Database, shift:string, worker:string) {
  const occupied = db.prepare(`SELECT json_extract(context_json,'$.burner') AS burner
    FROM service_tasks WHERE service_shift_id=? AND state='claimed' AND owner_role_id='cook'
    AND claimed_by_character_id=? AND json_extract(context_json,'$.panAt') IS NOT NULL`).all(shift,worker);
  const slot = BURNERS.find(i => !occupied.some(p => p.burner===i));
  if (!slot) throw new ApiError(409,"All four pans are cooking. Turn a pan first.");
  return slot;
}

export function startPan(db:Database, shift:string, worker:string, payload:Record<string,unknown>) {
  const task = db.prepare(`SELECT t.*, p.table_label FROM service_tasks t LEFT JOIN parties p ON t.party_id=p.id
    WHERE t.id=? AND t.service_shift_id=? AND t.state='claimed' AND t.claimed_by_character_id=?`)
    .get(String(payload.taskId??""),shift,worker) as any;
  if (!task || task.phase_index!==payload.phase) throw new ApiError(409,"Claim this sear first.");
  const context = JSON.parse(task.context_json);
  const challenge = visualChallenge(task,context);
  if (!context.visual || challenge.kind!=="sear" || context.panAt!=null)
    throw new ApiError(409,"Choose a sear that has not started.");
  const burner = freeBurner(db,shift,worker);
  const panLabel = "Pan "+burner+(task.table_label ? " · "+task.table_label : "");
  const panAt = Date.now();
  db.prepare("UPDATE service_tasks SET context_json=?, updated_at=? WHERE id=?")
    .run(JSON.stringify({...context,panAt,burner,panLabel,panAttended:true}),panAt,task.id);
  return {taskId:task.id,panActive:true,panScale:panScale(challenge),panLabel};
}

export function leavePan(db:Database, shift:string, worker:string, payload:Record<string,unknown>) {
  const taskId = String(payload.taskId??"");
  if (!Number.isInteger(payload.phase) || !db.prepare(`UPDATE service_tasks
    SET context_json=json_set(context_json,'$.panAttended',json('false'))
    WHERE id=? AND service_shift_id=? AND state='claimed' AND claimed_by_character_id=?
      AND phase_index=? AND json_extract(context_json,'$.panAt') IS NOT NULL`)
    .run(taskId,shift,worker,Number(payload.phase)).changes)
    throw new ApiError(409,"That pan is no longer cooking.");
  return {taskId,panActive:true,panAway:true};
}
