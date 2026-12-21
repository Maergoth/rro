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

// Health per second. Mirror the prediction values in movement.gd.
export const STANDING_RECOVERY=100/120;
export const WALKING_RECOVERY=100/300;
export const FAST_DRAIN=.6;
export const BREAK_MS=5*60_000;

type Resting={body:number;focus:number;depleted_at:number;shift_id:string|null;
  spot:ReturnType<typeof recoverySpot>;ready_at:number};

const recoveryLock=prepareOnce("SELECT * FROM worker_recovery WHERE worker=?");
const vitalsRead=prepareOnce(`SELECT body,focus,changed,body_at,physical_cost,mental_cost FROM shift_vitals
    WHERE shift_id=? AND worker=?`);

// Position comes from accepted server movement. Looking around, heartbeats
// and rereading a snapshot must not restart an uninterrupted break.
function recovery(db:Database,shift:string,id:string,now:number,standUntil:number,layout?:Record<string,unknown>){
  const lock=recoveryLock(db).get(id) as Resting|undefined;
  if(!lock)return;
  if(layout){
    const worker=db.prepare(`SELECT position_x,position_y FROM shift_presences WHERE service_shift_id=? AND character_id=?
      AND kind='employee' AND left_at IS NULL`).get(shift,id);
    if(worker){
      const spot=recoverySpot(layout,Number(worker.position_x),Number(worker.position_y));
      if(spot!==lock.spot || (spot && shift!==lock.shift_id)){
        lock.spot=spot;
        lock.shift_id=spot?shift:null;
        lock.ready_at=spot?Math.max(now,lock.depleted_at)+BREAK_MS:0;
        db.prepare("UPDATE worker_recovery SET shift_id=?,spot=?,ready_at=? WHERE worker=?")
          .run(lock.shift_id,spot,lock.ready_at,id);
      }
    }
  }
  // An accepted movement packet starts before its last frame arrives.
  // Only standing time before the first frame can complete a break.
  if(lock.shift_id!==shift || !lock.spot || Math.min(now,standUntil)<lock.ready_at)return lock;
  const {physicalMax,mentalMax}=limits(db,id);
  db.prepare(`INSERT INTO shift_vitals(shift_id,worker,body,body_at,focus,changed,physical_cost,mental_cost)
    VALUES(?,?,?,?,?,?,0,0) ON CONFLICT(shift_id,worker) DO UPDATE SET
    body=excluded.body,body_at=excluded.body_at,focus=excluded.focus,changed=excluded.changed,physical_cost=0,mental_cost=0`)
    .run(shift,id,physicalMax,lock.ready_at,mentalMax,lock.ready_at);
  db.prepare("DELETE FROM worker_recovery WHERE worker=?").run(id);
}

export function requireFit(db:Database,shift:string,id:string,now=Date.now()){
  if(recovery(db,shift,id,now,now))
    throw new ApiError(409,"Take a five-minute break in the walk-in or by the dumpster.");
}

export function interruptRecovery(db:Database,shift:string,id:string){
  db.prepare("UPDATE worker_recovery SET spot=NULL,ready_at=0,shift_id=NULL WHERE worker=? AND shift_id=?").run(id,shift);
}

// Personal resources belong to one shift. Charge only accepted inputs,
// so duplicate commands, lag and reconnects can't change the balance.
export function condition(db:Database,shift:string,id:string,now:number,standUntil=now,layout?:Record<string,unknown>,stats?:ReturnType<typeof characterAttributes>){
  const lock=recovery(db,shift,id,now,standUntil,layout);
  const {physicalMax,mentalMax,speed,zen}=limits(db,id,stats);
  const row=vitalsRead(db).get(shift,id);
  const rest=Math.max(0,now-Number(row?.changed??now)-5000)/1000;
  const bodyAt=Number(row?.body_at??row?.changed??0);
  const physical=Math.min(physicalMax,lock?.body??Number(row?.body??physicalMax)+Math.max(0,standUntil-bodyAt)*STANDING_RECOVERY/1000);
  const mental=Math.min(mentalMax,lock?.focus??Number(row?.focus??mentalMax)+rest*.25);
  return {physical,mental,physicalMax,mentalMax,speed,...(zen?{zen}:{}),bodyAt,physicalCost:Number(row?.physical_cost??0),mentalCost:Number(row?.mental_cost??0),
    at:Number(row?.changed??0),exhausted:!!lock,recoverySpot:lock?.shift_id===shift?lock.spot:null,
    recoveryUntil:lock?.shift_id===shift?lock.ready_at:0};
}
export function spend(db:Database,shift:string,id:string,now:number,physical:number,mental:number){
  const v=condition(db,shift,id,now);
  settleVitals(db,shift,id,now,v,v.physical-physical,physical,mental);
}
export function settleVitals(db:Database,shift:string,id:string,now:number,v:ReturnType<typeof condition>,
    balance:number,physical:number,mental:number){
  if(v.exhausted)return false;
  if(v.zen){
    balance=Math.max(v.physical,balance+physical);
    physical=mental=0;
  }
  const body=balance>v.physicalMax-1e-8?v.physicalMax:balance<1e-8?0:balance;
  const bodyAt=Math.max(v.bodyAt,now);
  // Ordinary walking changes physical recovery without restarting the
  // mental recovery delay or flashing the last injury on the HUD.
  if(!physical && !mental){
    if(v.physical<v.physicalMax)db.prepare("UPDATE shift_vitals SET body=?,body_at=? WHERE shift_id=? AND worker=?")
      .run(body,bodyAt,shift,id);
    return false;
  }
  const focus=Math.min(v.mentalMax,v.mental-mental<1e-8?0:v.mental-mental);
  db.prepare(`INSERT INTO shift_vitals(shift_id,worker,body,body_at,focus,changed,physical_cost,mental_cost)
    VALUES(?,?,?,?,?,?,?,?) ON CONFLICT(shift_id,worker) DO UPDATE SET
    body=excluded.body,body_at=excluded.body_at,focus=excluded.focus,changed=excluded.changed,
    physical_cost=excluded.physical_cost,mental_cost=excluded.mental_cost`)
    .run(shift,id,body,bodyAt,focus,Math.max(v.at,now),physical,mental);
  if(body && focus)return false;
  return !!db.prepare("INSERT OR IGNORE INTO worker_recovery(worker,body,focus,depleted_at) VALUES(?,?,?,?)")
    .run(id,body,focus,Math.max(v.at,now)).changes;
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
