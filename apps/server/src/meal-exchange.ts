import type {ContentRegistry} from "./content.js";
import {otherOnTray,servingParty} from "./drink-service.js";
import {exchangeExposure} from "./hygiene.js";
import {cookedBatch} from "./meal-delivery.js";
import {trayContents} from "./service-pass.js";
import type {ServingDetails} from "./table-conversation.js";
import {ApiError,type Database} from "./types.js";

type Context=Record<string,unknown>;
type Worker={character_id:string;service_shift_id:string};

// Compare what was physically prepared, including the companion's side,
// not the menu slot, displayed label, price or party identity.
function recipe(p:ServingDetails){
  return JSON.stringify([p.course,p.id,p.temperature,[...p.modifiers].sort(),p.side,[...p.sideModifiers].sort()]);
}

function meals(c:Context){
  if(c.drinkOnly || c.includeDrink || c.guestChallenge || c.practice || c.rivalry ||
     c.firstHandoffAt || c.partialDelivery || c.handedOut || !c.seatPlan)return [];
  const {meals}=trayContents(c);
  return meals.length===Number(c.quantity??1)?meals.map(recipe):[];
}

// An intact load and an unclaimed identical order at the pass are
// interchangeable. Never move the sales, guests, seat plans or timers.
// Transfer the physical pickup exactly once, including its balance score.
export function exchangeMeal(db:Database,reg:ContentRegistry,layout:Context,worker:Worker,task:string,
    objectId:string,at:number,inTransit:(id:string)=>boolean){
  const shift=worker.service_shift_id;
  const selected=db.prepare(`SELECT * FROM service_tasks WHERE id=? AND service_shift_id=? AND claimed_by_character_id=?
    AND state='claimed' AND activity_id='server-delivery-seat-match' AND phase_index=1 AND party_id IS NOT NULL
    AND context_json->>'drinkOnly' IS NOT 1`).get(task,shift,worker.character_id);
  if(!selected)return;
  const party=String(servingParty(db,reg,layout,worker,objectId).id);
  const carried=[selected,...otherOnTray(db,shift,worker.character_id,task,JSON.parse(String(selected.context_json)).drinkRun)];
  const pending=db.prepare(`SELECT * FROM service_tasks WHERE service_shift_id=? AND party_id=?
    AND activity_id='server-delivery-seat-match' AND state='open' AND phase_index=0 AND claimed_by_character_id IS NULL
    AND context_json->>'drinkOnly' IS NOT 1 ORDER BY created_at,rowid`).all(shift,party)
    .map(row=>({row,c:JSON.parse(String(row.context_json))}));
  for(const source of carried){
    if(!source.party_id || source.party_id===party)continue;
    const a=JSON.parse(String(source.context_json)),plates=meals(a);
    if(!plates.length || !a.visual)continue;
    for(const {row:dest,c:b} of pending){
      const wants=meals(b);
      if(wants.length!==plates.length || inTransit(String(dest.id)))continue;
      const flip=plates.length===2 && plates[0]!==wants[0];
      if(!wants.every((item,i)=>plates[flip?1-i:i]===item))continue;
      const from=String(source.party_id);
      const original=db.prepare(`SELECT table_label FROM parties WHERE id=? AND service_shift_id=?
        AND departed_at IS NULL AND state NOT IN ('waiting','walked-out','departed')`).get(from,shift);
      if(!original)continue;
      const incoming=cookedBatch(db,from,a),replacement=cookedBatch(db,party,b);
      if(flip){
        for(const batch of [incoming,replacement])for(const plate of batch.plates)plate.plate=3-plate.plate;
        if(a.trayPositions)a.trayPositions.reverse();
      }
      exchangeExposure(db,from,a,party,b);
      [a.cookFinishes,b.cookFinishes]=[b.cookFinishes,a.cookFinishes];
      if(flip){
        a.cookFinishes?.reverse();
        b.cookFinishes?.reverse();
      }
      a.exchangedBatch=replacement;
      b.exchangedBatch=incoming;
      for(const key of ["visual","visualStartedAt","visualSafety","visualPourMs","visualScrubRank",
          "offRole","rolePenalty","claimedRoleId","traySize","trayPositions","drinkRun"]){
        b[key]=a[key];
        delete a[key];
      }
      if(!db.prepare(`UPDATE service_tasks SET state='open',claimed_by_character_id=NULL,phase_index=0,
          score_total=0,action_count=0,history_json='[]',context_json=?,updated_at=?
          WHERE id=? AND state='claimed' AND claimed_by_character_id=? AND phase_index=1`)
          .run(JSON.stringify(a),at,source.id!,worker.character_id).changes ||
         !db.prepare(`UPDATE service_tasks SET state='claimed',claimed_by_character_id=?,phase_index=1,
          score_total=?,action_count=?,history_json=?,context_json=?,updated_at=?
          WHERE id=? AND state='open' AND phase_index=0 AND claimed_by_character_id IS NULL`)
          .run(worker.character_id,source.score_total!,source.action_count!,source.history_json!,
            JSON.stringify(b),at,dest.id!).changes)
        throw new ApiError(409,"The orders changed. Check the tray again.");
      return {taskId:String(dest.id),partyId:party,openMeal:true,
        message:"Matching order. The meal for "+original.table_label+" is ready at the pass."};
    }
  }
  return {taskId:task,partyId:party,keptOnTray:true,message:"No matching order ready for this table. The food is still on your tray."};
}
