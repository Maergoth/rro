import {randomInt} from "node:crypto";
import {newId} from "./database.js";
import {chairLoss,dirtyTable} from "./sanitation.js";
import {nextReputation} from "./guest-experience.js";
import {regionalTime} from "./regional-time.js";
import {lightingComfort} from "./room-lighting.js";
import type {Database} from "./types.js";

export const chairComplaint="There were crumbs on my chair.";
export const tableComplaint="Our table was still dirty when we sat down.";
const TABLE_LOSS=20;
export const EXTRAORDINARY=4.7;
const FAVORABLE_CRITIC=4.2,BASE_FRIEND_BP=100,MAX_FRIEND_BP=1000;

export function friendChanceBp(friendBonusBp:number) {
  return Math.min(MAX_FRIEND_BP,BASE_FRIEND_BP+Math.max(0,Math.floor(friendBonusBp)));
}

// Draw once per NPC party, after the menu and table have been accepted.
// Friends replace ordinary visits. Their growth never displaces critics.
export function drawSpecialGuest(friendBonusBp:number,roll=randomInt(10000)) {
  if(roll<200)return "critic";
  return roll<200+friendChanceBp(friendBonusBp)?"friend":"regular";
}

export function guestRating(kind:string,dimensions:Record<string,number>) {
  const ordinary=Object.values(dimensions).reduce((sum,value)=>sum+value,0)/5;
  // Half the critic's score is the ordinary five-way review and half is
  // the food alone. Preserve the measured dimensions for tips and coaching.
  const stars=kind==="critic"?(ordinary+dimensions.food!)/2:
    kind==="friend"?Math.min(5,Math.max(4.5,ordinary+.8)):ordinary;
  return Math.round(stars*10)/10;
}

export function reputationAfterVisit(kind:string,current:number,rating:number,rush=false) {
  const ordinary=nextReputation(current,rating,rush);
  if(kind!=="critic" || rating<FAVORABLE_CRITIC)return ordinary;
  // Even a celebrated venue benefits from a favorable write-up.
  return Math.min(5,Math.round((Math.max(current,ordinary)+(rush ? .13 : .20))*100)/100);
}

// The caller owns the unique review insert. A relaxed diner can leave
// delighted even when the rest of their table found the meal merely good.
// The private adjustment never changes the public rating or the tip.
export function growFriendNetwork(db:Database,house:string,party:string,rating:number) {
  if(Math.round(rating*100)+35<Math.round(EXTRAORDINARY*100))return 0;
  const visit=db.prepare(`SELECT h.friend_bonus_bp AS bonus,COUNT(g.seat) AS diners
    FROM guest_standards g JOIN parties p ON p.id=g.party_id
    JOIN service_shifts s ON s.id=p.service_shift_id
    JOIN restaurants h ON h.id=s.restaurant_id
    JOIN restaurant_reviews rv ON rv.party_id=p.id AND rv.restaurant_id=h.id
    WHERE p.id=? AND h.id=? AND p.party_kind='npc' AND p.special_guest IN ('regular','critic')
      AND p.state='departed' AND p.departed_at IS NOT NULL
      AND ROUND(rv.rating*100)+MAX(0,35-g.standards)>=ROUND(?*100)
    GROUP BY p.id`).get(party,house,EXTRAORDINARY);
  if(!visit)return 0;
  const room=MAX_FRIEND_BP-friendChanceBp(Number(visit.bonus));
  const added=Math.min(room,10*Number(visit.diners));
  if(added)db.prepare("UPDATE restaurants SET friend_bonus_bp=friend_bonus_bp+? WHERE id=?").run(added,house);
  return added;
}

// Every diner has their own expectations. Their party's spending room
// above the regional base meal explains at most 20 points. Selecting a
// more expensive dish from the same budget does not change the draw.
export function standardsFor(budgetRoom:number,roll:number) {
  return Math.round(.8*roll+20*Math.min(1,Math.max(0,budgetRoom/4800)));
}

// Keep both draws outside the public traits, tickets and client snapshots.
export function arriveGuests(db:Database,party:string,size:number,budgetRoom:number) {
  if(!db.prepare("SELECT 1 FROM parties WHERE id=? AND party_kind='npc' AND special_guest<>'friend'").get(party))return;
  const add=db.prepare("INSERT INTO guest_standards(party_id,seat,standards,attention_roll) VALUES(?,?,?,?)");
  for(let seat=1;seat<=size;seat++)
    add.run(party,seat,standardsFor(budgetRoom,randomInt(101)),randomInt(100));
}

