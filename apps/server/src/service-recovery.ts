import { newId, transaction } from "./database.js";
import { ApiError, type Database } from "./types.js";
import { chairComplaint,tableComplaint } from "./guest-standards.js";
import {illnessComplaint} from "./hygiene.js";
import {refreshPayment} from "./pos-checks.js";

export const recoveryOptions = [
  { id: "apology", label: "Apologize", costCents: 0, offset: 1 },
  { id: "dish", label: "House credit", costCents: 1200, offset: 3 },
  { id: "comp", label: "Partial comp", costCents: 3000, offset: 6 },
] as const;
type Option = typeof recoveryOptions[number];

// Snapshots refresh every active table several times per second. Reuse the
// statements, but always read the latest evidence and treasury balance.
const lookups = new WeakMap<Database, ReturnType<typeof prepareLookups>>();
function prepareLookups(db: Database) {
  const table = db.prepare(`SELECT s.state AS shift_state,s.closes_at,r.treasury_cents,r.status,
      p.state,p.departed_at,rec.choice,rec."offset" AS recovered,rec.dimension,
      EXISTS(SELECT 1 FROM restaurant_reviews WHERE party_id=p.id) AS reviewed
    FROM parties p JOIN service_shifts s ON p.service_shift_id=s.id
    JOIN restaurants r ON r.id=s.restaurant_id
    LEFT JOIN service_recoveries rec ON rec.party_id=p.id
    WHERE p.id=? AND s.id=?`);
  const evidence = db.prepare(`SELECT dimension,
      MAX(fact=?) AS chair_issue, MAX(fact=?) AS illness, MAX(fact=?) AS table_issue,
      SUM(CASE WHEN delta<0 THEN -delta ELSE 0 END) AS harm, -SUM(delta) AS deficit
    FROM review_evidence WHERE service_shift_id=? AND party_id=?
    AND dimension IN ('food','cleanliness','service','value','ambience')
    AND (? IS NULL OR dimension=?) GROUP BY dimension HAVING harm>0 AND (deficit>=2 OR ? IS NOT NULL)
    ORDER BY harm DESC,deficit DESC,dimension LIMIT 1`);
  const adjusted = db.prepare(`SELECT 1 FROM pos_checks WHERE party_id=? AND percent>0
    UNION ALL SELECT 1 FROM service_tasks WHERE party_id=? AND activity_id='server-split-payment'
    AND state IN ('claimed','completed') LIMIT 1`);
  const statements = { table,evidence,adjusted };
  lookups.set(db,statements);
  return statements;
}

// Rank unresolved complaints by harm. Positive evidence reduces the cap
// before the manager acts, so recovery cannot turn a loss into a bonus.
export function recoveryStatus(db: Database, shiftId: string, partyId: string) {
  const queries = lookups.get(db) ?? prepareLookups(db);
  const table = queries.table.get(partyId, shiftId);
  const evidence = table && queries.evidence
    .get(chairComplaint, illnessComplaint, tableComplaint, shiftId, partyId, table.dimension!, table.dimension!, table.dimension!);
  const dimension = String(evidence?.dimension ?? table?.dimension ?? "");
  const loss = Math.max(0, Number(evidence?.deficit ?? 0));
  const cap = Math.floor(loss / 2);
  const eligible = !!table && !table.choice && table.shift_state === "open" && table.status === "active" &&
    Number(table.closes_at) > Date.now() && table.departed_at === null && !table.reviewed &&
    table.state !== "walked-out" && table.state !== "departed" && cap > 0;
  const locked = eligible && !!queries.adjusted.get(partyId,partyId);
  return {
    ...(locked ? {checkLocked:true} : {}),
    ...(evidence?.illness ? {complaint:illnessComplaint} : evidence?.table_issue ? {complaint:tableComplaint}
      : evidence?.chair_issue ? { complaint:chairComplaint } : {}),
    dimension, loss, grossLoss: Number(evidence?.harm ?? 0), eligible,
    recovered: Number(table?.recovered ?? 0), choice: String(table?.choice ?? ""),
    options: recoveryOptions.map(option => ({
      ...option, offset: eligible ? Math.min(cap, option.offset) : 0,
      affordable: eligible && (!option.costCents || !locked && Number(table?.treasury_cents) >= option.costCents),
    })),
  };
}

