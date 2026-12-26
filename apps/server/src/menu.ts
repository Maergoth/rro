import { ApiError, type Database } from "./types.js";
import {transaction} from "./database.js";
import {recordMenuUpkeep} from "./menu-upkeep.js";
import {barRecipe} from "./bar-stock.js";
import {boardDraft,catalog,customize,defaultDressings,dressingChoices,menuOffersDressings,menuVariety,recipeItem,softSlots,type ActiveMenu,type Board} from "./menu-board.js";
import {installedSoftDrinks,softDrinkIds,softDrinkOptions} from "./soft-drinks.js";
import type {availableDispensers} from "./bar-access.js";
import {activeEntrees,houseMenu,houseTargets,signatureIds} from "./house-menu.js";

import {bands,type PriceBand} from "./menu-demand.js";

// Prices are supplements to the normal check, per dish. Weights are relative
// to the dishes still available, so an unavailable main is never rolled.
// Ingredient numbers match the illustrated mise en place on the prep bench.
export const ingredients = ["Tomato", "Basil", "Onion", "Cheese", "Olives"];
// A main includes one side. The garnish and the duo's starter are separate.
export const sides = [
  {id:"fries",label:"Fries"},
  {id:"salad",label:"Side salad"},
  {id:"potatoes",label:"Roasted potatoes"},
  {id:"vegetables",label:"Seasonal vegetables"},
];
const sideIds=sides.map(side=>side.id);
export const starters=[
  {id:"tomato",label:"Grilled tomato",cents:500},
  {id:"garden",label:"Garden salad",cents:600},
];
export const desserts=[
  {id:"cake",label:"Chocolate cake",cents:800},
  {id:"sundae",label:"Berry sundae",cents:700},
];
const starterIds=starters.map(dish=>dish.id);
const dessertIds=desserts.map(dish=>dish.id);
// Live stage duration for a medium, standard cut. Browning targets stay in
// artwork units. Only legacy tasks use the abbreviated grillRate.
function cooking(...stages:["grill"|"baste"|"onion",number][]){
  const heat=stages.map(([action])=>action);
  const heatSeconds=stages.map(([,seconds])=>seconds);
  const steps=heat.length;
  return {heat,heatSeconds,steps,difficulty:["","Easy","Standard","Expert"][steps]!,
    phaseCounts:{prep:1,sear:steps,inspect:3,order:2,tray:1}};
}
// These are promises to the table. Actual heat, prep and finishing times
// depend on the selected dish, cut and cook, independently of service pace.
export const coursePace = {smallPlate:8*60,main:15*60} as const;
const signatures = [
  { id:"house",label:"House burger",targetSeconds:coursePace.main,cents:0,kind:"main",weight:70,...cooking(["grill",480]),
    protein:"beef" as const,grillRate:8,cut:"Burger",side:"Fries",garnish:[0],sear:1480,crust:"Golden crust",
    method:"Slice the tomato. Flip the patty once and match the requested finish." },
  { id:"special",label:"Butter-basted steak",targetSeconds:coursePace.main,cents:800,kind:"main",weight:22,...cooking(["grill",480],["baste",60]),
    protein:"beef" as const,grillRate:4.2,cut:"Steak",side:"Roasted potatoes",garnish:[0,1],sear:1900,crust:"Deep sear",
    method:"Prep tomato and basil. Crosshatch the steak, then spoon butter over it three times." },
  { id:"tasting",label:"Onion steak duo",targetSeconds:coursePace.main,cents:2500,kind:"main",weight:8,...cooking(["grill",420],["baste",60],["onion",90]),
    protein:"beef" as const,grillRate:5,cut:"Steak",side:"Seasonal vegetables",garnish:[2,3,1],sear:1120,crust:"Light sear",
    method:"Prep onion, cheese and basil. Sear, baste three times and finish the caramelized onions with a half turn." },
];
// A recipe can be sold alongside another that uses the same cooking
// sequence. Keep the preparation template but carry its own ID to the bill.
export const mains=signatures.concat(catalog.filter(item=>item.kind==="main" && !item.original).map(item=>{
  const base=signatures.find(main=>main.id===item.base)!;
  return {...base,id:item.id,label:item.label,weight:item.weight,cents:item.priceCents,cut:item.label,
    method:item.label,heatSeconds:item.stageSeconds,
    side:sides.find(side=>side.id===item.defaultSideId)?.label??base.side};
}));
export const maxEntrees=18;
// Keep the first three illustration indices stable. The roll uses only the
// enabled weights. Each measured ingredient occupies one station step.
const houseDrinks = [
  { id:"orange", label:"Orange fizz", cents:400, weight:14, difficulty:"Standard", toleranceMs:230,
    note:"Finish with an orange wheel.", mix:[
    {label:"Orange",ml:120,msPerMl:10,color:"ff982f"},
    {label:"Vanilla",ml:40,msPerMl:25,color:"df9f57"},
    {label:"Soda",ml:160,msPerMl:7,color:"72c8df"},
  ]},
  { id:"berry", label:"Berry cooler", cents:600, weight:8, difficulty:"Standard", toleranceMs:230,
    note:"Serve over crushed ice.", mix:[
    {label:"Berry",ml:60,msPerMl:18,color:"c84271"},
    {label:"Cranberry",ml:80,msPerMl:14,color:"ef5c59"},
    {label:"Iced tea",ml:100,msPerMl:12,color:"d79341"},
  ]},
  { id:"lime", label:"Lime soda", cents:200, weight:20, difficulty:"Easy", toleranceMs:260,
    note:"Finish with a lime wheel.", mix:[
    {label:"Lime",ml:50,msPerMl:20,color:"95cd35"},
    {label:"Soda",ml:300,msPerMl:7,color:"72c8df"},
  ]},
  { id:"soda", label:"Plain soda", cents:0, weight:55, difficulty:"Easy", toleranceMs:320,
    note:"One pour from the soda fountain.", mix:[
    {label:"Soda",ml:300,msPerMl:5,color:"49c1e9"},
  ]},
  { id:"sunset", label:"Sunset cocktail", cents:1200, weight:3, difficulty:"Expert", toleranceMs:145,
    note:"Layer the grenadine last and garnish with a cherry.", mix:[
    {label:"Rum",ml:45,msPerMl:32,color:"d98c36"},
    {label:"Pineapple",ml:90,msPerMl:14,color:"ffce42"},
    {label:"Grenadine",ml:15,msPerMl:92,color:"cf274e"},
  ]},
];
export const drinkIds=houseDrinks.map(d=>d.id);
// Append fixed recipe slots so existing illustration and saved task indices
// do not move. Only posted slots participate in guest orders and costs.
export const drinks=houseDrinks.concat([...softSlots].map(([id,item])=>({
  id,label:item.label,cents:item.priceCents,weight:item.weight,difficulty:"Easy",toleranceMs:item.toleranceMs!,
  note:"One pour from the soda fountain.",mix:item.mix!,
}))).map(drink=>({...drink,steps:drink.mix.length,ml:drink.mix.reduce((sum,part)=>sum+part.ml,0)}));

