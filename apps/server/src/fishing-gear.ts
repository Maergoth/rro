import {prepareOnce} from "./statements.js";
import type {Database} from "./types.js";

// Rods improve hook timing. Both the rod and line contribute to the
// tackle's strength. Bait changes the catch table.
export const tackle=[
  {id:"willow",kind:"rod",name:"Willow creek rod",cents:800,bonus:0,detail:"106 rod strength · standard line included"},
  {id:"surf",kind:"rod",name:"Drift surf rod",cents:4200,bonus:45,detail:"121 rod strength · +45 ms to hook"},
  {id:"carbon",kind:"rod",name:"Osprey carbon rod",cents:12200,bonus:90,detail:"136 rod strength · +90 ms to hook"},
  {id:"braid",kind:"line",name:"Braided line",cents:1800,bonus:1,detail:"126 line strength, up from 112"},
  {id:"leader",kind:"line",name:"Fluoro leader",cents:6700,bonus:2,detail:"140 line strength, up from 112"},
  {id:"worms",kind:"bait",name:"Worms",cents:125,bonus:1,detail:"10 casts · more perch and trout"},
  {id:"shrimp",kind:"bait",name:"River shrimp",cents:270,bonus:2,detail:"10 casts · more salmon and trophy fish"},
  {id:"lure",kind:"bait",name:"Silver spoons",cents:560,bonus:3,detail:"10 casts · best odds for rare fish"}
] as const;
export const charms=[
  {id:"knot",kind:"trinket",name:"Bosun’s knot",grade:"rare",stat:"stamina",value:10},
  {id:"gull",kind:"trinket",name:"Sea glass gull",grade:"rare",stat:"dexterity",value:10},
  {id:"crown",kind:"trinket",name:"Crown of Tides",grade:"legendary",stat:"charisma",value:25},
  {id:"star",kind:"trinket",name:"Polaris chronometer",grade:"legendary",stat:"intellect",value:25},
  {id:"marlin",kind:"trinket",name:"Blue Marlin brooch",grade:"legendary",stat:"dexterity",value:25}
] as const;
const charmOf=prepareOnce("SELECT json_extract(gear,'$.equipped.trinket') AS charm FROM fishing_gear WHERE character_id=?");

export function workCharm(db:Database,id:string){
  const worn=charmOf(db).get(id)?.charm;
  return worn?charms.find(c=>c.id===worn):undefined;
}