function result(partyId: string, option: Option, costCents: number, offset: number, dimension: string, replayed: boolean) {
  const message = offset < option.offset
    ? `Restored ${offset} in ${dimension}, capped at half the remaining loss.`
    : `Restored ${offset} in ${dimension}.`;
  return { partyId, choice: option.id, costCents, offset, dimension, replayed, message };
}

export function recoverService(db: Database, shiftId: string, characterId: string,
  payload: Record<string, unknown>, commandId: string) {
  const partyId = payload.partyId;
  const option = recoveryOptions.find(entry => entry.id === payload.choice);
  if (typeof partyId !== "string" || !partyId || !option ||
      typeof commandId !== "string" || !commandId || commandId.length > 100)
    throw new ApiError(400, "Choose a table and a service recovery option.");
  return transaction(db, () => {
    // The receipt closes the gap between committing the purchase and the
    // shared command log. A retry can recover its result after a restart.
    const prior = db.prepare(`SELECT rec.*,p.service_shift_id FROM service_recoveries rec
      JOIN parties p ON p.id=rec.party_id WHERE rec.character_id=? AND rec.command_id=?`).get(characterId,commandId);
    if (prior) {
      if (prior.service_shift_id !== shiftId || prior.party_id !== partyId || prior.choice !== option.id)
        throw new ApiError(409, "That command already recovered another order.");
      return result(partyId, option, Number(prior.cost_cents), Number(prior.offset), String(prior.dimension), true);
    }
    const duty = db.prepare(`SELECT s.restaurant_id FROM shift_presences p
      JOIN service_shifts s ON p.service_shift_id=s.id WHERE p.service_shift_id=? AND p.character_id=?
        AND p.kind='employee' AND p.role_id='manager' AND p.left_at IS NULL`).get(shiftId,characterId);
    if (!duty) throw new ApiError(403, "Only the manager on duty can offer service recovery.");
    const status = recoveryStatus(db,shiftId,partyId);
    if (status.choice) throw new ApiError(409, "This table already received service recovery.");
    if (!status.eligible) throw new ApiError(409, "Choose an active table with an unresolved complaint.");
    const { costCents, offset } = status.options.find(entry => entry.id === option.id)!;
    if (costCents && status.checkLocked) throw new ApiError(409, "Check already adjusted or in payment. An apology is still available.");
    // A teammate can change the complaint within the same input batch. The
    // preview is only a condition on the purchase, never a source of amounts.
    const preview = payload.preview as Record<string, unknown> | null | undefined;
    if (preview !== undefined && (preview?.dimension !== status.dimension ||
        preview?.offset !== offset || preview?.costCents !== costCents))
      throw new ApiError(409, "The complaint or offer changed. No funds spent. Review the new options.");
    // Older clients send no preview. Never let them waste the one recovery
    // on an offer matched by a cheaper option, including a free apology.
    if (status.options.some(other => other.costCents < costCents && other.offset >= offset))
      throw new ApiError(409, "A cheaper option restores just as much. No funds spent. Choose again.");
    const now = Date.now();
    if (costCents) {
      const debit = db.prepare(`UPDATE restaurants SET treasury_cents=treasury_cents-?
        WHERE id=? AND status='active' AND treasury_cents>=?`).run(costCents,duty.restaurant_id!,costCents);
      if (!debit.changes) throw new ApiError(409, "The restaurant cannot afford that offer. An apology is free.");
      db.prepare(`INSERT INTO ledger_entries
        (id,restaurant_id,character_id,category,amount_cents,reference_type,reference_id,created_at)
        VALUES(?,?,?,'service-recovery',?,'shift',?,?)`)
        .run(newId("ledger"),duty.restaurant_id!,characterId,-costCents,shiftId,now);
    }
    db.prepare(`INSERT INTO service_recoveries
      (party_id,character_id,command_id,choice,cost_cents,"offset",dimension,created_at)
      VALUES(?,?,?,?,?,?,?,?)`).run(partyId,characterId,commandId,option.id,costCents,offset,status.dimension,now);
    if (costCents) refreshPayment(db,partyId);
    db.prepare(`INSERT INTO review_evidence
      (id,service_shift_id,party_id,dimension,delta,fact,created_at) VALUES(?,?,?,?,?,?,?)`)
      .run(newId("evidence"),shiftId,partyId,status.dimension,offset,`Manager offered service recovery · ${option.label}`,now);
    db.prepare("UPDATE parties SET satisfaction=MIN(100,satisfaction+?) WHERE id=?").run(offset,partyId);
    return result(partyId, option, costCents, offset, status.dimension, false);
  });
}
