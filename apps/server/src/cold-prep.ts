import {ApiError} from "./types.js";

type Shape="leaf"|"dice"|"slice"|"shred"|"dressing";
type Ingredient={label:string;grams:number;color:string;shape:Shape};
type Recipe={turns:number;ingredients:Ingredient[]};
const part=(label:string,grams:number,color:string,shape:Shape):Ingredient=>({label,grams,color,shape});
const leaves=part("Greens",65,"74b548","leaf"),tomato=part("Tomato",35,"eb5740","dice");
const cucumber=part("Cucumber",30,"9cd87c","slice"),croutons=part("Croutons",18,"da973b","dice");
const vinaigrette=part("Vinaigrette",15,"e8af41","dressing"),cream=part("Cream",20,"fff4ce","dressing");
const yogurt=part("Yogurt",85,"fff9de","dressing"),berries=part("Berries",35,"b44275","dice");
const mix=(turns:number,...ingredients:Ingredient[]):Recipe=>({turns,ingredients});
const recipes:Record<string,Recipe>={
  salad:mix(2,leaves,tomato,cucumber,vinaigrette),
  slaw:mix(3,part("Cabbage",80,"b6d685","shred"),part("Carrot",25,"ff922d","shred"),cream),
  cucumber:mix(2,part("Cucumber",85,"9cd87c","slice"),part("Dill",10,"367744","leaf"),vinaigrette),
  "caesar-side":mix(3,part("Romaine",75,"80bd49","leaf"),croutons,part("Parmesan",12,"ffeab1","shred"),
    part("Caesar",20,"f6d399","dressing")),
  fruit:mix(2,part("Melon",55,"ffb751","dice"),berries,part("Kiwi",30,"9ed751","slice")),
  yogurt:mix(2,yogurt,berries,part("Granola",20,"bc7735","dice")),
  "pasta-salad":mix(3,part("Pasta",85,"f2c463","slice"),tomato,cucumber,vinaigrette),
  garden:mix(2,leaves,tomato,cucumber,part("Radish",15,"ff8e93","slice")),
  wedge:mix(2,part("Iceberg",90,"bee68d","leaf"),tomato,part("Blue cheese",25,"ebeacd","dice"),cream),
  caprese:mix(2,part("Tomato",75,"d44032","slice"),part("Mozzarella",55,"ffefdf","slice"),
    part("Basil",10,"419544","leaf"),vinaigrette),
  beet:mix(2,part("Beet",70,"ad235b","dice"),leaves,part("Goat cheese",20,"ffffea","dice"),vinaigrette),
  gazpacho:mix(3,part("Tomato purée",100,"ea482d","dressing"),cucumber,part("Pepper",25,"ffad32","dice"),vinaigrette),
  "leek-soup":mix(3,part("Leek",60,"99c861","slice"),part("Potato purée",90,"e7c390","dressing"),cream),
  cobb:mix(2,leaves,tomato,part("Egg",40,"ffe488","slice"),part("Chicken",50,"cd8448","dice")),
  greek:mix(2,cucumber,tomato,part("Feta",35,"fffadc","dice"),vinaigrette),
  southwest:mix(3,leaves,part("Black beans",35,"493342","dice"),part("Corn",30,"fbd24e","dice"),tomato),
  "pear-salad":mix(2,leaves,part("Pear",45,"e3dc91","slice"),part("Walnut",18,"bc834e","dice"),vinaigrette)
};
export function coldRecipe(id:string){return recipes[id]??recipes.salad!}

// Score the submitted measurements against the house recipe, never a client
// score or a client-supplied target. One careless pour affects the entire bowl.
export function coldQuality(id:string,count:number,grams:unknown,turns:unknown){
  const plan=coldRecipe(id);
  if(!Array.isArray(grams) || grams.length!==plan.ingredients.length ||
    typeof turns!=="number" || !Number.isFinite(turns) || turns<.25 || turns>100)
    throw new ApiError(400,"Portion and mix the cold side first.");
  let error=0;
  for(const [i,part] of plan.ingredients.entries()){
    const goal=part.grams*count;
    const weight=grams[i];
    if(!Number.isInteger(weight) || weight<1 || weight>goal*3)
      throw new ApiError(400,"Check the amount of "+part.label.toLowerCase()+".");
    error+=Math.min(1,Math.max(0,Math.abs(weight-goal)/goal-.05)*1.5);
  }
  const target=plan.turns+count-1;
  const mixing=Math.min(1,Math.max(0,Math.abs(turns-target)-.2)/target);
  return Math.round(100-70*error/plan.ingredients.length-30*mixing);
}
