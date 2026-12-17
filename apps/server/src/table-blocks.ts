import {ApiError,type Database} from "./types.js";

// A host's mark belongs to one physical table for the shift. It never
// reserves a table, changes its section or displaces an existing party.
export function blockedTables(db:Database,shift:string):Set<string>{
  return new Set(db.prepare("SELECT object_id FROM shift_table_blocks WHERE shift_id=?")
    .all(shift).map(row=>String(row.object_id)));
}

export function setTableBlock(db:Database,shift:string,tables:readonly {tableObjectId:string}[],payload:Record<string,unknown>){
  const {tableObjectId,blocked}=payload;
  if(typeof blocked!=="boolean" || typeof tableObjectId!=="string" || !tables.some(t=>t.tableObjectId===tableObjectId))
    throw new ApiError(400,"Select a table on the current floor.");
  // Send the desired state explicitly so two hosts marking the same table
  // at once cannot accidentally reopen it.
  if(blocked)db.prepare("INSERT OR IGNORE INTO shift_table_blocks(shift_id,object_id) VALUES(?,?)").run(shift,tableObjectId);
  else db.prepare("DELETE FROM shift_table_blocks WHERE shift_id=? AND object_id=?").run(shift,tableObjectId);
  return {tableObjectId,blocked};
}
