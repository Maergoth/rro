import type {Database} from "./types.js";
import {transaction} from "./database.js";

// A joined table has one party. Seating, working the bar, loading a tray,
// checking the room from a distance and resetting after departure are not
// visits to the guests. Check-ins keep their own positive receipt.
const atTable=new Set(["server-contextual-greeting","server-seat-order","server-two-bite-check",
  "server-dessert-check-read","server-split-payment","host-busser-prebus-circuit"]);

export function tableWork(db:Database,task:{activity_id:string;service_shift_id:string;party_id?:string},
    context:Record<string,unknown>,worker:string,at:number,final:boolean){
  if(context.practice || context.guestChallenge)return;
  const party=task.party_id??(context.prebus as {party?:string}|undefined)?.party;
  if(party && (atTable.has(task.activity_id) || (final && task.activity_id==="server-delivery-seat-match")))
    tableContact(db,task.service_shift_id,party,worker,at);
}

export function tableContact(db:Database,shift:string,party:string,worker:string,at:number){
  return transaction(db,()=>{
    // Returning to the same guests renews service coverage without costing
    // another satisfaction point.
    db.prepare(`UPDATE host_rotation SET last_visit_at=MAX(COALESCE(last_visit_at,0),?)
      WHERE shift_id=? AND party_id=? AND greeter_id IS NOT NULL`).run(at,shift,party);
    const receipt=db.prepare(`INSERT OR IGNORE INTO review_evidence
      (id,service_shift_id,party_id,dimension,delta,fact,created_at)
      SELECT ?,service_shift_id,id,'service',-1,'Another member of staff visited the table',?
      FROM parties WHERE id=? AND service_shift_id=? AND departed_at IS NULL
        AND state NOT IN ('waiting','walked-out','departed')
        AND service_phase NOT IN ('host-busser-arrival-dialogue','host-busser-reset-sequence')`)
      .run("contact:"+party+":"+worker,at,party,shift);
    if(receipt.changes)db.prepare("UPDATE parties SET satisfaction=MAX(0,satisfaction-1) WHERE id=?").run(party);
    return !!receipt.changes;
  });
}
