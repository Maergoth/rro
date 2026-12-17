import type { Database } from "./types.js";
import {recordTime,shiftPayroll} from "./payroll.js";
import {clearSettings,pitState,queuePiece,rackSpace,removeLoad} from "./dishware.js";
import {addWaste,emptyCan,trashCans} from "./trash-cans.js";

const FACILITY = 200, RELIEF_BATCH = 150;
export const queues = ["dishes", "trash", "spills", "maintenance"] as const;
export type Queue = typeof queues[number];
type Counts = Record<Queue, number>;
type Work = Counts & { pans:number; labor_ms:number; last_out:number };
export type CleanupSnapshot = Counts & {
  workers: number; overtimeCents: number; perMinuteCents: number; penalty: number;
  relief?: {batches:number; crewCents:number; extraCents:number};
  capacity?: {scrub:number;rack:number;trash:number};
  pans?:number;
  incoming?:number;
  pit?:ReturnType<typeof pitState>;
  cans?:ReturnType<typeof trashCans>;
};

export function workload(db:Database, id:string) {
  return db.prepare("SELECT * FROM shift_cleanup WHERE shift_id=?").get(id) as Work | undefined;
}

export function addCovers(db:Database,id:string,n:number) {
  // A tub contains dirty place settings and waste, never a scripted incident.
  db.prepare(`UPDATE shift_cleanup SET dishes=dishes+2*$n,trash=trash+$n,
    covers=covers+$n WHERE shift_id=$id`).run({$id:id,$n:Math.round(n)});
  addWaste(db,id,n);
}

// Moving a setting into a tub is a transfer, not a second delivery.
// Only an actual drop at the dish pit starts dish work for a walking player.
export function collectCovers(db:Database,shift:string,party:string|undefined,covers:number,worker?:string|null){
  if(party)clearSettings(db,shift,party,covers,worker);
  if(!party || !worker)return addCovers(db,shift,covers);
  db.prepare(`INSERT INTO shift_bus_tubs(shift_id,character_id,party_id,covers) VALUES(?,?,?,?)
    ON CONFLICT(shift_id,character_id,party_id) DO UPDATE SET covers=covers+excluded.covers`)
    .run(shift,worker,party,covers);
}

// Plates still in use cannot be washed and do not count against the line.
// Move them exactly once when cleared, on the last reset, or at closing.
export function busTable(db:Database,shift:string,party?:string,worker?:string|null) {
  const ids=party?[shift,party]:[shift];
  // A Server may clear first. Retire any optional busser work in the
  // same transaction, including late arrivals and end-of-shift cleanup.
  db.prepare(`UPDATE service_tasks SET state='expired',claimed_by_character_id=NULL,updated_at=?
    WHERE service_shift_id=? AND activity_id='host-busser-prebus-circuit'
    AND state IN ('dining','open','claimed') AND json_extract(context_json,'$.prebus.party') IS NOT NULL`+
    (party?" AND json_extract(context_json,'$.prebus.party')=?":"")).run(Date.now(),...ids);
  const where="service_shift_id=? AND unbussed_covers>0"+(party?" AND id=?":"");
  // Friends still see and eat the meal. Their clean table never sends
  // anything to the pit or advances spill, waste or fault counters.
  const due=db.prepare("SELECT id,unbussed_covers FROM parties WHERE special_guest<>'friend' AND "+where).all(...ids);
  db.prepare("UPDATE parties SET unbussed_covers=0 WHERE "+where).run(...ids);
  if(!due.length)return false;
  for(const row of due)collectCovers(db,shift,String(row.id),Number(row.unbussed_covers),worker);
  return true;
}

export function quickRackReady(db:Database,shift:string,required=1) {
  const w=workload(db,shift);
  if(!w || w.dishes<=w.pans || parallelLoads(w.dishes)>1 || rackSpace(db,shift)<required)return false;
  return !db.prepare(`SELECT 1 FROM service_tasks WHERE service_shift_id=? AND state IN ('open','claimed')
    AND activity_id='dishwasher-rack-geometry' AND json_extract(context_json,'$.cleanup')='dishes'`).get(shift);
}

