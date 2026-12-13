import type { Database } from "./types.js";

const FACILITY = 200, WORKER = 100, RELIEF_BATCH = 150;
export const queues = ["dishes", "trash", "spills", "maintenance"] as const;
export type Queue = typeof queues[number];
type Counts = Record<Queue, number>;
type Work = Counts & { labor_ms:number; last_out:number };
export type CleanupSnapshot = Counts & {
  workers: number; overtimeCents: number; perMinuteCents: number; penalty: number;
  relief?: {batches:number; crewCents:number; extraCents:number};
  capacity?: {scrub:number;rack:number;trash:number};
};

export function workload(db:Database, id:string) {
  return db.prepare("SELECT * FROM shift_cleanup WHERE shift_id=?").get(id) as Work | undefined;
}

export function addCovers(db:Database,id:string,n:number) {
  // Cumulative thresholds make the rate independent of how customers are grouped.
  db.prepare(`UPDATE shift_cleanup SET dishes=dishes+2*$n,trash=trash+$n,
    spills=spills+CAST((covers+$n)/24 AS INTEGER)-covers/24, maintenance=maintenance+CAST((covers+$n)/64 AS INTEGER)-covers/64,
    covers=covers+$n WHERE shift_id=$id`).run({$id:id,$n:Math.round(n)});
}

// A three-round ticket represents a whole load. Leave the scrubber a
// share of the work when two people finish different racks on one tick.
function capacity(score:number){
  const grade=Math.floor(score/20);
  return {scrub:4*(2+grade),rack:5*(2+grade),trash:5*(1+grade)};
}
export function parallelLoads(dishes:number){
  return Math.min(3,Math.ceil(dishes/24));
}

export function finishWork(db:Database,id:string,activity:string,queue:unknown,score:number,receipt?:Record<string,number>) {
  if (queues.includes(queue as Queue)) {
    const before=workload(db,id);
    if(!before)return false;
    const sizes=capacity(score);
    const active=queue==="dishes" ? Number(db.prepare(`SELECT COUNT(*) n FROM service_tasks
      WHERE service_shift_id=? AND owner_role_id='dishwasher' AND state IN ('open','claimed')
      AND json_extract(context_json,'$.cleanup')='dishes'`).get(id)!.n) : 0;
    // The finishing ticket has already been marked completed. Reserve
    // at least one piece for every other ticket, including active covers.
    const batch = queue === "dishes" ? Math.min(Math.max(0,before.dishes-active),
      activity==="dishwasher-rack-geometry"?sizes.rack:sizes.scrub) : queue==="trash"?sizes.trash:1;
    db.prepare(`UPDATE shift_cleanup SET ${queue}=MAX(0,${queue}-?) WHERE shift_id=?`).run(batch,id);
    if(receipt){
      const after=workload(db,id)!;
      receipt.cleared=before[queue as Queue]-after[queue as Queue];
      receipt.kitchenBefore=pressure(before);
      receipt.kitchenAfter=pressure(after);
    }
  } else if (["cook-heat-control","cook-knife-prep","cook-batch-scaling","chef-plate-inspection"].includes(activity)) {
    db.prepare("UPDATE shift_cleanup SET dishes=dishes+1,trash=trash+? WHERE shift_id=?")
      .run(Number(activity==="cook-knife-prep" || activity==="cook-batch-scaling"),id);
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
export function clockOut(db:Database,p:any,at:number) {
  if(p.kind!=="employee" || p.left_at!==null)return;
  db.prepare(`INSERT INTO shift_work(shift_id,character_id,worked_ms) VALUES(?,?,?)
    ON CONFLICT(shift_id,character_id) DO UPDATE SET worked_ms=worked_ms+excluded.worked_ms`)
    .run(p.service_shift_id,p.character_id,Math.max(0,at-Number(p.joined_at)));
  db.prepare(`UPDATE shift_cleanup SET last_out=MAX(last_out,?),
    labor_ms=labor_ms+MAX(0,?-MAX(?,(SELECT closes_at FROM service_shifts WHERE id=shift_id)))
    WHERE shift_id=?`).run(at,at,p.joined_at,p.service_shift_id);
}

export function cleanupState(db:Database,shift:{id:string;state:string;closes_at:number;closed_at?:number},now=Date.now()) {
  const w=workload(db,shift.id);
  const counts:Counts={dishes:w?.dishes??0,trash:w?.trash??0,spills:w?.spills??0,maintenance:w?.maintenance??0};
  const duty=db.prepare(`SELECT COUNT(*) n, COALESCE(SUM(MAX(0,?-MAX(joined_at,?))),0) ms
    FROM shift_presences WHERE service_shift_id=? AND kind='employee' AND left_at IS NULL`)
    .get(now,shift.closes_at,shift.id)!;
  const workers=Number(duty.n);
  const sizes=capacity(80);
  const batches=Math.ceil(counts.dishes/sizes.rack)+Math.ceil(counts.trash/sizes.trash)+counts.spills+counts.maintenance;
  // Extra hands cap the wait, not the cost. Price every remaining load,
  // including the ones that run in parallel. The last exit starts the clock.
  const delay=Math.min(180000,batches*36000);
  const fallbackAt=Math.max(shift.closes_at,w?.last_out??0)+delay;
  const until=shift.closed_at??(workers?now:Math.min(now,fallbackAt));
  const facility=w?Math.round(FACILITY*Math.max(0,until-shift.closes_at)/60000):0;
  const labor=w?Math.round(WORKER*(w.labor_ms+Number(duty.ms))/60000):0;
  const crewCents=batches*RELIEF_BATCH;
  const extraCents=crewCents+Math.round(FACILITY*(workers?delay:Math.max(0,fallbackAt-now))/60000);
  // Close resets all queues. Read the posted amount for a closed snapshot
  // rather than trying to infer what relief finished from those zeroes.
  const relief=shift.state==="closed" ? -Number(db.prepare(`SELECT amount_cents FROM ledger_entries
    WHERE category='closing-relief' AND reference_id=?`).get(shift.id)?.amount_cents??0) :
    shift.state==="closing" && !workers && now>=fallbackAt ? crewCents : 0;
  const snapshot:CleanupSnapshot={...counts,workers,penalty:pressure(w),overtimeCents:facility+labor+relief,
    ...(batches ? {capacity:capacity(100)}:{}),
    ...(batches && shift.state==="closing" && !relief ? {relief:{batches,crewCents,extraCents}}:{}),
    perMinuteCents:w && shift.state==="closing"?FACILITY+WORKER*workers:0};
  return { snapshot, fallbackAt, labor, facility, relief };
}
