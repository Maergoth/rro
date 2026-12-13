import { courseDish, mains } from "./menu.js";
import { panScale } from "./pans.js";
import { visualChallenge } from "./visual-tasks.js";

type HeatTicket = Parameters<typeof visualChallenge>[0];

// Rebuild the targets with the very same cut, finish and pan rules used by
// the live grill. Time spent finding a burner or switching stations buys
// no extra time under the lamp. Include every heat stage, even after resume.
export function originalCookMs(task:HeatTicket,context:Record<string,unknown>):number{
  const dish=courseDish(context.menuId,context.course,context.tomato)??mains[0]!;
  if(dish.id!==context.menuId)context={menuId:dish.id,practice:true};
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
    {menuId:dish.id,course,tomato,practice:true});
  return {targetSeconds:dish.targetSeconds,cookMs};
}

export function mealTargetMs(menuId:unknown,course:unknown=1,tomato?:unknown){
  return (courseDish(menuId,course,tomato)??mains[0]!).targetSeconds*1000;
}

// The public curve is stable across snapshots. Clients only advance the
// elapsed time. No diner information belongs in this projection.
export function lampCurve(cookMs:number){
  return {graceMs:12000,fadeMs:2*Math.max(1,cookMs),maxLoss:30};
}

export function lampPenalty(ageMs:number,cookMs:number){
  const {graceMs,fadeMs,maxLoss}=lampCurve(cookMs);
  const elapsed=Math.max(0,ageMs-graceMs);
  return Math.min(maxLoss,Math.floor(elapsed*maxLoss/fadeMs));
}

// Private. A disappointing temperature normally costs quality, not a
// second trip to the kitchen. Well-made food gets several cook cycles
// of leeway. Only the extreme tail of the existing diner roll loses it.
// Use the original Cook/Chef result so the lamp isn't scored twice.
export function refireThresholdMs(cookMs:number,standards:number,quality=90){
  const strictness=Math.min(100,Math.max(0,standards));
  const extraCycles=7-4*strictness/100;
  const tolerance=Math.min(1,(100-strictness)/4)**2;
  const workmanship=.1+.9*Math.min(1,Math.max(0,(quality-45)/40));
  return Math.max(12000,cookMs)+Math.round(cookMs*extraCycles*tolerance*workmanship);
}

export function needsRefire(ageMs:number,cookMs:number,standards:number,quality=90){
  return ageMs>=refireThresholdMs(cookMs,standards,quality);
}
