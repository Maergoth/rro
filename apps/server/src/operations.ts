import {ApiError,type Database,type AuthenticatedAccount} from "./types.js";
import type {ContentRegistry} from "./content.js";
import {newId,transaction} from "./database.js";
import {worldDate,dateLabel,midnight,activeEvents,adjustedDemand} from "./calendar.js";
import {closeMonths} from "./career.js";
import {property,impact} from "./plots.js";
import {displayUpkeep} from "./supplier.js";
import {getFurnitureEffects} from "./layout-service.js";
import {operatingResult,STAFF_QUALITY,supplyPressureFor} from "./settlement.js";

function openingMask(db:Database,id:string){
  return Number(db.prepare("SELECT days FROM opening_weeks WHERE restaurant_id=?").get(id)?.days??127);
}
export function isOpen(db:Database,id:string,day:number){
  const exception=db.prepare("SELECT is_open FROM opening_exceptions WHERE restaurant_id=? AND day=?").get(id,day);
  return exception?Boolean(exception.is_open):!!(openingMask(db,id)&(1<<((day+3)%7)));
}

export function schedule(db:Database,id:string,now=Date.now()){
  const today=worldDate(now).ordinal;
  const changes=db.prepare("SELECT day,is_open FROM opening_exceptions WHERE restaurant_id=? AND day>=? ORDER BY day").all(id,today);
  const recent=db.prepare(`SELECT day,source,covers,revenue,expenses,passive FROM operating_days
    WHERE restaurant_id=? ORDER BY day DESC LIMIT 7`).all(id);
  return {week:openingMask(db,id),exceptions:Object.fromEntries(changes.map(d=>[String(d.day),Boolean(d.is_open)])),
    today,open:isOpen(db,id,today),recent:recent.map(row=>({...row,date:dateLabel(Number(row.day))}))};
}

export function setSchedule(db:Database,account:AuthenticatedAccount,id:string,body:Record<string,unknown>,now=Date.now()){
  const week=body.week;
  if(typeof week!=="number"||!Number.isInteger(week)||week<0||week>127)throw new ApiError(400,"Select opening days.");
  if(!body.exceptions||typeof body.exceptions!=="object"||Array.isArray(body.exceptions))throw new ApiError(400,"Invalid calendar.");
  const today=worldDate(now).ordinal;
  if(body.today!==today)throw new ApiError(409,"The date changed. Reopen your calendar.");
  return transaction(db,()=>{
    if(!db.prepare("SELECT 1 FROM restaurants WHERE id=? AND owner_character_id=? AND status='active'").get(id,account.characterId))
      throw new ApiError(403,"Only the owner can change the calendar.");
    db.prepare("INSERT OR REPLACE INTO opening_weeks VALUES(?,?)").run(id,week);
    db.prepare("DELETE FROM opening_exceptions WHERE restaurant_id=? AND day>=?").run(id,today);
    for(const [key,value] of Object.entries(body.exceptions as Record<string,unknown>)){
      const day=Number(key);
      if(String(day)!==key||!Number.isInteger(day)||day<today||day>today+365||typeof value!=="boolean")
        throw new ApiError(400,"Choose a date in the next year.");
      db.prepare("INSERT INTO opening_exceptions VALUES(?,?,?)").run(id,day,Number(value));
    }
    for(const s of db.prepare("SELECT opened_at,closes_at FROM service_shifts WHERE restaurant_id=? AND opened_at<? AND closes_at>?").all(id,midnight(today+2),midnight(today))){
      for(let d=today;d<=worldDate(Number(s.closes_at)-1).ordinal;d++){
        if(Number(s.opened_at)<midnight(d+1)&&!isOpen(db,id,d))throw new ApiError(409,"A shift already covers that date. Keep it open.");
      }
    }
    return schedule(db,id,now);
  });
}

