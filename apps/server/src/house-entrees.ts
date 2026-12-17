import {createHash} from "node:crypto";
import type {MenuSource} from "./house-menu.js";
import type {Board} from "./menu-board.js";
import {venueFormat,type VenueFormat} from "./npc-venues.js";

// The house, special and tasting recipes lead the menu. Fill the rest in
// kitchen sections so a seafood grill still has a few land and garden dishes,
// and a breakfast counter has room for lunch without becoming a steakhouse.
const selections={
  pier:[
    "salmon salmon-honey tuna swordfish trout shrimp scallops lobster-tail fish-tacos fish-sandwich",
    "portobello cauliflower","chicken-skillet strip short-rib steak-sandwich"],
  gulf:[
    "fish-sandwich fish-tacos shrimp scallops swordfish tuna salmon trout salmon-honey",
    "bean-burger veg-fajitas","jerk-chicken chicken-quarters green-chile pork-skewers chicken-fajitas"],
  smoke:[
    "short-rib smokehouse steak-sandwich chicken-quarters pork-chop ham-steak strip pork-apple",
    "portobello bean-burger","salmon salmon-honey chicken-club buffalo-wrap beef-skewers ribeye"],
  supper:[
    "strip ribeye filet pepper-steak flat-iron short-rib skirt lamb-chops pork-medallions",
    "cauliflower portobello halloumi","salmon trout scallops chicken-skillet pork-chop shrimp steak-sandwich"],
  garden:[
    "chicken-skillet salmon trout pork-apple lamb-chops chicken-kebab lamb-kebab swordfish",
    "halloumi cauliflower portobello eggplant","pork-medallions flat-iron shrimp scallops salmon-honey chicken-and-onions"],
  market:[
    "fish-tacos chicken-fajitas quesadilla green-chile skirt pork-skewers beef-skewers",
    "veg-fajitas bean-burger","shrimp chicken-quarters breakfast-burrito chicken-kebab cubano tuna jerk-chicken"],
  coast:[
    "fish-tacos tuna shrimp swordfish fish-sandwich salmon scallops jerk-chicken",
    "veg-fajitas bean-burger","chicken-fajitas pork-skewers quesadilla green-chile skirt cubano chicken-quarters"],
  pub:[
    "smash smokehouse mushroom-swiss patty-melt chicken-burger steak-sandwich fish-sandwich reuben lamb-burger",
    "portobello bean-burger","chicken-quarters pork-chop flat-iron short-rib buffalo-wrap chicken-club cheesesteak"],
  griddle:[
    "pancakes french-toast breakfast-hash steak-eggs egg-muffin omelet breakfast-burrito ham-steak",
    "avocado-toast","patty-melt chicken-club steak-sandwich reuben cheesesteak halloumi"],
  pacific:[
    "teriyaki-bowl salmon-bowl tuna salmon salmon-honey pork-skewers shrimp scallops",
    "tofu eggplant","chicken-kebab beef-skewers pork-medallions chicken-and-onions swordfish chicken-skillet"],
  lunch:[
    "chicken-club buffalo-wrap fish-sandwich reuben patty-melt chicken-burger cubano cheesesteak steak-sandwich",
    "portobello bean-burger avocado-toast","mushroom-swiss smash quesadilla chicken-skillet fish-tacos chicken-kebab"],
} satisfies Record<VenueFormat["cuisine"]|"lunch",[string,string,string]>;

function neighborhood(concept:string):keyof typeof selections{
  if(/breakfast|bakery|brunch|caf[eé]/i.test(concept))return "griddle";
  if(/noodle|night market|shokud|pacific/i.test(concept))return "pacific";
  if(/coastal cocina/i.test(concept))return "coast";
  if(/cocina/i.test(concept))return "market";
  if(/gulf/i.test(concept))return "gulf";
  if(/seafood|coast/i.test(concept))return "pier";
  if(/tasting|supper/i.test(concept))return "supper";
  if(/bistro|provençal|seasonal|market|small plates/i.test(concept))return "garden";
  if(/lunch/i.test(concept))return "lunch";
  return "pub";
}

const cache=new Map<string,string[]>();
export function houseEntrees(row:MenuSource,board:Board):string[]{
  const id=String(row.id),concept=String(row.concept);
  const venue=venueFormat(id,row.build_width===undefined?undefined:Number(row.build_width));
  // One coastal smokehouse pairs smoked meats with the local catch.
  const cuisine=venue?.cuisine==="smoke" && /seafood/i.test(concept)?"pier":
    venue?.cuisine??neighborhood(concept);
  const specials=["house","special","tasting"].map(slot=>board.variations[slot]??slot);
  const key=[id,concept,cuisine,venue?.scale,...specials].join("/");
  const existing=cache.get(key);
  if(existing)return existing.slice();
  const seed=createHash("sha256").update(key).digest();
  const total=venue?.scale==="flagship"?16:venue?.scale==="hall"?13+seed[0]!%2:
    venue?.scale==="district"?10+seed[0]!%3:7+seed[0]!%4;
  const extra=total-specials.length;
  const options=(section:string)=>section.split(" ").filter(dish=>!specials.includes(dish));
  const [line,plants,alternatives]=selections[cuisine];
  const specialty=options(line),vegetarian=options(plants);
  const choices:string[]=[];
  function take(pool:string[],count:number){
    for(let i=0;i<count && pool.length;i++){
      const index=seed[choices.length+1]!%pool.length;
      choices.push(pool.splice(index,1)[0]!);
    }
  }
  take(specialty,Math.ceil(extra*.55));
  take(vegetarian,extra>=10?2:1);
  take(options(alternatives),extra-choices.length);
  take([...specialty,...vegetarian],extra-choices.length);
  cache.set(key,choices);
  return choices.slice();
}
