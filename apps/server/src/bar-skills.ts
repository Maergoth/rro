import type {Recipe} from "./bar-stock.js";

// Keys and units come from barPassives in tools/generate-production-data.mjs.
type Bonuses=Record<string,number>;
export function stockEffort(b:Bonuses,unitMl:number){
  const bulk=unitMl>=1000;
  const saving=(b.carry??0)+(bulk?b.bulk??0:0);
  return {physical:1-saving/100,mental:.25*(1-(b.organize??0)/100),soil:8-(b.clean??0)-(bulk?0:b.bottles??0)};
}

export function drinkBonus(b:Bonuses,recipe:Recipe,input:Record<string,unknown>,
  grade:{score:number,used:{ml:number}[]},rush:boolean,onTime:boolean){
  let score=rush?b.rush??0:0;
  if(grade.used.some((part,i)=>part.ml<recipe.ingredients[i]!.ml))
    score+=Math.min(100-grade.score,b.measure??0);
  if(recipe.blendMs){
    score+=b.frozen??0;
    score+=(recipe.alcoholic?b.frozenMix:b.shake)??0;
    if(onTime)score+=b.onTimeBlend??0;
    if(rush)score+=b.summer??0;
    if(recipe.ingredients.length>=3)score+=b.blendRecipe??0;
    if(Math.abs(Number(input.blendMs)-recipe.blendMs)<=500)score+=b.texture??0;
  }else{
    score+=b.mixed??0;
    if(recipe.ingredients.length===1)score+=b.single??0;
    if(recipe.ingredients.length>=3)score+=b.cocktail??0;
    if(onTime)score+=b.quick??0;
    if(recipe.garnish && recipe.garnish===input.garnish)score+=b.garnish??0;
  }
  return score;
}
