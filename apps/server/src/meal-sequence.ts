import {barRecipe} from "./bar-stock.js";
import {ACTIVITY,type ActivityId} from "./content-bindings.js";
import {createHash} from "node:crypto";
import {type restaurantMenu,starters,desserts,drinks} from "./menu.js";

type Menu=ReturnType<typeof restaurantMenu>;
type Part="starter"|"dessert"|"refill";
type Table={occasion:string,trait:string,size:number,courseOrders?:boolean,opening?:string[]};
export type CourseDrink={course:"starter"|"main"|"dessert",seat:number,slot:string};
const minute=60_000;
export const TABLE_PAUSE_MS=2*minute;
export const VISIT_LIMIT_MS=60*minute;
// Seat one keeps the pairing that got the group through the door. Each
// companion gets the same per-cover spending room and an independent vote.
// Freeze slot names only. The table's board already freezes recipes and prices.
export function openingDrinks(id:string,menu:Menu,first:string,size:number,allowance:number,adult:(seat:number)=>boolean){
  if(size<2)return;
  const rolls=createHash("sha256").update("opening/"+id).digest();
  const licensed=menu.drinks.some(slot=>barRecipe(menu.variations[slot]??slot)?.alcoholic);
  const options=menu.drinkChoices.filter(d=>menu.drinks.includes(d.id) && d.cents<=allowance)
    .map(d=>({slot:d.id,adult:!!barRecipe(menu.variations[d.id]??d.id)?.alcoholic,
      weight:licensed?Math.pow(d.weight,.58):d.weight}));
  return Array.from({length:size},(_,i)=>{
    if(!i)return first;
    const choices=adult(i+1)?options:options.filter(o=>!o.adult);
    let roll=rolls.readUInt16LE(2*i)/65536*choices.reduce((n,d)=>n+d.weight,0);
    for(const d of choices)if((roll-=d.weight)<0)return d.slot;
    return first;
  });
}

export function planVisit(id:string,menu:Menu,main:string,drink:string,remaining:number,table?:Table){
  const seed=createHash("sha256").update("courses/"+id).digest();
  // Roll once at admission. A rushed lunch and a celebration can share a
  // menu and a ticket target without spending the same time at the table.
  const quick=table?.occasion==="quick meal" || table?.trait==="time-sensitive";
  const social=!quick && (table?.occasion==="birthday" || table?.occasion==="date night");
  const pick=(items:{id:string,cents:number}[],active:string[],roll:number)=>{
    const available=items.filter(i=>active.includes(i.id) && i.cents<=remaining);
    const chosen=available[roll%available.length];
    if(!chosen)return "";
    remaining-=chosen.cents;
    return chosen.id;
  };
  // The paired tomato is part of the set price. Optional orders compete
  // for the same remaining budget. No customer gets a hidden surcharge.
  const pair=main==="tasting" && menu.starters.includes("tomato");
  const starter=pair?"tomato":seed[0]!<(quick?26:social?132:83)?pick(menu.starterChoices??starters,menu.starters,seed[1]!):"";
  const repeat=(roll:number)=>pick(menu.drinkChoices??drinks,[drink],roll)||pick(menu.drinkChoices??drinks,menu.drinks,roll);
  // Seat votes are stable through repeat checks, reconnects and handoffs.
  // Each diner has the same individual allowance for a second drink.
  const alcoholic=(id:string)=>!!barRecipe(menu.variations?.[id]??id)?.alcoholic;
  const opening=table?.opening;
  const costs=new Map((menu.drinkChoices??drinks).map(d=>[d.id,d.cents]));
  const refillSeats=Array.from({length:table?.size??1},(_,i)=>i)
    .filter(i=>seed[11+i]!<(quick?192:social?236:218) && !alcoholic(opening?.[i]??drink) &&
      (!opening || (costs.get(opening[i]!)??Infinity)<=remaining));
  // Hold enough for whichever ready diner asks first. The actual pour
  // repeats their own choice and temperature, including at the checkback.
  const held=opening && refillSeats.map(i=>opening[i]!).sort((a,b)=>costs.get(b)!-costs.get(a)!)[0];
  const refill=held?pick(menu.drinkChoices,[held],0):refillSeats.length?repeat(seed[3]!):"";
  const dessert=seed[4]!<(quick?18:social?164:89)?pick(menu.dessertChoices??desserts,menu.desserts,seed[5]!):"";
  // A request with food is a new order. A server may still offer ordinary
  // soft-drink refills at other seats. Don't silently repeat an alcoholic drink.
  const rounds:CourseDrink[]=[];
  if(table?.courseOrders){
    const rolls=createHash("sha256").update("rounds/"+id).digest();
    const seats=Array.from({length:table.size},(_,i)=>i);
    for(const [i,course] of (["starter","main","dessert"] as const).entries()){
      if(!seats.length || course==="starter" && !starter || course==="dessert" && !dessert)continue;
      const chance=(quick?0.06:social?0.36:0.19)*(course==="main"?1.35:1);
      if(rolls[i]!>=256*chance)continue;
      const index=rolls[3+i]!%seats.length;
      const current=opening?.[seats[index]!]??drink;
      const choices=menu.drinkChoices.filter(d=>menu.drinks.includes(d.id) && d.cents<=remaining && d.id!==current);
      if(!choices.length)continue;
      const seat=seats.splice(index,1)[0]!;
      const pick=choices[rolls[6+i]!%choices.length]!;
      remaining-=pick.cents;
      rounds.push({course,seat,slot:pick.id});
    }
  }
  const after=dessert && !rounds.some(r=>r.course==="dessert") && !alcoholic(drink) && seed[6]!<55
    ?opening?pick(menu.drinkChoices,[drink],0):repeat(seed[7]!):"";
  // A table waits for its last diner. Larger groups and heavier plates take
  // a little longer. These clocks measure eating, never kitchen performance.
  const company=Math.min(120,Math.max(0,(table?.size??1)-1)*20);
  const plate=main==="house"?0:main==="tasting"?90:60;
  const seconds=(quick?480:social?960:720)+seed[8]!+company+plate;
  const pace=table?{mainMs:Math.min(22*minute,seconds*1000),
    dessertMs:Math.min(6*minute,((quick?120:social?240:180)+seed[9]!%121)*1000),
    lastDrinkMs:minute+(seed[10]!%61)*1000}:undefined;
  const refills=refillSeats.filter(i=>!rounds.some(r=>r.seat===i));
  return {starter,refill:refills.length?refill:"",refillSeats:refill?refills:[],refillAsked:false,
    ...(opening?{opening}:{}),...(rounds.length?{rounds}:{}),
    dessert,after,pair,starters:menu.starters,desserts:menu.desserts,pace};
}
type Plan=ReturnType<typeof planVisit>;
type Ctx=Record<string,unknown>;
type Step={next:ActivityId,data:Ctx};

