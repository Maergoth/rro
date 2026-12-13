import {dateLabel,midnight,worldDate} from "./calendar.js";
import type {ContentRegistry} from "./content.js";
import {transaction} from "./database.js";
import {getInventoryState,grantShiftLoot} from "./inventory-service.js";
import {assertOffClock} from "./style-shop.js";
import {editionPreview} from "./gear-stats.js";
import {ApiError,type AuthenticatedAccount,type Database,type RoleEquipmentDefinition} from "./types.js";

// Seven themes, each with three personal set pieces and one standalone
// orange. House equipment stays in the supply closet throughout the 28 days.
function featuredItem(reg:ContentRegistry,day:number) {
  const themes=new Map<string,RoleEquipmentDefinition[]>();
  for(const item of reg.content.roleEquipment.items){
    if(item.restaurantOnly || !item.edition)continue;
    const role=item.edition.roleId;
    if(!themes.has(role))themes.set(role,[]);
    themes.get(role)!.push(item);
  }
  const role=[...themes.keys()].sort()[day%themes.size];
  if(!role)return;
  const items=themes.get(role)!.sort((a,b)=>Number(a.rarity==="orange")-Number(b.rarity==="orange") || a.id.localeCompare(b.id));
  return items[day%items.length];
}

// Pin one quote per civil day across restarts and catalog reorderings.
// The purchase receipts are the stock counter and the account limit.
function offer(db:Database,reg:ContentRegistry,account:AuthenticatedAccount,day:number,serverTime:number) {
  const lookup=db.prepare(`SELECT d.*,
      (SELECT COUNT(*) FROM world_shop_purchases WHERE day=d.day) AS sold,
      EXISTS(SELECT 1 FROM world_shop_purchases WHERE day=d.day AND account_id=?) AS purchased,
      COALESCE((SELECT quantity FROM character_inventory WHERE character_id=? AND item_id=d.item_id),0) AS owned
    FROM world_shop_days d WHERE d.day=?`);
  let row=lookup.get(account.id,account.characterId,day);
  if(!row) {
    const item=featuredItem(reg,day);
    if(!item)return null;
    db.prepare(`INSERT INTO world_shop_days(day,item_id,price_cents,stock_limit)
      VALUES(?,?,?,?) ON CONFLICT(day) DO NOTHING`).run(day,item.id,item.priceCents,item.rarity==="orange"?3:10);
    row=lookup.get(account.id,account.characterId,day)!;
  }
  const item=reg.roleEquipmentById.get(String(row.item_id));
  if(!item?.lootOnly || item.restaurantOnly)return null;
  const limit=Number(row.stock_limit);
  return {id:"world-"+dateLabel(day)+"-"+item.id,item:editionPreview(db,reg,account.characterId)(item),roleId:item.edition!.roleId,
    priceCents:Number(row.price_cents),monthlyCents:item.monthlyCents??0,
    remaining:limit-Number(row.sold),limit,endsAt:midnight(day+1),serverTime,
    purchased:Boolean(row.purchased),ownedQuantity:Number(row.owned)};
}

export function worldShop(db:Database,reg:ContentRegistry,account:AuthenticatedAccount) {
  const now=Date.now();
  return offer(db,reg,account,worldDate(now).ordinal,now);
}

export function buyWorldItem(db:Database,reg:ContentRegistry,account:AuthenticatedAccount,body:Record<string,unknown>) {
  if(typeof body.id!=="string" || !body.id)throw new ApiError(400,"Choose today's world shop offer.");
  // BEGIN IMMEDIATE serializes the stock check, wallet debit and receipt.
  // Retrying the last purchase still succeeds once stock reaches zero.
  return transaction(db,()=>{
    assertOffClock(db,account.characterId);
    const now=Date.now(),day=worldDate(now).ordinal;
    const current=offer(db,reg,account,day,now);
    if(!current || current.id!==body.id)throw new ApiError(409,"That world shop offer has ended. Refresh the shop.");
    if(current.purchased) {
      const prior=db.prepare("SELECT character_id FROM world_shop_purchases WHERE day=? AND account_id=?").get(day,account.id);
      if(prior?.character_id!==account.characterId)throw new ApiError(409,"Another character on your account bought today's item.");
    } else {
      if(current.remaining<=0)throw new ApiError(409,"Today's world shop item sold out.");
      grantShiftLoot(db,reg,account,current.item.id,current.roleId,current.priceCents,"world");
      db.prepare("INSERT INTO world_shop_purchases(day,account_id,character_id,purchased_at) VALUES(?,?,?,?)")
        .run(day,account.id,account.characterId,now);
    }
    const inventory=getInventoryState(db,account);
    return {inventory,cashCents:inventory.cashCents,worldShop:offer(db,reg,account,day,now)};
  });
}
