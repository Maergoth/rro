import { courseDish, mains } from "./menu.js";
import { panScale } from "./pans.js";
import { visualChallenge } from "./visual-tasks.js";

type HeatTicket = Parameters<typeof visualChallenge>[0];

// Rebuild the targets with the very same cut, finish and pan rules used by
// the live grill. Time spent finding a burner or switching stations buys
// no extra time under the lamp. Include every heat stage, even after resume.
export function originalCookMs(task:HeatTicket,context:Record<string,unknown>):number{
  const dish=courseDish(context.menuId,context.course,context.tomato)??mains[0]!;
  if(dish.id!==context.menuId)context={menuId:dish.id,standardCut:true};
  let ms=0;
  for(let phase_index=0;phase_index<dish.heat.length;phase_index++){
    const challenge=visualChallenge({...task,phase_index},context);
    ms+=Math.round(challenge.target*panScale(challenge));
  }
  return ms;
}

// The menu promise spans acceptance through delivery. The shorter cook
// duration is a fallback for old saves with no recorded cut or doneness.
export function recipeTime(menuId:unknown,course:unknown=1,tomato?:unknown){
  const dish=courseDish(menuId,course,tomato)??mains[0]!;
  const cookMs=originalCookMs({id:"standard",activity_id:"cook-heat-control",owner_role_id:"cook",phase_index:0},
    {menuId:dish.id,course,tomato,standardCut:true});
  return {targetSeconds:dish.targetSeconds,cookMs};
}

export function mealTargetMs(menuId:unknown,course:unknown=1,tomato?:unknown){
  return (courseDish(menuId,course,tomato)??mains[0]!).targetSeconds*1000;
}

// The public curve is stable across snapshots. Clients only advance the
// elapsed time. No diner information belongs in this projection.
// A 100-point holding clock shared by the pass and the bain-marie.
export const holdingMsPerPoint=600_000/5;
export function lampCurve(cookMs:number,held=false){
  if(held)return {graceMs:0,fadeMs:100*holdingMsPerPoint,maxLoss:100};
  // Longer cooks hold heat a little better. A plate still cools in a
  // few minutes. Preserve the curve of plates saved during a short cook.
  return {graceMs:12_000,fadeMs:cookMs<30_000?2*Math.max(1,cookMs):Math.min(150_000,Math.round(cookMs*.25)),maxLoss:30};
}

export function lampPenalty(ageMs:number,cookMs:number,held=false){
  const {graceMs,fadeMs,maxLoss}=lampCurve(cookMs,held);
  const elapsed=Math.max(0,ageMs-graceMs);
  return Math.min(maxLoss,Math.floor(elapsed*maxLoss/fadeMs));
}

// Private. Tie a return to the actual cut, workmanship and diner, with
// the strictest 1–2% of the standards scale especially sensitive to delay.
// A typical well-made burger lasts 12 s + 50% of its original heat time.
// Preserve the old behavior of short plates already on the pass in saves.
export function refireThresholdMs(cookMs:number,standards:number,quality=90){
  const strictness=Math.min(100,Math.max(0,standards));
  const legacy=cookMs<30_000;
  const tolerance=Math.min(1,(100-strictness)/4)**(legacy?2:3);
  const fraction=(7-4*strictness/100)*(legacy ? 1 : .1);
  const floor=legacy?Math.max(12_000,cookMs):12_000;
  const minimum=legacy ? .1 : .025;
  const workmanship=minimum+(1-minimum)*Math.min(1,Math.max(0,(quality-45)/40));
  return floor+Math.round(cookMs*fraction*tolerance*workmanship);
}

export function needsRefire(ageMs:number,cookMs:number,standards:number,quality=90){
  return ageMs>=refireThresholdMs(cookMs,standards,quality);
}
