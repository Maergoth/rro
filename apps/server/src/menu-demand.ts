import {barRecipe} from "./bar-stock.js";
import type {Database} from "./types.js";
import type {ContentRegistry} from "./content.js";
import type {restaurantMenu} from "./menu.js";
import {neighborhood} from "./market-sites.js";
import {marketTerms} from "./market.js";
import {activeEvents,worldDate} from "./calendar.js";
import {menuRates} from "./menu-upkeep.js";
import {ingredientCost,supplyPressureFor,LIVE_HOUR_CENTS,STAFF_SHARE} from "./settlement.js";
import {supplementCost} from "./menu-board.js";
import {staffedHour,restaurantRates} from "./payroll.js";
import {barSeats} from "./npc-venues.js";

// Price the basic meal once per cover. An ordered upgrade is a separate
// table ticket. Neither changing the menu nor charging more changes its cost.
export const bands={value:-200,standard:0,premium:300};
export type PriceBand=keyof typeof bands;
type Menu=ReturnType<typeof restaurantMenu>;
type Audience={rating:number,base:number,cost:number,localDemand:number,staffedCents?:number,npc?:boolean};
type Pair={menuId:string,drinkId:string,quantity:number,orderCents:number,extra:number,weight:number};

export function baseMealCents(demand:number){
  return 1700+11*demand;
}

export function audience(db:Database,id:string,reg:ContentRegistry,at=Date.now()):Audience {
  const row=db.prepare(`SELECT r.*,h.rating,h.is_npc,d.cell FROM restaurants h JOIN regions r ON r.id=h.region_id
    LEFT JOIN district_sites d ON d.restaurant_id=h.id WHERE h.id=?`).get(id)!;
  const region=marketTerms(row,activeEvents(reg,at));
  const area=row.cell==null?region:neighborhood(region,Number(row.cell));
  const base=baseMealCents(region.demand);
  const cost=ingredientCost(base,area.costIndex,supplyPressureFor(area.resources));
  return {rating:Number(row.rating),base,cost,localDemand:area.demand,staffedCents:staffedHour(restaurantRates(db,id),barSeats(db,id)),npc:!!row.is_npc};
}

// A prospect has the same budget percentile at every door. Better reviews
// attract diners willing to spend more and more inclined to order specialties.
export function spendingRoom(group:Audience,percentile:number) {
  const trust=Math.max(0,(group.rating-2.5)*260+(group.localDemand-65)*4);
  const buyingPower=1-percentile;
  return Math.round(trust*buyingPower+4800*buyingPower**3);
}

function pairs(menu:Menu,group:Audience) {
  const result:Pair[]=[];
  // Some diners shop the drinks list first. Temper the old free soda
  // weighting on a licensed menu, after which the same budget filter applies.
  const bar=menu.drinks.some(id=>barRecipe(menu.variations?.[id]??id)?.alcoholic);
  const taste=Math.max(.4,Math.min(2,1+.36*(group.rating-3)+.004*(group.localDemand-65)));
  for(const meal of menu.choices)if(menu.mains.includes(meal.id))
    for(const drink of menu.drinkChoices)if(menu.drinks.includes(drink.id)){
      const extra=meal.cents+drink.cents;
      const weight=meal.weight*(bar?Math.pow(drink.weight,.58):drink.weight)*Math.pow(taste,extra/1000);
      const pair={menuId:meal.id,drinkId:drink.id,quantity:1,orderCents:meal.cents,extra,weight};
      result.push(pair);
    }
  return result;
}

function available(offers:Pair[],allowance:number,bulk:boolean) {
  const result:Pair[]=[];
  for(const p of offers){
    if(p.extra>allowance)continue;
    const second=Math.max(800,p.orderCents);
    if(!bulk || p.extra+second>allowance){result.push(p);continue}
    result.push({...p,quantity:2,weight:p.weight*.2,extra:p.extra+second},{...p,weight:p.weight*.8});
  }
  return result;
}

