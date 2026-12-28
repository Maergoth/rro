import {prepareOnce} from "./statements.js";
import {ApiError,type Database} from "./types.js";
import {recoverySpot} from "./recovery-spots.js";
import {characterHardship} from "./hardship.js";
import {BASE_ATTRIBUTE,characterAttributes} from "./attributes.js";
import {webEffects} from "./web-talents.js";

function limits(db:Database,id:string,stats?:ReturnType<typeof characterAttributes>){
  const web=webEffects(db,id);
  const values=stats??characterAttributes(db,id,web);
  const caps=characterHardship(db,id);
  const bonus=(key:string)=>Math.max(0,(values.find(a=>a.attributeId===key)?.value??BASE_ATTRIBUTE)-BASE_ATTRIBUTE);
  // Scale before rounding so 5.1 Stamina grants the intended half point on a 100 HP base.
  const maximum=(base:number,key:string)=>Math.round(base*(20000+Math.round(1000*bonus(key)))/20000);
  return {physicalMax:maximum(caps.physicalMax,"stamina")+web.physical,
    mentalMax:maximum(caps.mentalMax,"intellect")+web.mental,
    speed:(1+Math.min(.30,bonus("dexterity")*.03))*(1+web.speed/100),zen:web.zen};
}

// Sprinting continuously for one hour costs ten points. Walking remains
// available at zero health so there is always a way to reach care.
export const FAST_DRAIN=10/3600;
export const DAY_MS=86400000;
export const CARE_MS=60000;
export const CARE_GAIN=5;
export const DOCTOR_CENTS=2500;
type Kit={x:number,y:number,dx:number,dy:number};
const vitalsRead=prepareOnce("SELECT * FROM character_vitals WHERE character_id=?");
const workerPosition=prepareOnce(`SELECT position_x,position_y,elevation FROM shift_presences WHERE service_shift_id=? AND character_id=?
  AND kind='employee' AND left_at IS NULL`);
const write=prepareOnce(`INSERT INTO character_vitals(character_id,body,focus,changed,recovery_at,care_until,physical_cost,mental_cost)
  VALUES(?,?,?,?,?,?,?,?) ON CONFLICT(character_id) DO UPDATE SET body=excluded.body,focus=excluded.focus,
  changed=excluded.changed,recovery_at=excluded.recovery_at,care_until=excluded.care_until,
  physical_cost=excluded.physical_cost,mental_cost=excluded.mental_cost`);

// Start each recovery day with the first injury, independent of district or
// shift. Project missed days in one step and persist only when health changes.
export function condition(db:Database,shift:string,id:string,now:number,_standUntil=now,layout?:Record<string,unknown>,stats?:ReturnType<typeof characterAttributes>){
  const {physicalMax,mentalMax,speed,zen}=limits(db,id,stats);
  const row=vitalsRead(db).get(id);
  const due=Number(row?.recovery_at??0);
  const days=due&&now>=due?Math.floor((now-due)/DAY_MS)+1:0;
  const retained=Math.pow(.9,days);
  const recover=(max:number,old:number)=>{
    const balance=max-Math.max(0,max-old)*retained;
    return balance>max-1e-8?max:balance;
  };
  const physical=recover(physicalMax,Number(row?.body??physicalMax));
  const mental=recover(mentalMax,Number(row?.focus??mentalMax));
  const at=Number(row?.changed??0);
  const worker=layout&&shift?workerPosition(db).get(shift,id):undefined;
  const spot=worker&&layout?recoverySpot(layout,Number(worker.position_x),Number(worker.position_y),Number(worker.elevation)):null;
  const aid=worker&&layout?(layout.firstAid??layout.lightSwitch) as Kit|undefined:undefined;
  return {physical,mental,physicalMax,mentalMax,speed,...(zen?{zen}:{}),bodyAt:at,physicalCost:Number(row?.physical_cost??0),
    mentalCost:Number(row?.mental_cost??0),at,exhausted:!physical||!mental,firstAid:aid??null,recoverySpot:spot,
    recoveryAt:physical===physicalMax&&mental===mentalMax?0:due+days*DAY_MS,
    careUntil:Number(row?.care_until??0),doctorCents:DOCTOR_CENTS};
}

