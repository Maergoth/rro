import { ApiError, type Database } from "./types.js";
import { visualChallenge, type Challenge } from "./visual-tasks.js";
import {consumeProtein,proteinFor} from "./protein-stock.js";
import {portionScale} from "./portions.js";
import { freeBurner } from "./burners.js";
import {dirtyHands} from "./hygiene.js";
import type { ContentRegistry } from "./content.js";

// One rate per recipe, unchanged when the cook steps away. The grill artwork
// and judgeStep both use the same 0–5000 browning scale as the practice game.
const NORMAL_SCALE = 8;
const OVERDONE_WINDOW = 300;
export type PanFailure = "Burnt" | "Time expired" | "Abandoned";
export type PanSample = {taskId:string, phase:number, label:string, message:string};
export type PanNotice = {taskId:string, phase:number, at:number, outcome:PanFailure, message:string};

function burnLevel(challenge:Challenge) {
  return challenge.target + challenge.tolerance + OVERDONE_WINDOW;
}

export function panScale(challenge:Challenge) {
  // The server and clients use the same real elapsed time for every live
  // stage and in training. Old tickets without durations keep their rate.
  const recipe=challenge.recipe;
  if(recipe?.portion)return portionScale(recipe.portion);
  if(recipe?.stageSeconds)return recipe.stageSeconds*1000/challenge.target;
  const rate=recipe?.action==="baste" || recipe?.action==="onion"?2:
    recipe?.tomato?4:recipe?.id==="tasting"?5:recipe?.id==="special"?6:NORMAL_SCALE;
  return challenge.timeLimitMs
    ? Math.min(rate, challenge.timeLimitMs / burnLevel(challenge))
    : rate;
}

export function panHeat(challenge:Challenge, started:number, now:number) {
  return Math.max(0, Math.min(5000, Math.floor((now-started)/panScale(challenge))));
}

// Distance turned by the cook. Either quarter-turn produces the same marks.
export function panRotation(value:unknown) {
  if(value===undefined)return 0;
  if(!Number.isInteger(value)||Number(value)<0||Number(value)>180)
    throw new ApiError(400,"Rotate the cut between 0 and 180 degrees.");
  return Number(value);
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

// A double has two cook tickets. Each one removes one piece when the
// cook starts heat. Focus, subsequent stages and resuming never spend stock.
export function takeCut(db:Database,restaurant:string,context:Record<string,unknown>,thickness?:unknown,
  handler?:{shift:string;worker:string;at:number}){
  const protein=proteinFor(context.menuId,context.course,context.tomato);
  if(!protein || context.proteinUsed)return;
  if(thickness!==undefined && !Number.isInteger(thickness))
    throw new ApiError(400,"Select a cut in the protein drawer.");
  const portion=consumeProtein(db,restaurant,protein,thickness as number|undefined);
  context.thicknessPct=portion.thickness;
  context.proteinUsed=protein;
  context.proteinCostCents=portion.costCents;
  context.freshness=Math.min(Number(context.freshness??100),portion.quality);
  if(handler && !context.practice)dirtyHands(db,handler.shift,handler.worker,"Raw meat",handler.at);
}

export function startPan(db:Database, registry:ContentRegistry, shift:string, worker:string, payload:Record<string,unknown>, inputAt=Date.now(),
    reachable?:Set<string>) {
  const task = db.prepare(`SELECT t.*, p.table_label FROM service_tasks t LEFT JOIN parties p ON t.party_id=p.id
    WHERE t.id=? AND t.service_shift_id=? AND t.state='claimed' AND t.claimed_by_character_id=?`)
    .get(String(payload.taskId??""),shift,worker) as any;
  if (!task || task.phase_index!==payload.phase) throw new ApiError(409,"Claim this sear first.");
  const context = JSON.parse(task.context_json);
  let challenge = visualChallenge(task,context);
  if (!context.visual || challenge.kind!=="sear" || context.panAt!=null)
    throw new ApiError(409,"Choose a sear that has not started.");
  const place = freeBurner(db,registry,shift,{applianceId:payload.applianceId,position:payload.position,reachable});
  if(challenge.recipe?.portion){
    const house=db.prepare("SELECT restaurant_id FROM service_shifts WHERE id=?").get(shift)!;
    takeCut(db,String(house.restaurant_id),context,payload.thicknessPct,{shift,worker,at:inputAt});
    challenge=visualChallenge(task,context);
  }
  const panLabel = "Pan "+place.burner+(task.table_label ? " · "+task.table_label : "");
  const panAt = Math.max(inputAt, Number(context.visualStartedAt));
  db.prepare("UPDATE service_tasks SET context_json=?, updated_at=? WHERE id=?")
    .run(JSON.stringify({...context,panAt,...place,panLabel,panAttended:true}),panAt,task.id);
  return {taskId:task.id,panActive:true,applianceId:place.burnerObjectId,position:place.burnerPosition,
    ...(challenge.recipe?.portion?{portion:challenge.recipe.portion}:{}),panScale:panScale(challenge),panLabel,heatedMs:Math.max(0,Date.now()-panAt)};
}

export function leavePan(db:Database, shift:string, worker:string, payload:Record<string,unknown>) {
  const taskId = String(payload.taskId??"");
  if (!Number.isInteger(payload.phase) || !db.prepare(`UPDATE service_tasks
    SET context_json=json_set(context_json,'$.panAttended',json('false'),'$.panRotation',?)
    WHERE id=? AND service_shift_id=? AND state='claimed' AND claimed_by_character_id=?
      AND phase_index=? AND json_extract(context_json,'$.panAt') IS NOT NULL`)
    .run(panRotation(payload.rotation),taskId,shift,worker,Number(payload.phase)).changes)
    throw new ApiError(409,"That pan is no longer cooking.");
  return {taskId,panActive:true,panAway:true};
}
