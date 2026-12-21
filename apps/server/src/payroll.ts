import {transaction} from "./database.js";
import {creditShiftIncome} from "./housing.js";
import {ROLE_SLOT_COUNTS} from "./crew.js";
import {barSeats} from "./npc-venues.js";
import {houseBarWells} from "./bar-access.js";
import {apportion,paidBarSales} from "./pos-checks.js";
import type {ContentRegistry} from "./content.js";
import {ApiError,type Database} from "./types.js";

export const DEFAULT_RATES:Readonly<Record<string,number>>=Object.freeze({
  "host-busser":3000,server:1500,cook:3400,dishwasher:3400,manager:3800,chef:4000,bartender:3200
});
export const MIN_RATE_CENTS=1000;
export const MAX_RATE_CENTS=7500;
export const DEFAULT_BAR_SHARE_BP=500;
export function hourlyPay(rateCents:number,elapsedMs:number) {
  return Math.round(rateCents*Math.max(0,elapsedMs)/3_600_000);
}

export function staffedHour(rates:Readonly<Record<string,number>>=DEFAULT_RATES,wells=0){
  return Object.entries(ROLE_SLOT_COUNTS).reduce((sum,[role,count])=>sum+count*rates[role]!,0)
    +wells*(rates.bartender??DEFAULT_RATES.bartender!);
}

export function restaurantRates(db:Database,restaurant:string) {
  const rates={...DEFAULT_RATES};
  for(const row of db.prepare("SELECT role_id,cents FROM restaurant_wages WHERE restaurant_id=?").all(restaurant))
    rates[String(row.role_id)]=Number(row.cents);
  return rates;
}

export function wageSettings(db:Database,restaurant:string,worker:string,reg?:ContentRegistry) {
  const row=db.prepare(`SELECT owner_character_id,is_npc,
    (SELECT share_bp FROM restaurant_bar_pay WHERE restaurant_id=r.id) AS bar_share,EXISTS(
    SELECT 1 FROM service_shifts WHERE restaurant_id=r.id AND state IN ('crew-call','open','closing')
  ) locked FROM restaurants r WHERE id=? AND status='active'`).get(restaurant);
  if(!row)throw new ApiError(404,"Restaurant not found.");
  const wells=reg && !row.is_npc?houseBarWells(db,reg,restaurant).length:barSeats(db,restaurant);
  return {rates:restaurantRates(db,restaurant),barWells:wells,canEdit:!row.is_npc && row.owner_character_id===worker,
    barShareBp:Number(row.bar_share??DEFAULT_BAR_SHARE_BP),
    minCents:MIN_RATE_CENTS,maxCents:MAX_RATE_CENTS,locked:!!row.locked};
}

export function setWages(db:Database,restaurant:string,worker:string,body:Record<string,unknown>,reg?:ContentRegistry) {
  return transaction(db,()=>{
    const settings=wageSettings(db,restaurant,worker,reg);
    if(!settings.canEdit)throw new ApiError(403,"Only the restaurant owner can change payroll.");
    if(settings.locked)throw new ApiError(409,"The shift has started. Change wages after closing.");
    const share=body.barShareBp,rates=body.rates===undefined && share!==undefined?{}:body.rates;
    if(!rates || typeof rates!=="object" || Array.isArray(rates) || (!Object.keys(rates).length && share===undefined))
      throw new ApiError(400,"Choose at least one hourly rate.");
    if(share!==undefined){
      if(typeof share!=="number" || !Number.isInteger(share) || share<0 || share>10000)
        throw new ApiError(400,"Choose a bar share between 0% and 100% with up to two decimals.");
      db.prepare(`INSERT INTO restaurant_bar_pay(restaurant_id,share_bp) VALUES (?,?)
        ON CONFLICT(restaurant_id) DO UPDATE SET share_bp=excluded.share_bp`).run(restaurant,share);
    }
    const save=db.prepare(`INSERT INTO restaurant_wages(restaurant_id,role_id,cents) VALUES (?,?,?)
      ON CONFLICT(restaurant_id,role_id) DO UPDATE SET cents=excluded.cents`);
    for(const [role,cents] of Object.entries(rates)) {
      if(!Object.hasOwn(DEFAULT_RATES,role))throw new ApiError(400,"Choose a shift role.");
      if(!Number.isInteger(cents) || cents<MIN_RATE_CENTS || cents>MAX_RATE_CENTS)
        throw new ApiError(400,"Choose an hourly wage from $10 to $75 in whole cents.");
      save.run(restaurant,role,cents);
    }
    return wageSettings(db,restaurant,worker,reg);
  });
}

