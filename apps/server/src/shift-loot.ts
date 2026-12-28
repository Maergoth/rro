import {prepareOnce} from "./statements.js";
import {randomInt} from "node:crypto";
import type {ContentRegistry} from "./content.js";
import {newId,transaction} from "./database.js";
import {getInventoryState,grantShiftLoot,MAX_LOOT_QUANTITY} from "./inventory-service.js";
import {serverTips} from "./server-tips.js";
import {creditFurniture} from "./housing.js";
import {editionPreview} from "./gear-stats.js";
import {ApiError,type AuthenticatedAccount,type Database,type RoleEquipmentDefinition} from "./types.js";

const HOUR=3600000;
const TIP_CENTS_PER_POINT=100;
const discounts={green:35,blue:25,purple:0,orange:0};

// Hour zero is the guaranteed shop discount. Preserve the first duty worked
// for the item pool even when a player later switches seats or covers a table.
const hiringGrade=prepareOnce(`INSERT INTO hiring_scores(character_id,role_id,scored_at,points,samples)
  VALUES(?,?,?,?,1) ON CONFLICT(character_id,scored_at,role_id)
  DO UPDATE SET points=points+excluded.points,samples=samples+1`);
const oldGrades=prepareOnce("DELETE FROM hiring_scores WHERE character_id=? AND scored_at<?");
export const HIRING_WINDOW=30*86400000;
export function earnShiftLoot(db:Database,shift:string,worker:string,role:string,duty=role,score=0,automatic=false,scoredAt:number|null=Date.now()) {
  if(!automatic)db.prepare(`INSERT INTO shift_loot(shift_id,character_id,role_id) VALUES(?,?,?)
    ON CONFLICT(shift_id,character_id,hour) DO NOTHING`).run(shift,worker,role);
  db.prepare(`INSERT INTO shift_work(shift_id,character_id,step_count,points,server_steps,hands_on) VALUES(?,?,1,?,?,?)
    ON CONFLICT(shift_id,character_id) DO UPDATE SET step_count=step_count+1,points=points+excluded.points,
      hands_on=hands_on+excluded.hands_on,server_steps=server_steps+excluded.server_steps`)
    .run(shift,worker,score,Number(duty==="server"),Number(!automatic));
  // Match the action-weighted shift report, including failed actions. Cover
  // work demonstrates aptitude for the ticket's job, even after switching duty.
  if(scoredAt!=null){
    oldGrades(db).run(worker,scoredAt-HIRING_WINDOW);
    hiringGrade(db).run(worker,role,scoredAt,score);
  }
}

export function gradeChances(value:number) {
  const score=Math.max(0,Math.min(100,Math.floor(value)));
  const purpleChance=Math.max(0,score-85),orangeChance=Math.max(0,score-95);
  return {score,purpleChance,orangeChance,blueChance:100-purpleChance-orangeChance,greenChance:0};
}

const rewardRead=prepareOnce(`SELECT w.*,s.closes_at,p.role_id,d.hourly_cents,
    CASE WHEN p.kind='employee' AND p.left_at IS NULL THEN MAX(0,?-p.joined_at) ELSE 0 END active_ms
    FROM service_shifts s LEFT JOIN shift_work w ON w.shift_id=s.id AND w.character_id=?
    LEFT JOIN shift_presences p ON p.service_shift_id=s.id AND p.character_id=?
    LEFT JOIN duty_slots d ON d.id=p.duty_slot_id WHERE s.id=?`);

// Only employee intervals count. Completed intervals accrue in clockOut.
// Credit the final minute for joining a crew as the owner opens the doors.
export function rewardProgress(db:Database,shift:string,worker:string,at=Date.now()) {
  const row=rewardRead(db).get(at,worker,worker,shift);
  const elapsed=Number(row?.worked_ms??0)+Number(row?.active_ms??0);
  const grace=at>=Number(row?.closes_at)?60000:0;
  const hours=Math.floor((elapsed+grace)/HOUR);
  const {tables,tipCents}=serverTips(db,shift,worker);
  const steps=Number(row?.step_count??0);
  const serving=steps ? Number(row?.server_steps)*2>=steps : row?.role_id==="server";
  const quality=steps ? Math.floor(Number(row?.points)/steps) : 0;
  // Do not extrapolate a strong opening minute. After an hour, use the
  // exact time on the clock so crossing an hour never halves the score.
  // Grace grants eligibility only. The wallet always keeps the full tip.
  const scoredTipCents=Math.floor(tipCents*HOUR/Math.max(HOUR,elapsed));
  const wagesCents=Math.round((Number(row?.regular_units??0)+Number(row?.closing_units??0)+
    Number(row?.active_ms??0)*Number(row?.hourly_cents??0))/HOUR);
  return {hours,tables,tipCents,wagesCents,quality,basis:serving?"tips":"quality",
    ...(serving?{scoredTipCents}:{}),
    ...gradeChances(serving?scoredTipCents/TIP_CENTS_PER_POINT:quality)};
}

// One disjoint 0..99 roll preserves the exact advertised chance of each
// grade. The separate discount always comes from the regular shop catalog.
export function drawLoot(items:RoleEquipmentDefinition[],score:number|null,draw:(limit:number)=>number=randomInt) {
  items=items.filter(item=>!item.restaurantOnly);
  let pool=items.filter(item=>!item.lootOnly);
  if(score!==null){
    const {orangeChance,purpleChance}=gradeChances(score);
    const roll=draw(100);
    const grade=roll<orangeChance?"orange":roll<orangeChance+purpleChance?"purple":"blue";
    pool=items.filter(item=>item.rarity===grade);
    if(!pool.length)pool=items.filter(item=>item.rarity==="blue");
  }
  if(!pool.length)return null;
  const item=pool[draw(pool.length)]!,discountPercent=discounts[item.rarity];
  return {item,priceCents:Math.max(1,Math.round(item.priceCents*(100-discountPercent)/100)),discountPercent};
}