// Resolve one unattended hour for each open venue. Human shifts settle separately.
// Split twelve five-minute waves across the district. Live receipts reduce this
// budget before unattended bookings, so offline play cannot multiply the pool.
function resolveDay(db:Database,reg:ContentRegistry,day:number){
  const start=midnight(day),end=midnight(day+1);
  const events=activeEvents(reg,start);
  const regions=db.prepare(`SELECT DISTINCT g.id,g.demand,g.cost_index,g.resources_json FROM regions g JOIN restaurants r
    ON r.region_id=g.id WHERE r.status='active' AND r.opened_at<? AND r.is_npc=0`).all(end);
  for(const region of regions){
    const houses=db.prepare(`SELECT r.id,r.is_npc,r.build_width,r.rating,r.sanitation FROM restaurants r
      WHERE r.status='active' AND r.region_id=? AND r.opened_at<? ORDER BY r.id`).all(region.id!,end);
    const used=db.prepare(`SELECT COALESCE(SUM(p.size),0) n FROM parties p JOIN service_shifts s ON s.id=p.service_shift_id
      JOIN restaurants r ON r.id=s.restaurant_id WHERE r.region_id=? AND r.is_npc=0 AND p.party_kind='npc'
      AND p.created_at>=? AND p.created_at<?`).get(region.id!,start,end);
    const demand=adjustedDemand(Number(region.demand),events);
    const supplyPressure=supplyPressureFor(JSON.parse(String(region.resources_json)));
    const pool=Math.max(0,12*(24+Math.floor(demand*.6))-Number(used?.n??0));
    let total=0;
    const plans=houses.map(r=>{
      const id=String(r.id);
      const available=!!r.build_width && isOpen(db,id,day);
      const live=!r.is_npc&&!!db.prepare(`SELECT 1 FROM service_shifts WHERE restaurant_id=? AND opened_at<?
        AND (closed_at IS NULL OR closed_at>?) LIMIT 1`).get(id,end,start);
      const source=live?"crew":available?"npc":"closed";
      const plot=property(db,id);
      const weight=source==="npc"?Math.max(.01,Number(r.rating)**2*(.5+Number(r.sanitation)/200)*impact(plot).arrivalRate):0;
      total+=weight;
      return {id,seed:!!r.is_npc,source,weight,plot};
    });
    for(const {id,seed,source,weight,plot} of plans){
      if(seed)continue;
      const crew=source==="crew",staffed=source==="npc";
      const fx=getFurnitureEffects(db,reg,id);
      const daily=plot.upkeepCents+displayUpkeep(db,reg,id)+Math.round(fx.inventory.upkeepCentsPerShift);
      let covers=staffed?Math.min(90,Math.floor(pool*weight/total)):0;
      let revenue=0,expenses=0;
      if(staffed){
        const base=operatingResult({covers,hours:1,demand,costIndex:Number(region.cost_index),
          supplyPressure,quality:STAFF_QUALITY,revenueBonus:fx.serviceModifiers.revenue});
        const cleaning=Math.round(Math.min(500,Math.max(0,fx.cleaningWorkload))*30);
        revenue=base.revenue;
        expenses=base.operatingCost+cleaning+Math.round(fx.inventory.repairReserveCentsPerShift);
      }
      let passive=daily;
      if(crew){
        // Actual revenue and expenses were posted on shift settlement.
        const totals=db.prepare(`SELECT COALESCE(SUM(CASE WHEN l.category='shift-revenue' THEN l.amount_cents ELSE 0 END),0) income,
          COALESCE(SUM(CASE WHEN l.category IN ('shift-costs','service-recovery','order-supplies','closing-facility','closing-labor','furniture-cleaning','furniture-repair-reserve','loan-payment') THEN -l.amount_cents ELSE 0 END),0) costs,
          COALESCE(SUM(CASE WHEN l.category IN ('property-upkeep','display-upkeep','furniture-upkeep') THEN -l.amount_cents ELSE 0 END),0) passive
          FROM ledger_entries l JOIN service_shifts s ON s.id=l.reference_id
          WHERE s.restaurant_id=? AND s.closed_at>? AND s.closed_at<=? AND l.reference_type='shift'`).get(id,start,end)!;
        revenue=Number(totals.income);expenses=Number(totals.costs);passive=Number(totals.passive);
        covers=Number(db.prepare(`SELECT COALESCE(SUM(p.size),0) n FROM parties p JOIN service_shifts s ON s.id=p.service_shift_id
          WHERE s.restaurant_id=? AND s.closed_at>? AND s.closed_at<=? AND p.departed_at IS NOT NULL`).get(id,start,end)?.n??0);
        // A shift spanning midnight has no receipts until it ends. The previous
        // date still carries its own fixed costs, exactly once.
        if(!db.prepare("SELECT 1 FROM service_shifts WHERE restaurant_id=? AND closed_at>? AND closed_at<=? AND state='closed' LIMIT 1").get(id,start,end)){
          passive=daily;
          db.prepare("UPDATE restaurants SET treasury_cents=treasury_cents-? WHERE id=?").run(passive,id);
          if(passive)db.prepare(`INSERT INTO ledger_entries (id,restaurant_id,category,amount_cents,reference_type,reference_id,created_at)
            VALUES(?,?,'passive-upkeep',?,'date',?,?)`).run(newId("ledger"),id,-passive,dateLabel(day),end-1);
        }
      }else{
        db.prepare("UPDATE restaurants SET treasury_cents=treasury_cents+? WHERE id=?").run(revenue-expenses-passive,id);
        for(const [category,amount] of [["npc-sales",revenue],["npc-service",-expenses],["passive-upkeep",-passive]] as const){
          if(amount)db.prepare(`INSERT INTO ledger_entries (id,restaurant_id,category,amount_cents,reference_type,reference_id,created_at)
            VALUES(?,?,?,?,'date',?,?)`).run(newId("ledger"),id,category,amount,dateLabel(day),end-1);
        }
      }
      db.prepare("INSERT INTO operating_days VALUES(?,?,?,?,?,?,?)").run(id,day,source,covers,revenue,expenses,passive);
    }
  }
}

// One transaction per date. If the process stops at a month boundary the next
// start resumes that statement before processing another day.
export function catchUp(db:Database,reg:ContentRegistry,now=Date.now(),settle?:(start:number,end:number)=>void){
  const today=worldDate(now).ordinal;
  const closed:string[]=[];
  let day=Number(db.prepare("SELECT value FROM application_meta WHERE key='accounting_day'").get()!.value);
  for(;day<today;day++){
    const time=midnight(day);
    if(worldDate(time).day===1)closed.push(...closeMonths(db,reg,time));
    settle?.(time,midnight(day+1));
    transaction(db,()=>{
      const moved=db.prepare("UPDATE application_meta SET value=? WHERE key='accounting_day' AND value=?").run(String(day+1),String(day));
      if(moved.changes)resolveDay(db,reg,day);
    });
  }
  closed.push(...closeMonths(db,reg,now));
  return closed;
}
