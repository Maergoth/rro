import {randomInt} from "node:crypto";
import {newId} from "./database.js";
import {chairLoss} from "./sanitation.js";

export const chairComplaint="There were crumbs on my chair.";
import type {Database} from "./types.js";

// Every diner has their own expectations. Their party's spending room
// above the regional base meal explains at most 20 points. Selecting a
// more expensive dish from the same budget does not change the draw.
export function standardsFor(budgetRoom:number,roll:number) {
  return Math.round(.8*roll+20*Math.min(1,Math.max(0,budgetRoom/4800)));
}

// Keep both draws outside the public traits, tickets and client snapshots.
export function arriveGuests(db:Database,party:string,size:number,budgetRoom:number) {
  const add=db.prepare("INSERT INTO guest_standards(party_id,seat,standards,attention_roll) VALUES(?,?,?,?)");
  for(let seat=1;seat<=size;seat++)
    add.run(party,seat,standardsFor(budgetRoom,randomInt(101)),randomInt(100));
}

// Check the actual seats once as the Host seats the party. Cleaning while
// they wait still helps. Several diners noticing creates one complaint.
export function seatGuests(db:Database,party:string) {
  const seat=db.prepare(`SELECT s.id AS shift,s.restaurant_id,pt.object_id FROM party_tables pt
    JOIN parties p ON p.id=pt.party_id JOIN service_shifts s ON s.id=p.service_shift_id
    WHERE pt.party_id=?`).get(party);
  if(!seat)return;
  const loss=chairLoss(db,String(seat.restaurant_id),String(seat.object_id));
  // With average standards the three severities give 12%, 24% and 36%.
  const checks=db.prepare(`UPDATE guest_standards SET chair_noticed=(attention_roll < ROUND(?*(3+.06*standards)))
    WHERE party_id=? AND chair_noticed IS NULL RETURNING chair_noticed`).all(loss,party);
  if(!checks.some(r=>r.chair_noticed))return;
  db.prepare(`INSERT INTO review_evidence(id,service_shift_id,party_id,dimension,delta,fact,created_at)
    VALUES(?,?,?,'cleanliness',?,?,?)`)
    .run(newId("evidence"),seat.shift!,party,-loss,chairComplaint,Date.now());
  db.prepare("UPDATE parties SET satisfaction=MAX(0,satisfaction-?) WHERE id=?").run(loss,party);
}

// Apply the group mean to unresolved losses only, after service recovery.
// In-progress visits from older saves have neutral expectations.
export function guestReview(db:Database,party:string) {
  const r=db.prepare(`SELECT AVG(standards) AS mean,MAX(chair_noticed) AS noticed
    FROM guest_standards WHERE party_id=?`).get(party)!;
  return {sensitivity:1+(Number(r.mean??50)-50)*.006,dirtyChair:!!r.noticed};
}
