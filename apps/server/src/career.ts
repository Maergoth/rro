import {settleHouseStock} from "./house-upkeep.js";
import {checkWagers} from "./commerce.js";
import { BASE_ATTRIBUTE } from "./attributes.js";
import { newId,STARTER_SKILL_POINTS,transaction } from "./database.js";
import { midnight,worldDate } from "./calendar.js";
import { BANKRUPTCY_WEEKS,hardship } from "./hardship.js";
import {quitJob} from "./job-market.js";
import {personalCosts,settlePersonal} from "./personal-upkeep.js";
import type { ContentRegistry } from "./content.js";
import {ApiError,type Database} from "./types.js";

const POINTS_PER_DEFAULT=100; // annual basis points
const houseFor=(db:Database,id:string)=>db.prepare(`SELECT r.id,r.name,r.treasury_cents,COALESCE(p.debt_cents,0) AS debt
  FROM restaurants r LEFT JOIN restaurant_plots p ON p.restaurant_id=r.id
  WHERE r.owner_character_id=? AND r.status='active'`).get(id);

export function careerStatus(db:Database,id:string) {
  const profile=db.prepare(`SELECT a.generation,a.period,a.owner_defaults,a.notice,w.broke_weeks,w.empty_since,
      w.cash_cents AS account_cents
    FROM careers a JOIN characters c ON c.id=a.character_id
    JOIN account_wallets w ON w.account_id=c.account_id WHERE a.character_id=?`).get(id)!;
  const house=houseFor(db,id);
  const last=db.prepare(`SELECT period,closing_cents AS closingCents,interest_cents AS interestCents
    FROM career_statements WHERE character_id=? AND generation=? ORDER BY period DESC LIMIT 1`).get(id,profile.generation!);
  const since=profile.empty_since;
  const streak=Number(profile.broke_weeks);
  return {generation:profile.generation,period:profile.period,streak,limit:BANKRUPTCY_WEEKS,hardship:hardship(streak),
    accountCents:Number(profile.account_cents),
    nextWeekAt:since==null || streak>=BANKRUPTCY_WEEKS?null:midnight(Number(since)+7*(streak+1)),
    defaults:profile.owner_defaults,aprBps:Number(profile.owner_defaults)*POINTS_PER_DEFAULT,
    balance:"Account",debtCents:house?.debt??0,notice:profile.notice,last:last??null};
}

// Only the confirmed Start Over action can retire a restaurant. Its caller
// has already checked that no service shift is running.
function retireHouse(db:Database,id:string,now:number) {
  db.prepare("UPDATE restaurants SET status='failed',closed_at=? WHERE id=?").run(now,id);
  db.prepare("UPDATE employments SET status='closed',quit_at=? WHERE restaurant_id=? AND status='active'").run(now,id);
  db.prepare("UPDATE employment_applications SET status='closed',decided_at=? WHERE restaurant_id=? AND status='pending'").run(now,id);
  db.prepare("UPDATE personal_vehicles SET parked_at=NULL WHERE parked_at=?").run(id);
  db.prepare("DELETE FROM parking_reservations WHERE restaurant_id=?").run(id);
}

