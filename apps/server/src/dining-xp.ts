import type {Database} from "./types.js";
import {prepareOnce} from "./statements.js";

type Meal={character:string,house:string,partyId:string,creditCents?:number,lines:{priceCents:number,course:string,delivered:boolean,refunded?:boolean}[]};
// A settled visit to someone else's restaurant grants one buff, independent
// of the number of guests. A weaker meal cannot refresh a stronger one.
export function rewardVisit(db:Database,v:Meal,now=Date.now()){
  const paid=v.lines.filter(line=>line.delivered && !line.refunded);
  if(!paid.some(line=>line.course==="main" && line.priceCents>0))return;
  if(db.prepare(`SELECT 1 FROM characters c JOIN characters a ON c.account_id=a.account_id
    WHERE c.id=? AND (a.id=(SELECT owner_character_id FROM restaurants WHERE id=?) OR EXISTS(
      SELECT 1 FROM employments WHERE character_id=a.id AND restaurant_id=? AND status='active'))`)
    .get(v.character,v.house,v.house))return;
  const total=paid.reduce((sum,l)=>sum+l.priceCents,0)-(v.creditCents??0);
  if(total<=0)return;
  // Verify the individual debit for every seat, including a party of one.
  const payment=db.prepare(`SELECT -SUM(amount_cents) AS paid FROM ledger_entries
    WHERE reference_id=? AND reference_type='party' AND character_id=?
      AND category IN ('meal-order','meal-refund') AND restaurant_id=?`).get(v.partyId,v.character,v.house);
  if(Number(payment?.paid)!==total)return;
  // Record the decision even when a stronger buff is active. An old check
  // cannot become eligible later when a different visit replaces the buff.
  if(!db.prepare("INSERT OR IGNORE INTO rewarded_visits(party,worker) VALUES(?,?)").run(v.partyId,v.character).changes)return;
  const percent=total>=4000?15:total>=2500?10:5;
  db.prepare(`INSERT INTO dining_rewards(worker,party,percent,until_ms) VALUES(?,?,?,?)
    ON CONFLICT(worker) DO UPDATE SET party=excluded.party,percent=excluded.percent,until_ms=excluded.until_ms
    WHERE party<>excluded.party AND (percent<=excluded.percent OR until_ms<=?)`).run(v.character,v.partyId,percent,now+3600000,now);
}

const active=prepareOnce("SELECT percent,until_ms AS until,remainder FROM dining_rewards WHERE worker=? AND until_ms>?");
export function diningBuff(db:Database,worker:string,now:number){
  const row=active(db).get(worker,now);
  return row?{percent:Number(row.percent),until:Number(row.until)}:null;
}
export function diningXp(db:Database,worker:string,base:number,now:number){
  const row=active(db).get(worker,now);
  if(!row || !Number.isSafeInteger(base) || base<=0)return 0;
  const units=Number(row.remainder)+base*Number(row.percent);
  db.prepare("UPDATE dining_rewards SET remainder=? WHERE worker=?").run(units%100,worker);
  return Math.floor(units/100);
}
