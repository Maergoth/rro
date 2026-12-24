import {randomUUID} from "node:crypto";
import {transaction} from "./database.js";
import {ApiError,type AuthenticatedAccount,type Database} from "./types.js";

export function installAccountExport(db:Database){
  db.exec(`
    CREATE TABLE IF NOT EXISTS moderation_events (
      account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
      action TEXT NOT NULL CHECK(action IN ('kick','ban','unban')),
      occurred_at INTEGER NOT NULL, public_reason TEXT
    );
    CREATE INDEX IF NOT EXISTS moderation_by_account ON moderation_events(account_id);
    INSERT INTO moderation_events(account_id,action,occurred_at,public_reason)
      SELECT account_id,'ban',banned_at,reason FROM account_bans b
      WHERE NOT EXISTS(SELECT 1 FROM moderation_events e WHERE e.account_id=b.account_id);
    CREATE TABLE IF NOT EXISTS account_exports (
      account_id TEXT PRIMARY KEY REFERENCES accounts(id) ON DELETE CASCADE,
      started_at INTEGER NOT NULL, session_id TEXT, cursor TEXT, section INTEGER, after_row INTEGER
    );
    CREATE INDEX IF NOT EXISTS export_by_customer ON ledger_entries(character_id) WHERE character_id IS NOT NULL;
    CREATE INDEX IF NOT EXISTS export_by_bidder ON world_shop_purchases(character_id);
  `);
}

export function recordModeration(db:Database,account:string,action:"kick"|"ban"|"unban",reason?:string){
  db.prepare("INSERT INTO moderation_events(account_id,action,occurred_at,public_reason) VALUES(?,?,?,?)")
    .run(account,action,Date.now(),action==="ban"?reason??null:null);
}

// Keep every projection explicit. Metadata, command payloads, login secrets,
// private notes, messages, visitor keys and other players' identifiers stay out.
const own="character_id IN (SELECT id FROM characters WHERE account_id=?)";
const sections=[
  ["characters","characters","id,name,created_at createdAt,retired_period retiredPeriod,level,xp,skill_points skillPoints,"+
    "reputation,active_role_id activeRoleId,home_region_id homeRegionId,outfit,primary_color primaryColor,"+
    "secondary_color secondaryColor,skin_tone skinTone,hair_style hairStyle,hair_color hairColor","account_id=?"],
  ["attributes","character_attributes","character_id characterId,attribute_id attributeId,value,potential"],
  ["roles","role_progress","character_id characterId,role_id roleId,level,xp,tasks_completed tasksCompleted,failures_recovered failuresRecovered"],
  ["trees","action_progress","character_id characterId,node,xp,spent"],
  ["starterSkills","skill_unlocks","character_id characterId,skill_id skillId,role_id roleId,ranks,unlocked_at unlockedAt"],
  ["skills","action_perks","character_id characterId,perk skillId,ranks"],
  ["employment","employments","character_id characterId,restaurant_id restaurantId,role_id roleId,status,hired_at hiredAt,quit_at quitAt"],
  ["inventory","character_inventory","character_id characterId,item_id itemId,quantity,acquired_at acquiredAt"],
  ["purchases","character_inventory_events","character_id characterId,item_id itemId,role_id roleId,"+
    "quantity_delta quantity,-cash_delta_cents priceCents,created_at purchasedAt",own+" AND action='purchase'"],
  ["wardrobe","style_items","character_id characterId,item_id itemId,price_cents priceCents,slot"],
  ["vehicles","personal_vehicles","character_id characterId,sku,selected,monthly_cents monthlyCents,paint_seed paintSeed"],
  ["energy","vehicle_energy","character_id characterId,sku,revision,meters"],
  ["health","character_vitals","character_id characterId,body physical,focus mental,changed,recovery_at recoveryAt,care_until careUntil"],
  ["snacks","station_snacks","character_id characterId,snack_id snackId,shift_id shiftId"],
  ["vehicleContracts","vehicle_contracts","character_id characterId,sku,edition,price priceCents,payment paymentCents,balance balanceCents"],
  ["homes","player_housing","character_id characterId,region_id regionId,listing_id listingId,tenure,price_cents priceCents,rent_cents rentCents"],
  ["homeLoans","home_loans","character_id characterId,principal principalCents,fee feeCents,payment paymentCents,remaining balanceCents"],
  ["households","households","character_id characterId,phone"],
  ["restaurants","restaurants","owner_character_id characterId,id,name,region_id regionId,status",
    "owner_character_id IN (SELECT id FROM characters WHERE account_id=?)"],
  ["housingReceipts","housing_receipts","character_id characterId,occurred_at occurredAt,description,amount_cents amountCents"],
  ["ownershipChanges","personal_ownership","character_id characterId,source,item_id itemId,occurred_at occurredAt,delta,monthly_cents monthlyCents"],
  ["auctionPurchases","world_shop_purchases","character_id characterId,day auction,purchased_at purchasedAt,"+
    "(SELECT item_id FROM world_shop_days WHERE day=r.day) itemId,"+
    "(SELECT bid FROM world_bids WHERE day=r.day AND account_id=r.account_id) priceCents"],
  ["furnitureMerit","furniture_merit","character_id characterId,hours,delivered"],
  ["furnitureBids","furniture_bids","character_id characterId,round auction,collection,bid bidCents,placed_at placedAt,result,"+
    "(SELECT item_id FROM furniture_lots WHERE round=r.round AND collection=r.collection) itemId"],
  ["transactions","ledger_entries","character_id characterId,restaurant_id restaurantId,category,amount_cents amountCents,created_at createdAt"],
  ["upkeep","personal_statements","character_id characterId,period,billed_cents billedCents,paid_cents paidCents,closing_cents closingCents"],
  ["moderation","moderation_events","action,occurred_at occurredAt,public_reason reason","account_id=?"],
] as const;

