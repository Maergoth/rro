import type {ContentRegistry} from "./content.js";
import {transaction} from "./database.js";
import {near,workStop} from "./floor-work.js";
import {diningTables} from "./floor-visits.js";
import {ApiError,type Database} from "./types.js";

type Context=Record<string,unknown>;
export function writeTicket(context:Context,payload:Context){
  const {tableNumber}=payload;
  if(tableNumber===undefined)return; // legacy inputs and rehearsals
  if(typeof tableNumber!=="number" || !Number.isInteger(tableNumber) || tableNumber<1 || tableNumber>999)
    throw new ApiError(400,"Enter a table number.");
  context.tableNumber=tableNumber;
}

// Keep the guest, the check and the tip attached to the real party. The
// runner sees what was written for this course, including transcription errors.
export function routeTicket(db:Database,registry:ContentRegistry,party:string,c:Context,layout:()=>Context){
  if(c.reorderStage || c.guestChallenge || c.recook || c.practice)return;
  const part=c.drinkOnly?(c.part==="refill"?"refill":"drink"):c.part==="dessert"?"dessert":
    c.tomato || c.part==="starter"?"starter":"main";
  const row=db.prepare(`SELECT t.context_json,p.table_label,p.service_shift_id FROM service_tasks t
    JOIN parties p ON p.id=t.party_id WHERE p.id=? AND t.state='completed'
    AND json_extract(t.context_json,'$.conversation')=1
    AND (CASE WHEN t.activity_id='server-contextual-greeting' THEN 'drink'
      ELSE COALESCE(json_extract(t.context_json,'$.part'),'main') END)=?
    AND COALESCE(json_extract(t.context_json,'$.dinnerTray'),1)=?
    ORDER BY t.completed_at DESC,t.rowid DESC LIMIT 1`).get(party,part,Number(c.dinnerTray??1));
  if(!row)return;
  const source=JSON.parse(String(row.context_json));
  if(!source.tableNumber)return;
  const written="T"+source.tableNumber;
  c.ticketLabel=String(row.table_label);
  if(String(row.table_label).split("+").includes(written))return;
  const target=db.prepare(`SELECT pt.object_id FROM parties p JOIN party_tables pt ON pt.party_id=p.id
      WHERE p.service_shift_id=? AND p.table_label=? AND p.departed_at IS NULL
      UNION ALL SELECT g.object_id FROM parties p JOIN party_group_tables g ON g.party_id=p.id
      WHERE p.service_shift_id=? AND g.table_label=? AND p.departed_at IS NULL LIMIT 1`)
    .get(row.service_shift_id!,written,row.service_shift_id!,written);
  const id=target?.object_id??diningTables(layout(),registry.furnitureById).find(t=>t.label===written)?.tableObjectId;
  if(id){c.writtenTableId=id;c.ticketLabel=written;}
}

// Do not force the runner to repeat a mistake they spotted at the pass.
export function redirectDelivery(db:Database,registry:ContentRegistry,layout:Context,worker:{character_id:string,service_shift_id:string},
    taskId:string,at:number){
  return transaction(db,()=>{
    const row=db.prepare(`SELECT t.*,p.table_label FROM service_tasks t JOIN parties p ON p.id=t.party_id
      WHERE t.id=? AND t.activity_id='server-delivery-seat-match' AND t.service_shift_id=? AND t.state='claimed'
        AND t.claimed_by_character_id=? AND p.departed_at IS NULL`).get(taskId,worker.service_shift_id,worker.character_id);
    if(!row)throw new ApiError(409,"This tray is no longer being carried.");
    const c=JSON.parse(String(row.context_json));
    if(!c.writtenTableId || !(c.drinkCarried || Number(row.phase_index)>0))
      throw new ApiError(409,"There is no tray for that table.");
    const stop=workStop(layout,registry,"",{},0,c.writtenTableId);
    if(!stop || !near(worker,stop,layout))throw new ApiError(409,"Approach the table.");
    delete c.writtenTableId;
    c.ticketLabel=row.table_label;
    db.prepare("UPDATE service_tasks SET context_json=?,updated_at=? WHERE id=?").run(JSON.stringify(c),at,taskId);
    ticketMistake(db,worker.service_shift_id,String(row.party_id),taskId,at,"Took the order to another table",5);
    return {taskId,redirected:true,message:"Wrong table. Bring this to "+row.table_label+"."};
  });
}

export function ticketMistake(db:Database,shift:string,party:string,task:string,at:number,fact:string,loss:number){
  const receipt=db.prepare(`INSERT OR IGNORE INTO review_evidence(id,service_shift_id,party_id,dimension,delta,fact,created_at)
    VALUES(?,?,?,'service',?,?,?)`).run("ticket-mistake:"+task,shift,party,-loss,fact,at);
  if(receipt.changes)db.prepare("UPDATE parties SET satisfaction=MAX(0,satisfaction-?) WHERE id=?").run(loss,party);
}
