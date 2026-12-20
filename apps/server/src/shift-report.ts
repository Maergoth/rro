import type {Database} from "./types.js";

// Keep internal task labels, numeric grades and guest traits out of reviews.
// Only describe events recorded for this party before they left.
function observation(fact:string,activity:string) {
  if(fact.includes("wrong guest a drink"))return "Someone else got my drink.";
  if(fact.includes("wrong drinks"))return "The drinks that arrived weren’t ours.";
  if(fact.includes("wrong guest"))return "My plate went to someone else at the table.";
  if(fact==="They look away.")return "The greeting didn’t quite suit us.";
  if(fact.includes("repeat an order"))return "We had to repeat our order.";
  if(fact.includes("nobody followed up"))return "We asked for help but nobody followed up.";
  if(fact.includes("Dropped food unavailable"))return "They dropped our food and couldn’t make a replacement.";
  if(fact.includes("under the lamp"))return "Our food sat under the heat lamp too long.";
  if(fact.includes("cut too thin"))return "My portion was sliced too thin.";
  if(fact.includes("ingredients tasted stale"))return "The ingredients tasted stale.";
  if(fact.includes("Replacement unavailable"))return "They couldn’t replace the dish we sent back.";
  if(fact.includes("sent back"))return "We had to send a dish back.";
  if(fact.includes("dirty when we sat") || fact.includes("crumbs on my chair") || fact.includes("felt sick"))return fact;
  if(/\d+s (late|past target)/.test(fact)){
    if(activity==="server-split-payment")return "We waited a long time to pay.";
    if(activity==="server-contextual-greeting")return "It took a while for someone to greet us.";
    if(activity==="server-seat-order")return "We were ready to order long before anyone came by.";
    if(activity==="server-beverage-discovery")return "Our drinks took a long time.";
    if(activity==="host-busser-arrival-dialogue")return "We waited a long time to be seated.";
    if(activity==="server-delivery-seat-match" || activity.startsWith("cook-") || activity==="chef-plate-inspection")
      return "We waited a long time for our order.";
  }
  if(/\d+ missed/.test(fact)){
    if(activity==="server-seat-order")return "There was a mix-up when they took our order.";
    if(activity==="server-beverage-discovery")return "The drinks weren’t quite right.";
    if(activity==="server-split-payment")return "There was a problem with our check.";
    if(activity==="host-busser-arrival-dialogue")return "Getting seated didn’t go smoothly.";
    if(activity==="cook-heat-control")return "The food wasn’t cooked the way we wanted.";
  }
  if(fact.includes("checked in during the meal"))return "We appreciated someone checking in during the meal.";
  if(fact.includes("Enjoyed a custom order"))return "They got our special request right.";
  return "";
}

// Rebuild on returning home so reviews posted after an early clock-out can
// arrive later. A guest visit or a rejoined, active shift cannot expose a score.
export function lastShiftReport(db:Database,worker:string){
  const row=db.prepare(`SELECT p.service_shift_id AS shift_id, w.points, w.step_count, r.name, p.role_id
    FROM shift_presences p LEFT JOIN shift_work w ON w.shift_id=p.service_shift_id AND w.character_id=p.character_id
    JOIN service_shifts s ON s.id=p.service_shift_id JOIN restaurants r ON r.id=s.restaurant_id
    WHERE p.character_id=? AND p.kind='employee' AND p.left_at IS NOT NULL
      AND (w.shift_id IS NOT NULL OR EXISTS (
        SELECT 1 FROM service_recoveries c JOIN parties t ON t.id=c.party_id
        WHERE c.character_id=p.character_id AND t.service_shift_id=p.service_shift_id))
    ORDER BY p.left_at DESC,p.rowid DESC LIMIT 1`).get(worker);
  if(!row)return null;
  // The same per-action mean used for shift rewards, including failed actions
  // and bar work. Tip eligibility and the crew’s review rating are separate.
  const shift=String(row.shift_id),steps=Number(row.step_count??0);
  // Keep offers separate from the limited list of reviews. A recovery can
  // be the only work a manager did and does not earn a task grade.
  const recoveries=db.prepare(`SELECT p.table_label AS "table",c.choice,c.cost_cents AS costCents,c.dimension
    FROM service_recoveries c JOIN parties p ON p.id=c.party_id
    WHERE c.character_id=? AND p.service_shift_id=? ORDER BY c.created_at,c.rowid`).all(worker,shift);
  if(!steps && !recoveries.length)return null;
  const score=steps?Math.floor(Number(row.points)/steps):null;
  // A handoff can leave somebody else on the ticket. Match the actual steps,
  // plus guest-facing work that bypasses the ordinary task pipeline.
  const parties=db.prepare(`SELECT t.party_id FROM service_tasks t
      WHERE t.service_shift_id=? AND t.party_id IS NOT NULL AND t.activity_id<>'host-busser-reset-sequence'
        AND instr(t.history_json,?)>0 AND EXISTS(SELECT 1 FROM json_each(t.history_json) a
          WHERE json_extract(a.value,'$.characterId')=?)
    UNION SELECT party_id FROM host_rotation WHERE shift_id=? AND greeter_id=?
    UNION SELECT party_id FROM bar_glasses WHERE shift_id=? AND mixer=? AND mixed_at IS NOT NULL
    UNION SELECT c.party_id FROM checkin_requests c JOIN parties p ON p.id=c.party_id
      WHERE p.service_shift_id=? AND c.worker=?
    UNION SELECT c.party_id FROM service_recoveries c JOIN parties p ON p.id=c.party_id
      WHERE p.service_shift_id=? AND c.character_id=?`)
    .all(shift,worker,worker,shift,worker,shift,worker,shift,worker,shift,worker);
  const reviews=parties.length?db.prepare(`SELECT p.id,p.table_label,v.rating,v.summary
    FROM parties p JOIN restaurant_reviews v ON v.party_id=p.id
    WHERE p.service_shift_id=? AND p.id IN (SELECT value FROM json_each(?))
    ORDER BY v.rating,v.created_at DESC,v.rowid DESC LIMIT 12`)
    .all(shift,JSON.stringify(parties.map(p=>p.party_id))):[];
  const ids=JSON.stringify(reviews.map(r=>r.id));
  const notes=new Map<string,string>();
  if(reviews.length){
    for(const f of db.prepare(`SELECT party_id,seat,label FROM order_refusals
      WHERE party_id IN (SELECT value FROM json_each(?)) ORDER BY refused_at`).all(ids)){
      const id=String(f.party_id);
      if(!notes.has(id))notes.set(id,`Seat ${f.seat} requested a refund for ${f.label} after a long wait.`);
    }
    for(const e of db.prepare(`SELECT e.party_id,e.fact,t.activity_id FROM review_evidence e
      LEFT JOIN service_tasks t ON t.id=e.source_task_id
      WHERE e.party_id IN (SELECT value FROM json_each(?)) AND e.delta<>0
      ORDER BY e.delta,e.created_at,e.rowid`).all(ids)){
      const id=String(e.party_id);
      if(notes.has(id))continue;
      const note=observation(String(e.fact),String(e.activity_id));
      if(note)notes.set(id,note);
    }
  }
  return {shiftId:shift,restaurant:String(row.name),roleId:String(row.role_id),score,steps,
    ...(recoveries.length?{recoveries}:{}),
    reviews:reviews.map(r=>({table:String(r.table_label??""),rating:Number(r.rating),
      summary:String(r.summary),detail:notes.get(String(r.id))??""}))};
}
