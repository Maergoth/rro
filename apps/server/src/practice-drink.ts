import {houseDispensers} from "./bar-access.js";
import {barRecipe} from "./bar-stock.js";
import type {ContentRegistry} from "./content.js";
import {checkedPours} from "./drink-service.js";
import {restaurantMenu} from "./menu.js";
import {recipeItem} from "./menu-board.js";
import {judgeStep,visualChallenge,type Challenge} from "./visual-tasks.js";
import {matchPercent} from "./work-assessment.js";
import type {Database} from "./types.js";

// Use the same alcohol substitutions and working-well rule as the floor.
// A menu slot can be reassigned from soda to coffee or even a blended drink.
export function practiceMenu(db:Database,reg:ContentRegistry,house:string){
  const dispensers=houseDispensers(db,reg,house),hasWell=!!dispensers?.gunCapacity;
  const menu=restaurantMenu(db,house,hasWell,dispensers);
  const drinkChoices=menu.drinkChoices.map(choice=>{
    const item=recipeItem(choice.id,menu)!;
    const well=hasWell?barRecipe(item.id):undefined;
    const hot=choice.mix.length===1 && ["warm","hot"].includes(item.defaultTemperatureId??"");
    const station=well?"well":hot?"brewer":"fountain";
    const steps=well?well.ingredients.length+Number(!!well.blendMs)+Number(!!well.garnish):hot?3:choice.mix.length;
    return {...choice,station,steps,...(well?{garnish:well.garnish,blendMs:well.blendMs}:{})};
  });
  return {...menu,drinkChoices};
}

// All taps belong to one glass. Save the first challenge once and only the
// changing fields for later pours. Menu changes cannot alter a started drill.
export function drinkDrill(task:Parameters<typeof visualChallenge>[0],context:Record<string,unknown>,
  menu:ReturnType<typeof practiceMenu>){
  const choice=menu.drinkChoices.find(d=>d.id===context.drinkId)!;
  if(choice.station==="well")return {slot:choice.id,well:barRecipe(recipeItem(choice.id,menu)!.id)!};
  const more=choice.mix.slice(1).map((_,i)=>{
    const {target,sequence}=visualChallenge({...task,phase_index:i+1},context);
    return {target,sequence};
  });
  return {slot:choice.id,more};
}

export function scoreFountain(first:Challenge,more:Pick<Challenge,"sequence"|"target">[],inputs:unknown,elapsed:number,safety:number){
  const pours=checkedPours(inputs,1+more.length,elapsed);
  const grades=pours.map(({inputs,elapsedMs},i)=>{
    const step=i?{...first,...more[i-1]!,recipe:{...first.recipe!,phase:i}}:first;
    const grade=judgeStep(step,inputs,elapsedMs,safety);
    return {...grade,match:matchPercent(step,inputs,grade)};
  });
  const missed=grades.findIndex(g=>!g.success || g.modifier<0);
  const outcome=missed<0?"All measures on target.":(grades.length>1?"Pour "+(missed+1)+" · ":"")+grades[missed]!.outcome;
  return {success:missed<0,modifier:Math.min(...grades.map(g=>g.modifier)),outcome,
    matchPercent:Math.round(grades.reduce((sum,g)=>sum+g.match,0)/grades.length)};
}