// The relief crew uses commercial machine loads for its quote. A player
// hand-washes only the pieces in front of them.
function capacity(score:number){
  const grade=Math.floor(score/20);
  return {scrub:4*(2+grade),rack:5*(2+grade),trash:5*(1+grade)};
}
export function parallelLoads(dishes:number,livePit=false){
  if(livePit && dishes>0)return Math.min(3,Math.max(1,Math.floor(dishes/3)));
  return Math.min(3,Math.ceil(dishes/24));
}

export function finishWork(db:Database,id:string,activity:string,queue:unknown,score:number,receipt?:Record<string,number>,washed=3,ticket="",at=Date.now(),canId?:string) {
  if (queues.includes(queue as Queue)) {
    const before=workload(db,id);
    if(!before)return false;
    const sizes=capacity(score);
    if(queue==="dishes"){
      // The finishing ticket is already complete. Protect a teammate's
      // started load, including a handoff, but never save a dirty piece
      // just to keep an unopened extra ticket on the board.
      const other=db.prepare(`SELECT id,state,action_count,json_extract(context_json,'$.visualStartedAt') started
        FROM service_tasks WHERE service_shift_id=? AND owner_role_id='dishwasher' AND state IN ('open','claimed')
        AND json_extract(context_json,'$.cleanup')='dishes' ORDER BY created_at DESC,id`).all(id);
      const idle=other.filter(t=>t.state==="open" && !t.action_count && t.started===null);
      const active=other.length-idle.length;
      const rack=activity==="dishwasher-rack-geometry";
      const batch=Math.min(Math.max(0,before.dishes-active),washed,
        rack?Math.max(0,before.dishes-before.pans):before.dishes);
      // Scrub cooked-on pans first. This also keeps one rackable piece for
      // an outstanding rack even when a coworker finishes on the same tick.
      const {cleared,pans}=removeLoad(db,id,ticket,rack,batch,rack?0:before.pans);
      db.prepare("UPDATE shift_cleanup SET dishes=dishes-?,pans=pans-? WHERE shift_id=?").run(cleared,pans,id);
      const unneeded=Math.max(0,other.length-(before.dishes-cleared));
      for(const t of idle.slice(0,unneeded))
        db.prepare("UPDATE service_tasks SET state='expired',updated_at=? WHERE id=? AND state='open'").run(Date.now(),String(t.id));
      if(receipt)receipt.pansCleared=pans;
    }else{
      const batch=queue==="trash"?(canId?emptyCan(db,id,canId):sizes.trash):1;
      db.prepare(`UPDATE shift_cleanup SET ${queue}=MAX(0,${queue}-?) WHERE shift_id=?`).run(batch,id);
    }
    if(receipt){
      const after=workload(db,id)!;
      receipt.cleared=before[queue as Queue]-after[queue as Queue];
      receipt.kitchenBefore=pressure(before);
      receipt.kitchenAfter=pressure(after);
    }
  } else if (["cook-heat-control","cook-knife-prep","cook-batch-scaling"].includes(activity)) {
    if(workload(db,id)){
      queuePiece(db,id,activity==="cook-heat-control"?"pan":"sauce",at);
      if(activity!=="cook-heat-control")addWaste(db,id,1);
    }
    db.prepare("UPDATE shift_cleanup SET dishes=dishes+1,pans=pans+?,trash=trash+? WHERE shift_id=?")
      .run(Number(activity==="cook-heat-control"),Number(activity==="cook-knife-prep" || activity==="cook-batch-scaling"),id);
  } else if (activity === "cook-equipment-anomaly") {
    db.prepare("UPDATE shift_cleanup SET maintenance=maintenance+1 WHERE shift_id=?").run(id);
  } else return false;
  return true;
}

function pressure(w?:Counts) {
  if(!w)return 0;
  const load=w.dishes+w.trash+8*w.spills+8*w.maintenance;
  return Math.max(0,Math.min(18,Math.floor((load-40)/6)));
}
export function kitchenPenalty(db:Database,id:string,role:string) {
  return role==="cook" || role==="chef" ? pressure(workload(db,id)) : 0;
}

