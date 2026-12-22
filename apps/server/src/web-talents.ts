import {prepareOnce} from "./statements.js";
import type {Database} from "./types.js";

type Primary="stamina"|"intellect"|"dexterity"|"charisma";
type Bonus=Partial<Record<Primary|"physical"|"mental"|"speed"|"tips"|"discount",number>> & {zen?:boolean};
type Talent={id:string;label:string;effect:string;tier:"tiny"|"small"|"large"|"ornate";maxRank:1};
type Named=[label:string,effect:string,bonus:Bonus];

// These are shared passives. The role is their location in the web, never
// a restriction on where the point came from or which shift benefits.
const routes:[string,string[],Named,Named][]=[
  ["manager",["fundamentals","flow","people","compliance"],
    ["Buying power","5% lower shop prices and +10 Mental Health.",{discount:5,mental:10}],
    ["Lean operation","10% lower shop prices, but 15% less tip income.",{discount:10,tips:-15}]],
  ["server",["fundamentals","timing","sales","recovery"],
    ["Lovable","5% more income from tips and 5% lower shop prices.",{tips:5,discount:5}],
    ["Showstopper","25% more tip income, but −20 maximum Mental Health.",{tips:25,mental:-20}]],
  ["dishwasher",["fundamentals","flow","chemistry","reliability"],
    ["Second wind","+20 Physical Health and 2% faster movement.",{physical:20,speed:2}],
    ["Ironclad","+60 Physical Health, but 6% slower movement.",{physical:60,speed:-6}]],
  ["chef",["fundamentals","cuisine","expo","leadership"],
    ["Perfect timing","+15 Mental Health and 3% faster movement.",{mental:15,speed:3}],
    ["Zen","Take no physical or mental damage. Move 10% slower.",{zen:true,speed:-10}]],
  ["cook",["fundamentals","stations","mise","tempo"],
    ["Double shift","+15 Physical and +15 Mental Health.",{physical:15,mental:15}],
    ["Rush hour","Move 12% faster, but lose 25 maximum Physical Health.",{speed:12,physical:-25}]],
  ["host-busser",["fundamentals","door","room","support"],
    ["First impressions","8% more tip income and 2% faster movement.",{tips:8,speed:2}],
    ["Grace under pressure","+55 Mental Health, but −20 maximum Physical Health.",{mental:55,physical:-20}]],
  ["bartender",["fundamentals","mixing","frozen","stock"],
    ["Steady hands","+1 Dexterity and +15 Mental Health.",{dexterity:1,mental:15}],
    ["Night owl","+1.5 Stamina and +1.5 Intellect, but 10% less tip income.",{stamina:1.5,intellect:1.5,tips:-10}]]
];
const stats:Primary[]=["stamina","intellect","dexterity","charisma"];
const small:Named[]=[
  ["Long stride","+10 Physical Health and 1% faster movement.",{physical:10,speed:1}],
  ["Clear head","+10 Mental Health.",{mental:10}],
  ["Quick step","Move 1% faster.",{speed:1}],
  ["Good company","2% more income from tips.",{tips:2}]
];
const bonuses=new Map<string,Bonus>();
export const webTalents:Record<string,Talent[]>={};
for(const [i,[role,paths,large,ornate]] of routes.entries()){
  for(const [j,path] of paths.entries()){
    const list:Talent[]=webTalents[role+"/"+path]=[];
    function add(tier:Talent["tier"],[label,effect,bonus]:Named){
      const id="web-"+role+"-"+path+"-"+tier;
      list.push({id,tier,label,effect,maxRank:1});
      bonuses.set(id,bonus);
    }
    const stat=stats[(i+j)%stats.length]!;
    const title=stat[0]!.toUpperCase()+stat.slice(1);
    add("tiny",[title,"+0.1 "+title+".",{[stat]:.1}]);
    add("small",small[(i+j)%small.length]!);
    if(j===1)add("large",large);
    if(j===3)add("ornate",ornate);
  }
}

// Storage limits for the original source IDs. The tree exposes each
// increment separately, with one purchase per node including old saves.
export const MAX_SKILL_RANK=3;
const talentLimits=new Map(Object.values(webTalents).flat().map(t=>[t.id,t.maxRank]));
export function skillRankLimit(id:string){return talentLimits.get(id)??MAX_SKILL_RANK;}

// Read one indexed scalar instead of materializing a character's graph
// for each movement packet. Content keys also survive transaction rollback.
const signature=prepareOnce(`SELECT group_concat(perk) AS ids FROM action_perks
  WHERE character_id=? AND perk GLOB 'web-*' AND ranks>0`);
const base={stamina:0,intellect:0,dexterity:0,charisma:0,physical:0,mental:0,speed:0,tips:0,discount:0,zen:false};
const combinations=new Map<string,Readonly<typeof base>>();
export function webEffects(db:Database,id:string){
  const ids=String(signature(db).get(id)?.ids??"");
  if(!ids)return base;
  const hit=combinations.get(ids);
  if(hit)return hit;
  const result={...base};
  for(const key of ids.split(",")){
    const bonus=bonuses.get(key);
    if(!bonus)continue;
    for(const field of Object.keys(bonus) as (keyof Bonus)[]){
      if(field==="zen")result.zen=true;
      else result[field]=Math.round((result[field]+bonus[field]!)*10)/10;
    }
  }
  if(combinations.size>=512)combinations.delete(combinations.keys().next().value!);
  combinations.set(ids,Object.freeze(result));
  return result;
}
