import {settleHouseStock} from "./house-upkeep.js";
import { BASE_ATTRIBUTE } from "./attributes.js";
import { newId,STARTER_SKILL_POINTS,transaction } from "./database.js";
import { worldDate } from "./calendar.js";
import {personalCosts,settlePersonal} from "./personal-upkeep.js";
import {rollShiftLoot} from "./shift-loot.js";
import {clockOut} from "./cleanup.js";
import {shiftPayroll} from "./payroll.js";
import type { ContentRegistry } from "./content.js";
import {ApiError,type Database} from "./types.js";

const LIMIT=12;
const POINTS_PER_DEFAULT=100; // annual basis points
const houseFor=(db:Database,id:string)=>db.prepare(`SELECT r.id,r.name,r.treasury_cents,COALESCE(p.debt_cents,0) AS debt
  FROM restaurants r LEFT JOIN restaurant_plots p ON p.restaurant_id=r.id
  WHERE r.owner_character_id=? AND r.status='active'`).get(id);

export function careerStatus(db:Database,id:string) {
  const profile=db.prepare("SELECT * FROM careers WHERE character_id=?").get(id)!;
  const house=houseFor(db,id);
  const last=db.prepare(`SELECT period,closing_cents AS closingCents,interest_cents AS interestCents,broke_months AS brokeMonths
    FROM career_statements WHERE character_id=? AND generation=? ORDER BY period DESC LIMIT 1`).get(id,profile.generation!);
  return {generation:profile.generation,period:profile.period,streak:profile.broke_months,limit:LIMIT,
    defaults:profile.owner_defaults,aprBps:Number(profile.owner_defaults)*POINTS_PER_DEFAULT,
    balance:house?"Treasury":"Wallet",debtCents:house?.debt??0,notice:profile.notice,last:last??null};
}

// Leave historical parties, earned wages, ledgers and other characters intact.
function retireHouse(db:Database,reg:ContentRegistry,id:string,now:number) {
  const shifts=db.prepare("SELECT id FROM service_shifts WHERE restaurant_id=? AND state IN ('crew-call','open','closing')").all(id);
  for(const shift of shifts){
    for(const worker of db.prepare("SELECT * FROM shift_presences WHERE service_shift_id=? AND left_at IS NULL AND kind='employee'").all(shift.id!))
      clockOut(db,worker,now);
    db.prepare("UPDATE shift_presences SET left_at=? WHERE service_shift_id=? AND left_at IS NULL").run(now,shift.id!);
    const payroll=shiftPayroll(db,String(shift.id),now);
    const total=payroll.wages+payroll.labor;
    if(total){
      db.prepare("UPDATE restaurants SET treasury_cents=treasury_cents-? WHERE id=?").run(total,id);
      db.prepare(`INSERT INTO ledger_entries(id,restaurant_id,category,amount_cents,reference_type,reference_id,created_at)
        VALUES(?,?,'staff-wages',?,'shift',?,?)`).run(newId("ledger"),id,-total,shift.id!,now);
    }
    db.prepare("UPDATE service_shifts SET state='closed',closed_at=?,closes_at=? WHERE id=?").run(now,now,shift.id!);
    rollShiftLoot(db,reg,String(shift.id),undefined,now);
    db.prepare("UPDATE duty_slots SET occupant_character_id=NULL,staffing='npc' WHERE service_shift_id=?").run(shift.id!);
    db.prepare("UPDATE rival_attempts SET won=0 WHERE shift_id=? AND won IS NULL").run(shift.id!);
  }
  db.prepare("UPDATE restaurants SET status='failed',closed_at=? WHERE id=?").run(now,id);
  db.prepare("UPDATE employments SET status='closed',quit_at=? WHERE restaurant_id=? AND status='active'").run(now,id);
  db.prepare("UPDATE employment_applications SET status='closed',decided_at=? WHERE restaurant_id=? AND status='pending'").run(now,id);
  db.prepare("UPDATE personal_vehicles SET parked_at=NULL WHERE parked_at=?").run(id);
  db.prepare("DELETE FROM parking_reservations WHERE restaurant_id=?").run(id);
  return shifts.map(s=>String(s.id));
}

