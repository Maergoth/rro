import {ApiError,type Database} from "./types.js";
import {newId} from "./database.js";
import {prepareOnce} from "./statements.js";
import {newPreferences} from "./table-conversation.js";
import type {ContentRegistry} from "./content.js";

export type GuestSeat={character:string,seat:number,responded:number,done:number,leftAt:number|null};
const members=prepareOnce(`SELECT character_id AS character,seat,responded,done,left_at AS leftAt
  FROM dining_seats WHERE party_id=? ORDER BY seat`);
export function diners(db:Database,party:string){return members(db).all(party) as GuestSeat[];}

// The original guest stays on the party for reporting, even after leaving.
// Active ownership always comes from the accepted seats on shared tables.
const partyFor=prepareOnce(`SELECT p.id FROM parties p LEFT JOIN dining_seats d ON d.party_id=p.id
  WHERE p.service_shift_id=? AND coalesce(d.character_id,p.guest_character_id)=?
    AND d.left_at IS NULL AND p.departed_at IS NULL AND p.state<>'walked-out'
  ORDER BY p.rowid DESC LIMIT 1`);
export function currentParty(db:Database,shift:string,character:string){
  return partyFor(db).get(shift,character)?.id as string|undefined;
}

// Invitations expire with either booking, not just the players' account IDs.
// Only two visitors can be live here. A single indexed room read only runs
// while diners are still available to share their first course.
const available=prepareOnce(`SELECT p.id,p.created_at AS arrived,p.table_label AS label,v.stage,c.name,c.id AS guest,
    o.definition_id AS definition,o.level,c.account_id AS account
  FROM shift_presences s JOIN parties p ON p.service_shift_id=s.service_shift_id AND p.guest_character_id=s.character_id
  JOIN characters c ON c.id=s.character_id JOIN dining_visits v ON v.party_id=p.id
  JOIN party_tables t ON t.party_id=p.id JOIN object_instances o ON o.id=t.object_id
  WHERE s.service_shift_id=? AND s.kind='guest' AND s.left_at IS NULL AND s.away_from_table=0
    AND p.departed_at IS NULL AND p.state<>'walked-out' AND v.stage IN ('seating','drink')
    AND v.lines_json='[]' AND p.size<=2 AND NOT EXISTS(SELECT 1 FROM dining_seats d WHERE d.party_id=p.id)`);
const inviteFor=prepareOnce(`SELECT id,host_party AS host,guest_party AS target,expires_at AS until
    FROM dining_invitations WHERE (host_party=? OR guest_party=?) AND expires_at>?`);
function options(db:Database,reg:ContentRegistry,shift:string,character:string,now:number){
  const rows=available(db).all(shift);
  const me=rows.find(r=>r.guest===character);
  if(!me)return;
  const other=rows.find(r=>r.account!==me.account);
  if(!other)return;
  const invite=inviteFor(db).get(me.id!,me.id!,now);
  const canHost=(row:typeof me)=>row.stage==="drink" && (reg.furnitureById.get(String(row.definition))?.stats.seats??0)>=2;
  if(invite && ((invite.host===me.id && invite.target===other.id && canHost(me)) ||
      (invite.host===other.id && invite.target===me.id && canHost(other))))
    return {me,other,invite};
  if(canHost(me))return {me,other};
}
export function tableInvitation(db:Database,reg:ContentRegistry,shift:string,character:string,now:number){
  const o=options(db,reg,shift,character,now);
  if(!o)return;
  const {me,other,invite}=o;
  return {characterId:other.guest,name:other.name,table:invite?.target===me.id?other.label:me.label,
    ...(invite?{id:invite.id,incoming:invite.target===me.id,until:invite.until}:{})};
}

// Called inside the command receipt transaction. Never trust an incoming seat
// number, restaurant, account name, bill or proposed membership list.
export function tableAction(db:Database,reg:ContentRegistry,shift:string,character:string,payload:Record<string,unknown>,
    releaseEmpty:(party:string)=>void){
  const now=Date.now();
  const o=options(db,reg,shift,character,now);
  if(!o || o.me.id!==payload.partyId || o.other.guest!==payload.characterId)
    throw new ApiError(409,"Both diners need to be here and have no orders yet.");
  const {me,other,invite}=o;
  if(payload.action==="invite" && !invite){
    db.prepare("DELETE FROM dining_invitations WHERE host_party IN (?,?) OR guest_party IN (?,?)")
      .run(me.id!,other.id!,me.id!,other.id!);
    const id=newId("table");
    db.prepare("INSERT INTO dining_invitations VALUES(?,?,?,?)").run(id,me.id!,other.id!,now+60000);
    return {invited:true};
  }
  if(!invite || invite.id!==payload.id)throw new ApiError(409,"This table invitation has changed.");
  const incoming=invite.target===me.id;
  if(payload.action===(incoming?"decline":"cancel")){
    db.prepare("DELETE FROM dining_invitations WHERE id=?").run(invite.id!);
    return {dismissed:true};
  }
  if(!incoming || payload.action!=="accept")throw new ApiError(403,"Only the invited diner can accept.");
  const party=String(other.id);
  db.prepare("DELETE FROM dining_invitations WHERE id=?").run(invite.id!);
  // A move keeps the earlier arrival deadline, the actual staff assignment
  // and menu of the host, and both active presences.
  releaseEmpty(String(me.id));
  db.prepare("UPDATE parties SET size=2,created_at=min(created_at,?) WHERE id=?").run(me.arrived!,party);
  db.prepare("UPDATE dining_visits SET revision=revision+1 WHERE party_id=?").run(party);
  const seat=db.prepare("INSERT INTO dining_seats(party_id,character_id,seat) VALUES(?,?,?)");
  seat.run(party,other.guest!,1);
  seat.run(party,character,2);
  if(Number(me.level)!==Number(other.level))
    db.prepare("UPDATE shift_presences SET away_from_table=1 WHERE service_shift_id=? AND character_id=?")
      .run(shift,character);
  const voice=JSON.parse(String(db.prepare("SELECT guest_voice FROM party_orders WHERE party_id=?").get(party)!.guest_voice));
  const {diners,speakers,positions}=newPreferences(party,String(other.label),voice.sides,false,2);
  db.prepare("UPDATE party_orders SET guest_voice=? WHERE party_id=?")
    .run(JSON.stringify({...voice,diners,speakers,positions}),party);
  return {joined:true,partyId:party};
}
