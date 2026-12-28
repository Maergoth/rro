import {kitchenCapacity} from "./burners.js";
import type {ContentRegistry} from "./content.js";
import {panFailure,panHeat,panRotation,panScale} from "./pans.js";
import {ApiError,type Database} from "./types.js";
import {judgeStep,type Challenge} from "./visual-tasks.js";
import {matchPercent} from "./work-assessment.js";
import {panFinish,type PanFinish} from "./grill-cooking.js";

// A linked drill continues the previous successful cut. An isolated baste
// lesson has no predecessor and uses the cooked example from cookPlan.
export function resumeBaste(db:Database,seat:string,key:string,c:Challenge){
  if(c.recipe?.action!=="baste")return;
  const prior=db.prepare(`SELECT d.result_json FROM practice_pans p JOIN practice_drills d ON d.example=p.example
    WHERE p.training_id=? AND p.next_step=? ORDER BY p.rowid DESC LIMIT 1`).get(seat,key);
  if(!prior?.result_json)return;
  const carry=JSON.parse(String(prior.result_json)).grillCarry as PanFinish|undefined;
  if(!carry)return;
  c.startTempF=carry.temperatureF;
  c.targetTempF=carry.targetTempF;
  c.recipe.searedLevel=carry.level;
  c.recipe.searedMarks=carry.marks;
}

export function practiceCapacity(db:Database,reg:ContentRegistry,restaurant:string){
  return Math.min(3,kitchenCapacity(db,reg,restaurant).capacity || 3);
}

export function grillOffer(challenge:Challenge){
  // The same recipe clock and heat window as service. Training has no
  // guest deadline. Heat still accumulates and abandoned food can burn.
  challenge.timeLimitMs=0;
  return {panScale:panScale(challenge)};
}

export function cancelCooking(db:Database,id:string,shift:string){
  const seat=db.prepare("SELECT id FROM training_tables WHERE character_id=? AND service_shift_id=?").get(id,shift);
  if(!seat)return;
  db.prepare(`UPDATE practice_drills SET training_id=NULL WHERE training_id=? AND result_json IS NULL
    AND example IN (SELECT example FROM practice_pans WHERE training_id=?)`).run(seat.id!,seat.id!);
  db.prepare("DELETE FROM practice_pans WHERE training_id=?").run(seat.id!);
}

export function startCooking(db:Database,seat:string,example:string,challenge:Challenge,now:number,limit:number){
  const pan=db.prepare("SELECT started_at FROM practice_pans WHERE training_id=? AND example=?").get(seat,example);
  if(!pan)throw new ApiError(409,"Start a new grill drill.");
  if(pan.started_at==null){
    const running=db.prepare(`SELECT p.started_at,d.sample_json FROM practice_pans p
      JOIN practice_drills d ON d.example=p.example
      WHERE p.training_id=? AND p.started_at IS NOT NULL AND d.result_json IS NULL`).all(seat);
    // Expired pans don't block new starts, but submitting one still gives
    // the original burnt result. A retry cannot restart a running clock.
    const active=running.filter(row=>{
      const start=Number(row.started_at);
      return !panFailure(JSON.parse(String(row.sample_json)).challenge,start,start,now);
    });
    if(active.length>=limit)throw new ApiError(409,"All practice burners are busy. Finish a pan first.");
    db.prepare("UPDATE practice_pans SET started_at=? WHERE example=?").run(now,example);
  }
  return {example,panScale:panScale(challenge),heatedMs:Math.max(0,now-Number(pan.started_at??now))};
}

export function finishCooking(db:Database,example:string,challenge:Challenge,reported:unknown,now:number,safety:number){
  const pan=db.prepare("SELECT started_at FROM practice_pans WHERE example=?").get(example);
  if(pan?.started_at==null)throw new ApiError(409,"Start the practice pan before finishing this step.");
  if(!Array.isArray(reported) || ![2,3].includes(reported.length) || reported[1]===undefined)
    throw new ApiError(400,"Send the turn angle or butter strokes with this pan.");
  const motion=panRotation(reported[1]),method=challenge.recipe?.action;
  if(method==="baste" && motion>4)throw new ApiError(400,"Use zero to four butter strokes.");
  const start=Number(pan.started_at);
  const failure=panFailure(challenge,start,start,now);
  if(failure)return {success:false,modifier:-88,softened:false,outcome:failure,matchPercent:0};
  const inputs=[panHeat(challenge,start,now),motion,reported[2]??1];
  const verdict=judgeStep(challenge,inputs,now-start,safety,true);
  const match=matchPercent(challenge,inputs,verdict);
  // Timing can salvage a rushed plate on the line. In training the worker
  // must also demonstrate the exact motion being taught.
  const correct=method==="baste"?motion===3:method==="onion"?motion>=164:true;
  if(verdict.success && !correct){
    const goal=method==="baste"?"Sweep the butter three times.":"Stir the onions through half a turn.";
    return {...verdict,success:false,modifier:Math.min(-1,verdict.modifier),outcome:goal,matchPercent:match};
  }
  const grillCarry=challenge.recipe?.heat[challenge.recipe.phase+1]==="baste"?
    panFinish(challenge,inputs[0]!,Number(inputs[2]),motion):undefined;
  return {...verdict,matchPercent:match,...(grillCarry?{grillCarry}:{})};
}
