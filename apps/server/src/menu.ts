import { ApiError, type Database } from "./types.js";

import {bands,type PriceBand} from "./menu-demand.js";

// Prices are supplements to the normal check, per dish. Weights are relative
// to the dishes still available, so an unavailable main is never rolled.
// Ingredient numbers match the illustrated mise en place on the prep bench.
export const ingredients = ["Tomato", "Basil", "Onion", "Cheese", "Olives"];
function cooking(...heat:("grill"|"baste"|"onion")[]){
  const steps=heat.length;
  return {heat,steps,difficulty:["","Easy","Standard","Expert"][steps]!,
    phaseCounts:{prep:1,sear:steps,inspect:steps,order:2,tray:3}};
}
// These are promises to the table. Actual heat, prep and finishing times
// depend on the selected dish, cut and cook, independently of service pace.
export const coursePace = {smallPlate:8*60,main:15*60} as const;
export const mains = [
  { id:"house",label:"House burger",targetSeconds:coursePace.main,cents:0,kind:"main",weight:70,...cooking("grill"),
    protein:"beef" as const,grillRate:8,cut:"Burger",side:"Tomato",garnish:[0],sear:1480,crust:"Golden crust",
    method:"Slice the tomato. Turn the patty a quarter turn and match the requested finish." },
  { id:"special",label:"Butter-basted steak",targetSeconds:coursePace.main,cents:800,kind:"main",weight:22,...cooking("grill","baste"),
    protein:"beef" as const,grillRate:4.2,cut:"Steak",side:"Herb butter",garnish:[0,1],sear:1900,crust:"Deep sear",
    method:"Prep tomato and basil. Crosshatch the steak, then spoon butter over it three times." },
  { id:"tasting",label:"Onion steak duo",targetSeconds:coursePace.main,cents:2500,kind:"main",weight:8,...cooking("grill","baste","onion"),
    protein:"beef" as const,grillRate:5,cut:"Steak",side:"Caramelized onion",garnish:[2,3,1],sear:1120,crust:"Light sear",
    method:"Prep onion, cheese and basil. Sear, baste three times and stir the onion half a turn." },
];
// Keep the first three illustration indices stable. The roll uses only the
// enabled weights. Each measured ingredient occupies one station step.
export const drinks = [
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
].map(drink=>({...drink,steps:drink.mix.length,ml:drink.mix.reduce((sum,part)=>sum+part.ml,0)}));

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
const tastingStarter={
  protein:null,grillRate:4,label:"Grilled tomato",targetSeconds:coursePace.smallPlate,cut:"Grilled tomato",side:"Roasted tomato",...cooking("grill"),
  garnish:[0],sear:1450,crust:"Golden crust",
  method:"Slice the tomato, turn it a quarter turn, then flip when golden.",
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
const drinkIds = drinks.map(drink => drink.id);

export function restaurantMenu(db: Database, restaurantId: string) {
  const row = db.prepare(`SELECT m.mains_json, m.drinks_json, m.bulk, m.pricing
    FROM restaurants r LEFT JOIN restaurant_menus m ON m.restaurant_id = r.id
    WHERE r.id = ? AND r.status = 'active'`).get(restaurantId);
  if (!row) throw new ApiError(404, "Restaurant not found.");
  return {
    mains: row.mains_json ? JSON.parse(String(row.mains_json)) as string[] : [...ids],
    bulk: Boolean(row.bulk),
    pricing:(row.pricing??"standard") as PriceBand,
    choices: mains.map(dish => ({...dish,repeatCents:Math.max(800,dish.cents),
      courses:dish.id==="tasting"?2:1,...(dish.id==="tasting"?{firstCourse:tastingStarter,secondCourse:dish}:{})})),
    ingredients,
    drinks: row.drinks_json ? JSON.parse(String(row.drinks_json)) as string[] : [...drinkIds],
    drinkChoices: drinks,
  };
}

export function menuDraft(db: Database, restaurantId: string, characterId: string, body: Record<string, unknown>) {
  const restaurant = db.prepare("SELECT owner_character_id FROM restaurants WHERE id = ? AND status = 'active'").get(restaurantId);
  if (!restaurant) throw new ApiError(404, "Restaurant not found.");
  if (restaurant.owner_character_id !== characterId) {
    const chef = db.prepare(`SELECT 1 FROM shift_presences p JOIN service_shifts s ON s.id = p.service_shift_id
      WHERE s.restaurant_id = ? AND s.state IN ('crew-call','open','closing') AND p.character_id = ?
      AND p.kind = 'employee' AND p.role_id = 'chef' AND p.left_at IS NULL`).get(restaurantId, characterId);
    if (!chef) throw new ApiError(403, "Only the owner or the chef on duty can change this menu.");
  }
  const selected = body.mains;
  if (!Array.isArray(selected) || !selected.length || selected.length > ids.length ||
      new Set(selected).size !== selected.length || selected.some(id => !ids.includes(id))) {
    throw new ApiError(400, "Pick at least one available main and list each main only once.");
  }
  if (typeof body.bulk !== "boolean") throw new ApiError(400, "Choose whether to allow double orders.");
  const active = ids.filter(id => selected.includes(id));
  const current=restaurantMenu(db,restaurantId);
  const pricing=body.pricing===undefined?current.pricing:body.pricing;
  if(typeof pricing!=="string" || !Object.hasOwn(bands,pricing)) throw new ApiError(400,"Choose Value, Standard or Premium.");
  const beverages = body.drinks === undefined ? current.drinks : body.drinks;
  if (!Array.isArray(beverages) || !beverages.length || beverages.length > drinkIds.length ||
      new Set(beverages).size !== beverages.length || beverages.some(id => !drinkIds.includes(id))) {
    throw new ApiError(400, "Pick at least one drink and list each drink only once.");
  }
  return {...current,mains:active,drinks:drinkIds.filter(id=>beverages.includes(id)),bulk:body.bulk,pricing:pricing as PriceBand};
}

export function setMenu(db: Database, restaurantId: string, characterId: string, body: Record<string, unknown>) {
  const menu=menuDraft(db,restaurantId,characterId,body);
  db.prepare(`INSERT INTO restaurant_menus (restaurant_id,mains_json,drinks_json,bulk,pricing) VALUES (?,?,?,?,?)
    ON CONFLICT(restaurant_id) DO UPDATE SET mains_json=excluded.mains_json,drinks_json=excluded.drinks_json,
      bulk=excluded.bulk,pricing=excluded.pricing`)
    .run(restaurantId,JSON.stringify(menu.mains),JSON.stringify(menu.drinks),Number(menu.bulk),menu.pricing);
  return menu;
}

export function drawOrder(db: Database, restaurantId: string, menu=restaurantMenu(db,restaurantId)) {
  const available = mains.filter(dish => menu.mains.includes(dish.id));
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
