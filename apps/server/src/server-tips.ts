import {transaction} from "./database.js";
import type {Database} from "./types.js";

// Use the completed visit's step history. The final claimant can be a
// different worker, and the original server may have clocked out or swapped
// roles before the guests leave. Legacy steps lack an explicit duty.
function leadServer(db:Database,partyId:string) {
  return db.prepare(`
    SELECT worker.id AS workerId
    FROM service_tasks t
      JOIN parties p ON p.id=t.party_id AND p.service_shift_id=t.service_shift_id
      JOIN json_each(t.history_json) step
      JOIN characters worker ON worker.id=json_extract(step.value,'$.characterId')
      LEFT JOIN characters guest ON guest.id=p.guest_character_id
    WHERE t.party_id=? AND t.state='completed' AND t.owner_role_id='server'
      AND worker.account_id IS NOT guest.account_id
      AND NOT COALESCE(json_extract(step.value,'$.npc'),0)
      AND (json_extract(step.value,'$.dutyRoleId')='server'
        OR (json_extract(step.value,'$.dutyRoleId') IS NULL AND NOT COALESCE(json_extract(step.value,'$.offRole'),0)))
    GROUP BY worker.id
    ORDER BY COUNT(*) DESC, SUM(json_extract(step.value,'$.score')) DESC,
      MIN(COALESCE(json_extract(step.value,'$.at'),t.completed_at,t.created_at)),worker.id
    LIMIT 1`).get(partyId)?.workerId;
}

// The check uses the same regional base price per diner as settlement.
// A paid plate or extra course contributes once, only when actually sold.
// Difficulty fees never count. Use the same total on the check presenter
// and at departure, after outstanding extra courses have been resolved.
export function checkCents(db:Database,partyId:string) {
  const party=db.prepare(`
    SELECT p.size,r.demand,
      COALESCE((SELECT price_delta FROM party_orders WHERE party_id=p.id),0) AS priceChange,
      COALESCE((SELECT SUM(json_extract(t.context_json,'$.orderCents'))
        FROM service_tasks t WHERE t.party_id=p.id AND t.state='completed'
        AND json_extract(t.context_json,'$.servedOrder')=1),0) AS extras
    FROM parties p JOIN service_shifts s ON s.id=p.service_shift_id
      JOIN restaurants h ON h.id=s.restaurant_id JOIN regions r ON r.id=h.region_id
    WHERE p.id=?`).get(partyId)!;
  return Math.round(Number(party.size)*(1700+11*Number(party.demand)+Number(party.priceChange))+Number(party.extras));
}

export function payServerTip(db:Database,partyId:string) {
  const worker=leadServer(db,partyId);
  if(!worker)return;
  const party=db.prepare(`
    SELECT p.service_shift_id AS shiftId,
      COALESCE(json_extract(v.dimensions_json,'$.service'),v.rating) AS service,
      json_extract(v.dimensions_json,'$.food') AS food
    FROM parties p JOIN service_shifts s ON s.id=p.service_shift_id
      JOIN restaurant_reviews v ON v.party_id=p.id AND v.restaurant_id=s.restaurant_id
    WHERE p.id=? AND p.state='departed' AND p.departed_at IS NOT NULL`).get(partyId);
  if(!party)return;
  const check=checkCents(db,partyId);
  const experience=.75*Number(party.service)+.25*Number(party.food??party.service);
  const percent=Math.max(0,Math.min(20,Math.round((experience-1)*5)));
  const amount=Math.round(check*percent/100);
  // The party is the idempotency key. Guest tips are separate from house
  // sales and from any amount the guest spent to increase the difficulty.
  transaction(db,()=>{
    const credit=db.prepare(`INSERT INTO server_tips
      (party_id,shift_id,character_id,check_cents,percent,tip_cents,created_at)
      VALUES (?,?,?,?,?,?,?) ON CONFLICT(party_id) DO NOTHING`)
      .run(partyId,party.shiftId!,worker,check,percent,amount,Date.now());
    if(credit.changes && amount)db.prepare("UPDATE characters SET cash_cents=cash_cents+? WHERE id=?").run(amount,worker);
  });
}

export function serverTips(db:Database,shiftId:string,characterId:string) {
  const totals=db.prepare(`SELECT COUNT(*) AS tables,COALESCE(SUM(tip_cents),0) AS tipCents
    FROM server_tips WHERE shift_id=? AND character_id=?`).get(shiftId,characterId)!;
  return {tables:Number(totals.tables),tipCents:Number(totals.tipCents)};
}
