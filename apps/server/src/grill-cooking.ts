import type {Challenge} from "./visual-tasks.js";
import {recipeItem} from "./menu-board.js";

// Simulation temperatures. The recipe and thickness determine *when* the
// center reaches this finish. Changing a portion never changes the request.
const targets:Record<string,number>={"Rare":125,"Medium rare":135,Medium:145,"Medium well":155,"Well done":165};
const turnable=new Set(["Burger","Steak","Skewer","Pork","Lamb","Fish"]);
const fancySteaks=new Set(["special","tasting","pepper-steak","strip","ribeye","filet"]);
// Finish-to-order sides share the plate's clock across grill, baste and
// garnish steps. Cold sides and the day's hot-held batches go on at plating.
const sideSeconds:Record<string,number>={
  fries:180,shoestring:110,"sweet-fries":155,wedges:195,"onion-rings":135,"fried-pickles":90,
  vegetables:120,asparagus:135,"green-beans":105,brussels:175,"garlic-toast":75,
  "hash-browns":180,plantains:140,corn:130,
};
export function sideOrder(id:string,label:string,baseSeconds:number,started:unknown){
  const duration=sideSeconds[id];
  if(!duration)return;
  const seconds=Math.min(duration,Math.floor(baseSeconds*.60));
  return {id,label,seconds,...(typeof started==="number"?{startedAt:started}:{})};
}
const flipItems=new Set(["chicken-quarters","jerk-chicken","pancakes","french-toast","steak-eggs",
  "quesadilla","patty-melt","reuben","steak-sandwich","chicken-club","scallops","cauliflower","tofu","eggplant"]);

export function cookPlan(recipe:Challenge["recipe"],context:Record<string,unknown>){
  const item=recipeItem(recipe?.artId??recipe?.id);
  const grill=recipe?.action==="grill";
  const flipRequired=!!(grill && item && item.id!=="short-rib" && (turnable.has(item.family)||flipItems.has(item.id)));
  const targetTempF=recipe?.action==="onion"?200:recipe?.action==="baste"?180:
    item?.protein==="chicken"?165:item?.protein==="egg"?160:
    targets[recipe?.portion?.doneness??""]??(recipe?.tomato?160:145);
  const crosshatch=!!(flipRequired && item && fancySteaks.has(item.id));
  const grillMarks=crosshatch?"crosshatch":flipRequired && item &&
    (turnable.has(item.family) || item.protein==="chicken")?"parallel":"none";
  return {flipRequired,crosshatch,grillMarks,targetTempF,flipCount:Number(context.flipCount??0),checkReadyAt:Number(context.checkReadyAt??0),
    ...(typeof context.firstFlipHeat==="number"?{firstFlipHeat:context.firstFlipHeat}:{})};
}

export const probeInterval=10_000;
export function probe(c:Challenge,heat:number){
  const target=c.targetTempF??145;
  const temperatureF=Math.round(40+(target-40)*heat/Math.max(1,c.target));
  const readyToFlip=!!c.flipRequired && heat>=c.target*.5;
  const phase=temperatureF>target+5?"Overdone":temperatureF>=target-3?"Ready to finish":
    c.flipRequired && !c.flipCount?(readyToFlip?"Ready to flip":"Not ready to flip"):"Still cooking";
  return {temperatureF,readyToFlip,message:temperatureF+"°F · "+phase};
}

export function grillFit(c:Challenge,heat:number,flips:number){
  const {temperatureF}=probe(c,heat);
  const error=temperatureF-(c.targetTempF??145);
  const temperature=Math.max(0,100-2*Math.abs(error));
  const extra=c.flipRequired?Math.max(0,flips-1):0;
  const uneven=!!c.flipRequired && flips===0;
  // Measure against the recipe, never a late finish or time spent focused.
  // Older checkpoints lack a first-flip timestamp and keep their old score.
  const timing=c.flipRequired && flips>0 && c.firstFlipHeat!==undefined?
    Math.min(1,Math.abs(2*c.firstFlipHeat/Math.max(1,c.target)-1)):0;
  const crust=uneven ? .8:Math.max(0,1-.1*(extra+timing));
  const accuracy=Math.round(temperature*crust);
  const done=Math.abs(error)<=5;
  const outcome=(done?"On target":error<0?"Underdone":"Overdone")+" · "+temperatureF+"°F"+
    (uneven?" · Uneven crust":extra?" · "+flips+" flips":"")+
    (timing>=.05?" · Flipped "+(c.firstFlipHeat!<c.target/2?"early":"late")+" −"+Math.round(10*timing)+"%":"");
  return {success:done && !uneven,accuracy,modifier:8,softened:false,outcome};
}

// Apply heat and crust after gear/skill/crit bonuses so the ceiling cannot
// hide a missed finish, or turn a second flip into a free action.
export function grillScore(score:number,c:Challenge|null,accuracy?:number){
  if(c?.kind!=="sear" || c.recipe?.action!=="grill" || accuracy===undefined)return score;
  return Math.max(5,Math.round(score*accuracy/100));
}