// Extra orders rejoin the regular kitchen, or go straight to the cold
// pass. Only the first drink and the main use the ordinary chain.
export function nextCourse(plan:Plan,activity:string,c:Ctx,elapsed:number):Step|undefined{
  const ask=(part:Part,item:string,delay=0,after=false):Step=>({
    next:ACTIVITY.SERVER_SEAT_ORDER,data:{part,item,after,pauseMs:delay,quantity:1}
  });
  const check=(pause=240_000):Step=>({next:ACTIVITY.SERVER_SPLIT_PAYMENT,
    data:{pauseMs:Math.min(pause,Math.max(0,VISIT_LIMIT_MS-2*minute-elapsed))}});
  if(activity===ACTIVITY.SERVER_BEVERAGE_DISCOVERY){
    if(c.part==="refill")return c.after?check(plan.pace?.lastDrinkMs):{next:ACTIVITY.SERVER_TWO_BITE_CHECK,data:{mainServedAt:c.mainServedAt}};
    if(plan.starter)return ask("starter",plan.starter,TABLE_PAUSE_MS);
  }
  if(activity===ACTIVITY.SERVER_SEAT_ORDER && c.part==="refill")
    return {next:ACTIVITY.SERVER_BEVERAGE_DISCOVERY,data:{part:c.part,drinkId:c.item,after:c.after,
      refillSeat:c.refillSeat,repeatDrink:c.repeatDrink,mainServedAt:c.mainServedAt}};
  if(activity===ACTIVITY.SERVER_SEAT_ORDER && (c.part==="starter" || c.part==="dessert")){
    if(c.withEntree)return {next:ACTIVITY.SERVER_SEAT_ORDER,data:{part:"main",pauseMs:0,course:2,courses:2,
      tomato:false,pairedStarter:c.item}};
    if(c.item==="tomato")return;
    const dish=[...starters,...desserts].find(s=>s.id===c.item)!;
    return {next:ACTIVITY.CHEF_PLATE_INSPECTION,data:{extra:c.item,part:c.part,quantity:1,course:c.part==="starter"?1:3,
      tomato:false,orderedAt:Date.now(),targetSeconds:c.part==="starter"?480:360,stakesCents:dish.cents}};
  }
  if(activity===ACTIVITY.CHEF_PLATE_INSPECTION && c.extra)
    return {next:ACTIVITY.SERVER_DELIVERY_SEAT_MATCH,data:{extra:c.extra,part:c.part,quantity:1,course:c.course,tomato:false,
      ...(c.withEntree?{withEntree:true,bundled:c.bundled}:{}),
      ...(c.recook?{recook:true,recookAt:c.recookAt}:{}),
      orderedAt:c.orderedAt,targetSeconds:c.targetSeconds,orderCents:c.stakesCents,stakesCents:c.stakesCents}};
  if(activity===ACTIVITY.SERVER_DELIVERY_SEAT_MATCH){
    if(c.part==="dessert"){
      const pause=plan.pace?.dessertMs;
      if(!plan.after || elapsed+(pause??0)>=VISIT_LIMIT_MS-5*minute)return check(pause);
      const request=ask("refill",plan.after,pause,true);
      if(plan.opening)Object.assign(request.data,{refillSeat:0,repeatDrink:true});
      return request;
    }
    if(c.part==="starter" || c.tomato)
      return {next:ACTIVITY.SERVER_SEAT_ORDER,data:{part:"main",pauseMs:0,course:2,courses:2,tomato:false}};
    if(plan.refill && !plan.refillAsked && elapsed<VISIT_LIMIT_MS-5*minute){
      const request=ask("refill",plan.refill);
      request.data.mainServedAt=Date.now();
      return request;
    }
  }
  if(activity===ACTIVITY.SERVER_DESSERT_CHECK_READ && plan.dessert && elapsed<VISIT_LIMIT_MS-10*minute)return ask("dessert",plan.dessert);
  return;
}

export function courseItem(extra:unknown){
  return [...starters,...desserts].find(s=>s.id===extra);
}