function openingBudget(group:Audience,min:number) {
  const willing=Array.from({length:100},(_,i)=>spendingRoom(group,(i+.5)/100)).filter(x=>x>=min);
  return willing[Math.floor(Math.random()*willing.length)];
}

// Opening parties are already willing to visit. During the shift a guest who
// cannot afford any full pairing tries the next eligible venue in this draw.
export function chooseMeal(menu:Menu,group:Audience,percentile?:number) {
  const offers=pairs(menu,group);
  const price=bands[menu.pricing];
  const min=Math.min(...offers.map(p=>p.extra))+price;
  const budget=percentile===undefined ? openingBudget(group,min) : spendingRoom(group,percentile);
  if(budget===undefined)return null;
  const choices=available(offers,budget-price,menu.bulk);
  if(!choices.length)return null;
  let roll=Math.random()*choices.reduce((sum,c)=>sum+c.weight,0);
  let picked=choices.at(-1)!;
  for(const choice of choices)if((roll-=choice.weight)<0){picked=choice;break}
  return {...picked,price,budget:group.base+budget};
}

// Preview integrates the actual order probabilities over 100 equally likely
// budgets. The forecast is for one guest, before reviews, dining bonuses,
// labor, fixed costs or failed service, never a promise of net profit.
export function forecast(menu:Menu,group:Audience,covers=24) {
  const offers=pairs(menu,group);
  const terms=menuRates(menu);
  const {menuUpkeepCents}=terms;
  // Project one service hour per calendar day. This is a share of the
  // monthly bill for comparison only. No shift or ticket pays it again.
  const menuShareCents=Math.round(menuUpkeepCents/worldDate().monthDays);
  const budgets=Array.from({length:100},(_,i)=>spendingRoom(group,(i+.5)/100));
  const plans=(Object.keys(bands) as PriceBand[]).map(id=>{
    const change=bands[id];
    const shares:Record<string,number>={};
    let reach=0,extras=0,costs=0;
    for(const cap of budgets){
      const choices=available(offers,cap-change,menu.bulk);
      if(!choices.length)continue;
      reach++;
      const total=choices.reduce((s,c)=>s+c.weight,0);
      for(const option of choices){
        const chance=option.weight/total;
        extras+=chance*option.extra;
        costs+=chance*(supplementCost(option.menuId,menu)+supplementCost(option.drinkId,menu)+
          (option.quantity>1?Math.max(640,supplementCost(option.menuId,menu)):0));
        for(const key of [option.menuId,option.drinkId])shares[key]=(shares[key]??0)+chance;
      }
    }
    const mean=extras/Math.max(1,reach);
    const check=reach?group.base+change+Math.round(mean):0;
    const food=reach?Math.round(group.cost+costs/reach):0;
    for(const key of Object.keys(shares))shares[key]=Math.round(1000*shares[key]!/reach)/10;
    const margin=check-food;
    const fixed=Math.round(LIVE_HOUR_CENTS*(1-STAFF_SHARE));
    const overheadCents=fixed+menuShareCents;
    const staff=(n:number)=>(group.staffedCents??staffedHour())+Math.round(Math.max(0,n-44)*.55*group.base*1.15);
    const laborCents=staff(covers),revenueCents=check*covers,suppliesCents=food*covers;
    const profitCents=revenueCents-suppliesCents-laborCents-overheadCents;
    const breakEven=Array.from({length:80},(_,i)=>i+1).find(n=>n*margin>=staff(n)+overheadCents)??0;
    return {id,change,reach,check,food,margin,shares,base:group.base+change,
      laborCents,overheadCents,revenueCents,suppliesCents,profitCents,breakEven,covers,menuUpkeepCents,menuShareCents};
  });
  return {rating:group.rating,low:group.base+budgets[89]!,high:group.base+budgets[10]!,plans,...terms,menuShareCents};
}
