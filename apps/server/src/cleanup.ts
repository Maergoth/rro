import type { Database } from "./types.js";

const FACILITY = 200, WORKER = 100;
export const queues = ["dishes", "trash", "spills", "maintenance"] as const;
export type Queue = typeof queues[number];
type Counts = Record<Queue, number>;
type Work = Counts & { labor_ms:number; last_out:number };
export type CleanupSnapshot = Counts & {
  workers: number; overtimeCents: number; perMinuteCents: number; penalty: number;
};

export function workload(db:Database, id:string) {
  return db.prepare("SELECT * FROM shift_cleanup WHERE shift_id=?").get(id) as Work | undefined;
}

export function addCovers(db:Database,id:string,n:number) {
  // Cumulative thresholds make the rate independent of how customers are grouped.
  db.prepare(`UPDATE shift_cleanup SET dishes=dishes+2*$n,trash=trash+$n,
    spills=spills+CAST((covers+$n)/8 AS INTEGER)-covers/8, maintenance=maintenance+CAST((covers+$n)/16 AS INTEGER)-covers/16,
    covers=covers+$n WHERE shift_id=$id`).run({$id:id,$n:Math.round(n)});
}

export function finishWork(db:Database,id:string,activity:string,queue:unknown,score:number) {
  if (queues.includes(queue as Queue)) {
    // Parallel dish loads are only offered when a full seven-piece load can
    // finish without exhausting the other worker's ticket.
    const batch = queue === "dishes" ? 2+Math.floor(score/20) :
      queue === "trash" ? 1+Math.floor(score/20) : 1;
    db.prepare(`UPDATE shift_cleanup SET ${queue}=MAX(0,${queue}-?) WHERE shift_id=?`).run(batch,id);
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
  const load=w.dishes+w.trash+4*w.spills+3*w.maintenance;
  return Math.max(0,Math.min(18,Math.floor((load-16)/4)));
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
  const batches=Math.ceil(counts.dishes/5)+Math.ceil(counts.trash/4)+counts.spills+counts.maintenance;
  // A relief team needs 36 seconds per batch, capped at three minutes.
  // Derive its finish from the last exit, never the time a tick happens to run.
  const fallbackAt=Math.max(shift.closes_at,w?.last_out??0)+Math.min(180000,batches*36000);
  const until=shift.closed_at??(workers?now:Math.min(now,fallbackAt));
  const facility=w?Math.round(FACILITY*Math.max(0,until-shift.closes_at)/60000):0;
  const labor=w?Math.round(WORKER*(w.labor_ms+Number(duty.ms))/60000):0;
  const snapshot:CleanupSnapshot={...counts,workers,penalty:pressure(w),overtimeCents:facility+labor,
    perMinuteCents:w && shift.state==="closing"?FACILITY+WORKER*workers:0};
  return { snapshot, fallbackAt, labor, facility };
}