export function drinkById(id:unknown){
  return drinks.find(drink=>drink.id===id)??drinks[0]!;
}

export function drawDrink(active:readonly string[]){
  const choices=drinks.filter(d=>active.includes(d.id)).sort((a,b)=>b.weight-a.weight);
  let roll=Math.floor(Math.random()*choices.reduce((sum,d)=>sum+d.weight,0));
  for(const choice of choices){
    if(roll<choice.weight)return choice;
    roll-=choice.weight;
  }
  throw new ApiError(500,"This menu has no available drinks.");
}
// A new tasting set starts with this small plate. A stand-alone extra
// or a paid steak request still gets the main only.
const starterHeat=cooking(["grill",240]);
const tastingStarter={
  protein:null,grillRate:4,label:"Grilled tomato",targetSeconds:coursePace.smallPlate,cut:"Grilled tomato",side:"",...starterHeat,
  phaseCounts:{...starterHeat.phaseCounts,inspect:1},
  garnish:[0],sear:1450,crust:"Golden crust",
  method:"Slice the tomato and cook until golden.",
};
// The position is for display. The plate type travels with a ticket so
// in-flight orders from saves which served tomato last can finish unchanged.
export function isTomato(menuId:unknown,course:unknown,tomato?:unknown){
  return menuId==="tasting" && (typeof tomato==="boolean"?tomato:course===2);
}
export function courseDish(menuId:unknown,course:unknown,tomato?:unknown){
  const main=mains.find(d=>d.id===menuId);
  return main && isTomato(menuId,course,tomato) ? {...main,...tastingStarter} : main;
}
const ids = mains.map(dish => dish.id);

