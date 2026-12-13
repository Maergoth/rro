import type {ContentRegistry} from "./content.js";
import {vehicleMonthlyCents} from "./ratings.js";
import {styleCatalog} from "./style-shop.js";
import type {Database} from "./types.js";

type Line = {
  id:string, kind:"clothes"|"accessory"|"gear"|"vehicle",
  label:string, quantity:number, monthlyCents:number
};

// Ownership is the billable unit. Equipment slots, the carry grid, parking
// reservations and active deliveries never add a second copy of an item.
export function personalCosts(db:Database,reg:ContentRegistry,id:string) {
  const items:Line[]=[];
  for (const row of db.prepare("SELECT item_id FROM style_items WHERE character_id=? ORDER BY item_id").all(id)) {
    const item=styleCatalog.find(s=>s.id===row.item_id);
    if (item) items.push({id:item.id,kind:item.kind,label:item.label,quantity:1,monthlyCents:item.monthlyCents});
  }
  for (const row of db.prepare("SELECT item_id,quantity FROM character_inventory WHERE character_id=? ORDER BY item_id").all(id)) {
    const item=reg.roleEquipmentById.get(String(row.item_id));
    const quantity=Number(row.quantity);
    if (item?.monthlyCents) items.push({id:item.id,kind:"gear",label:item.name,quantity,monthlyCents:item.monthlyCents*quantity});
  }
  for (const row of db.prepare(`SELECT v.sku,t.monthly_cents,t.age_years FROM personal_vehicles v
      LEFT JOIN starting_car_offers o ON o.character_id=v.character_id AND o.sku=v.sku
      LEFT JOIN starting_car_terms t ON t.character_id=o.character_id
      WHERE v.character_id=? ORDER BY v.sku`).all(id)) {
    for (const model of reg.supplies) {
      if (model.bay!=="personal") continue;
      const variant=model.variants.find(v=>v.key===row.sku);
      if (!variant) continue;
      items.push({id:variant.key,kind:"vehicle",label:model.name+" · "+(row.age_years==null?variant.tier+" "+variant.style:
        row.age_years===0?"New":row.age_years+" yr"),
        quantity:1,monthlyCents:Number(row.monthly_cents??vehicleMonthlyCents(variant.priceCents))});
      break;
    }
  }
  return {items,totalCents:items.reduce((sum,item)=>sum+item.monthlyCents,0)};
}

export function personalUpkeep(db:Database,reg:ContentRegistry,id:string) {
  const profile=db.prepare("SELECT generation,period FROM careers WHERE character_id=?").get(id)!;
  const receipt=db.prepare(`SELECT period,billed_cents,paid_cents,closing_cents,items_json FROM personal_statements
    WHERE character_id=? AND generation=? ORDER BY period DESC LIMIT 1`).get(id,profile.generation!);
  return {...personalCosts(db,reg,id),period:profile.period,last:receipt ? {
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
  db.prepare(`INSERT INTO personal_statements
    (character_id,generation,period,billed_cents,paid_cents,closing_cents,items_json)
    VALUES(?,?,?,?,?,?,?)`).run(id,generation,period,bill.totalCents,paid,closing,JSON.stringify(bill.items));
  if (paid) db.prepare("UPDATE characters SET cash_cents=? WHERE id=?").run(closing,id);
  return closing;
}
