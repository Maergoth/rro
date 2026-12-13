import type {Database} from "./types.js";

type Step={visual?:{success:boolean}};
export function serviceWindow(trait:string, role:string) {
  if(trait==="patient")return 90000;
  if(trait==="time-sensitive")return 45000;
  if(trait==="high-touch")return 60000;
  if(trait==="menu-curious" && role==="server")return 55000;
  return 75000;
}

export function lateness(elapsed:number,table:boolean) {
  const seconds=Math.max(0,Math.floor(elapsed/1000));
  return table?Math.min(30,seconds*2):Math.min(28,3*Math.floor(seconds/5));
}

// One complaint per ticket. A bad answer, a late table and a low average
// can describe the same incident, so use the worst consequence just once.
export function ticketReaction(score:number,history:Step[],overdueMs:number,cents:number) {
  const misses=history.filter(s=>s.visual?.success===false).length;
  const seconds=Math.max(0,Math.floor(overdueMs/1000));
  const loss=Math.max(0,2*Math.ceil((70-score)/5),misses*3,seconds*2);
  const stakes=cents>=1800?2:cents>=800?1.5:1;
  const delta=loss ? -Math.min(18,Math.ceil(loss*stakes)) : score>=95?2:score>=80?1:0;
  return {delta,misses,seconds};
}

export function nextReputation(rating:number,review:number) {
  const rate=review<rating ? .15 : .05;
  return Math.round((rating+(review-rating)*rate)*100)/100;
}

// Supplemental dishes and requests are priced once per ticket. The challenge
// markup is personal spending only. It never enters the restaurant's sales.
export function orderTotals(db:Database,shiftId:string) {
  const row=db.prepare(`SELECT COALESCE(SUM(CASE WHEN p.departed_at IS NOT NULL
    AND json_extract(t.context_json,'$.servedOrder')=1
    THEN json_extract(t.context_json,'$.orderCents') ELSE 0 END),0) sales,
    COALESCE(SUM(json_extract(t.context_json,'$.orderCents')),0) orders
    FROM service_tasks t JOIN parties p ON p.id=t.party_id
    WHERE t.service_shift_id=? AND t.state='completed'`).get(shiftId)!;
  return {sales:Number(row.sales),supplies:Math.round(Number(row.orders)*.8)};
}
