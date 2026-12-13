import {transaction} from "./database.js";
import {PREP_MS} from "./shift-prep.js";
import {ApiError,type Database} from "./types.js";

// NPC employers always have backup, even if ownership changed since a save.
export function npcStaffEnabled(db:Database,restaurantId:string):boolean {
  const row=db.prepare("SELECT is_npc,npc_staff FROM restaurants WHERE id=?").get(restaurantId);
  return Boolean(row && (row.is_npc || row.npc_staff));
}

function readPolicy(db:Database,restaurantId:string){
  const row=db.prepare(`SELECT r.owner_character_id,r.is_npc,r.npc_staff,s.id AS shift,s.state,
    s.service_mode,s.opened_at FROM restaurants r LEFT JOIN service_shifts s
      ON s.restaurant_id=r.id AND s.state IN ('crew-call','open','closing')
    WHERE r.id=? AND r.status='active'`).get(restaurantId);
  if(!row)throw new ApiError(404,"Restaurant not found.");
  // The door timer also applies between ticks, before service_mode is updated.
  const locked=Boolean(row.is_npc || (row.shift && (row.state!=="open" || row.service_mode!=="prep" ||
    Date.now()>=Number(row.opened_at)+PREP_MS)));
  return {row,settings:{enabled:Boolean(row.is_npc || row.npc_staff),locked}};
}

export function npcStaffSettings(db:Database,restaurantId:string){
  return readPolicy(db,restaurantId).settings;
}

export function setNpcStaff(db:Database,restaurantId:string,characterId:string,body:Record<string,unknown>){
  return transaction(db,()=>{
    const {row,settings}=readPolicy(db,restaurantId);
    if(row.is_npc || row.owner_character_id!==characterId)
      throw new ApiError(403,"Only the restaurant owner can change NPC staffing.");
    if(typeof body.enabled!=="boolean")throw new ApiError(400,"Choose NPC staff on or off.");
    if(body.enabled===settings.enabled)return settings;
    if(settings.locked)throw new ApiError(409,"Staffing is set for this shift. Change it before the next service.");
    db.prepare("UPDATE restaurants SET npc_staff=? WHERE id=?").run(Number(body.enabled),restaurantId);
    if(row.shift)db.prepare("UPDATE service_shifts SET version=version+1 WHERE id=?").run(row.shift);
    return {enabled:body.enabled,locked:false};
  });
}