// Store completed worker intervals once, just before the presence is replaced
// or clocked out. A rejoin can never restart a previous interval.
export function clockOut(db:Database,p:any,at:number,leaving=true) {
  if(p.kind!=="employee" || p.left_at!==null)return;
  recordTime(db,p,at,leaving);
  db.prepare(`UPDATE shift_cleanup SET last_out=MAX(last_out,?),
    labor_ms=labor_ms+MAX(0,?-MAX(?,(SELECT closes_at FROM service_shifts WHERE id=shift_id)))
    WHERE shift_id=?`).run(at,at,p.joined_at,p.service_shift_id);
}

export function cleanupState(db:Database,shift:{id:string;state:string;closes_at:number;closed_at?:number;manual_close?:number},now=Date.now(),pay?:ReturnType<typeof shiftPayroll>) {
  const w=workload(db,shift.id);
  const counts:Counts={dishes:w?.dishes??0,trash:w?.trash??0,spills:w?.spills??0,maintenance:w?.maintenance??0};
  const duty=db.prepare(`SELECT COUNT(*) n
    FROM shift_presences WHERE service_shift_id=? AND kind='employee' AND left_at IS NULL`)
    .get(shift.id)!;
  const workers=Number(duty.n);
  const incoming=2*Number(db.prepare("SELECT SUM(unbussed_covers) n FROM parties WHERE service_shift_id=? AND special_guest<>'friend' AND unbussed_covers>0").get(shift.id)!.n);
  const sizes=capacity(80);
  // Relief follows the same rules as players. Scrub pans first, fill the
  // rest of that load with tableware, then rack any light pieces left over.
  const scrubs=Math.ceil((w?.pans??0)/sizes.scrub);
  const racks=Math.ceil(Math.max(0,counts.dishes-scrubs*sizes.scrub)/sizes.rack);
  const pit=w?pitState(db,shift.id,counts.dishes):undefined;
  const bags=Number(db.prepare(`SELECT count(*) n FROM service_tasks WHERE service_shift_id=?
    AND state IN ('open','claimed') AND activity_id='dishwasher-scrape-waste' AND json_extract(context_json,'$.trashBag')=1`).get(shift.id)!.n);
  const batches=scrubs+racks+Math.ceil(counts.trash/sizes.trash)+counts.spills+counts.maintenance+Math.ceil((pit?.clean??0)/12)+bags;
  // Extra hands cap the wait, not the cost. Price every remaining load,
  // including the ones that run in parallel. The last exit starts the clock.
  // Walk-in crews pay for any unfinished loads at the final clock-out.
  // The store need not stay open billing empty-room time after they leave.
  const delay=shift.manual_close?0:Math.min(180000,batches*36000);
  const fallbackAt=Math.max(shift.closes_at,w?.last_out??0)+delay;
  const until=shift.closed_at??(workers?now:Math.min(now,fallbackAt));
  const facility=w?Math.round(FACILITY*Math.max(0,until-shift.closes_at)/60000):0;
  const payroll=pay??(w && now>=shift.closes_at?shiftPayroll(db,shift.id,now):null);
  const labor=payroll?.labor??0;
  const crewCents=batches*RELIEF_BATCH;
  const extraCents=crewCents+Math.round(FACILITY*(workers?delay:Math.max(0,fallbackAt-now))/60000);
  // Close resets all queues. Read the posted amount for a closed snapshot
  // rather than trying to infer what relief finished from those zeroes.
  const relief=shift.state==="closed" ? -Number(db.prepare(`SELECT amount_cents FROM ledger_entries
    WHERE category='closing-relief' AND reference_id=?`).get(shift.id)?.amount_cents??0) :
    shift.state==="closing" && !workers && now>=fallbackAt ? crewCents : 0;
  const snapshot:CleanupSnapshot={...counts,workers,...(pit?{pit}:{}),penalty:pressure(w),overtimeCents:facility+labor+relief,
    ...(w?.pans?{pans:w.pans}:{}),...(incoming?{incoming}:{}),
    ...(batches ? {capacity:capacity(100)}:{}),
    ...(batches && shift.state==="closing" && !relief ? {relief:{batches,crewCents,extraCents}}:{}),
    perMinuteCents:w && shift.state==="closing"?FACILITY+Math.round((payroll?.activeRate??0)/60):0};
  return { snapshot, fallbackAt, labor, facility, relief };
}