function restart(db:Database,reg:ContentRegistry,id:string,now:number) {
  const house=houseFor(db,id);
  if(house)retireHouse(db,String(house.id),now);
  db.prepare("DELETE FROM crews WHERE leader_id=?").run(id);
  db.prepare("DELETE FROM crew_members WHERE character_id=?").run(id);
  quitJob(db,reg,id,now);
  db.prepare("DELETE FROM hiring_scores WHERE character_id=?").run(id);
  // Retain reviews without carrying the previous career's closure notice over.
  db.prepare(`UPDATE employments SET status='archived' WHERE character_id=? AND status='closed'
    AND restaurant_id IN (SELECT id FROM restaurants WHERE is_npc=1 AND status='failed')`).run(id);
  db.prepare("DELETE FROM parking_reservations WHERE occupant=?").run("driver:"+id);
  db.prepare("DELETE FROM queued_gear WHERE character_id=?").run(id);
  db.prepare("DELETE FROM player_housing WHERE character_id=?").run(id);
  db.prepare("DELETE FROM furniture_merit WHERE character_id=?").run(id);
  db.prepare("DELETE FROM fishing_gear WHERE character_id=?").run(id);
  db.prepare("UPDATE buried_chests SET finder=NULL WHERE finder=?").run(id);
  db.prepare("DELETE FROM households WHERE character_id=?").run(id);
  db.prepare("UPDATE personal_vehicles SET parked_at=NULL WHERE character_id=?").run(id);
  // A solo restart still replaces the entire career. Resetting one worker
  // in a roster must neither refill nor drain the other workers' account.
  const shared=!!db.prepare(`SELECT 1 FROM characters WHERE account_id=(SELECT account_id FROM characters WHERE id=?)
    AND id<>?`).get(id,id);
  // A fresh solo grant cannot inherit wager eligibility from the previous
  // career. Keep historical payroll intact for restaurant accounting.
  if(!shared && db.prepare("SELECT 1 FROM sqlite_master WHERE type='table' AND name='parlor_results'").get())
    db.prepare(`INSERT OR REPLACE INTO parlor_results(account_id,net_cents)
      SELECT account_id,-COALESCE((SELECT SUM(wage_cents) FROM shift_work WHERE character_id=? AND wage_cents>0),0)
      FROM characters WHERE id=?`).run(id,id);
  db.prepare("UPDATE characters SET cash_cents=CASE WHEN ? THEN cash_cents ELSE ? END,active_role_id='host-busser' WHERE id=?")
    .run(Number(shared),reg.startingCashCents,id);
  db.prepare("UPDATE shift_loot SET state='expired' WHERE character_id=? AND state IN ('earned','open')").run(id);
  db.prepare("DELETE FROM dining_rewards WHERE worker=?").run(id);
  for(const table of ["career_paths","rested_xp","character_vitals","station_snacks","duty_xp","training_rewards","action_progress","action_perks","starting_builds","style_profiles","style_items","personal_vehicles","personal_trips","character_inventory","character_role_loadouts","skill_unlocks","employment_applications","personal_ownership"]){
    db.prepare("DELETE FROM "+table+" WHERE character_id=?").run(id);
  }
  db.prepare("DELETE FROM level_milestones WHERE character_id=?").run(id);
  db.prepare(`UPDATE characters SET xp=0,level=1,skill_points=?,reputation=50,home_region_id=NULL,home_country_id='us',
    primary_color=?,secondary_color=?,skin_tone='#b9825c',hair_style='short',hair_color='#30231d',outfit='classic',creator_json=NULL WHERE id=?`)
    .run(STARTER_SKILL_POINTS,reg.content.appearance.defaultPrimary,reg.content.appearance.defaultSecondary,id);
  db.prepare("UPDATE role_progress SET level=1,xp=0,tasks_completed=0,failures_recovered=0 WHERE character_id=?").run(id);
  db.prepare("UPDATE character_attributes SET value=?,potential=100 WHERE character_id=?").run(BASE_ATTRIBUTE,id);
  db.prepare("UPDATE careers SET generation=generation+1,period=?,owner_defaults=0,notice='' WHERE character_id=?")
    .run(worldDate(now).period,id);
}

