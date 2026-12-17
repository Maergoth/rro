import {randomInt} from "node:crypto";
import type {Database} from "./types.js";
import {transaction} from "./database.js";
import {installedStalls} from "./facilities.js";
import {useRestroom} from "./sanitation.js";

// Hold a stall for the full visit. Allow time for the walk down the aisle,
// a stop at the fixture, washing at the sink, and the walk back.
const WASH_MS=42_000, RETURN_MS=50_000, BACK_MS=65_000;

export function planRestroom(db:Database,party:string,now:number){
  const p=db.prepare("SELECT size FROM parties WHERE id=? AND party_kind='npc' AND special_guest<>'friend'").get(party);
  if(!p)return;
  const add=db.prepare("INSERT OR IGNORE INTO guest_restroom(party_id,seat,due_at) VALUES (?,?,?)");
  for(let i=0;i<Number(p.size);i++)
    if(randomInt(100)<45)add.run(party,i,now+randomInt(240,961)*1000);
}

const active=`FROM guest_restroom v JOIN parties p ON p.id=v.party_id
  WHERE p.service_shift_id=? AND p.departed_at IS NULL AND p.state<>'walked-out'`;

export function restroomTrips(db:Database,shift:string,now:number){
  return db.prepare(`SELECT v.party_id,v.seat,v.started_at,v.stall_index ${active}
      AND v.started_at>? ORDER BY v.started_at,v.stall_index`).all(shift,now-BACK_MS).map(r=>{
    const at=Number(r.started_at);
    return {partyId:String(r.party_id),seat:Number(r.seat),stallIndex:Number(r.stall_index),
      startedAt:at,washAt:at+WASH_MS,returnAt:at+RETURN_MS};
  });
}

export function restroomTrip(db:Database,shift:string,now:number){
  return restroomTrips(db,shift,now)[0];
}

// Only seated diners use supplies. Late ticks account for a completed trip
// once, even after a host restart. A blocked door postpones the trip.
export function restroomTick(db:Database,shift:string,house:string,now:number,reachable:()=>boolean|number[],
    offer:Parameters<typeof useRestroom>[2],report:(party:string)=>void){
  const rows=db.prepare(`SELECT v.* ${active} AND (
      (v.started_at IS NOT NULL AND (v.used_at IS NULL OR v.started_at>?)) OR
      (v.started_at IS NULL AND v.due_at<=? AND p.service_phase IN
        ('cook-knife-prep','cook-heat-control','server-two-bite-check','server-dessert-check-read')
        AND NOT EXISTS(SELECT 1 FROM service_tasks WHERE party_id=p.id AND state IN ('open','claimed')
          AND owner_role_id='server')))
    ORDER BY v.started_at IS NULL,v.due_at,v.party_id,v.seat LIMIT 5`).all(shift,now-BACK_MS,now);
  if(!rows.length)return false;
  // The largest room has four stalls. Stagger departures down the aisle by
  // admitting only the first waiting guest each tick, even if more fit.
  const taken=new Set<number>();
  let changed=false;
  for(const row of rows){
    if(row.started_at===null){
      if(taken.size>=4 || (taken.size>0 && taken.size>=installedStalls(db,house)))break;
      const access=reachable(),slots=Array.isArray(access)?access:access?[0]:[];
      if(!slots.length){
        db.prepare("UPDATE guest_restroom SET due_at=? WHERE party_id=? AND seat=?").run(now+60_000,row.party_id!,row.seat!);
        break;
      }
      const stall=slots.find(i=>!taken.has(i));
      if(stall===undefined)break;
      db.prepare("UPDATE guest_restroom SET started_at=?,stall_index=? WHERE party_id=? AND seat=? AND started_at IS NULL")
        .run(now,stall,row.party_id!,row.seat!);
      return true;
    }
    if(Number(row.started_at)>now-BACK_MS)taken.add(Number(row.stall_index));
    if(row.used_at!==null || now<Number(row.started_at)+WASH_MS)continue;
    transaction(db,()=>{
      if(!db.prepare("UPDATE guest_restroom SET used_at=? WHERE party_id=? AND seat=? AND used_at IS NULL").run(now,row.party_id!,row.seat!).changes)return;
      useRestroom(db,house,offer,1);
      const uses=Number(db.prepare("SELECT uses FROM station_soil WHERE restaurant_id=? AND station='restroom'").get(house)?.uses);
      if(uses>=48 && randomInt(100)<Math.min(40,uses-42) &&
         db.prepare("UPDATE shift_cleanup SET maintenance=1 WHERE shift_id=? AND maintenance=0").run(shift).changes)
        report(String(row.party_id));
      changed=true;
    });
  }
  return changed;
}
