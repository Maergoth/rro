import {readFileSync} from "node:fs";
import {resolve} from "node:path";
import {ApiError} from "./types.js";
type Option={id:string,label:string,base:string,original:boolean,kind:string,priceCents:number,ingredientCents:number,
  family:string,defaultTemperatureId:string|null,defaultSideId:string|null,
  stageSeconds:number[],protein:string|null,temperatureIds:string[],toppingIds:string[],maxToppings:number,
  weight:number,ml?:number,toleranceMs?:number,mix?:{label:string,ml:number,msPerMl:number,color:string}[]};
const data=JSON.parse(readFileSync(resolve("packages/game-data/menu/catalog.json"),"utf8")) as
  {items:Option[],temperatures:{id:string,label:string}[],toppings:{id:string,label:string}[]};
export const catalog=data.items;
const byId=new Map(catalog.map(x=>[x.id,x]));
export type Board={variations:Record<string,string>,prices:Record<string,number>};
export function readBoard(raw:unknown):Board{
  return raw?JSON.parse(String(raw)):{variations:{},prices:{}};
}
export function boardDraft(existing:Board,body:Record<string,unknown>):Board{
  const result:Board={variations:{},prices:{}};
  for(const key of ["variations","prices"] as const){
    const value=body[key]===undefined?existing[key]:body[key];
    if(!value || typeof value!=="object" || Array.isArray(value))throw new ApiError(400,"Choose a valid menu.");
    for(const [slot,id] of Object.entries(value)){
      const base=byId.get(slot);
      if(!base?.original)throw new ApiError(400,"Unknown recipe slot.");
      if(key==="variations"){
        if(typeof id!=="string" || byId.get(id)?.base!==slot)throw new ApiError(400,"Choose a compatible recipe.");
        if(id!==slot)result.variations[slot]=id;
      }else{
        if(!Number.isSafeInteger(id) || id<0 || id>6000 || base.kind==="side")
          throw new ApiError(400,"Use a price between $0 and $60. Sides are included.");
        if(body.prices===undefined && result.variations[slot]!==existing.variations[slot])continue;
        result.prices[slot]=id;
      }
    }
  }
  return result;
}
export function recipeItem(slot:unknown,board?:Board){
  return byId.get(board?.variations[String(slot)]??String(slot));
}
export function menuPrice(slot:string,board?:Board){
  return board?.prices[slot]??recipeItem(slot,board)?.priceCents??0;
}
// The regular cover already includes a basic entree and drink. Charge the
// incremental food cost independently of the price the chef typed.
export function supplementCost(slot:string,board?:Board){
  const item=recipeItem(slot,board)!;
  if(item.original)return Math.round(item.priceCents*.8);
  return Math.max(0,item.ingredientCents-(item.kind==="main"?480:item.kind==="drink"?40:0));
}
export function customize<T extends {id:string,label:string}>(original:T,board?:Board):T{
  const item=recipeItem(original.id,board);
  if(!item || (!board?.variations[original.id] && board?.prices[original.id]===undefined))return original;
  return {...original,...(!item.original?{label:item.label,weight:item.weight,
    ...(item.mix?{mix:item.mix,toleranceMs:item.toleranceMs,ml:item.ml,note:item.label}:{}),
    ...(item.stageSeconds.length?{heatSeconds:item.stageSeconds,cut:item.label,method:item.label}:{}),
  }:{}),...("cents" in original?{cents:menuPrice(original.id,board)}:{})};
}
export function toppingsFor(id:string,board?:Board){
  const allowed=recipeItem(id,board)?.toppingIds??[];
  return data.toppings.filter(t=>allowed.includes(t.id));
}
export function servingTemps(id:string,board?:Board){
  const allowed=recipeItem(id,board)?.temperatureIds??[];
  return data.temperatures.filter(t=>allowed.includes(t.id));
}
