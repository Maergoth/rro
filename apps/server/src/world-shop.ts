import {auctionWindow} from "./calendar.js";
import {furnitureOffers,settleFurniture} from "./furniture-auction.js";
import type {ContentRegistry} from "./content.js";
import {AUCTION_COPIES,transaction} from "./database.js";
import {grantShiftLoot,MAX_LOOT_QUANTITY} from "./inventory-service.js";
import {characterLevel} from "./mastery.js";
import {assertOffClock} from "./style-shop.js";
import {editionPreview} from "./gear-stats.js";
import {ApiError,type AuthenticatedAccount,type Database} from "./types.js";

const RESERVE_MULTIPLIER=10;
const LEVEL_REQUIRED=2;

// One purple item per round across all regions. Cycle through all seven sets
// before the next slot. Orange rewards stay exclusive to shifts.
function featuredItem(reg:ContentRegistry,round:number) {
  const eligible=reg.content.roleEquipment.items.filter(i=>i.edition && i.rarity==="purple" && i.lootOnly && !i.restaurantOnly);
  eligible.sort((a,b)=>a.edition!.slotLabel.localeCompare(b.edition!.slotLabel)||a.id.localeCompare(b.id));
  return eligible[round%eligible.length];
}

// Sealed pay-as-bid auction. No holds or speculative wallet credits. Visit
// each eligible account once, skip unfunded bids, never re-award after a
// restart. A career reset disqualifies a bid from its earlier generation.
export function settleAuctions(db:Database,reg:ContentRegistry,now=Date.now()) {
  const {round}=auctionWindow(now);
  settleEquipment(db,reg,round,now);
  settleFurniture(db,round,now);
}
function settleEquipment(db:Database,reg:ContentRegistry,round:number,now:number){
  if(!db.prepare("SELECT 1 FROM world_bids WHERE day<? AND result='pending' LIMIT 1").get(round))return;
  transaction(db,()=>{
    const auctions=db.prepare(`SELECT * FROM world_shop_days WHERE day IN
      (SELECT day FROM world_bids WHERE day<? AND result='pending') ORDER BY day`).all(round);
    const finish=db.prepare("UPDATE world_bids SET result=? WHERE day=? AND account_id=? AND result='pending'");
    for(const sale of auctions){
      const day=Number(sale.day);
      const item=reg.roleEquipmentById.get(String(sale.item_id));
      let slots=Number(sale.stock_limit)-Number(db.prepare("SELECT COUNT(*) n FROM world_shop_purchases WHERE day=?").get(day)!.n);
      const bids=db.prepare(`SELECT b.*,c.name,c.cash_cents,a.username,k.generation current_generation,
          COALESCE(i.quantity,0) quantity FROM world_bids b
        JOIN accounts a ON a.id=b.account_id JOIN characters c ON c.id=b.character_id AND c.account_id=b.account_id
        JOIN careers k ON k.character_id=c.id LEFT JOIN character_inventory i ON i.character_id=c.id AND i.item_id=?
        WHERE b.day=? AND b.result='pending' ORDER BY b.bid DESC,b.placed_at,b.rowid`).all(sale.item_id!,day);
      for(const b of bids){
        let result="outbid";
        if(slots>0){
          if(!item?.edition || item.rarity!=="purple" || item.restaurantOnly || b.current_generation!==b.generation ||
             Number(b.quantity)>=MAX_LOOT_QUANTITY || Number(b.bid)<item.priceCents)result="unavailable";
          else if(Number(b.cash_cents)<Number(b.bid))result="unfunded";
          else{
            const account={id:String(b.account_id),characterId:String(b.character_id),username:String(b.username),displayName:String(b.name)};
            grantShiftLoot(db,reg,account,item.id,item.edition.roleId,Number(b.bid),"world");
            db.prepare("INSERT INTO world_shop_purchases(day,account_id,character_id,purchased_at) VALUES(?,?,?,?)")
              .run(day,account.id,account.characterId,now);
            result="won";
            slots--;
          }
        }
        finish.run(result,day,b.account_id!);
      }
    }
  });
}