function menuChoices(active:string[],enabledStarters:string[],enabledMains:string[]) {
  const available=sides.filter(side=>active.includes(side.id));
  return mains.filter(main=>signatureIds.includes(main.id) || enabledMains.includes(main.id)).map(main=>{
    const paired=main.id==="tasting" && enabledStarters.includes("tomato");
    const dish={...main,label:main.id==="tasting" && !paired?"Onion steak":main.label,
      side:(available.find(side=>side.label===main.side)??available[0]!).label};
    return {...dish,repeatCents:Math.max(800,dish.cents),courses:paired?2:1,
      ...(paired?{firstCourse:tastingStarter,secondCourse:dish}:{})};
  });
}

function menuItems(activeSides:string[],activeStarters:string[],board:Board,enabledMains:string[],enabledDrinks:string[]){
  const sideChoices=sides.map(s=>customize(s,board));
  const choices=menuChoices(activeSides,activeStarters,enabledMains).map(main=>{
    const slot=sides.findIndex(s=>main.side===s.label);
    const choice=customize(main,board);
    return {...choice,side:sideChoices[slot]?.label??main.side,
      ...(choice.firstCourse?{firstCourse:customize({...choice.firstCourse,id:"tomato"},board),
      secondCourse:customize(choice.secondCourse!,board)}:{})};
  });
  const drinkChoices=drinks.filter(d=>drinkIds.includes(d.id) || enabledDrinks.includes(d.id))
    .map(d=>({...customize(d,board),recipeId:recipeItem(d.id,board)!.id}));
  const dailySales=Object.fromEntries([...choices.map(c=>c.id),...starterIds,...dessertIds,...sideIds,...drinkChoices.map(d=>d.id)]
    .map(slot=>[slot,board.dailySales?.[slot]??10]));
  return {choices,dailySales,starterChoices:starters.map(s=>customize(s,board)),dessertChoices:desserts.map(d=>customize(d,board)),
    drinkChoices,sideChoices,variations:board.variations,prices:board.prices,
    dressings:board.dressings??[...defaultDressings],dressingChoices};
}

function describeMenu<T extends ActiveMenu>(menu:T){
  return {...menu,offersDressings:menuOffersDressings(menu),...menuVariety(menu)};
}

