import type {Database} from "./types.js";

type Step={visual?:{success:boolean}};
export function serviceWindow(trait:string, role:string,rush=false) {
  const normal=trait==="patient"?90000:trait==="time-sensitive"?45000:trait==="high-touch"?60000
    :trait==="menu-curious" && role==="server"?55000:75000;
  return rush?Math.round(normal*.85):normal;
}

export function lateness(elapsed:number,table:boolean) {
  const seconds=Math.max(0,Math.floor(elapsed/1000));
  return table?Math.min(30,seconds*2):Math.min(28,3*Math.floor(seconds/5));
}

export function orderStakes(cents:number){
  return cents>=1800?2:cents>=800?1.5:1;
}

// One complaint per ticket. A bad answer, a late table and a low average
// can describe the same incident, so use the worst consequence just once.
export function ticketReaction(score:number,history:Step[],overdueMs:number,cents:number,mealWaitPenalty=0) {
  const misses=history.filter(s=>s.visual?.success===false).length;
  const seconds=Math.max(0,Math.floor(overdueMs/1000));
  const loss=Math.max(0,2*Math.ceil((70-score)/5),misses*3,seconds*2);
  // Waiting for a meal is assessed once across the whole kitchen chain.
  // The price and any previous delivery are already included in this amount.
  const penalty=Math.max(mealWaitPenalty,Math.min(18,Math.ceil(loss*orderStakes(cents))));
  const delta=penalty ? -penalty : score>=95?2:score>=80?1:0;
  return {delta,misses,seconds};
}

export function nextReputation(rating:number,review:number,rush=false) {
  const rate=(review<rating ? .15 : .05)*(rush?2/3:1);
  return Math.round((rating+(review-rating)*rate)*100)/100;
}

// Supplemental dishes and requests are priced once per ticket. The challenge
// markup is personal spending only. It never enters the restaurant's sales.
export function orderTotals(db:Database,shiftId:string) {
  const row=db.prepare(`SELECT COALESCE(SUM(CASE WHEN p.departed_at IS NOT NULL
    AND json_extract(t.context_json,'$.servedOrder')=1
    THEN json_extract(t.context_json,'$.orderCents') ELSE 0 END),0) sales,
    COALESCE(SUM(COALESCE(json_extract(t.context_json,'$.menuSupplyCents'),.8*json_extract(t.context_json,'$.orderCents'))),0) orders
    FROM service_tasks t JOIN parties p ON p.id=t.party_id
    WHERE t.service_shift_id=? AND t.state='completed'`).get(shiftId)!;
  return {sales:Number(row.sales),supplies:Math.round(Number(row.orders))};
}