type PaidDuty={roleId:string,hourlyCents:number,workedMs:number};

// This is a house payroll expense, separate from gratuities. Use the
// bartender who made the final glass, even if their duty has since changed.
export function payBarCommission(db:Database,party:string){
  const row=db.prepare(`SELECT p.service_shift_id AS shift,b.share_bp FROM parties p
    JOIN service_shifts s ON s.id=p.service_shift_id
    LEFT JOIN restaurant_bar_pay b ON b.restaurant_id=s.restaurant_id
    WHERE p.id=? AND p.state='departed' AND p.departed_at IS NOT NULL AND s.service_mode<>'training'
      AND (EXISTS(SELECT 1 FROM bar_glasses WHERE party_id=p.id AND bartender=1 AND status='served')
        OR EXISTS(SELECT 1 FROM pos_line_moves WHERE billed=p.id))
      AND NOT EXISTS(SELECT 1 FROM bar_commissions WHERE party_id=p.id)`).get(party);
  if(!row)return;
  const bp=Number(row.share_bp??DEFAULT_BAR_SHARE_BP);
  const sales=paidBarSales(db,party);
  if(!sales.length)return;
  const total=sales.reduce((sum,s)=>sum+s.sales,0);
  const shares=apportion(Math.round(total*bp/10000),sales.map(s=>s.sales));
  transaction(db,()=>{
    const record=db.prepare(`INSERT INTO bar_commissions(party_id,shift_id,mixer,sales_cents,share_bp,amount_cents,paid_at)
      VALUES(?,?,?,?,?,?,?) ON CONFLICT(party_id,mixer) DO NOTHING`);
    const active=db.prepare(`SELECT 1 FROM shift_presences WHERE service_shift_id=? AND character_id=?
      AND kind='employee' AND left_at IS NULL`);
    for(const [i,{worker,sales:cents}] of sales.entries()){
      const npc=worker.startsWith("npc/");
      const pending=!npc && !!active.get(row.shift!,worker);
      const changed=record.run(party,row.shift!,worker,cents,bp,shares[i]!,pending?null:Date.now()).changes;
      if(changed && !npc && !pending)creditShiftIncome(db,worker,shares[i]!);
    }
  });
}

// Accrue integer cent-milliseconds. Changing duty closes one interval, but
// does not cash out. Carry the rounding remainder across rejoins.
export function recordTime(db:Database,p:any,at:number,leaving:boolean) {
  const shift=String(p.service_shift_id),worker=String(p.character_id);
  const slot=db.prepare(`SELECT d.role_id,d.hourly_cents,s.closes_at,s.service_mode FROM duty_slots d
    JOIN service_shifts s ON s.id=d.service_shift_id WHERE d.id=? AND s.id=?`).get(p.duty_slot_id,shift);
  const rate=Number(slot?.hourly_cents??0),end=Number(slot?.closes_at??at);
  const regular=Math.max(0,Math.min(end,at)-Number(p.joined_at));
  const closing=slot?.service_mode==="training"?0:Math.max(0,at-Math.max(end,Number(p.joined_at)));
  const ms=regular+closing;
  if(regular>0 && slot?.service_mode==="open")
    db.prepare("INSERT OR IGNORE INTO staff_intervals(shift,worker,start_ms,end_ms) VALUES(?,?,?,?)")
      .run(shift,worker,Number(p.joined_at),Number(p.joined_at)+regular);
  db.prepare(`INSERT INTO shift_work(shift_id,character_id,worked_ms,pending_ms,regular_units,closing_units)
    VALUES(?,?,?,?,?,?) ON CONFLICT(shift_id,character_id) DO UPDATE SET
    worked_ms=worked_ms+excluded.worked_ms,pending_ms=pending_ms+excluded.pending_ms,
    regular_units=regular_units+excluded.regular_units,closing_units=closing_units+excluded.closing_units`)
    .run(shift,worker,ms,ms,regular*rate,closing*rate);
  const work=db.prepare("SELECT * FROM shift_work WHERE shift_id=? AND character_id=?").get(shift,worker)!;
  // Receipt detail only. Group repeats of the same locked rate without
  // rounding each interval or consulting the owner's current price list.
  const rates:PaidDuty[]=JSON.parse(String(work.pending_rates_json??"[]"));
  if(slot && (ms>0 || (leaving && !rates.length && !work.pending_ms))){
    const roleId=String(slot.role_id);
    const row=rates.find(r=>r.roleId===roleId && r.hourlyCents===rate);
    if(row)row.workedMs+=ms;
    else rates.push({roleId,hourlyCents:rate,workedMs:ms});
  }
  if(!leaving){
    db.prepare("UPDATE shift_work SET pending_rates_json=? WHERE shift_id=? AND character_id=?")
      .run(JSON.stringify(rates),shift,worker);
    return;
  }
  const gross=hourlyPay(1,Number(work.regular_units)+Number(work.closing_units));
  const wagesCents=gross-Number(work.wage_cents),tipCents=Number(work.pending_tips);
  const commission=db.prepare(`SELECT SUM(sales_cents) sales,SUM(amount_cents) amount,MAX(share_bp) bp
    FROM bar_commissions WHERE shift_id=? AND mixer=? AND paid_at IS NULL`).get(shift,worker)!;
  const barCommissionCents=Number(commission.amount??0);
  if(commission.sales)db.prepare("UPDATE bar_commissions SET paid_at=? WHERE shift_id=? AND mixer=? AND paid_at IS NULL")
    .run(at,shift,worker);
  const familyContributionCents=creditShiftIncome(db,worker,wagesCents+tipCents+barCommissionCents);
  const balanceCents=Number(db.prepare("SELECT cash_cents FROM characters WHERE id=?").get(worker)!.cash_cents);
  const receipt={workedMs:Number(work.pending_ms),wagesCents,tipCents,rates,balanceCents,
    ...(commission.sales?{barSalesCents:Number(commission.sales),barShareBp:Number(commission.bp),barCommissionCents}:{}),
    ...(familyContributionCents?{familyContributionCents}:{})};
  db.prepare(`UPDATE shift_work SET wage_cents=?,pending_tips=0,pending_ms=0,pending_rates_json=NULL,last_pay_json=?
    WHERE shift_id=? AND character_id=?`).run(gross,JSON.stringify(receipt),shift,worker);
  return receipt;
}

