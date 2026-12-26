import {drinkIds,drinks} from "./menu.js";
import {menuPrice} from "./menu-board.js";
import {activeEntrees,houseMenu,type MenuSource} from "./house-menu.js";
import {bands,baseMealCents,type PriceBand} from "./menu-demand.js";
import type {regionalTime} from "./regional-time.js";

type Street={x:number,y:number,demand:number,costIndex:number};
type MenuRow=MenuSource & {drinks_json?:unknown,pricing?:unknown};
type Period=Exclude<ReturnType<typeof regionalTime>["period"],"off">;

function average(items:{id:string,cents:number}[],ids:unknown){
  const enabled:string[]|null=ids?JSON.parse(String(ids)):null;
  const menu=enabled?items.filter(item=>enabled.includes(item.id)):items;
  return menu.reduce((sum,item)=>sum+item.cents,0)/Math.max(1,menu.length);
}

// Equal weight for every available main + drink pairing, just as on the map.
// This stays independent of the actual sales mix, tips and additional courses.
export function menuProfile(row:MenuRow,regionalDemand:number){
  const band=(row.pricing??"standard") as PriceBand;
  const board=houseMenu(row);
  const cost=({id}:{id:string})=>({id,cents:menuPrice(id,board)});
  const main=average(activeEntrees(row,board).map(id=>cost({id})),null);
  const drink=average(row.drinks_json?drinks.map(cost):drinkIds.map(id=>cost({id})),row.drinks_json);
  const priceCents=Math.round(baseMealCents(regionalDemand)+bands[band]+main+drink);
  return {priceCents,concept:String(row.concept??""),main,drink};
}

export function mealTraffic(profile:ReturnType<typeof menuProfile>,area:Street){
  const clamp=(n:number)=>Math.min(1,Math.max(0,n));
  // A residential street leans toward morning, office foot traffic toward
  // lunch, and a high-spending neighborhood toward longer evening menus.
  const traffic=clamp((area.demand-60)/40);
  const offices=traffic*(1-Math.abs(area.x-.52));
  const residential=(1-offices)*(.6+.4*area.y);
  const spend=clamp((area.costIndex-45)/50);
  const price=clamp((profile.priceCents-2200-750*spend)/1850);
  const elaborate=clamp(profile.main/2500*.65+profile.drink/1200*.35);
  const morning=/breakfast|bakery|caf[eé]|diner/i.test(profile.concept);
  const midday=/lunch|noodle|deli/i.test(profile.concept);
  const evening=/tasting|supper|grill|seafood|night/i.test(profile.concept);
  const appeal={
    breakfast:.32*residential+.29*(1-price)+.19*(1-elaborate)+(morning?.54:0),
    lunch:.34*offices+.26*(1-price)+.20*(1-elaborate)+(midday?.53:0),
    dinner:.21*spend+.42*price+.31*elaborate+(evening?.38:0),
  };
  const order=(Object.keys(appeal) as Period[]).sort((a,b)=>appeal[b]-appeal[a]);
  const forPeriod=(key:Period)=>{
    const fit=clamp(appeal[key]);
    // Even a poor match beats the quiet baseline. Only automatic arrivals
    // are spaced. Players visiting and the two opening groups keep their turn.
    return {draw:1.08+fit*.82,intervalSeconds:Math.round(51-36*fit),
      label:key===order[0]?"Busiest":key===order[1]?"Very busy":"Busy"};
  };
  return {breakfast:forPeriod("breakfast"),lunch:forPeriod("lunch"),dinner:forPeriod("dinner")};
}