export function startOver(db:Database,reg:ContentRegistry,id:string,body:Record<string,unknown>,now=Date.now()){
  return transaction(db,()=>{
    const profile=careerStatus(db,id);
    if(body.confirm!=="START OVER"||body.generation!==profile.generation)
      throw new ApiError(409,"Review your current career before starting over.");
    if(db.prepare(`SELECT 1 FROM service_shifts s JOIN restaurants r ON r.id=s.restaurant_id
      LEFT JOIN shift_presences p ON p.service_shift_id=s.id AND p.character_id=? AND p.left_at IS NULL
      WHERE (p.character_id IS NOT NULL OR r.owner_character_id=?) AND s.state<>'closed' LIMIT 1`).get(id,id))
      throw new ApiError(409,"Leave your shift and wait for your restaurant to close before starting over.");
    checkWagers(db,id);
    restart(db,reg,id,now);
    return careerStatus(db,id);
  });
}

// A week is seven New York calendar days. Cash movements start and stop
// the account clock immediately, even between two calendar updates.
export function settleWeeks(db:Database,now=Date.now()){
  const today=worldDate(now).ordinal;
  db.prepare(`UPDATE account_wallets SET broke_weeks=MIN(?,CAST((?-empty_since)/7 AS INTEGER))
    WHERE empty_since IS NOT NULL AND broke_weeks<? AND empty_since+7*(broke_weeks+1)<=?`)
    .run(BANKRUPTCY_WEEKS,today,BANKRUPTCY_WEEKS,today);
}

// A period is the month currently in progress. Settle each missed close once,
// including February and months with no shifts. No interest on the first career.
export function closeMonths(db:Database,reg:ContentRegistry,now=Date.now()){
  const current=worldDate(now).period;
  return transaction(db,()=>{
    // A deleted character's last bill covers only the time they actually
    // held their belongings. No statements or bills after that month.
    const due=db.prepare(`SELECT a.*,c.retired_period FROM careers a JOIN characters c ON c.id=a.character_id
      WHERE a.period<? AND (c.retired_period IS NULL OR a.period<=c.retired_period)
      ORDER BY a.period,c.created_at,c.rowid`).all(current);
    if (!due.length) return;
    const billingStart=Number(db.prepare("SELECT value FROM application_meta WHERE key='personal_upkeep_since'").get()!.value);
    const accounts=due.map(row=>{
      const id=String(row.character_id),house=houseFor(db,id);
      return {row,id,house,
        debt:Number(house?.debt??0),bps:Number(row.owner_defaults)*POINTS_PER_DEFAULT};
    });
    const funds=db.prepare("SELECT cash_cents FROM characters WHERE id=?");
    for(let period=Number(due[0]!.period);period<current;period++){
      const workers=accounts.filter(({row})=>Number(row.period)<=period &&
        (row.retired_period==null || period<=Number(row.retired_period)));
      if(!workers.length)continue;
      // Read the shared balance again after each worker's bill.
      if(period>=billingStart)for(const {row,id} of workers) {
        const wallet=Number(funds.get(id)!.cash_cents);
        settlePersonal(db,id,Number(row.generation),period,wallet,personalCosts(db,reg,id,period));
      }
      for(const person of workers){
        const {row,id,house,bps}=person;
        if(house)house.treasury_cents=Number(house.treasury_cents)-settleHouseStock(db,reg,String(house.id),period,now);
        const balance=house?Number(house.treasury_cents):Number(funds.get(id)!.cash_cents);
        const interest=Math.round(person.debt*bps/120000);
        if(house && interest>0){
          person.debt+=interest;
          db.prepare("UPDATE restaurant_plots SET debt_cents=? WHERE restaurant_id=?").run(person.debt,house.id!);
          db.prepare(`INSERT INTO ledger_entries (id,restaurant_id,category,amount_cents,reference_type,reference_id,created_at)
            VALUES (?,?,'loan-interest',?,'month',?,?)`).run(newId("ledger"),house.id!,-interest,String(period),now);
        }
        // Older monthly receipts retain their historical strike count.
        db.prepare("INSERT INTO career_statements VALUES (?,?,?,?,?,?,0)")
          .run(id,row.generation!,period,house?.id??null,balance,interest);
        db.prepare("UPDATE careers SET period=? WHERE character_id=?").run(period+1,id);
      }
    }
  });
}
