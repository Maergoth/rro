import {randomInt} from "node:crypto";
import type {ContentRegistry} from "./content.js";
import {newId,transaction} from "./database.js";
import {getInventoryState,grantShiftLoot} from "./inventory-service.js";
import {ApiError,type AuthenticatedAccount,type Database,type RoleEquipmentDefinition} from "./types.js";

const grades=[
  {rarity:"green",weight:55,discount:35},
  {rarity:"blue",weight:30,discount:25},
  {rarity:"purple",weight:12,discount:0},
  {rarity:"orange",weight:3,discount:0},
] as const;

// The first real step earns a roll for the duty performed, including cover.
// A drop, role swap or another clock-in cannot change that duty or roll twice.
export function earnShiftLoot(db:Database,shift:string,worker:string,role:string) {
  db.prepare(`INSERT INTO shift_loot(shift_id,character_id,role_id) VALUES(?,?,?)
    ON CONFLICT(shift_id,character_id) DO NOTHING`).run(shift,worker,role);
}

// Grades are drawn before individual items. A larger catalog must not make
// exclusives more common. Preserve the exclusive odds if a shop pool runs dry.
export function drawLoot(items:RoleEquipmentDefinition[],draw:(limit:number)=>number=randomInt) {
  const roll=draw(100);
  let cumulative=0;
  const preferred=grades.find(g=>roll<(cumulative+=g.weight))!;
  for(const grade of new Set([preferred,...grades])) {
    const pool=items.filter(item=>item.rarity===grade.rarity);
    if(!pool.length)continue;
    const item=pool[draw(pool.length)]!;
    return {item,priceCents:Math.max(1,Math.round(item.priceCents*(100-grade.discount)/100)),discountPercent:grade.discount};
  }
  return null;
}

// Runs in the same transaction as clock-out, closure or house retirement.
// Offline workers keep the same right to an offer as those viewing the recap.
export function rollShiftLoot(db:Database,reg:ContentRegistry,shift:string,onlyWorker?:string) {
  const earned=db.prepare(`SELECT character_id,role_id FROM shift_loot
    WHERE shift_id=? AND state='earned' AND (? IS NULL OR character_id=?)`).all(shift,onlyWorker??null,onlyWorker??null);
  for(const worker of earned){
    const id=String(worker.character_id),role=String(worker.role_id);
    const level=Number(db.prepare("SELECT level FROM role_progress WHERE character_id=? AND role_id=?").get(id,role)?.level??1);
    const owned=new Map(db.prepare("SELECT item_id,quantity FROM character_inventory WHERE character_id=?")
      .all(id).map(row=>[String(row.item_id),Number(row.quantity)]));
    const eligible=reg.content.roleEquipment.items.filter(item=>item.requiredRoleLevel<=level &&
      (owned.get(item.id)??0)<item.stackLimit);
    const matching=eligible.filter(item=>item.allowedRoleIds.includes(role));
    const offer=drawLoot(matching.length ? matching : eligible.filter(item=>item.requiredRoleLevel===1));
    if(!offer){
      db.prepare("UPDATE shift_loot SET state='expired' WHERE shift_id=? AND character_id=?").run(shift,id);
      continue;
    }
    const roleId=offer.item.allowedRoleIds.includes(role)?role:offer.item.allowedRoleIds[0]!;
    db.prepare("UPDATE shift_loot SET state='expired' WHERE character_id=? AND state='open'").run(id);
    db.prepare(`UPDATE shift_loot SET state='open',offer_id=?,item_id=?,role_id=?,price_cents=?,discount_percent=?
      WHERE shift_id=? AND character_id=? AND state='earned'`).run(newId("loot"),offer.item.id,roleId,
        offer.priceCents,offer.discountPercent,shift,id);
  }
}

export function pendingLoot(db:Database,reg:ContentRegistry,worker:string) {
  const offer=db.prepare("SELECT * FROM shift_loot WHERE character_id=? AND state='open'").get(worker);
  if(!offer)return null;
  const item=reg.roleEquipmentById.get(String(offer.item_id));
  if(!item)return null;
  return {id:offer.offer_id,shiftId:offer.shift_id,roleId:offer.role_id,item,
    priceCents:offer.price_cents,listPriceCents:item.priceCents,discountPercent:offer.discount_percent,
    monthlyCents:item.monthlyCents??0};
}

export function decideLoot(db:Database,reg:ContentRegistry,account:AuthenticatedAccount,body:Record<string,unknown>) {
  const {id,action}=body;
  if(typeof id!=="string" || !id || (action!=="buy" && action!=="pass"))
    throw new ApiError(400,"Choose Buy or Pass for the current offer.");
  return transaction(db,()=>{
    const row=db.prepare("SELECT * FROM shift_loot WHERE offer_id=? AND character_id=?").get(id,account.characterId);
    const state=action==="buy"?"bought":"passed";
    if(!row || (row.state!=="open" && row.state!==state))throw new ApiError(409,"That offer is no longer available.");
    if(row.state==="open"){
      if(action==="buy")
        grantShiftLoot(db,reg,account,String(row.item_id),String(row.role_id),Number(row.price_cents));
      db.prepare("UPDATE shift_loot SET state=? WHERE offer_id=?").run(state,id);
    }
    const inventory=getInventoryState(db,account);
    return {id,action,inventory,cashCents:inventory.cashCents};
  });
}