type Dispensers=ReturnType<typeof availableDispensers>;
export function restaurantMenu(db: Database, restaurantId: string, workingBar=true, dispensers?:Dispensers) {
  const row = db.prepare(`SELECT r.id,r.is_npc,r.concept,r.build_width,m.mains_json, m.drinks_json, m.sides_json, m.starters_json, m.desserts_json, m.bulk, m.pricing, m.board_json
    FROM restaurants r LEFT JOIN restaurant_menus m ON m.restaurant_id = r.id
    WHERE r.id = ? AND r.status = 'active'`).get(restaurantId);
  if (!row) throw new ApiError(404, "Restaurant not found.");
  const activeSides=row.sides_json?JSON.parse(String(row.sides_json)) as string[]:[...sideIds];
  const activeStarters=row.starters_json?JSON.parse(String(row.starters_json)) as string[]:[...starterIds];
  let board=houseMenu(row);
  const active=activeEntrees(row,board);
  if(active.length>signatureIds.length && (!row.mains_json || row.mains_json===JSON.stringify(signatureIds)))
    board={...board,dailySales:{...board.dailySales,...houseTargets(active,board)}};
  if(!workingBar){
    // Keep the saved board intact. Each substitute belongs to its recipe slot.
    const variations={...board.variations},prices={...board.prices};
    for(const slot of drinkIds){
      if(!barRecipe(variations[slot]??slot)?.alcoholic)continue;
      if(slot==="sunset")variations[slot]="sunrise";
      else delete variations[slot];
      if(prices[slot]!==0)delete prices[slot];
    }
    board={...board,variations,prices};
  }
  const capacity=dispensers??installedSoftDrinks(db,restaurantId,workingBar,!!row.is_npc);
  const posted=row.drinks_json?JSON.parse(String(row.drinks_json)) as string[]:[...drinkIds];
  // A machine may have been sold, broken or replaced since the last edit.
  // Preserve the saved board so repairs restore its original assortment.
  const inactiveDrinks=softDrinkOptions(posted,board).slice(capacity.softDrinkCapacity).map(item=>item.slot);
  const enabled=posted.filter(slot=>!inactiveDrinks.includes(slot));
  if(!enabled.length){
    // A hot drink remains possible while all cold equipment is down.
    enabled.push("soda");
    board={...board,variations:{...board.variations,soda:"coffee"},prices:{...board.prices,soda:0}};
  }
  return describeMenu({
    mains:active,
    bulk: Boolean(row.bulk),
    pricing:(row.pricing??"standard") as PriceBand,
    ...menuItems(activeSides,activeStarters,board,active,enabled),
    ...capacity,softDrinkIds,starterSoftDrinks:!row.drinks_json,inactiveDrinks,
    starters:activeStarters,
    starterTargetSeconds:coursePace.smallPlate,
    desserts:row.desserts_json?JSON.parse(String(row.desserts_json)) as string[]:[...dessertIds],
    sides:activeSides,
    ingredients,
    drinks:enabled,
  });
}

// Old clients may update drinks and mains without touching these sections.
// An explicitly empty list disables that course on the next shift/menu.
function optionalCourse(request:unknown,current:string[],all:string[],course:string){
  if(request===undefined)return current;
  if(!Array.isArray(request) || request.length>all.length || new Set(request).size!==request.length ||
      request.some(id=>!all.includes(id)))throw new ApiError(400,"Choose each available "+course+" at most once.");
  return all.filter(id=>request.includes(id));
}

