import type {Database} from "./types.js";
import {finishWork} from "./cleanup.js";

// Keep the original cooked row and its clock through handoffs and save/load.
// Several pans can supply one tray, but other courses and reorders cannot.
type Context=Record<string,unknown>;
function tray(c:Context){
  return JSON.stringify([c.orderedAt,c.dinnerTray??0,c.calledAt??0,c.course??1,!!c.recook]);
}
export function holdMain(db:Database,id:string,c:Context,name:string,score:number){
  db.prepare(`UPDATE service_tasks SET context_json=json_set(context_json,'$.restingPan',?,'$.panDish',?,'$.panScore',?,
    '$.holdingClock',1) WHERE id=?`).run(tray(c),name,score,id);
}
export function heldMains(db:Database,shift:string){
  return db.prepare(`SELECT t.id,t.party_id partyId,p.table_label AS "table",t.completed_at AS heldAt,
    json_extract(t.context_json,'$.panDish') name,json_extract(t.context_json,'$.panScore') score
    FROM service_tasks t JOIN parties p ON p.id=t.party_id WHERE t.service_shift_id=? AND t.state='completed'
    AND t.activity_id='cook-heat-control' AND json_extract(t.context_json,'$.restingPan') IS NOT NULL
    ORDER BY t.completed_at,t.rowid`).all(shift);
}
export function clearHeld(db:Database,shift:string,at:number,party?:string,plate?:Context){
  const released=db.prepare(`UPDATE service_tasks SET context_json=json_remove(context_json,'$.restingPan')
    WHERE service_shift_id=? AND activity_id='cook-heat-control' AND state='completed'
    AND (? IS NULL OR party_id=?) AND json_extract(context_json,'$.restingPan') IS NOT NULL
    AND (? IS NULL OR json_extract(context_json,'$.restingPan')=?) RETURNING id`)
    .all(shift,party??null,party??null,plate?tray(plate):null,plate?tray(plate):null);
  for(const row of released)finishWork(db,shift,"cook-heat-control",null,0,undefined,1,String(row.id),at);
  return released.length;
}
