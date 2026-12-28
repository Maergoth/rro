import {authenticateSession,selectCharacter} from "./auth.js";
import {checkWagers} from "./commerce.js";
import {worldDate} from "./calendar.js";
import {transaction} from "./database.js";
import {withdrawRide} from "./shared-ride.js";
import {ApiError,type AuthenticatedAccount,type Database} from "./types.js";
import type {ContentRegistry} from "./content.js";
import {quitJob} from "./job-market.js";

function checkObligations(db:Database,id:string,now:number){
  if(db.prepare(`SELECT 1 FROM shift_presences p JOIN service_shifts s ON s.id=p.service_shift_id
      WHERE p.character_id=? AND (p.left_at IS NULL OR s.state<>'closed') LIMIT 1`).get(id))
    throw new ApiError(409,"Leave service and wait for the shift to close before deleting this character.");
  if(db.prepare("SELECT 1 FROM restaurants WHERE owner_character_id=? AND status='active'").get(id))
    throw new ApiError(409,"This character still owns a restaurant. Resolve ownership before deleting them.");
  if(db.prepare("SELECT 1 FROM vehicle_contracts WHERE character_id=? AND balance>0").get(id))
    throw new ApiError(409,"Pay off or trade in financed vehicles first.");
  if(db.prepare("SELECT 1 FROM home_loans WHERE character_id=? AND remaining>0").get(id))
    throw new ApiError(409,"Pay off or sell the financed home first.");
  if(db.prepare("SELECT 1 FROM world_bids WHERE character_id=? AND result='pending'").get(id)||
     db.prepare("SELECT 1 FROM furniture_bids WHERE character_id=? AND result='pending'").get(id))
    throw new ApiError(409,"Wait for this character’s auction to settle first.");
  if(db.prepare("SELECT 1 FROM house_stock WHERE borrower=?").get(id))
    throw new ApiError(409,"Return borrowed equipment first.");
  if(db.prepare("SELECT 1 FROM home_visitors WHERE owner_id=? AND character_id<>? AND expires_at>?").get(id,id,now))
    throw new ApiError(409,"Wait for visitors to leave this character’s home first.");
  if(db.prepare("SELECT 1 FROM personal_trips WHERE character_id=?").get(id))
    throw new ApiError(409,"Wait for the current trip to finish first.");
}

function releaseCharacter(db:Database,id:string,now:number,reg?:ContentRegistry){
  db.prepare("UPDATE employment_applications SET status='closed',decided_at=? WHERE character_id=? AND status='pending'").run(now,id);
  quitJob(db,reg,id,now);
  db.prepare("DELETE FROM hiring_scores WHERE character_id=?").run(id);
  db.prepare("UPDATE shift_loot SET state='expired' WHERE character_id=? AND state IN ('earned','open')").run(id);
  db.prepare("DELETE FROM crews WHERE leader_id=?").run(id);
  db.prepare("DELETE FROM character_mutes WHERE character_id=? OR target_id=?").run(id,id);
  db.prepare("DELETE FROM shift_inbox WHERE sender=? OR recipient=?").run(id,id);
  db.prepare("DELETE FROM home_visitors WHERE owner_id=? OR character_id=?").run(id,id);
  db.prepare("DELETE FROM home_access WHERE visitor_id=?").run(id);
  db.prepare("DELETE FROM parking_reservations WHERE occupant=?").run("driver:"+id);
  db.prepare("DELETE FROM application_meta WHERE key=?").run("checkout:"+id);

  // Deletion runs normal release triggers, closing ownership intervals rather
  // than wiping accrued costs. Retain each signed rate after the contract ends.
  const vehicles=db.prepare(`SELECT v.sku, v.monthly_cents AS base, COALESCE(c.damage,0) AS wear
    FROM personal_vehicles v LEFT JOIN vehicle_contracts c
      ON c.character_id=v.character_id AND c.sku=v.sku WHERE v.character_id=?`).all(id);
  for(const table of ["company_logins","crew_members","home_codes","player_housing","furniture_merit","households","street_parking",
    "personal_vehicles","pending_character_fees","career_paths","starting_builds","rested_xp","duty_xp",
    "training_rewards","practice_drills","action_progress","action_perks","style_profiles","style_items",
    "queued_gear","character_inventory","skill_unlocks","role_progress","character_attributes"]){
    db.prepare("DELETE FROM "+table+" WHERE character_id=?").run(id);
  }
  for(const {sku,base,wear} of vehicles)if(base!=null){
    const rate=Number(base)+Math.round(Number(base)*Number(wear)/100);
    db.prepare(`UPDATE personal_ownership SET monthly_cents=?
      WHERE character_id=? AND source='vehicle' AND item_id=? AND monthly_cents IS NULL`).run(rate,id,sku!);
  }
}

// Keep the ID and name for service history, public receipts and per-account
// auction limits. The roster, authentication and selection exclude it forever.
export function retireCharacter(db:Database,account:AuthenticatedAccount,token:string,body:Record<string,unknown>,reg?:ContentRegistry){
  const {id,confirmName}=body;
  if(typeof id!=="string"||!id)throw new ApiError(400,"Choose a character to delete.");
  const selected=transaction(db,()=>{
    const current=authenticateSession(db,token).account;
    if(current.id!==account.id||current.characterId!==account.characterId)
      throw new ApiError(409,"Your character changed. Reopen character select.");
    const target=db.prepare("SELECT name FROM characters WHERE account_id=? AND id=? AND retired_period IS NULL").get(account.id,id);
    if(!target)throw new ApiError(404,"That character is unavailable.");
    if(confirmName!==target.name)throw new ApiError(400,"Type the character’s exact name to delete them.");
    const other=db.prepare(`SELECT c.id, EXISTS(SELECT 1 FROM shift_presences p
        WHERE p.character_id=c.id AND p.left_at IS NULL) AS busy
      FROM characters c WHERE c.account_id=? AND c.id<>? AND c.retired_period IS NULL
      ORDER BY busy,c.created_at,c.rowid LIMIT 1`).get(account.id,id);
    if(!other)throw new ApiError(409,"Keep at least one character on this account.");
    const now=Date.now();
    checkWagers(db,id);
    checkObligations(db,id,now);
    const remaining=current.characterId===id?selectCharacter(db,current,token,String(other.id)):current;
    db.prepare("DELETE FROM sessions WHERE character_id=?").run(id);
    releaseCharacter(db,id,now,reg);
    db.prepare("UPDATE characters SET retired_period=?,creator_json=NULL,home_region_id=NULL WHERE id=?")
      .run(worldDate(now).period,id);
    return remaining;
  });
  // The in-memory directory must survive a rolled-back transaction.
  withdrawRide(db,id);
  return selected;
}
