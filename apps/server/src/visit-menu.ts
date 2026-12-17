import {ApiError,type Database} from "./types.js";
import {loadContent,type ContentRegistry} from "./content.js";
import {restaurantMenu} from "./menu.js";
import {audience,bands} from "./menu-demand.js";
import {dressings,menuPrice,recipeItem,servingTemps,toppingsFor,type Board} from "./menu-board.js";

export type VisitCourse="drink"|"starter"|"main"|"side"|"dessert";
export type VisitItem={
  course:VisitCourse,id:string,slot:string,artId:string,label:string,description:string,
  priceCents:number,supplementCents:number,bandCents:number,
  temperatures:string[],defaultTemperature:string,temperatureLabels:Record<string,string>,askTemperature?:boolean,
  modifiers:string[],maxModifiers:number,modifierLabels:Record<string,string>,defaultSide:string,dressings?:string[],
  modifierBases?:Record<string,string>,modifierPortions?:Record<string,string>,modifierPrices?:Record<string,number>
};
let fallback:ContentRegistry|undefined;

// The restaurant sells a specific recipe, not the underlying production
// slot. Do not silently substitute a newly posted recipe for a stale order.
export function visitMenu(db:Database,house:string,registry?:ContentRegistry,
    admitted?:(Board & {drinks:string[]})|ReturnType<typeof restaurantMenu>):VisitItem[]{
  // A seated diner must see the same recipes and prices the waiter's ticket
  // uses, including the zero-proof substitutions for this particular party.
  const board=admitted && "mains" in admitted?admitted:
    {...restaurantMenu(db,house),...admitted};
  const base=audience(db,house,registry??(fallback??=loadContent())).base;
  const groups:[VisitCourse,string[]][]=[
    ["drink",board.drinks],["starter",board.starters],["main",board.mains],
    ["side",board.sides],["dessert",board.desserts],
  ];
  const availableSides=board.sides.map(s=>recipeItem(s,board)!.id);
  const labels=(list:{id:string,label:string}[])=>Object.fromEntries(list.map(o=>[o.id,o.label]));
  return groups.flatMap(([course,slots])=>slots.map(slot=>{
    const item=recipeItem(slot,board)!;
    const supplementCents=course==="side"?0:menuPrice(slot,board);
    const bandCents=course==="main"?bands[board.pricing]:0;
    const priceCents=course==="main"?base+bandCents+supplementCents:supplementCents;
    const temperatureLabels=labels(servingTemps(slot,board));
    const toppings=toppingsFor(slot,board);
    const modifierLabels=labels(toppings);
    const modifierBases=Object.fromEntries(toppings.map(t=>[t.id,t.baseId??t.id]));
    const modifierPortions=Object.fromEntries(toppings.map(t=>[t.id,t.portion??"normal"]));
    const modifierPrices=Object.fromEntries(toppings.map(t=>[t.id,t.priceCents]));
    const defaultSide=course==="main"?availableSides.find(s=>s===item.defaultSideId)??availableSides[0]!:"";
    const description=course==="drink" && item.mix
      ?item.mix.map(m=>m.label).join(", ")+" · "+item.ml+" ml"
      :course==="main"?item.family+" · "+(item.temperatureIds.length?"Choose the finish and one side":"Includes one side")
      :course==="side"?"Included with a main"+(item.maxToppings?" · Up to "+item.maxToppings+" extras":"")
      :[item.family,temperatureLabels[item.defaultTemperatureId??""]].filter(Boolean).join(" · ");
    return {
      course,id:item.id,slot,artId:slot,label:item.id==="tasting"?"Onion steak":item.label,description,
      priceCents,supplementCents,bandCents,defaultSide,
      temperatures:[...item.temperatureIds],defaultTemperature:item.defaultTemperatureId??"",temperatureLabels,
      ...(course==="drink"?{askTemperature:!!item.askTemperature}:{}),
      modifiers:toppings.map(t=>t.id),maxModifiers:item.maxToppings,modifierLabels,modifierBases,modifierPortions,modifierPrices,
      dressings:toppings.filter(t=>dressings.includes(t.id)).map(t=>t.id)
    };
  }));
}

function extras(value:unknown,max:number):string[]{
  if(value===undefined)return [];
  if(!Array.isArray(value)||value.length>max||new Set(value).size!==value.length||
    value.some(v=>typeof v!=="string"))throw new ApiError(400,"Choose each topping once, within the listed limit.");
  return value;
}

function priceExtras(item:VisitItem,ids:string[]){
  const bases=ids.map(id=>item.modifierBases?.[id]??id);
  if(new Set(bases).size!==bases.length)
    throw new ApiError(400,"Choose only one portion of each topping.");
  if(bases.filter(base=>item.dressings?.includes(base)).length>1)
    throw new ApiError(400,"Choose one dressing per salad.");
  // Preserve the inclusive quote on meals ordered from pre-pricing menus.
  return ids.reduce((sum,id)=>sum+(item.modifierPrices?.[id]??0),0);
}

// Receive IDs only. The quoted check, labels and production slots always
// come from a server-owned copy of the menu.
export function chooseCourse(menu:readonly VisitItem[],payload:Record<string,unknown>){
  if(payload.quantity!==undefined && payload.quantity!==1)throw new ApiError(400,"Choose one item per guest.");
  const selected=menu.find(m=>m.course===payload.course && m.id===payload.id);
  if(!selected)throw new ApiError(409,"That item is unavailable. Check the restaurant menu.");
  const {course,id,label,slot,priceCents,supplementCents,bandCents}=selected;
  const temperature=payload.temperature===undefined || payload.temperature===""?selected.defaultTemperature:payload.temperature;
  if(typeof temperature!=="string" || temperature && !selected.temperatures.includes(temperature))
    throw new ApiError(400,"Choose one of the listed temperatures.");
  const sideId=payload.side===undefined || payload.side===""?selected.defaultSide:payload.side;
  const side=course==="main"?menu.find(m=>m.course==="side" && m.id===sideId):undefined;
  if(course==="main"?!side:sideId!=="")throw new ApiError(400,"Choose an available side with a main.");
  const modifiers:string[]=[];
  const sideModifiers=[...extras(payload.sideModifiers,side?.maxModifiers??0)];
  for(const key of extras(payload.modifiers,selected.maxModifiers+(side?.maxModifiers??0))){
    if(selected.modifiers.includes(key))modifiers.push(key);
    else if(side?.modifiers.includes(key) && !sideModifiers.includes(key))sideModifiers.push(key);
    else throw new ApiError(400,"Choose a topping offered with this order.");
  }
  if(modifiers.length>selected.maxModifiers || sideModifiers.length>(side?.maxModifiers??0) ||
    sideModifiers.some(key=>!side?.modifiers.includes(key)))
    throw new ApiError(400,"Check the available toppings and limits for each item.");
  const modifierCents=priceExtras(selected,modifiers)+(side?priceExtras(side,sideModifiers):0);
  return {course,id,slot,label,priceCents:priceCents+modifierCents,supplementCents:supplementCents+modifierCents,modifierCents,bandCents,temperature,
    temperatureLabel:selected.temperatureLabels[temperature]??"",modifiers,
    modifierLabels:modifiers.map(key=>selected.modifierLabels[key]!),
    side:side?.id??"",sideSlot:side?.slot??"",sideLabel:side?.label??"",sideModifiers,
    sideModifierLabels:sideModifiers.map(key=>side!.modifierLabels[key]!)};
}
export type VisitChoice=ReturnType<typeof chooseCourse>;
