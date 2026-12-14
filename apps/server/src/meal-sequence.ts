import {createHash} from "node:crypto";
import {type restaurantMenu,starters,desserts,drinks} from "./menu.js";

type Menu=ReturnType<typeof restaurantMenu>;
type Part="starter"|"dessert"|"refill";
export function planVisit(id:string,menu:Menu,main:string,drink:string,remaining:number){
  const seed=createHash("sha256").update("courses/"+id).digest();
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
  const starter=pair?"tomato":seed[0]!<83?pick(menu.starterChoices??starters,menu.starters,seed[1]!):"";
  const repeat=(roll:number)=>pick(menu.drinkChoices??drinks,[drink],roll)||pick(menu.drinkChoices??drinks,menu.drinks,roll);
  const refill=seed[2]!<184?repeat(seed[3]!):"";
  const dessert=seed[4]!<89?pick(menu.dessertChoices??desserts,menu.desserts,seed[5]!):"";
  const after=dessert && seed[6]!<55?repeat(seed[7]!):"";
  return {starter,refill,dessert,after,pair,starters:menu.starters,desserts:menu.desserts};
}
type Plan=ReturnType<typeof planVisit>;
type Ctx=Record<string,unknown>;
type Step={next:string,data:Ctx};

// Extra orders rejoin the regular kitchen, or go straight to the cold
// pass. Only the first drink and the main use the ordinary chain.
export function nextCourse(plan:Plan,activity:string,c:Ctx,elapsed:number):Step|undefined{
  const ask=(part:Part,item:string,delay=0,after=false):Step=>({
    next:"server-seat-order",data:{part,item,after,pauseMs:delay,quantity:1}
  });
  const check=():Step=>({next:"server-split-payment",data:{pauseMs:Math.min(240_000,Math.max(0,3_480_000-elapsed))}});
  if(activity==="server-beverage-discovery"){
    if(c.part==="refill")return c.after?check():{next:"server-two-bite-check",data:{mainServedAt:c.mainServedAt}};
    if(plan.starter)return ask("starter",plan.starter,c.rush?90_000:120_000);
  }
  if(activity==="server-seat-order" && c.part==="refill")
    return {next:"server-beverage-discovery",data:{part:c.part,drinkId:c.item,after:c.after,mainServedAt:c.mainServedAt}};
  if(activity==="server-seat-order" && (c.part==="starter" || c.part==="dessert")){
    if(c.item==="tomato")return;
    const dish=[...starters,...desserts].find(s=>s.id===c.item)!;
    return {next:"chef-plate-inspection",data:{extra:c.item,part:c.part,quantity:1,course:c.part==="starter"?1:3,
      tomato:false,orderedAt:Date.now(),targetSeconds:c.part==="starter"?480:360,stakesCents:dish.cents}};
  }
  if(activity==="chef-plate-inspection" && c.extra)
    return {next:"server-delivery-seat-match",data:{extra:c.extra,part:c.part,quantity:1,course:c.course,tomato:false,
      orderedAt:c.orderedAt,targetSeconds:c.targetSeconds,orderCents:c.stakesCents,stakesCents:c.stakesCents}};
  if(activity==="server-delivery-seat-match"){
    if(c.part==="dessert")return plan.after && elapsed<3_300_000?ask("refill",plan.after,0,true):check();
    if(c.part==="starter" || c.tomato)
      return {next:"server-seat-order",data:{part:"main",pauseMs:0,course:2,courses:2,tomato:false}};
    if(plan.refill && elapsed<3_300_000){
      const request=ask("refill",plan.refill);
      request.data.mainServedAt=Date.now();
      return request;
    }
  }
  if(activity==="server-dessert-check-read" && plan.dessert && elapsed<3_000_000)return ask("dessert",plan.dessert);
  return;
}

export function courseItem(extra:unknown){
  return [...starters,...desserts].find(s=>s.id===extra);
}