// Check the actual seats once as the Host seats the party. Cleaning while
// they wait still helps. Several diners noticing creates one complaint.
export function seatGuests(db:Database,party:string) {
  const seat=db.prepare(`SELECT s.id AS shift,s.restaurant_id,pt.object_id,p.size,p.party_kind,r.light_level,r.region_id FROM party_tables pt
    JOIN parties p ON p.id=pt.party_id JOIN service_shifts s ON s.id=p.service_shift_id
    JOIN restaurants r ON r.id=s.restaurant_id
    WHERE pt.party_id=? AND p.state='waiting' AND p.special_guest<>'friend'`).get(party);
  if(!seat)return;
  if(seat.party_kind==="npc"){
    const comfort=lightingComfort(Number(seat.light_level),regionalTime(String(seat.region_id)).localTime);
    if(comfort){
      const comfortable="The evening lighting felt cozy.",dim="It was too dark to read the menu.";
      const evidence=db.prepare(`INSERT INTO review_evidence(id,service_shift_id,party_id,dimension,delta,fact,created_at)
        SELECT ?,?,?,'ambience',?,?,? WHERE NOT EXISTS
        (SELECT 1 FROM review_evidence WHERE party_id=? AND fact IN (?,?))`)
        .run(newId("evidence"),seat.shift!,party,comfort,comfort>0?comfortable:dim,Date.now(),party,comfortable,dim);
      if(evidence.changes)db.prepare("UPDATE parties SET satisfaction=MAX(0,MIN(100,satisfaction+?)) WHERE id=?").run(comfort,party);
    }
  }
  const tables=db.prepare("SELECT object_id,seats FROM party_group_tables WHERE party_id=? ORDER BY ordinal").all(party);
  if(!tables.length)tables.push({object_id:seat.object_id!,seats:16});
  // Check the actual row each diner used. Charge the worst notice only once.
  const check=db.prepare(`UPDATE guest_standards SET chair_noticed=(attention_roll < ROUND(?*(3+.06*standards)))
    WHERE party_id=? AND seat>? AND seat<=? AND chair_noticed IS NULL RETURNING chair_noticed`);
  let offset=0,loss=0,tabletop=false;
  for(const table of tables){
    if(offset>=Number(seat.size))break;
    tabletop ||= dirtyTable(db,String(seat.restaurant_id),String(table.object_id));
    const penalty=chairLoss(db,String(seat.restaurant_id),String(table.object_id));
    const end=offset+Number(table.seats);
    if(check.all(penalty,party,offset,end).some(r=>r.chair_noticed))loss=Math.max(loss,penalty);
    offset=end;
  }
  // Food and drink residue from the previous party is hard to miss. Do
  // not stack a second complaint for the same seating, even on a long row.
  if(tabletop)loss=TABLE_LOSS;
  if(!loss)return;
  const effect=db.prepare(`INSERT INTO review_evidence(id,service_shift_id,party_id,dimension,delta,fact,created_at)
    SELECT ?,?,?,'cleanliness',?,?,? WHERE NOT EXISTS
      (SELECT 1 FROM review_evidence WHERE party_id=? AND fact IN (?,?))`)
    .run(newId("evidence"),seat.shift!,party,-loss,tabletop?tableComplaint:chairComplaint,Date.now(),
      party,tableComplaint,chairComplaint);
  if(!effect.changes)return;
  db.prepare("UPDATE parties SET satisfaction=MAX(0,satisfaction-?) WHERE id=?").run(loss,party);
}

// Apply the group mean to unresolved losses only, after service recovery.
// In-progress visits from older saves have neutral expectations.
export function guestReview(db:Database,party:string) {
  const r=db.prepare(`SELECT AVG(standards) AS mean,MAX(chair_noticed) AS noticed
    FROM guest_standards g JOIN parties p ON p.id=g.party_id
    WHERE p.id=? AND p.party_kind='npc' AND p.special_guest<>'friend'`).get(party)!;
  return {sensitivity:1+(Number(r.mean??50)-50)*.006,dirtyChair:!!r.noticed};
}
