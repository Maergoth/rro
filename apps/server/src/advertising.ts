import {midnight,worldDate} from "./calendar.js";
import {newId,transaction} from "./database.js";
import {monthBounds} from "./proration.js";
import {ApiError,type Database} from "./types.js";

const maximumCents=150_000,stepCents=5_000;

// Percent of extra draw, not a percentage of the district or a sales credit.
// Use the displayed tenth of a point for both kinds of service.
export function advertisingBoost(cents:number){
  return Math.round(400*cents/(50_000+cents))/10;
}

type PaidTime={active_cents?:unknown,changed_at?:unknown,prior_lift_ms?:unknown,renew_at?:unknown};
function liftMs(row:PaidTime,start:number,end:number){
  const changed=Number(row.changed_at);
  if(!(changed<=end))return 0;
  const earlier=changed>=start?Number(row.prior_lift_ms):0;
  const elapsed=Math.max(0,Math.min(end,Number(row.renew_at))-Math.max(start,changed));
  return earlier+elapsed*advertisingBoost(Number(row.active_cents));
}

// The daily simulation must not apply a late increase to earlier business.
// One running total for the last edited day, even after many slider changes.
export function dayAdvertising(row:PaidTime,start:number,end:number){
  return 1+liftMs(row,start,end)/(end-start)/100;
}

export function advertisingPlan(db:Database,id:string,canEdit:boolean,now:number){
  const row=db.prepare(`SELECT a.* FROM restaurant_advertising a JOIN restaurants r
    ON a.restaurant_id=r.id AND a.owner_id=r.owner_character_id WHERE r.id=?`).get(id);
  const {period}=worldDate(now),{start,end}=monthBounds(period);
  const monthlyCents=Number(row?.monthly_cents??0);
  const activeCents=Number(row?.renew_at)>now?Number(row?.active_cents):0;
  return {monthlyCents,activeCents,maximumCents,stepCents,boostPercent:advertisingBoost(activeCents),
    canEdit,revision:row?.revision??String(period),remainingFraction:(end-now)/(end-start),
    renewAt:end,paused:monthlyCents>0 && !activeCents};
}

function pay(db:Database,id:string,amount:number,revision:string,at:number){
  if(!amount)return true;
  if(!db.prepare(`UPDATE restaurants SET treasury_cents=treasury_cents-?
    WHERE id=? AND treasury_cents>=? AND status='active' AND is_npc=0`).run(amount,id,amount).changes)return false;
  db.prepare(`INSERT INTO ledger_entries(id,restaurant_id,category,amount_cents,reference_type,reference_id,created_at)
    VALUES(?,?,'advertising',?,'advertising',?,?)`).run(newId("ledger"),id,-amount,revision,at);
  return true;
}

export function setAdvertising(db:Database,id:string,input:Record<string,unknown>,now:number){
  const cents=input.monthlyCents;
  if(typeof cents!=="number"||!Number.isSafeInteger(cents)||cents<0||cents>maximumCents||cents%stepCents)
    throw new ApiError(400,"Choose a monthly budget from $0 to $1,500 in $50 steps.");
  transaction(db,()=>{
    const plan=advertisingPlan(db,id,true,now);
    if(input.revision!==plan.revision)throw new ApiError(409,"Advertising changed. Refresh the computer before saving.");
    if(cents===plan.monthlyCents && !plan.paused)return;
    const active=Math.max(plan.activeCents,cents);
    const charge=active===plan.activeCents?0:Math.max(1,
      Math.round(active*plan.remainingFraction)-Math.round(plan.activeCents*plan.remainingFraction));
    const revision=newId("ads");
    if(!pay(db,id,charge,revision,now))throw new ApiError(409,"The restaurant treasury cannot cover this increase.");
    const previous=db.prepare(`SELECT a.* FROM restaurant_advertising a JOIN restaurants r
      ON a.restaurant_id=r.id AND a.owner_id=r.owner_character_id WHERE r.id=?`).get(id);
    const prior=previous?liftMs(previous,midnight(worldDate(now).ordinal),now):0;
    db.prepare(`INSERT INTO restaurant_advertising
      SELECT id,owner_character_id,?,?,?,?,?,? FROM restaurants WHERE id=?
      ON CONFLICT(restaurant_id) DO UPDATE SET owner_id=excluded.owner_id,monthly_cents=excluded.monthly_cents,
        active_cents=excluded.active_cents,renew_at=excluded.renew_at,changed_at=excluded.changed_at,
        prior_lift_ms=excluded.prior_lift_ms,revision=excluded.revision`).run(cents,active,plan.renewAt,now,prior,revision,id);
  });
}

// Run at existing calendar boundaries, after the previous month's bills.
// A missed renewal skips the benefit and charge. Never borrow to advertise.
export function renewAdvertising(db:Database,now:number){
  const due=db.prepare(`SELECT a.restaurant_id,a.monthly_cents,a.renew_at FROM restaurant_advertising a
    JOIN restaurants r ON r.id=a.restaurant_id AND r.owner_character_id=a.owner_id
    WHERE (a.monthly_cents>0 OR a.active_cents>0) AND a.renew_at<=? AND r.status='active' AND r.is_npc=0`).all(now);
  if(!due.length)return;
  const end=monthBounds(worldDate(now).period).end;
  transaction(db,()=>{
    for(const row of due){
      const id=String(row.restaurant_id),amount=Number(row.monthly_cents),revision=newId("ads");
      const paid=pay(db,id,amount,revision,Number(row.renew_at));
      db.prepare(`UPDATE restaurant_advertising SET active_cents=?,changed_at=renew_at,renew_at=?,prior_lift_ms=0,revision=?
        WHERE restaurant_id=?`).run(paid?amount:0,end,revision,id);
    }
  });
}