function restart(db:Database,reg:ContentRegistry,id:string,now:number,scratch:boolean) {
  const house=houseFor(db,id);
  const closed=house?retireHouse(db,reg,String(house.id),now):[];
  db.prepare("DELETE FROM crews WHERE leader_id=?").run(id);
  db.prepare("DELETE FROM crew_members WHERE character_id=?").run(id);
  db.prepare("UPDATE employments SET status='quit',quit_at=? WHERE character_id=? AND status='active'").run(now,id);
  db.prepare("DELETE FROM parking_reservations WHERE occupant=?").run("driver:"+id);
  db.prepare("DELETE FROM queued_gear WHERE character_id=?").run(id);
  db.prepare("UPDATE personal_vehicles SET parked_at=NULL WHERE character_id=?").run(id);
  // A solo restart still replaces the entire career. Resetting one worker
  // in a roster must neither refill nor drain the other workers' account.
  const shared=!!db.prepare(`SELECT 1 FROM characters WHERE account_id=(SELECT account_id FROM characters WHERE id=?)
    AND id<>?`).get(id,id);
  db.prepare("UPDATE characters SET cash_cents=CASE WHEN ? THEN cash_cents ELSE ? END,active_role_id='host-busser' WHERE id=?")
    .run(Number(shared),reg.startingCashCents,id);
  if(scratch){
    db.prepare("UPDATE shift_loot SET state='expired' WHERE character_id=? AND state IN ('earned','open')").run(id);
    for(const table of ["career_paths","rested_xp","duty_xp","training_rewards","action_progress","action_perks","starting_builds","style_profiles","style_items","personal_vehicles","personal_trips","character_inventory","character_role_loadouts","skill_unlocks","employment_applications","personal_ownership"]){
      db.prepare("DELETE FROM "+table+" WHERE character_id=?").run(id);
    }
    db.prepare(`UPDATE characters SET xp=0,level=1,skill_points=?,reputation=50,home_region_id=NULL,home_country_id='us',
      primary_color=?,secondary_color=?,skin_tone='#b9825c',hair_style='short',hair_color='#30231d',outfit='classic',creator_json=NULL WHERE id=?`)
      .run(STARTER_SKILL_POINTS,reg.content.appearance.defaultPrimary,reg.content.appearance.defaultSecondary,id);
    db.prepare("UPDATE role_progress SET level=1,xp=0,tasks_completed=0,failures_recovered=0 WHERE character_id=?").run(id);
    db.prepare("UPDATE character_attributes SET value=?,potential=100 WHERE character_id=?").run(BASE_ATTRIBUTE,id);
  }
  const notice=scratch?"":house
    ? "Your restaurant closed after 12 months without funds. Your next loan costs 1 percentage point more per year."
    : shared ? "After 12 months without funds you can find a new job. Your account balance carries over."
      : "After 12 months without funds you have a fresh wallet and can find a new job.";
  db.prepare(`UPDATE careers SET generation=generation+1,period=?,broke_months=0,
    owner_defaults=CASE WHEN ? THEN 0 ELSE owner_defaults+? END,notice=? WHERE character_id=?`)
    .run(worldDate(now).period,Number(scratch),Number(!!house),notice,id);
  return closed;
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
    restart(db,reg,id,now,true);
    return careerStatus(db,id);
  });
}

// A period is the month currently in progress. Settle each missed close once,
// including February and months with no shifts. No interest on the first career.
export function closeMonths(db:Database,reg:ContentRegistry,now=Date.now()){
  const current=worldDate(now).period;
  return transaction(db,()=>{
    const closed:string[]=[];
    const due=db.prepare(`SELECT a.*,c.account_id FROM careers a JOIN characters c ON c.id=a.character_id
      WHERE a.period<? ORDER BY a.period,c.created_at,c.rowid`).all(current);
    if (!due.length) return closed;
    const billingStart=Number(db.prepare("SELECT value FROM application_meta WHERE key='personal_upkeep_since'").get()!.value);
    const accounts=due.map(row=>{
      const id=String(row.character_id),house=houseFor(db,id);
      return {row,id,house,retired:false,streak:Number(row.broke_months),
        debt:Number(house?.debt??0),bps:Number(row.owner_defaults)*POINTS_PER_DEFAULT};
    });
    const funds=db.prepare("SELECT cash_cents FROM account_wallets WHERE account_id=?");
    for(let period=Number(due[0]!.period);period<current;period++){
      const workers=accounts.filter(person=>!person.retired && Number(person.row.period)<=period);
      if(!workers.length)continue;
      // Charge each worker's own inventory exactly once against the balance
      // left by preceding charges, then evaluate the same month-end wallet.
      if(period>=billingStart)for(const {row,id} of workers) {
        const wallet=Number(funds.get(row.account_id!)!.cash_cents);
        settlePersonal(db,id,Number(row.generation),period,wallet,personalCosts(db,reg,id,period));
      }
      for(const person of workers){
        const {row,id,house,bps}=person;
        if(house)house.treasury_cents=Number(house.treasury_cents)-settleHouseStock(db,reg,String(house.id),period,now);
        const balance=house?Number(house.treasury_cents):Number(funds.get(row.account_id!)!.cash_cents);
        const interest=Math.round(person.debt*bps/120000);
        if(house && interest>0){
          person.debt+=interest;
          db.prepare("UPDATE restaurant_plots SET debt_cents=? WHERE restaurant_id=?").run(person.debt,house.id!);
          db.prepare(`INSERT INTO ledger_entries (id,restaurant_id,category,amount_cents,reference_type,reference_id,created_at)
            VALUES (?,?,'loan-interest',?,'month',?,?)`).run(newId("ledger"),house.id!,-interest,String(period),now);
        }
        const streak=person.streak=balance>0?0:person.streak+1;
        db.prepare("INSERT INTO career_statements VALUES (?,?,?,?,?,?,?)")
          .run(id,row.generation!,period,house?.id??null,balance,interest,streak);
        if(streak>=LIMIT){
          closed.push(...restart(db,reg,id,now,false));
          person.retired=true;
          continue;
        }
        db.prepare("UPDATE careers SET period=?,broke_months=? WHERE character_id=?").run(period+1,streak,id);
      }
    }
    return closed;
  });
}
