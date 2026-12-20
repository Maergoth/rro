import type {Database,Snapshot} from "./types.js";
import {npcStaffEnabled} from "./npc-staff.js";

// Owners can buy supplies or receive shipments during service. Take the cash
// and cumulative prep counters at both ends inside the shift transactions.
export function openOwnerReport(db:Database,house:string,shift:string){
  db.prepare(`INSERT INTO owner_shift_reports(shift_id,restaurant_id,opening_cents,waste_portions,waste_cents)
    SELECT ?,r.id,r.treasury_cents,COALESCE(SUM(w.portions),0),COALESCE(SUM(w.cost_cents),0)
    FROM restaurants r LEFT JOIN prep_waste w ON w.restaurant_id=r.id WHERE r.id=? GROUP BY r.id`).run(shift,house);
}

export function closeOwnerReport(db:Database,shift:string,now:number,balance:NonNullable<Snapshot["balance"]>,
  overtime:number,relief:number){
  const row=db.prepare(`SELECT a.opening_cents,a.restaurant_id,s.service_mode,r.treasury_cents,
      COALESCE(SUM(w.portions),0)-a.waste_portions AS portions,
      COALESCE(SUM(w.cost_cents),0)-a.waste_cents AS lost
    FROM owner_shift_reports a JOIN restaurants r ON r.id=a.restaurant_id JOIN service_shifts s ON s.id=a.shift_id
    LEFT JOIN prep_waste w ON w.restaurant_id=a.restaurant_id
    WHERE a.shift_id=? AND a.closed_at IS NULL GROUP BY a.shift_id`).get(shift);
  // A shift already in progress at the upgrade has no reliable opening figures.
  if(!row)return;
  const openingCents=Number(row.opening_cents);
  const staffCents=balance.wagesCents+overtime,npcCents=balance.npcWagesCents;
  const statement={covers:balance.covers,training:row.service_mode==="training",
    npcStaff:row.service_mode!=="training"&&npcStaffEnabled(db,String(row.restaurant_id)),
    openingCents,duringCents:balance.cashCents-openingCents,salesCents:balance.salesCents,staffCents,npcCents,
    reliefCents:relief,otherCents:balance.costCents-staffCents-npcCents-relief,loanCents:balance.loanCents,
    closingCents:Number(row.treasury_cents),serviceCents:balance.serviceCents,
    prepaidCents:balance.prepaidCents,recoveryCents:balance.recoveryCents,
    // Waste measures the cost of inventory discarded, never a second debit.
    wastePortions:Number(row.portions),wasteCents:Number(row.lost)};
  db.prepare("UPDATE owner_shift_reports SET closed_at=?,statement=? WHERE shift_id=?")
    .run(now,JSON.stringify(statement),shift);
}

export function ownerReports(db:Database,house:string){
  return db.prepare(`SELECT closed_at,statement FROM owner_shift_reports
    WHERE restaurant_id=? AND closed_at IS NOT NULL ORDER BY closed_at DESC,rowid DESC LIMIT 7`)
    .all(house).map(row=>({closedAt:row.closed_at,...JSON.parse(String(row.statement))}));
}