// Called within clock-out, closure or house retirement. Rejoins can unlock
// further hours but cannot replace an earlier roll, even after Buy or Pass.
export function rollShiftLoot(db:Database,reg:ContentRegistry,shift:string,onlyWorker?:string,at=Date.now()) {
  const earned=db.prepare(`SELECT character_id,role_id,state FROM shift_loot
    WHERE shift_id=? AND hour=0 AND state<>'expired' AND (? IS NULL OR character_id=?)`).all(shift,onlyWorker??null,onlyWorker??null);
  for(const worker of earned){
    const id=String(worker.character_id),role=String(worker.role_id);
    const progress=rewardProgress(db,shift,id,at);
    // Furniture is earned separately, even when every equipment stack is full.
    if(progress.hours && progress.quality>=80)creditFurniture(db,id,shift,progress.hours,at);
    const next=worker.state==="earned"?0:1+Number(db.prepare(
      "SELECT MAX(hour) n FROM shift_loot WHERE shift_id=? AND character_id=?").get(shift,id)!.n);
    if(next>progress.hours)continue;
    const level=Number(db.prepare("SELECT level FROM role_progress WHERE character_id=? AND role_id=?").get(id,role)?.level??1);
    const full=new Set(db.prepare("SELECT item_id FROM character_inventory WHERE character_id=? AND quantity>=?")
      .all(id,MAX_LOOT_QUANTITY).map(row=>row.item_id));
    const available=reg.content.roleEquipment.items.filter(item=>!item.restaurantOnly && !full.has(item.id));
    const eligible=available.filter(item=>item.requiredRoleLevel<=level && item.allowedRoleIds.includes(role));
    // Let players pursue one set by working its duty. If every piece of a
    // rarity is at the spare cap, the grade can still pay out another theme.
    const pool=eligible.filter(item=>!item.edition || item.edition.roleId===role);
    for(const rarity of ["purple","orange"]){
      if(!pool.some(item=>item.rarity===rarity))pool.push(...eligible.filter(item=>item.rarity===rarity));
    }
    // A completely full stack of every blue item in this duty should
    // still leave the worker a usable blue option in another duty.
    if(!pool.some(item=>item.rarity==="blue"))
      pool.push(...available.filter(item=>item.rarity==="blue" && item.requiredRoleLevel===1));
    for(let hour=next;hour<=progress.hours;hour++){
      const offer=drawLoot(pool,hour?progress.score:null);
      if(!offer)continue;
      const selectedRole=offer.item.allowedRoleIds.includes(role)?role:offer.item.allowedRoleIds[0]!;
      db.prepare("UPDATE shift_loot SET state='expired' WHERE character_id=? AND shift_id<>? AND state='open'").run(id,shift);
      db.prepare(`INSERT INTO shift_loot(shift_id,character_id,hour,role_id,offer_id,item_id,price_cents,discount_percent,details_json,state)
        VALUES(?,?,?,?,?,?,?,?,?,'open') ON CONFLICT(shift_id,character_id,hour) DO UPDATE SET
        state='open',offer_id=excluded.offer_id,item_id=excluded.item_id,price_cents=excluded.price_cents,
        discount_percent=excluded.discount_percent,details_json=excluded.details_json WHERE shift_loot.state='earned'`)
        .run(shift,id,hour,selectedRole,newId("loot"),offer.item.id,offer.priceCents,offer.discountPercent,JSON.stringify(progress));
    }
  }
}

export function lootOffers(db:Database,reg:ContentRegistry,worker:string) {
  const rows=db.prepare(`SELECT l.*,COALESCE(i.quantity,0) owned FROM shift_loot l LEFT JOIN character_inventory i
    ON i.character_id=l.character_id AND l.item_id=i.item_id WHERE l.character_id=? AND l.state='open' ORDER BY l.hour`).all(worker);
  if(!rows.length)return [];
  const preview=editionPreview(db,reg,worker);
  return rows.flatMap(row=>{
    const item=reg.roleEquipmentById.get(String(row.item_id));
    if(!item || item.restaurantOnly)return [];
    const hour=Number(row.hour);
    // A pre-hourly save can have a valid quoted item without score metadata.
    const details=row.details_json==="{}" ?
      {hours:0,quality:0,tables:0,tipCents:0,basis:"quality",...gradeChances(0)} :
      JSON.parse(String(row.details_json));
    return [{id:row.offer_id,shiftId:row.shift_id,roleId:row.role_id,item:preview(item),hour,kind:hour?"hourly":"discount",
      ownedQuantity:row.owned,priceCents:row.price_cents,listPriceCents:item.priceCents,discountPercent:row.discount_percent,
      monthlyCents:item.monthlyCents??0,...details}];
  });
}

export function pendingLoot(db:Database,reg:ContentRegistry,worker:string) {
  return lootOffers(db,reg,worker)[0]??null;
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
    const offers=lootOffers(db,reg,account.characterId);
    return {id,action,inventory,cashCents:inventory.cashCents,lootOffers:offers,loot:offers[0]??null};
  });
}