export function menuDraft(db: Database, restaurantId: string, characterId: string, body: Record<string, unknown>,
    dispensers?:()=>Dispensers|undefined) {
  const restaurant = db.prepare("SELECT owner_character_id FROM restaurants WHERE id = ? AND status = 'active'").get(restaurantId);
  if (!restaurant) throw new ApiError(404, "Restaurant not found.");
  if (restaurant.owner_character_id !== characterId) {
    const lead = db.prepare(`SELECT 1 FROM shift_presences p JOIN service_shifts s ON s.id = p.service_shift_id
      WHERE s.restaurant_id = ? AND s.state IN ('crew-call','open','closing') AND p.character_id = ?
      AND p.kind = 'employee' AND p.role_id IN ('chef','manager') AND p.left_at IS NULL`).get(restaurantId, characterId);
    if (!lead) throw new ApiError(403, "Only the owner or a manager or chef on duty can change this menu.");
  }
  const selected = body.mains;
  if (!Array.isArray(selected) || !selected.length || selected.length > maxEntrees ||
      new Set(selected).size !== selected.length || selected.some(id => !ids.includes(id))) {
    throw new ApiError(400, `Choose 1 to ${maxEntrees} different entrées.`);
  }
  if (typeof body.bulk !== "boolean") throw new ApiError(400, "Choose whether to allow double orders.");
  const active = ids.filter(id => selected.includes(id));
  const current=restaurantMenu(db,restaurantId,true,dispensers?.());
  const pricing=body.pricing===undefined?current.pricing:body.pricing;
  if(typeof pricing!=="string" || !Object.hasOwn(bands,pricing)) throw new ApiError(400,"Choose Value, Standard or Premium.");
  const beverages = body.drinks === undefined ? current.drinks : body.drinks;
  if (!Array.isArray(beverages) || !beverages.length || beverages.length > drinkIds.length+softSlots.size ||
      new Set(beverages).size !== beverages.length || beverages.some(id => !drinkIds.includes(id) && !softSlots.has(id))) {
    throw new ApiError(400, "Pick at least one drink and list each drink only once.");
  }
  const requested=body.sides===undefined?current.sides:body.sides;
  if (!Array.isArray(requested) || !requested.length || requested.length>sideIds.length ||
      new Set(requested).size!==requested.length || requested.some(id=>!sideIds.includes(id))) {
    throw new ApiError(400,"Choose at least one side and list each side only once.");
  }
  const activeSides=sideIds.filter(id=>requested.includes(id));
  const activeStarters=optionalCourse(body.starters,current.starters,starterIds,"starter");
  const activeDesserts=optionalCourse(body.desserts,current.desserts,dessertIds,"dessert");
  const board=boardDraft(current,body);
  if(new Set(active.map(id=>recipeItem(id,board)!.id)).size!==active.length)
    throw new ApiError(400,"List each entrée only once.");
  if(new Set(beverages.map(id=>recipeItem(id,board)!.id)).size!==beverages.length)
    throw new ApiError(400,"List each drink only once.");
  if(softDrinkOptions(beverages,board).length>current.softDrinkCapacity)
    throw new ApiError(400,`Your equipment supports ${current.softDrinkCapacity} soft drinks. Install or repair a larger fountain or bar gun.`);
  const enabled=drinkIds.filter(id=>beverages.includes(id)).concat(beverages.filter(id=>softSlots.has(id)));
  return describeMenu({...current,mains:active,drinks:enabled,sides:activeSides,starterSoftDrinks:false,inactiveDrinks:[],
    starters:activeStarters,desserts:activeDesserts,
    ...menuItems(activeSides,activeStarters,board,active,enabled),bulk:body.bulk,pricing:pricing as PriceBand});
}

export function setMenu(db: Database, restaurantId: string, characterId: string, body: Record<string, unknown>,
    dispensers?:()=>Dispensers|undefined) {
  return transaction(db,()=>{
    const menu=menuDraft(db,restaurantId,characterId,body,dispensers);
    db.prepare(`INSERT INTO restaurant_menus (restaurant_id,mains_json,drinks_json,sides_json,starters_json,desserts_json,bulk,pricing,board_json)
      VALUES (?,?,?,?,?,?,?,?,?)
      ON CONFLICT(restaurant_id) DO UPDATE SET mains_json=excluded.mains_json,drinks_json=excluded.drinks_json,
        sides_json=excluded.sides_json,starters_json=excluded.starters_json,desserts_json=excluded.desserts_json,
        bulk=excluded.bulk,pricing=excluded.pricing,board_json=excluded.board_json`)
      .run(restaurantId,JSON.stringify(menu.mains),JSON.stringify(menu.drinks),JSON.stringify(menu.sides),
        JSON.stringify(menu.starters),JSON.stringify(menu.desserts),Number(menu.bulk),menu.pricing,
        JSON.stringify({variations:menu.variations,prices:menu.prices,dressings:menu.dressings,dailySales:menu.dailySales}));
    recordMenuUpkeep(db,restaurantId,menu);
    return menu;
  });
}

export function drawOrder(db: Database, restaurantId: string, menu=restaurantMenu(db,restaurantId)) {
  const available = menu.choices.filter(dish => menu.mains.includes(dish.id));
  let roll = Math.floor(Math.random() * available.reduce((sum, dish) => sum + dish.weight, 0));
  for (const dish of available) {
    if (roll < dish.weight) {
      const quantity = menu.bulk && Math.random() < 0.2 ? 2 : 1;
      return { menuId: dish.id, orderCents: dish.cents, quantity };
    }
    roll -= dish.weight;
  }
  throw new ApiError(500, "This menu has no available mains.");
}