// Only the server advances the cursor. Each session can continue its own
// export once per page. Store the checkpoint, never a copy of the data.
const PAGE_ROWS=256,COOLDOWN=60_000,EXPIRY=15*60_000;
export function exportAccount(db:Database,account:AuthenticatedAccount,session:string,body:Record<string,unknown>){
  if(body.consent!==true || Object.keys(body).some(key=>key!=="consent" && key!=="cursor"))
    throw new ApiError(400,"Confirm the export for your signed-in account.");
  return transaction(db,()=>{
    const now=Date.now(),id=account.id;
    const prior=db.prepare("SELECT started_at,session_id,cursor,section,after_row FROM account_exports WHERE account_id=?").get(id);
    let started=now,index=0,after=0;
    if(body.cursor!==undefined){
      if(typeof body.cursor!=="string" || !body.cursor || prior?.cursor!==body.cursor || prior.session_id!==session ||
        Number(prior.started_at)+EXPIRY<=now)throw new ApiError(409,"This export has expired. Start a new copy.");
      started=Number(prior.started_at);
      index=Number(prior.section);
      after=Number(prior.after_row);
    }else if(prior && Number(prior.started_at)+COOLDOWN>now){
      const wait=Math.ceil((Number(prior.started_at)+COOLDOWN-now)/1000);
      throw new ApiError(429,`Please wait ${wait}s before requesting another export.`);
    }
    const profile=db.prepare(`SELECT a.id,a.username,a.email,a.created_at createdAt,w.cash_cents cashCents,
      w.broke_weeks weeksWithoutFunds FROM accounts a JOIN account_wallets w ON w.account_id=a.id WHERE a.id=?`).get(id);
    if(!profile)throw new ApiError(404,"Account unavailable.");
    const records:Record<string,unknown[]>={};
    let remaining=PAGE_ROWS;
    for(;index<sections.length;index++){
      const [name,table,fields,where=own]=sections[index]!;
      const rows=db.prepare(`SELECT r.rowid position,${fields} FROM ${table} r WHERE ${where}
        AND r.rowid>? ORDER BY r.rowid LIMIT ?`).all(id,after,remaining+1);
      const more=rows.length>remaining;
      if(more)rows.pop();
      records[name]=rows.map(({position,...entry})=>entry);
      if(more){
        after=Number(rows.at(-1)?.position??after);
        break;
      }
      after=0;
      remaining-=rows.length;
    }
    const cursor=index<sections.length?randomUUID():null;
    db.prepare(`INSERT OR REPLACE INTO account_exports(account_id,started_at,session_id,cursor,section,after_row)
      VALUES(?,?,?,?,?,?)`).run(id,started,cursor?session:null,cursor,cursor?index:null,cursor?after:null);
    return {format:"rro.account.v1",exportedAt:started,account:profile,records,cursor};
  });
}
