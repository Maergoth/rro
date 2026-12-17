import {recipeItem,type Board} from "./menu-board.js";

// Prices are cents per ready portion. One whole package yields five cuts.
const products=[
  ["patty","Burger patty","Ground beef roll",125],
  ["steak","Steak","Strip loin",350],
  ["medallion","Medallion","Tenderloin",550],
  ["chicken","Chicken","Chicken pack",180],
  ["pork","Pork","Pork loin",220],
  ["lamb","Lamb","Lamb rack",380],
  ["tuna","Tuna","Tuna loin",350],
  ["salmon","Salmon","Salmon side",320],
  ["swordfish","Swordfish","Swordfish loin",380],
  ["trout","Trout","Whole trout",280],
  ["fish","White fish","White fish fillet",210],
  ["shrimp","Shrimp","Shrimp pack",320],
  ["scallops","Scallops","Scallop pack",420],
  ["lobster","Lobster","Lobster pack",550],
  ["egg","Eggs","Egg carton",95],
  ["griddle","Griddle portion","Breakfast pack",95],
  ["portobello","Portobello","Portobello pack",145],
  ["cauliflower","Cauliflower","Whole cauliflower",115],
  ["tofu","Tofu","Tofu block",110],
  ["bean","Bean patty","Bean patty mix",105],
  ["vegetables","Vegetable strips","Vegetable pack",125],
  ["eggplant","Eggplant","Whole eggplant",120],
  ["halloumi","Halloumi","Halloumi block",200],
] as const;
export type Protein=typeof products[number][0];
export const cuts=products.map(([protein,label,wholeLabel,unitCents])=>
  ({protein,label,wholeLabel,unitCents,wholeCents:unitCents*4,yieldCount:5}));

// A single cut can appear under several different dishes on a menu.
export function reserveMain(stock:Map<string,number>,menuId:string,count:number,board?:Board){
  const cut=recipeProtein(menuId,board);
  for(const [id,left] of stock)if(id===menuId || (cut && recipeProtein(id,board)===cut))
    stock.set(id,left-count);
}

// A custom main keeps the cooking stages of its slot, but always draws
// from its own ingredient. Dishes sharing the same cut share stock.
export function recipeProtein(slot:string,board?:Board):Protein|null{
  const item=recipeItem(slot,board);
  if(!item || item.kind!=="main")return null;
  switch(item.protein){
    case "beef":return item.family==="Burger" || item.id==="patty-melt"?"patty":
      item.id==="tasting" || item.id==="filet"?"medallion":"steak";
    case "chicken":case "pork":case "lamb":case "egg":return item.protein;
    case "fish":return item.id.startsWith("salmon")?"salmon":
      item.id==="tuna" || item.id==="swordfish" || item.id==="trout"?item.id:"fish";
    case "seafood":return item.id==="shrimp" || item.id==="scallops"?item.id:"lobster";
    case "griddle":return item.id==="cubano"?"pork":item.id==="reuben"?"steak":"griddle";
    case "plant":return item.id==="bean-burger"?"bean":item.id==="veg-fajitas"?"vegetables":
      cuts.find(c=>c.protein===item.id)?.protein??null;
    default:return null;
  }
}
