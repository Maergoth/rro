import { randomInt } from "node:crypto";
import { newId,transaction } from "./database.js";
import { worldDate } from "./calendar.js";
import {personalCosts,settlePersonal} from "./personal-upkeep.js";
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
function retireHouse(db:Database,id:string,now:number) {
  const shifts=db.prepare("SELECT id FROM service_shifts WHERE restaurant_id=? AND state IN ('crew-call','open','closing')").all(id);
  for(const shift of shifts){
    db.prepare("UPDATE service_shifts SET state='closed',closed_at=?,closes_at=? WHERE id=?").run(now,now,shift.id!);
    db.prepare("UPDATE shift_presences SET left_at=? WHERE service_shift_id=? AND left_at IS NULL").run(now,shift.id!);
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
  const closed=house?retireHouse(db,String(house.id),now):[];
  db.prepare("DELETE FROM crews WHERE leader_id=?").run(id);
  db.prepare("DELETE FROM crew_members WHERE character_id=?").run(id);
  db.prepare("UPDATE employments SET status='quit',quit_at=? WHERE character_id=? AND status='active'").run(now,id);
  db.prepare("DELETE FROM parking_reservations WHERE occupant=?").run("driver:"+id);
  db.prepare("DELETE FROM queued_gear WHERE character_id=?").run(id);
  db.prepare("UPDATE personal_vehicles SET parked_at=NULL WHERE character_id=?").run(id);
  db.prepare("UPDATE characters SET cash_cents=?,active_role_id='host-busser' WHERE id=?").run(reg.startingCashCents,id);
  if(scratch){
    for(const table of ["career_paths","action_progress","action_perks","starting_builds","style_profiles","style_items","personal_vehicles","personal_trips","character_inventory","character_role_loadouts","skill_unlocks","employment_applications"]){
      db.prepare("DELETE FROM "+table+" WHERE character_id=?").run(id);
    }
    db.prepare(`UPDATE characters SET xp=0,level=1,skill_points=5,reputation=50,home_region_id=NULL,home_country_id='us',
      primary_color=?,secondary_color=?,skin_tone='#b9825c',hair_style='short',hair_color='#30231d',outfit='classic',creator_json=NULL WHERE id=?`)
      .run(reg.content.appearance.defaultPrimary,reg.content.appearance.defaultSecondary,id);
    db.prepare("UPDATE role_progress SET level=1,xp=0,tasks_completed=0,failures_recovered=0 WHERE character_id=?").run(id);
    const attrs=db.prepare("SELECT attribute_id FROM character_attributes WHERE character_id=? ORDER BY random()").all(id);
    attrs.forEach((a,i)=>db.prepare("UPDATE character_attributes SET value=?,potential=100 WHERE character_id=? AND attribute_id=?")
      .run(i<2?randomInt(72,87):i>=attrs.length-2?randomInt(28,46):randomInt(44,68),id,a.attribute_id!));
  }
  const notice=scratch?"":house
    ? "Your restaurant closed after 12 months without funds. Your next loan costs 1 percentage point more per year."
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
    const due=db.prepare(`SELECT a.*,c.cash_cents FROM careers a JOIN characters c ON c.id=a.character_id WHERE a.period<?`).all(current);
    if (!due.length) return closed;
    const billingStart=Number(db.prepare("SELECT value FROM application_meta WHERE key='personal_upkeep_since'").get()!.value);
    for(const row of due){
      const id=String(row.character_id),house=houseFor(db,id);
      const bill=personalCosts(db,reg,id);
      let wallet=Number(row.cash_cents);
      const bps=Number(row.owner_defaults)*POINTS_PER_DEFAULT;
      let streak=Number(row.broke_months),debt=Number(house?.debt??0);
      for(let period=Number(row.period);period<current;period++){
        if (period>=billingStart) wallet=settlePersonal(db,id,Number(row.generation),period,wallet,bill);
        const balance=house?Number(house.treasury_cents):wallet;
        const interest=Math.round(debt*bps/120000);
        if(house && interest>0){
          debt+=interest;
          db.prepare("UPDATE restaurant_plots SET debt_cents=? WHERE restaurant_id=?").run(debt,house.id!);
          db.prepare(`INSERT INTO ledger_entries (id,restaurant_id,category,amount_cents,reference_type,reference_id,created_at)
            VALUES (?,?,'loan-interest',?,'month',?,?)`).run(newId("ledger"),house.id!,-interest,String(period),now);
        }
        streak=balance>0?0:streak+1;
        db.prepare("INSERT INTO career_statements VALUES (?,?,?,?,?,?,?)")
          .run(id,row.generation!,period,house?.id??null,balance,interest,streak);
        if(streak>=LIMIT){
          closed.push(...restart(db,reg,id,now,false));
          break;
        }
        db.prepare("UPDATE careers SET period=?,broke_months=? WHERE character_id=?").run(period+1,streak,id);
      }
    }
    return closed;
  });
}
