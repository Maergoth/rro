import {activeEntrees,houseMenu,houseTargets} from "./house-menu.js";
import {venueFormat} from "./npc-venues.js";
import type {Database} from "./types.js";

// Neighbourhood shops share a local pantry. Lunch gets a regional lead dish,
// bistros borrow the special, and bakeries put the regional sweet on display.
// Keep these in production-slot order so every item still has a real recipe.
type Pantry=[lunch:string,special:string,starter:string,side:string,drink:string,sweet:string,
  music:string];
const districts:Record<string,Pantry>={
  "us-mid-atlantic":["fish-sandwich","cheesesteak","crab-cakes","baked-potato","iced-tea","apple-pie","jazz"],
  "us-pacific-northwest":["salmon","salmon-honey","chowder","wild-rice","cold-brew","cobbler","folk"],
  "us-gulf-coast":["jerk-chicken","shrimp","wings","grits","lemonade","beignets","funk"],
  "ca-great-lakes":["reuben","trout","cheese-toast","mash","root-beer","bread-pudding","rock"],
  "ca-british-columbia":["tuna","salmon-bowl","dumplings","wild-rice","ginger-ale","carrot-cake","ambient"],
  "mx-central":["green-chile","pork-skewers","nachos","rice","lemonade","churros","house"],
  "mx-yucatan":["quesadilla","fish-tacos","peppers","coconut-rice","orange-juice","flan","reggae"],
  "gb-london":["chicken-club","lamb-chops","onion-soup","mash","black-tea","bread-pudding","jazz"],
  "gb-northwest":["lamb-burger","short-rib","tomato-soup","baked-potato","ginger-ale","apple-pie","rock"],
  "fr-idf":["flat-iron","pepper-steak","onion-soup","gratin","espresso","creme-brulee","bossa"],
  "fr-provence":["portobello","eggplant","zucchini","risotto","sparkling","lemon-tart","folk"],
  "jp-kanto":["tuna","teriyaki-bowl","dumplings","rice","black-tea","cheesecake","lo-fi"],
  "jp-kansai":["pork-chop","tofu","calamari","rice","mint-tea","rice-pudding","synthwave"],
};

// Only the district series. Named landmarks and the larger specialty venues
// already have their own curated menus and service formats.
function pantry(id:string,region:string){
  if(!id.startsWith("rr-"+region+"-") || venueFormat(id))return;
  return districts[region];
}

// Called only after a successful INSERT, never on an existing restaurant.
// Store a normal, editable board including the same 30-cover service plan.
export function openLocalKitchen(db:Database,id:string,region:string,concept:string){
  const local=pantry(id,region);
  if(!local || concept==="Breakfast Counter")return;
  const [house,special,tomato,potatoes,soda,cake,music]=local;
  const lunch=concept==="Lunch Bar";
  const bakery=concept==="Bakery Café";
  const kitchen=lunch && region.startsWith("jp-")?"Shokudō":lunch && region.startsWith("mx-")?"Cocina":concept;
  const chef={id,concept:kitchen,is_npc:true};
  const base=houseMenu(chef);
  const variations={...base.variations,cake,
    ...(!bakery && {tomato,potatoes,soda}),
    ...(lunch && {house}),
    ...((lunch || concept==="Neighborhood Bistro") && {special})};
  const board={...base,variations};
  const mains=activeEntrees(chef,board);
  db.prepare("INSERT INTO restaurant_menus(restaurant_id,mains_json,board_json) VALUES(?,?,?)")
    .run(id,JSON.stringify(mains),JSON.stringify({...board,dailySales:houseTargets(mains,board)}));
  db.prepare("UPDATE restaurants SET playlist=? WHERE id=?").run(bakery?"lo-fi":music,id);
}
