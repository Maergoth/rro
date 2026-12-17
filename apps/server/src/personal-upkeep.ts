import type {ContentRegistry} from "./content.js";
import {monthBounds} from "./proration.js";
import {vehicleTerms} from "./vehicle-terms.js";
import {styleCatalog} from "./style-shop.js";
import type {Database} from "./types.js";

type Line = {
  id:string, kind:"clothes"|"accessory"|"gear"|"vehicle",
  label:string, quantity:number, monthlyCents:number, paymentCents?:number, wearCents?:number
};

function terms(db:Database,reg:ContentRegistry,worker:string,source:string,id:string) {
  if (source==="style") return styleCatalog.find(item=>item.id===id);
  if (source==="gear") {
    const item=reg.roleEquipmentById.get(id);
    if(item?.monthlyCents && !item.restaurantOnly)
      return {kind:"gear" as const,label:item.name,monthlyCents:item.monthlyCents};
    return;
  }
  const car=vehicleTerms(db,reg,worker,id);
  if(car)return {kind:"vehicle" as const,...car};
}

// Without a period the shop shows the monthly rates for today's inventory.
// On a statement each purchase adds its remaining time in the month and
// each release subtracts it. Sum unit-milliseconds before rounding per SKU.
export function personalCosts(db:Database,reg:ContentRegistry,id:string,period?:number) {
  const items:Line[]=[];
  const bounds=period===undefined?null:monthBounds(period);
  const rows=bounds
    ? db.prepare(`SELECT source,item_id,
        SUM(CASE WHEN occurred_at<? OR delta>0 THEN delta ELSE 0 END) AS quantity,
        SUM(duration) AS held,
        SUM(CASE WHEN monthly_cents IS NULL THEN duration ELSE 0 END) AS active,
        SUM(COALESCE(monthly_cents,0)*duration) AS archived
        FROM (SELECT *,delta*(?-max(?,occurred_at)) AS duration
          FROM personal_ownership WHERE character_id=? AND occurred_at<?)
        GROUP BY source,item_id HAVING held>0`).all(bounds.start,bounds.end,bounds.start,id,bounds.end)
    : db.prepare(`SELECT source,item_id,SUM(delta) AS quantity
        FROM personal_ownership WHERE character_id=? GROUP BY source,item_id HAVING SUM(delta)>0`).all(id);
  for (const row of rows) {
    const key=String(row.item_id);
    const item=terms(db,reg,id,String(row.source),key);
    if(!item)continue;
    const quantity=Number(row.quantity);
    const monthlyCents=bounds?Math.round((item.monthlyCents*Number(row.active)+Number(row.archived))/
      (bounds.end-bounds.start)):item.monthlyCents*quantity;
    const line:Line={id:key,kind:item.kind,label:item.label,quantity,monthlyCents};
    if(item.kind==="vehicle"){
      const terms=db.prepare("SELECT damage,payment,balance,start_period FROM vehicle_contracts WHERE character_id=? AND sku=?").get(id,key);
      if(terms?.damage){
        line.wearCents=Math.round(monthlyCents*Number(terms.damage)/100);
        line.monthlyCents+=line.wearCents;
      }
      // A loan is a fixed installment, never a prorated fraction. Only
      // actual money received at settlement reduces the balance.
      if(terms?.balance&&(period===undefined||period>=Number(terms.start_period))){
        line.paymentCents=Math.min(Number(terms.payment),Number(terms.balance));
        line.monthlyCents+=line.paymentCents;
      }
    }
    items.push(line);
  }
  return {items,totalCents:items.reduce((sum,item)=>sum+item.monthlyCents,0)};
}

export function personalUpkeep(db:Database,reg:ContentRegistry,id:string) {
  const profile=db.prepare("SELECT generation,period FROM careers WHERE character_id=?").get(id)!;
  const receipt=db.prepare(`SELECT period,billed_cents,paid_cents,closing_cents,items_json FROM personal_statements
    WHERE character_id=? AND generation=? ORDER BY period DESC LIMIT 1`).get(id,profile.generation!);
  const rates=personalCosts(db,reg,id);
  const projected=personalCosts(db,reg,id,Number(profile.period));
  return {...rates,...(rates.items.length||projected.items.length?{projectedCents:projected.totalCents}:{}),
    period:profile.period,last:receipt ? {
    period:receipt.period,billedCents:receipt.billed_cents,paidCents:receipt.paid_cents,
    shortfallCents:Number(receipt.billed_cents)-Number(receipt.paid_cents),
    closingCents:receipt.closing_cents,items:JSON.parse(String(receipt.items_json)) as Line[],
  } : null};
}

// Inside the same transaction as the career period advance. Unpaid upkeep is
// recorded on that month's receipt and never becomes a lien against a house.
export function settlePersonal(db:Database,id:string,generation:number,period:number,
    wallet:number,bill:ReturnType<typeof personalCosts>) {
  const paid=Math.min(Math.max(0,wallet),bill.totalCents);
  const closing=wallet-paid;
  let available=paid;
  for(const line of bill.items){
    if(!line.paymentCents||available<=0)continue;
    const installment=Math.min(line.paymentCents,available);
    db.prepare("UPDATE vehicle_contracts SET balance=max(0,balance-?) WHERE character_id=? AND sku=?").run(installment,id,line.id);
    available-=installment;
  }
  db.prepare(`INSERT INTO personal_statements
    (character_id,generation,period,billed_cents,paid_cents,closing_cents,items_json)
    VALUES(?,?,?,?,?,?,?)`).run(id,generation,period,bill.totalCents,paid,closing,JSON.stringify(bill.items));
  if (paid) db.prepare("UPDATE characters SET cash_cents=? WHERE id=?").run(closing,id);
  return closing;
}
