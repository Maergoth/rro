import {ApiError,type Database} from "./types.js";
import {counterId} from "./dining-tables.js";

// A host's mark belongs to one physical table for the shift. It never
// reserves a table, changes its section or displaces an existing party.
export function blockedTables(db:Database,shift:string):Set<string>{
  return new Set(db.prepare(`SELECT object_id FROM shift_table_blocks WHERE shift_id=?
    UNION ALL SELECT object_id||'/2' FROM shift_second_stool_blocks WHERE shift_id=?`)
    .all(shift,shift).map(row=>String(row.object_id)));
}

export function setTableBlock(db:Database,shift:string,tables:readonly {tableObjectId:string}[],payload:Record<string,unknown>){
  const {tableObjectId,blocked}=payload;
  if(typeof blocked!=="boolean" || typeof tableObjectId!=="string" || !tables.some(t=>t.tableObjectId===tableObjectId))
    throw new ApiError(400,"Select a table on the current floor.");
  // Send the desired state explicitly so two hosts marking the same table
  // at once cannot accidentally reopen it.
  const physical=counterId(tableObjectId);
  const table=physical===tableObjectId?"shift_table_blocks":"shift_second_stool_blocks";
  if(blocked)db.prepare(`INSERT OR IGNORE INTO ${table}(shift_id,object_id) VALUES(?,?)`).run(shift,physical);
  else db.prepare(`DELETE FROM ${table} WHERE shift_id=? AND object_id=?`).run(shift,physical);
  return {tableObjectId,blocked};
}
