import {createHash} from "node:crypto";

// Heat changes the requested appearance. Thickness only changes the speed
// at which that appearance is reached. Keep the recipe clock independent
// of the price, cook, congestion and whether this kitchen has an alarm.
const finishes = [
  ["Rare",.76],["Medium rare",.88],["Medium",1],["Medium well",1.12],["Well done",1.24]
] as const;

export function portionFor(meat:"beef"|"chicken",orderKey:string,baseHeat:number,rate:number,practice:boolean,selectedThickness=0){
  const seed=createHash("sha256").update("grill-portion-v1/"+orderKey).digest();
  // Most guests order one of the middle three finishes.
  const roll=seed[0]!%100;
  const index=meat==="chicken"?4:practice?2:roll<8?0:roll<33?1:roll<68?2:roll<88?3:4;
  const [doneness,multiplier]=finishes[index]!;
  const heat=Math.round(baseHeat*(meat==="chicken"?1:multiplier));
  const thicknessPct=practice?0:selectedThickness;
  return {doneness,thicknessPct,heat,baseSeconds:Math.round(heat*rate/100)/10};
}

export function portionScale(portion:ReturnType<typeof portionFor>){
  return Math.round(portion.baseSeconds*10*(100+portion.thicknessPct))/portion.heat;
}
