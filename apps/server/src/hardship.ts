import {prepareOnce} from "./statements.js";
import type {Database} from "./types.js";

// At bankruptcy the last set of restrictions stays in force. Earnings
// restore bonuses for the whole account, including gear still equipped.
const limits=[
  [100,100], [95,100], [95,95], [90,95], [90,90], [90,90],
  [85,90], [85,85], [85,85], [80,85], [80,85], [80,80],
] as const;
export const BANKRUPTCY_WEEKS=limits.length;

function effects(week:number){
  const [mentalMax,physicalMax]=limits[week]!;
  const vehicleDisabled=week>=5,styleDisabled=week>=8,gearDisabled=week>=10;
  const active:string[]=[];
  if(mentalMax<100)active.push("Mental cap "+mentalMax);
  if(physicalMax<100)active.push("Physical cap "+physicalMax);
  if(vehicleDisabled)active.push("No vehicle XP bonus");
  if(styleDisabled)active.push("No clothing or accessory bonuses");
  if(gearDisabled)active.push("No personal work gear bonuses");
  return {mentalMax,physicalMax,vehicleDisabled,styleDisabled,gearDisabled,active};
}

// Show only the current cap for each resource and only the change due next.
const stages=limits.map((_,week)=>{
  const current=effects(week);
  const next=week===limits.length-1?"Bankruptcy":
    effects(week+1).active.find(text=>!current.active.includes(text))!;
  return {...current,next};
});

export function hardship(weeks:number){
  const week=Math.max(0,Math.floor(weeks)||0);
  const state=stages[Math.min(week,stages.length-1)]!;
  return week>=stages.length?{...state,active:[...state.active,"Bankruptcy"],next:""}:state;
}

const accountHardship=prepareOnce(`SELECT w.broke_weeks FROM characters c
    JOIN account_wallets w ON w.account_id=c.account_id WHERE c.id=?`);

export function characterHardship(db:Database,id:string){
  const row=accountHardship(db).get(id);
  return hardship(Number(row?.broke_weeks??0));
}
