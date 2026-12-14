import {ApiError,type Database} from "./types.js";
import {loadContent,type ContentRegistry} from "./content.js";
import {restaurantMenu} from "./menu.js";
import {audience,bands} from "./menu-demand.js";
import {menuPrice,recipeItem,servingTemps,toppingsFor} from "./menu-board.js";

export type VisitCourse="drink"|"starter"|"main"|"side"|"dessert";
export type VisitItem={
  course:VisitCourse,id:string,slot:string,artId:string,label:string,description:string,
  priceCents:number,supplementCents:number,bandCents:number,
  temperatures:string[],defaultTemperature:string,temperatureLabels:Record<string,string>,
  modifiers:string[],maxModifiers:number,modifierLabels:Record<string,string>,defaultSide:string
};
let fallback:ContentRegistry|undefined;

// The restaurant sells a specific recipe, not the underlying production
// slot. Do not silently substitute a newly posted recipe for a stale order.
export function visitMenu(db:Database,house:string,registry?:ContentRegistry):VisitItem[]{
  const board=restaurantMenu(db,house);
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
    const modifierLabels=labels(toppingsFor(slot,board));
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
      modifiers:[...item.toppingIds],maxModifiers:item.maxToppings,modifierLabels
    };
  }));
}

function extras(value:unknown,max:number):string[]{
  if(value===undefined)return [];
  if(!Array.isArray(value)||value.length>max||new Set(value).size!==value.length||
    value.some(v=>typeof v!=="string"))throw new ApiError(400,"Choose each topping once, within the listed limit.");
  return value;
}

// Receive IDs only. The quoted check, labels and production slots always
// come from a server-owned copy of the menu.
export function chooseCourse(menu:readonly VisitItem[],payload:Record<string,unknown>){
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
  return {course,id,slot,label,priceCents,supplementCents,bandCents,temperature,
    temperatureLabel:selected.temperatureLabels[temperature]??"",modifiers,
    modifierLabels:modifiers.map(key=>selected.modifierLabels[key]!),
    side:side?.id??"",sideSlot:side?.slot??"",sideLabel:side?.label??"",sideModifiers,
    sideModifierLabels:sideModifiers.map(key=>side!.modifierLabels[key]!)};
}
export type VisitChoice=ReturnType<typeof chooseCourse>;
