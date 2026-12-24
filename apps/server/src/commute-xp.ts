import type {ContentRegistry} from "./content.js";
import type {Database} from "./types.js";
import {spend} from "./vitals.js";
import {characterHardship} from "./hardship.js";
import {commuteRate} from "./dealership.js";
import {startSnack} from "./vehicle-energy.js";

const HOUR = 60 * 60 * 1000;

// Only the employee's first clock-in counts. A role change, a garage switch
// or a reconnect can neither reroll the car nor reopen the time window.
export function startCommute(db: Database, reg: ContentRegistry, shift: string, worker: string, now: number) {
  const car=db.prepare("SELECT sku FROM personal_vehicles WHERE character_id=? AND selected=1").get(worker);
  let percent=0;
  if(car){
    for(const item of reg.supplies){
      if(item.bay!=="personal")continue;
      const variant=item.variants.find(v=>v.key===car.sku);
      if(!variant)continue;
      percent=commuteRate(db,worker,String(car.sku),Number(variant.stats.xpPercent??0));
      break;
    }
  }
  const clockIn=db.prepare(`INSERT INTO shift_commutes (shift_id,character_id,started_at,percent)
    VALUES(?,?,?,?) ON CONFLICT(shift_id,character_id) DO NOTHING`).run(shift,worker,now,percent);
  // A bike remains the fallback until the worker buys a car. The unique
  // commute record also prevents a second charge after reconnecting.
  if(clockIn.changes && !car)spend(db,shift,worker,now,15,0);
  if(clockIn.changes)startSnack(db,worker,shift);
  const row=db.prepare("SELECT started_at,percent FROM shift_commutes WHERE shift_id=? AND character_id=?").get(shift,worker)!;
  const until=Number(row.started_at)+HOUR;
  return row.percent && now<until && !characterHardship(db,worker).vehicleDisabled ? {percent:Number(row.percent),until} : null;
}

// Run inside the task settlement transaction. Track hundredths so ten small
// rewards and one equally valuable large reward earn the same bonus.
export function commuteBonus(db: Database, shift: string | undefined, worker: string, xp: number, now: number) {
  if(!shift)return 0;
  const row=db.prepare(`SELECT percent,remainder FROM shift_commutes
    WHERE shift_id=? AND character_id=? AND percent>0 AND started_at<=? AND started_at>?`)
    .get(shift,worker,now,now-HOUR);
  if(!row || characterHardship(db,worker).vehicleDisabled)return 0;
  const earned=Number(row.remainder)+xp*Number(row.percent);
  db.prepare("UPDATE shift_commutes SET remainder=? WHERE shift_id=? AND character_id=?")
    .run(earned%100,shift,worker);
  return Math.floor(earned/100);
}