export function lastPay(db:Database,shift:string,worker:string) {
  const row=db.prepare("SELECT last_pay_json FROM shift_work WHERE shift_id=? AND character_id=?").get(shift,worker);
  return row?.last_pay_json?JSON.parse(String(row.last_pay_json)):null;
}

// Include open intervals in forecasts without writing to wallets. Only the
// uncovered part of a staffed slot needs an NPC during regular service.
export function shiftPayroll(db:Database,shift:string,now:number) {
  const slots=db.prepare(`SELECT d.hourly_cents,p.character_id,p.joined_at,s.opened_at,s.closes_at,s.service_mode
    FROM duty_slots d JOIN service_shifts s ON s.id=d.service_shift_id
    LEFT JOIN shift_presences p ON p.duty_slot_id=d.id AND p.service_shift_id=s.id
      AND p.kind='employee' AND p.left_at IS NULL WHERE d.service_shift_id=?`).all(shift);
  const work=new Map<string,{regular:number,closing:number}>();
  for(const row of db.prepare("SELECT character_id,regular_units,closing_units FROM shift_work WHERE shift_id=?").all(shift))
    work.set(String(row.character_id),{regular:Number(row.regular_units),closing:Number(row.closing_units)});
  let capacity=0,activeRate=0,wages=0,labor=0;
  for(const slot of slots){
    const rate=Number(slot.hourly_cents),end=Number(slot.closes_at),until=Math.min(now,end);
    capacity+=rate*Math.max(0,until-Number(slot.opened_at));
    if(!slot.character_id)continue;
    const worker=String(slot.character_id),start=Number(slot.joined_at);
    const entry=work.get(worker)??{regular:0,closing:0};
    entry.regular+=rate*Math.max(0,until-start);
    if(slot.service_mode!=="training")entry.closing+=rate*Math.max(0,now-Math.max(end,start));
    work.set(worker,entry);
    activeRate+=rate;
  }
  for(const {regular,closing} of work.values()){
    capacity-=regular;
    const base=hourlyPay(1,regular);
    wages+=base;
    labor+=hourlyPay(1,regular+closing)-base;
  }
  const commissions=db.prepare(`SELECT SUM(amount_cents) FILTER (WHERE mixer NOT LIKE 'npc/%') humans,
    SUM(amount_cents) FILTER (WHERE mixer LIKE 'npc/%') npcs FROM bar_commissions WHERE shift_id=?`).get(shift)!;
  return {wages,labor,activeRate,npc:hourlyPay(1,capacity),
    bar:Number(commissions.humans??0),npcBar:Number(commissions.npcs??0)};
}