export function requireFit(db:Database,shift:string,id:string,now=Date.now()){
  const row=vitalsRead(db).get(id);
  if(!row||row.body&&row.focus||Number(row.recovery_at)<=now)return;
  if(!row.body)throw new ApiError(409,"Use the first aid kit near the light switch or visit the doctor off duty.");
  throw new ApiError(409,"Take a mental break in the walk-in or on the outdoor service pad.");
}

export function spend(db:Database,shift:string,id:string,now:number,physical:number,mental:number){
  const v=condition(db,shift,id,now);
  settleVitals(db,shift,id,now,v,v.physical-physical,physical,mental);
}

export function settleVitals(db:Database,_shift:string,id:string,now:number,v:ReturnType<typeof condition>,
    balance:number,physical:number,mental:number){
  if(v.zen||(!physical&&!mental))return false;
  const body=balance<1e-8?0:Math.min(v.physicalMax,balance);
  const focus=v.mental-mental<1e-8?0:Math.min(v.mentalMax,v.mental-mental);
  const changed=Math.max(v.at,now);
  write(db).run(id,body,focus,changed,v.recoveryAt||changed+DAY_MS,v.careUntil,physical,mental);
  return !v.exhausted&&(!body||!focus);
}

export function restoreHealth(db:Database,id:string,now:number,v:ReturnType<typeof condition>,action:"first-aid"|"mental"|"doctor"){
  const full=action==="doctor";
  const body=full?v.physicalMax:Math.min(v.physicalMax,v.physical+(action==="first-aid"?CARE_GAIN:0));
  const focus=full?v.mentalMax:Math.min(v.mentalMax,v.mental+(action==="mental"?CARE_GAIN:0));
  if(body===v.physical&&focus===v.mental)throw new ApiError(409,"You are already at full health for this treatment.");
  if(!full&&v.careUntil>now)throw new ApiError(409,"Wait for the care timer before taking another break.");
  write(db).run(id,body,focus,now,body===v.physicalMax&&focus===v.mentalMax?0:v.recoveryAt,full?0:now+CARE_MS,0,0);
}

// Per accepted step, including when another job covers it. Skill point
// placement and equipped ratings travel with the person doing the work.
type Load=[body:number,focus:number,technique:"dexterity"|"intellect"|"charisma"];
const loads:Record<string,Load>={
  seat:[.4,.5,"charisma"],reset:[2,.6,"dexterity"],
  order:[1,3,"charisma"],pour:[1.25,1,"dexterity"],tray:[3.5,2,"dexterity"],
  scrub:[2,.5,"dexterity"],rack:[1.7,.6,"dexterity"],trash:[4,1,"dexterity"],
  spill:[3.5,1.5,"dexterity"],maintenance:[3,2,"intellect"],
  prep:[1.5,1,"dexterity"],sear:[1,2.5,"intellect"],inspect:[.75,1.6,"dexterity"],
  dispatch:[.5,2.5,"intellect"],staff:[.5,2,"charisma"],
  restroom:[10,8,"dexterity"],"restroom-supplies":[3,1,"dexterity"],
};
export function toll(kind:string,failed:boolean,spill:boolean,attributes:{attributeId:string,value:number}[],
    gear:Record<string,number>,context:Record<string,unknown>){
  const surface=context.surface;
  const job=surface==="restroom" || surface==="restroom-supplies"?surface:kind;
  const [body,focus,technique]=loads[job]??[1,1,"intellect"];
  const points=(id:string)=>Math.max(0,(attributes.find(a=>a.attributeId===id)?.value??5)-5+(gear[id]??0)/25);
  const skill=points(technique);
  const cost=(raw:number,reduction:number)=>Math.round(raw*Math.max(.55,1-reduction)*100)/100;
  const physical=cost(body+(spill?3:0),.05*points("stamina")+.025*skill);
  const mental=cost(focus+(failed?3:0)+(spill?2:0),.045*skill+.02*points("intellect")+(failed?.02*points("luck"):0));
  return {physical,mental};
}

// A depleted resource matters in proportion to what the job actually uses.
export function fatiguePenalty(energy:{physical:number,mental:number,zen?:boolean},load:{physical:number,mental:number}){
  if(energy.zen)return 0;
  const deficit=(v:number)=>Math.max(0,20-v);
  const weighted=deficit(energy.physical)*load.physical+deficit(energy.mental)*load.mental;
  return Math.ceil(weighted/(4*Math.max(.01,load.physical+load.mental)));
}
