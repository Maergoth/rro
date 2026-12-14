import type {Database} from "./types.js";

// Personal resources belong to one shift. Charge only accepted inputs,
// so duplicate commands, lag and reconnects can't change the balance.
export function condition(db:Database,shift:string,id:string,now:number){
  const row=db.prepare(`SELECT body,focus,changed,physical_cost,mental_cost FROM shift_vitals
    WHERE shift_id=? AND worker=?`).get(shift,id);
  const dex=Number(db.prepare("SELECT value FROM character_attributes WHERE character_id=? AND attribute_id='dexterity'").get(id)?.value??5);
  const rest=Math.max(0,now-Number(row?.changed??now)-5000)/1000;
  const physical=Math.min(100,Number(row?.body??100)+rest*.32);
  const mental=Math.min(100,Number(row?.focus??100)+rest*.25);
  const speed=1+Math.min(.30,Math.max(0,dex-5)*.03);
  return {physical,mental,speed,physicalCost:Number(row?.physical_cost??0),mentalCost:Number(row?.mental_cost??0),at:Number(row?.changed??0)};
}
export function spend(db:Database,shift:string,id:string,now:number,physical:number,mental:number){
  const v=condition(db,shift,id,now);
  const body=Math.max(0,v.physical-physical),focus=Math.max(0,v.mental-mental);
  db.prepare(`INSERT INTO shift_vitals(shift_id,worker,body,focus,changed,physical_cost,mental_cost)
    VALUES(?,?,?,?,?,?,?) ON CONFLICT(shift_id,worker) DO UPDATE SET
    body=excluded.body,focus=excluded.focus,changed=excluded.changed,physical_cost=excluded.physical_cost,mental_cost=excluded.mental_cost`)
    .run(shift,id,body,focus,Math.max(v.at,now),physical,mental);
}
export function toll(kind:string,failed:boolean,spill:boolean,stamina:number){
  const heavy=["scrub","rack","spill","trash","reset","maintenance"].includes(kind);
  const movement=["seat","tray","pour","prep"].includes(kind);
  const raw=(heavy?2:movement?1:.25)+(spill?3:0);
  const physical=Math.round(raw*Math.max(.6,1-.04*Math.max(0,stamina-5))*100)/100;
  const mental=(heavy?.25:movement?.5:1)+(failed?3:0)+(spill?2:0);
  return {physical,mental};
}
