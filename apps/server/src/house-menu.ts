import {createHash} from "node:crypto";
import {readBoard,recipeItem,type Board} from "./menu-board.js";
import {venueBoard,venueFormat} from "./npc-venues.js";
import {houseEntrees} from "./house-entrees.js";

// House recipes for unattended venues. Each column stays in its production
// slot so the order pad, shopping list, kitchen and street price agree.
const menus=[
  {match:/breakfast|bakery|brunch|caf[eé]/i,
    house:"pancakes french-toast egg-muffin avocado-toast",special:"omelet breakfast-burrito breakfast-hash",
    tasting:"steak-sandwich halloumi patty-melt",potatoes:"hash-browns oatmeal grits biscuits",salad:"fruit yogurt",
    tomato:"pineapple cheese-toast",garden:"melon pear-salad",soda:"coffee apple-juice orange-juice",
    lime:"peach-tea hot-cocoa",orange:"mocha banana-shake",berry:"latte",cake:"waffle apple-pie beignets"},
  {match:/gulf|seafood|coast|pacific/i,
    house:"fish-sandwich salmon tuna",special:"trout shrimp fish-tacos salmon-honey swordfish",tasting:"scallops beef-skewers",
    potatoes:"wild-rice pilaf baked-potato",salad:"slaw cucumber",vegetables:"asparagus corn green-beans",
    tomato:"calamari crab-cakes chowder",garden:"shrimp-cocktail smoked-fish",soda:"iced-tea lemonade sparkling",
    lime:"half-and-half pink-lemonade",sunset:"island sunrise",cake:"lime-pie lemon-tart"},
  {match:/noodle|night market|shokud/i,
    house:"jerk-chicken tuna salmon",special:"tofu teriyaki-bowl salmon-bowl",tasting:"pork-medallions beef-skewers scallops",
    potatoes:"rice coconut-rice",vegetables:"cabbage noodles",tomato:"dumplings",garden:"smoked-fish melon",
    soda:"mint-tea black-tea iced-tea",orange:"ginger-spark",cake:"rice-pudding cheesecake"},
  {match:/cocina/i,
    house:"quesadilla green-chile",special:"fish-tacos skirt pork-skewers",tasting:"chicken-fajitas veg-fajitas",
    fries:"plantains",potatoes:"rice",vegetables:"black-beans corn",tomato:"nachos peppers",garden:"southwest",
    soda:"lemonade cola",berry:"hibiscus",cake:"churros flan"},
  {match:/tasting|supper|provençal|bistro|small plates/i,
    house:"flat-iron pork-chop portobello salmon",special:"ribeye lamb-chops pepper-steak short-rib chicken-skillet eggplant",
    tasting:"filet lamb-kebab scallops pork-medallions",potatoes:"gratin mash risotto",vegetables:"brussels asparagus",
    tomato:"stuffed-mushrooms onion-soup zucchini",garden:"beet caprese pear-salad",soda:"sparkling mint-tea",
    sunset:"citrus-sour ginger-mule",cake:"tiramisu creme-brulee lemon-tart",sundae:"mousse lemon-sorbet"},
  {match:/.*/,
    house:"house smash bean-burger buffalo-wrap chicken-club chicken-burger reuben fish-sandwich",
    special:"special cubano cheesesteak chicken-kebab chicken-skillet chicken-quarters mushroom-swiss",
    tasting:"tasting patty-melt chicken-and-onions steak-sandwich beef-skewers",
    fries:"fries wedges onion-rings shoestring",potatoes:"mac baked-potato mash",salad:"slaw caesar-side salad",
    tomato:"wings pretzel nachos cheese-toast",garden:"garden cobb greek",soda:"soda root-beer cola iced-tea",
    lime:"cherry-cola peach-tea chocolate-shake",cake:"cake apple-pie brownie pecan-pie"},
];
const cache=new Map<string,Board>();
export type MenuSource={id?:unknown,is_npc?:unknown,concept?:unknown,mains_json?:unknown,board_json?:unknown,build_width?:unknown};
export const signatureIds=["house","special","tasting"];

export function activeEntrees(row:MenuSource,board:Board){
  const selected=row.mains_json?JSON.parse(String(row.mains_json)) as string[]:[...signatureIds];
  if(!row.is_npc)return selected;
  if(row.mains_json || row.board_json){
    const format=venueFormat(String(row.id),row.build_width===undefined?undefined:Number(row.build_width));
    if(!format || row.mains_json!==JSON.stringify(signatureIds) || row.board_json!==venueBoard(format))return selected;
  }
  return selected.concat(houseEntrees(row,board));
}

// Redistribute the house's covers across its recipes, keeping the original
// number of meals and allocating the fractional remainder exactly once.
export function houseTargets(active:string[],board:Board){
  const covers=signatureIds.reduce((sum,id)=>sum+(board.dailySales?.[id]??10),0);
  const weights=active.map(id=>recipeItem(id,board)!.weight);
  const total=weights.reduce((sum,w)=>sum+w,0);
  let sold=0,cumulative=0;
  return Object.fromEntries(active.map((id,i)=>{
    cumulative+=weights[i]!;
    const quota=Math.round((covers-active.length)*cumulative/total);
    const count=1+quota-sold;
    sold=quota;
    return [id,count];
  }));
}

export function houseMenu(row:MenuSource):Board{
  if(row.board_json || row.mains_json || !row.is_npc)return readBoard(row.board_json);
  const concept=String(row.concept),key=row.id+"/"+concept;
  const existing=cache.get(key);
  if(existing)return existing;
  const seed=createHash("sha256").update(key).digest();
  const {match,...menu}=menus.find(m=>m.match.test(concept))!;
  const variations:Record<string,string>={};
  for(const [i,[slot,list]] of Object.entries(menu).entries()){
    const options=list.split(" ");
    const chosen=options[seed[i]!%options.length]!;
    if(slot!==chosen)variations[slot]=chosen;
  }
  // Each house offers an inclusive cover. Other orders keep their own
  // supplements, costs and demand weights.
  const board={variations,prices:{house:0,soda:0}};
  cache.set(key,board);
  return board;
}