function offer(db:Database,reg:ContentRegistry,account:AuthenticatedAccount,now:number) {
  const {round,endsAt}=auctionWindow(now);
  const read=db.prepare("SELECT * FROM world_shop_days WHERE day=?");
  let row=read.get(round);
  if(!row){
    const item=featuredItem(reg,round);
    if(!item)return null;
    db.prepare("INSERT OR IGNORE INTO world_shop_days(day,item_id,price_cents,stock_limit) VALUES(?,?,?,?)")
      .run(round,item.id,item.priceCents*RESERVE_MULTIPLIER,AUCTION_COPIES);
    row=read.get(round)!;
  }
  const item=reg.roleEquipmentById.get(String(row.item_id));
  // Preserve historical receipts. A pre-upgrade orange direct sale rolls
  // off at the next round instead of replacing the item on a prior buyer's bill.
  if(!item?.edition || item.rarity!=="purple" || !item.lootOnly || item.restaurantOnly)return null;
  const stats=db.prepare(`SELECT
    (SELECT COUNT(*) FROM world_bids WHERE day=?) bidders,
    (SELECT COUNT(*) FROM world_shop_purchases WHERE day=?) sold,
    EXISTS(SELECT 1 FROM world_shop_purchases WHERE day=? AND account_id=?) purchased,
    COALESCE((SELECT quantity FROM character_inventory WHERE character_id=? AND item_id=?),0) owned,
    (SELECT cash_cents FROM characters WHERE id=?) cash`).get(round,round,round,account.id,account.characterId,item.id,account.characterId)!;
  const own=db.prepare("SELECT bid,character_id FROM world_bids WHERE day=? AND account_id=?").get(round,account.id);
  const last=db.prepare(`SELECT d.item_id,b.result,b.bid,c.name FROM world_bids b JOIN world_shop_days d ON d.day=b.day
    JOIN characters c ON c.id=b.character_id WHERE b.account_id=? AND b.day<? AND b.result!='pending'
    ORDER BY b.day DESC LIMIT 1`).get(account.id,round);
  const eligibility={levelRequired:LEVEL_REQUIRED,level:characterLevel(db,account.characterId),cashCents:Number(stats.cash)};
  return {id:"auction-"+round+"-"+item.id,item:editionPreview(db,reg,account.characterId)(item),roleId:item.edition.roleId,
    ...eligibility,furniture:furnitureOffers(db,account,{round,endsAt},now).map(lot=>({...lot,...eligibility})),
    priceCents:Math.max(Number(row.price_cents),item.priceCents*RESERVE_MULTIPLIER),monthlyCents:item.monthlyCents??0,
    limit:Math.max(0,Number(row.stock_limit)-Number(stats.sold)),endsAt,serverTime:now,
    bidders:Number(stats.bidders),bidCents:Number(own?.bid??0),otherCharacter:!!own && own.character_id!==account.characterId,
    purchased:Boolean(stats.purchased),ownedQuantity:Number(stats.owned),
    last:last?{item:reg.roleEquipmentById.get(String(last.item_id))?.name,character:last.name,result:last.result,paidCents:last.result==="won"?last.bid:0}:null};
}

export function worldShop(db:Database,reg:ContentRegistry,account:AuthenticatedAccount) {
  const now=Date.now();
  settleAuctions(db,reg,now);
  return offer(db,reg,account,now);
}

export function bidWorldItem(db:Database,reg:ContentRegistry,account:AuthenticatedAccount,body:Record<string,unknown>) {
  const now=Date.now();
  settleAuctions(db,reg,now);
  return transaction(db,()=>{
    assertOffClock(db,account.characterId);
    const board=offer(db,reg,account,now);
    const current=board?.id===body.id?board:board?.furniture.find(lot=>lot.id===body.id);
    if(!current)throw new ApiError(409,"This auction has closed. Refresh the shop.");
    if(current.level<current.levelRequired)throw new ApiError(403,"Reach level 2 to bid in the world auction.");
    if(current.purchased || current.otherCharacter)throw new ApiError(409,"Another character on your account already entered.");
    if("storageFree" in current && current.storageFree<=0)throw new ApiError(409,"Free a space in home storage before bidding.");
    if(!current.limit || current.ownedQuantity>=MAX_LOOT_QUANTITY)throw new ApiError(409,"No available copy or inventory space.");
    const bid=body.bidCents;
    if(typeof bid!=="number" || !Number.isSafeInteger(bid) || bid<current.priceCents || bid%100!==0)
      throw new ApiError(400,"Enter a whole-dollar bid at or above the minimum.");
    if(bid===current.bidCents)return board;
    if(bid<current.bidCents)throw new ApiError(409,"You can only raise your bid.");
    if(bid>current.cashCents)throw new ApiError(409,"Your wallet cannot cover that bid.");
    // The rowid breaks ties within a millisecond. Replace only on a raise
    // so a network retry cannot lose the original place in line.
    if("storageFree" in current){
      db.prepare(`INSERT OR REPLACE INTO furniture_bids(round,collection,account_id,character_id,generation,bid,placed_at)
        SELECT ?,?,?,?,generation,?,? FROM careers WHERE character_id=?`)
        .run(auctionWindow(now).round,current.lotId,account.id,account.characterId,bid,now,account.characterId);
    }else db.prepare(`INSERT OR REPLACE INTO world_bids(day,account_id,character_id,generation,bid,placed_at)
      SELECT ?,?,?,generation,?,? FROM careers WHERE character_id=?`)
      .run(auctionWindow(now).round,account.id,account.characterId,bid,now,account.characterId);
    return offer(db,reg,account,now);
  });
}
