import type {Database} from "./types.js";

// Health per second. Mirror the prediction values in movement.gd.
export const STANDING_RECOVERY=100/120;
export const WALKING_RECOVERY=100/300;
export const FAST_DRAIN=.6;

// Personal resources belong to one shift. Charge only accepted inputs,
// so duplicate commands, lag and reconnects can't change the balance.
export function condition(db:Database,shift:string,id:string,now:number,standUntil=now){
  const row=db.prepare(`SELECT body,focus,changed,body_at,physical_cost,mental_cost FROM shift_vitals
    WHERE shift_id=? AND worker=?`).get(shift,id);
  const dex=Number(db.prepare("SELECT value FROM character_attributes WHERE character_id=? AND attribute_id='dexterity'").get(id)?.value??5);
  const rest=Math.max(0,now-Number(row?.changed??now)-5000)/1000;
  const bodyAt=Number(row?.body_at??row?.changed??0);
  const physical=Math.min(100,Number(row?.body??100)+Math.max(0,standUntil-bodyAt)*STANDING_RECOVERY/1000);
  const mental=Math.min(100,Number(row?.focus??100)+rest*.25);
  const speed=1+Math.min(.30,Math.max(0,dex-5)*.03);
  return {physical,mental,speed,bodyAt,physicalCost:Number(row?.physical_cost??0),mentalCost:Number(row?.mental_cost??0),at:Number(row?.changed??0)};
}
export function spend(db:Database,shift:string,id:string,now:number,physical:number,mental:number){
  const v=condition(db,shift,id,now);
  settleVitals(db,shift,id,now,v,v.physical-physical,physical,mental);
}
export function settleVitals(db:Database,shift:string,id:string,now:number,v:ReturnType<typeof condition>,
    balance:number,physical:number,mental:number){
  const body=balance>100-1e-8?100:Math.max(0,balance);
  const bodyAt=Math.max(v.bodyAt,now);
  // Ordinary walking changes physical recovery without restarting the
  // mental recovery delay or flashing the last injury on the HUD.
  if(!physical && !mental){
    if(v.physical<100)db.prepare("UPDATE shift_vitals SET body=?,body_at=? WHERE shift_id=? AND worker=?")
      .run(body,bodyAt,shift,id);
    return;
  }
  db.prepare(`INSERT INTO shift_vitals(shift_id,worker,body,body_at,focus,changed,physical_cost,mental_cost)
    VALUES(?,?,?,?,?,?,?,?) ON CONFLICT(shift_id,worker) DO UPDATE SET
    body=excluded.body,body_at=excluded.body_at,focus=excluded.focus,changed=excluded.changed,
    physical_cost=excluded.physical_cost,mental_cost=excluded.mental_cost`)
    .run(shift,id,body,bodyAt,Math.max(0,v.mental-mental),Math.max(v.at,now),physical,mental);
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
export function fatiguePenalty(energy:{physical:number,mental:number},load:{physical:number,mental:number}){
  const deficit=(v:number)=>Math.max(0,20-v);
  const weighted=deficit(energy.physical)*load.physical+deficit(energy.mental)*load.mental;
  return Math.ceil(weighted/(4*Math.max(.01,load.physical+load.mental)));
}
