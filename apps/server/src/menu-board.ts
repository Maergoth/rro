import {readFileSync} from "node:fs";
import {resolve} from "node:path";
import {ApiError} from "./types.js";
type Option={id:string,label:string,base:string,original:boolean,kind:string,priceCents:number,ingredientCents:number,
  family:string,defaultTemperatureId:string|null,askTemperature?:boolean,defaultSideId:string|null,
  stageSeconds:number[],protein:string|null,temperatureIds:string[],toppingIds:string[],modifierIds?:string[],dressingIds?:string[],maxToppings:number,
  weight:number,ml?:number,toleranceMs?:number,mix?:{label:string,ml:number,msPerMl:number,color:string}[]};
type Topping={id:string,label:string,priceCents:number,ingredientCents:number,baseId?:string,portion?:"none"|"side"|"extra"};
const data=JSON.parse(readFileSync(resolve("packages/game-data/menu/catalog.json"),"utf8")) as
  {items:Option[],temperatures:{id:string,label:string}[],toppings:Topping[],dressings?:string[]};
export const defaultDressings=["ranch","caesar","balsamic","honey-mustard"];
export const dressings=data.dressings??defaultDressings;
export const catalog=data.items.map(item=>({...item,offersDressings:item.toppingIds.some(id=>dressings.includes(id))}));
const byId=new Map(catalog.map(x=>[x.id,x]));
// Each single-pour, cold, non-alcoholic recipe can also occupy its own
// nozzle. Keep the five original drink slots and their old orders intact.
export const softSlots=new Map(catalog.filter(item=>item.kind==="drink" && item.mix?.length===1 &&
  item.defaultTemperatureId==="cold" && ["Fountain","Water","Juice","Tea","Coffee"].includes(item.family))
  .map(item=>["tap-"+item.id,{...item,original:false}]));
const toppingRows=new Map(data.toppings.map(t=>[t.id,t]));
export function topping(id:string){return toppingRows.get(id);}
export const dressingChoices=dressings.map(id=>toppingRows.get(id)!);
export type Board={variations:Record<string,string>,prices:Record<string,number>,dressings?:string[],dailySales?:Record<string,number>};
export type ActiveMenu=Board & {mains:string[],drinks:string[],sides:string[],starters:string[],desserts:string[]};
function slots(menu:ActiveMenu){
  return [...menu.mains,...menu.drinks,...menu.sides,...menu.starters,...menu.desserts];
}
export function menuOffersDressings(menu:ActiveMenu){
  return slots(menu).some(id=>recipeItem(id,menu)?.offersDressings);
}
export function assortment(menu:ActiveMenu){
  return {recipes:slots(menu).length,dressings:menuOffersDressings(menu)?(menu.dressings??defaultDressings).length:0};
}
// One main, one side and one drink is the smallest playable menu. Extra
// choices increase the odds of a specific request, with diminishing returns.
export function menuVariety(menu:ActiveMenu){
  const count=assortment(menu);
  const variety=Math.max(0,count.recipes-3)+count.dressings;
  return {customOrderChance:8+Math.round(50*variety/(32+variety)),varietyHappiness:Math.round(4*variety/(12+variety))};
}
export function readBoard(raw:unknown):Board{
  return raw?JSON.parse(String(raw)):{variations:{},prices:{}};
}
export function boardDraft(existing:Board,body:Record<string,unknown>):Board{
  const choices=body.dressings===undefined?existing.dressings??defaultDressings:body.dressings;
  if(!Array.isArray(choices) || choices.length>dressings.length || new Set(choices).size!==choices.length ||
    choices.some(id=>!dressings.includes(id)))throw new ApiError(400,"Choose each available dressing at most once.");
  const dailySales={...existing.dailySales};
  if(body.dailySales!==undefined){
    if(!body.dailySales || typeof body.dailySales!=="object" || Array.isArray(body.dailySales))
      throw new ApiError(400,"Enter daily sales for each dish.");
    for(const [slot,count] of Object.entries(body.dailySales)){
      const dish=byId.get(slot);
      if(!(dish?.original || dish?.kind==="main" || softSlots.has(slot)) || !Number.isInteger(count) || count<0 || count>999)
        throw new ApiError(400,"Use a whole number from 0 to 999 for each menu slot.");
      dailySales[slot]=count;
    }
  }
  const result:Board={variations:{},prices:{},dressings:dressings.filter(id=>choices.includes(id)),dailySales};
  for(const key of ["variations","prices"] as const){
    const value=body[key]===undefined?existing[key]:body[key];
    if(!value || typeof value!=="object" || Array.isArray(value))throw new ApiError(400,"Choose a valid menu.");
    for(const [slot,id] of Object.entries(value)){
      const tap=key==="prices"?softSlots.get(slot):undefined;
      const base=tap??byId.get(slot);
      if(!base || (!tap && !base.original && (key==="variations" || base.kind!=="main")))throw new ApiError(400,"Unknown recipe slot.");
      if(key==="variations"){
        // Beverage recipes carry their own ingredients and station. Keeping
        // them tied to a single base used to make coffee displace all sodas.
        const choice=typeof id==="string"?byId.get(id):undefined;
        const drink=base.kind==="drink" && choice?.kind==="drink" && !choice.original;
        if(!choice || (choice.base!==slot && !drink))throw new ApiError(400,"Choose a compatible recipe.");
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
  return softSlots.get(String(slot))??byId.get(board?.variations[String(slot)]??String(slot));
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
  const item=recipeItem(id,board);
  return (item?.modifierIds??item?.toppingIds??[]).map(key=>toppingRows.get(key)!).filter(t=>{
    const base=t.baseId??t.id;
    return !dressings.includes(base) || (board?.dressings??defaultDressings).includes(base);
  });
}
export function servingTemps(id:string,board?:Board){
  const allowed=recipeItem(id,board)?.temperatureIds??[];
  return data.temperatures.filter(t=>allowed.includes(t.id));
}
