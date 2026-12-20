import {applyPaidCleaning,inspectionDraw} from "./sanitation.js";
import {ApiError,type Database,type AuthenticatedAccount} from "./types.js";
import type {ContentRegistry} from "./content.js";
import {newId,transaction} from "./database.js";
import {worldDate,dateLabel,midnight,activeEvents} from "./calendar.js";
import {marketTerms} from "./market.js";
import {localDraw,neighborhood,pressure} from "./market-sites.js";
import {closeMonths,settleWeeks} from "./career.js";
import {dayAdvertising,renewAdvertising} from "./advertising.js";
import {settleTablets} from "./pos.js";
import {settleHousing} from "./housing.js";
import {property,impact} from "./plots.js";
import {getFurnitureEffects} from "./layout-service.js";
import {restaurantMenu} from "./menu.js";
import {audience,forecast} from "./menu-demand.js";
import {operatingResult,STAFF_QUALITY,supplyPressureFor} from "./settlement.js";
import {staffedHour} from "./payroll.js";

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
    WHERE restaurant_id=? ORDER BY day DESC LIMIT 7`).all(id) as {
      day:number,source:string,covers:number,revenue:number,expenses:number,passive:number
    }[];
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
    // An attended service only occupies dates actually worked. Its rolling
    // admission deadline must never reserve future calendar days.
    for(const s of db.prepare(`SELECT opened_at,CASE WHEN manual_close=1 AND state='open'
      THEN ? ELSE closes_at END closes_at FROM service_shifts WHERE restaurant_id=? AND opened_at<? AND closes_at>?`)
      .all(now+1,id,midnight(today+2),midnight(today))){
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
    const houses=db.prepare(`SELECT r.id,r.is_npc,r.build_width,r.rating,r.sanitation,r.inspection_warning_until,d.cell,
      a.active_cents,a.renew_at,a.changed_at,a.prior_lift_ms FROM restaurants r
      JOIN district_sites d ON d.restaurant_id=r.id
      LEFT JOIN restaurant_advertising a ON a.restaurant_id=r.id AND a.owner_id=r.owner_character_id AND r.is_npc=0
      WHERE r.status='active' AND r.region_id=? AND r.opened_at<? ORDER BY r.id`).all(region.id!,end);
    const used=db.prepare(`SELECT COALESCE(SUM(p.size),0) n FROM parties p JOIN service_shifts s ON s.id=p.service_shift_id
      JOIN restaurants r ON r.id=s.restaurant_id WHERE r.region_id=? AND r.is_npc=0 AND p.party_kind='npc'
      AND p.created_at>=? AND p.created_at<?`).get(region.id!,start,end);
    const terms=marketTerms(region,events);
    const demand=terms.demand;
    const pool=Math.max(0,12*(24+Math.floor(demand*.6))-Number(used?.n??0));
    let total=0;
    const plans=houses.map(r=>{
      const id=String(r.id);
      const available=!!r.build_width && isOpen(db,id,day);
      const live=!r.is_npc&&!!db.prepare(`SELECT 1 FROM service_shifts WHERE restaurant_id=? AND opened_at<?
        AND (closed_at IS NULL OR closed_at>?) LIMIT 1`).get(id,end,start);
      const source=live?"crew":available?"npc":"closed";
      const area={...neighborhood(terms,Number(r.cell)),rating:Number(r.rating)};
      // Simulate the house menu only on an unattended day. Seeded rivals
      // use the regional default and compete for the unclaimed customers.
      const menu=!r.is_npc && source==="npc"?restaurantMenu(db,id):null;
      const plan=menu?forecast(menu,audience(db,id,reg,start)).plans.find(p=>p.id===menu.pricing):undefined;
      return {id,seed:!!r.is_npc,source,area,attraction:inspectionDraw(r.inspection_warning_until,start),
        advertising:dayAdvertising(r,start,end),sanitation:Number(r.sanitation),weight:0,plan};
    });
    const rivals=plans.filter(p=>p.source==="npc").map(p=>p.area);
    for(const p of plans)if(p.source==="npc"){
      const draw=localDraw({demand:p.area.demand,competition:pressure(p.area,rivals)});
      const reach=p.plan?(p.plan.id==="value"?1.15:1)*p.plan.reach/100:1;
      p.weight=p.attraction*p.advertising*reach*Math.max(.01,p.area.rating**2*(.5+p.sanitation/200)*impact(property(db,p.id)).arrivalRate*draw);
      total+=p.weight;
    }
    for(const {id,seed,source,weight,attraction,area,plan} of plans){
      if(seed)continue;
      const crew=source==="crew",staffed=source==="npc";
      const fx=getFurnitureEffects(db,reg,id);
      let covers=staffed?Math.min(Math.round(90*attraction*(plan?.reach??100)/100),Math.floor(pool*weight/Math.max(total,.01))):0;
      let revenue=0,expenses=0;
      if(staffed){
        const base=operatingResult({covers,hours:1,demand,costIndex:area.costIndex,
          supplyPressure:supplyPressureFor(area.resources),quality:STAFF_QUALITY,revenueBonus:fx.serviceModifiers.revenue});
        const cleaning=Math.round(Math.min(500,Math.max(0,fx.cleaningWorkload))*30);
        // Like the live ledger, bill the base per diner and limit extras to
        // one order per party. Daily simulation uses three diners per party.
        const extras=plan?Math.round(Math.max(0,plan.check-plan.base)*covers/3):0;
        revenue=base.revenue+covers*(plan?.change??0)+extras;
        // The calendar estimate already includes a standard crew hour.
        // Apply only the difference from the owner's posted pay scale.
        expenses=base.operatingCost+cleaning+Math.round(.8*extras)+(plan?.laborCents??staffedHour())-staffedHour();
        applyPaidCleaning(db,id,cleaning);
      }
      // Asset upkeep posts once at the calendar close, independent of shifts.
      let passive=0;
      if(crew){
        // Actual revenue and expenses were posted on shift settlement.
        const totals=db.prepare(`SELECT COALESCE(SUM(CASE WHEN l.category='shift-revenue' THEN l.amount_cents ELSE 0 END),0) income,
          COALESCE(SUM(CASE WHEN l.category IN ('shift-costs','staff-wages','npc-wages','service-recovery','order-supplies','closing-facility','closing-labor','closing-relief','furniture-cleaning','furniture-repair-reserve','loan-payment') THEN -l.amount_cents ELSE 0 END),0) costs,
          COALESCE(SUM(CASE WHEN l.category IN ('property-upkeep','display-upkeep','furniture-upkeep') THEN -l.amount_cents ELSE 0 END),0) passive
          FROM ledger_entries l JOIN service_shifts s ON s.id=l.reference_id
          WHERE s.restaurant_id=? AND s.closed_at>? AND s.closed_at<=? AND l.reference_type='shift'`).get(id,start,end)!;
        revenue=Number(totals.income);expenses=Number(totals.costs);passive=Number(totals.passive);
        // Use the settled main count for partially refunded and drinks-only
        // visits. Pre-report shifts retain their historical guest count.
        covers=Number(db.prepare(`SELECT TOTAL(COALESCE(json_extract(a.statement,'$.covers'),
          (SELECT SUM(p.size) FROM parties p WHERE p.service_shift_id=s.id AND p.departed_at IS NOT NULL))) n
          FROM service_shifts s LEFT JOIN owner_shift_reports a ON a.shift_id=s.id
          WHERE s.restaurant_id=? AND s.closed_at>? AND s.closed_at<=?`).get(id,start,end)?.n??0);
      }else{
        db.prepare("UPDATE restaurants SET treasury_cents=treasury_cents+? WHERE id=?").run(revenue-expenses,id);
        for(const [category,amount] of [["npc-sales",revenue],["npc-service",-expenses]] as const){
          if(amount)db.prepare(`INSERT INTO ledger_entries (id,restaurant_id,category,amount_cents,reference_type,reference_id,created_at)
            VALUES(?,?,?,?,'date',?,?)`).run(newId("ledger"),id,category,amount,dateLabel(day),end-1);
        }
      }
      // Include prepaid advertising in reports without billing it twice.
      passive+=Number(db.prepare(`SELECT -TOTAL(amount_cents) amount FROM ledger_entries
        WHERE restaurant_id=? AND category='advertising' AND created_at>=? AND created_at<?`).get(id,start,end)?.amount??0);
      db.prepare("INSERT INTO operating_days VALUES(?,?,?,?,?,?,?)").run(id,day,source,covers,revenue,expenses,passive);
    }
  }
}

// One transaction per date. If the process stops at a month boundary the next
// start resumes that statement before processing another day.
export function catchUp(db:Database,reg:ContentRegistry,now=Date.now(),settle?:(start:number,end:number)=>void){
  const today=worldDate(now).ordinal;
  let day=Number(db.prepare("SELECT value FROM application_meta WHERE key='accounting_day'").get()!.value);
  for(;day<today;day++){
    const time=midnight(day);
    if(worldDate(time).day===1){
      closeMonths(db,reg,time);
      renewAdvertising(db,time);
    }
    settleTablets(db,time);
    settleHousing(db,time);
    settleWeeks(db,time);
    settle?.(time,midnight(day+1));
    transaction(db,()=>{
      const moved=db.prepare("UPDATE application_meta SET value=? WHERE key='accounting_day' AND value=?").run(String(day+1),String(day));
      if(moved.changes)resolveDay(db,reg,day);
    });
  }
  closeMonths(db,reg,now);
  renewAdvertising(db,now);
  settleTablets(db,now);
  settleHousing(db,now);
  settleWeeks(db,now);
}
