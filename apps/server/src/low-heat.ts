import { ApiError, type Database } from "./types.js";
import { visualChallenge, type Challenge } from "./visual-tasks.js";

// Slow cooking stretches the same target and tolerance, not the service deadline.
// Only the server measures a pan left on the stove.
const SCALE = 16;
export function panHeat(started:number, now:number) {
  return Math.max(0, Math.min(5000, Math.floor((now-started)/SCALE)));
}
export function panReading(challenge:Challenge, started:number, now:number, manual:boolean) {
  const rank = challenge.senseRank ?? 0;
  if (!manual && (challenge.senseRoll ?? 100) >= [0,45,75,100][rank]!) return "";
  const left = challenge.target - panHeat(started, now);
  if (left < -challenge.tolerance) return "Overdone";
  if (left <= challenge.tolerance) return "Ready to turn";
  if (left <= challenge.tolerance + (manual ? 400 : 125*rank)) return "Almost ready";
  return manual ? "Still pale" : "";
}

export function startPan(db:Database, shift:string, worker:string, payload:Record<string,unknown>) {
  const task = db.prepare(`SELECT * FROM service_tasks WHERE id=? AND service_shift_id=? AND state='claimed'
    AND claimed_by_character_id=?`).get(String(payload.taskId??""),shift,worker) as any;
  if (!task || task.phase_index!==payload.phase) throw new ApiError(409,"Start a sear first.");
  const context = JSON.parse(task.context_json);
  const challenge = visualChallenge(task,context);
  if (!context.visual || challenge.kind!=="sear" || challenge.timeLimitMs || context.rivalry || context.orderCents)
    throw new ApiError(409,"Only untimed sears can be left on low heat.");
  if (db.prepare(`SELECT 1 FROM service_tasks WHERE service_shift_id=? AND state='claimed'
    AND claimed_by_character_id=? AND json_extract(context_json,'$.panAt') IS NOT NULL`).get(shift,worker))
    throw new ApiError(409,"Finish the pan already on low heat.");
  db.prepare("UPDATE service_tasks SET context_json=json_set(context_json,'$.panAt',?) WHERE id=?").run(Date.now(),task.id);
  return {taskId:task.id,panActive:true,message:"On low heat. Visit the kitchen to check and turn it."};
}
