// All money is in cents. Furniture maintenance, exceptional costs, perks and
// debt payments stay separate so each ledger entry is posted exactly once.
export const STAFF_QUALITY=80;

export function supplyPressureFor(resources:Record<string,number>) {
  return Math.max(0,100-((resources.produce??50)+(resources.labor??50)+(resources.fuel??50))/3);
}

export function ingredientCost(menu:number,costIndex:number,supplyPressure:number) {
  return .41*menu*(.75+STAFF_QUALITY/200)+2*(costIndex-75)+(supplyPressure-35);
}

export function operatingResult(input:{
  covers:number; hours:number; demand:number; costIndex:number;
  supplyPressure:number; quality:number; revenueBonus:number;
}) {
  const {covers,hours,demand,costIndex,supplyPressure,quality,revenueBonus}=input;
  const menu=1700+11*demand;
  const furnishing=Math.min(1.30,Math.max(.75,1+revenueBonus/100));
  const revenue=Math.round(covers*menu*(.75+quality/200)*furnishing);

  // The base crew handles 44 covers per hour. Extra help scales with demand,
  // so a crowded dining room can't erase the cost of consistently bad service.
  // Use the regular check for costs. Selling a premium experience and reducing
  // waste each improve profit without increasing the price of extra labor.
  const regularCheck=menu*(.75+STAFF_QUALITY/200);
  const overflow=Math.max(0,covers-44*hours);
  const supplies=ingredientCost(menu,costIndex,supplyPressure);
  const waste=5*(STAFF_QUALITY-quality);
  const operatingCost=Math.round(62_000*hours+covers*(supplies+waste)+overflow*.55*regularCheck);
  return {revenue,operatingCost};
}
