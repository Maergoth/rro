import type {Database} from "./types.js";
import {midnight,worldDate,dateLabel} from "./calendar.js";
import {transaction} from "./database.js";
import {creditShiftIncome} from "./housing.js";

const HOUR=3_600_000;
export function installBonuses(db:Database){
  db.exec(`
    CREATE TABLE IF NOT EXISTS trading_periods (
      shift TEXT NOT NULL REFERENCES service_shifts(id) ON DELETE CASCADE,
      start_ms INTEGER NOT NULL, end_ms INTEGER, slots INTEGER NOT NULL,
      npc_staff INTEGER NOT NULL DEFAULT 0 CHECK(npc_staff IN (0,1)), PRIMARY KEY(shift,start_ms)
    );
    CREATE UNIQUE INDEX IF NOT EXISTS trading_now ON trading_periods(shift) WHERE end_ms IS NULL;
    CREATE INDEX IF NOT EXISTS settled_check_times ON service_tasks(service_shift_id,completed_at)
      WHERE activity_id='server-split-payment' AND state='completed';
    CREATE TABLE IF NOT EXISTS staff_intervals (
      shift TEXT NOT NULL REFERENCES service_shifts(id) ON DELETE CASCADE,
      worker TEXT NOT NULL REFERENCES characters(id) ON DELETE CASCADE,
      start_ms INTEGER NOT NULL, end_ms INTEGER NOT NULL, PRIMARY KEY(shift,worker,start_ms)
    );
    CREATE TABLE IF NOT EXISTS daily_dividends (
      day INTEGER NOT NULL, house TEXT NOT NULL, worker TEXT NOT NULL REFERENCES characters(id) ON DELETE CASCADE,
      place INTEGER NOT NULL, venues INTEGER NOT NULL, pool INTEGER NOT NULL, minutes REAL NOT NULL,
      total_minutes REAL NOT NULL, gross INTEGER NOT NULL, contribution INTEGER NOT NULL,
      PRIMARY KEY(day,house,worker)
    );
    CREATE INDEX IF NOT EXISTS worker_dividends ON daily_dividends(worker,day DESC);
    CREATE TABLE IF NOT EXISTS rewarded_visits (
      party TEXT NOT NULL,worker TEXT NOT NULL REFERENCES characters(id) ON DELETE CASCADE,
      PRIMARY KEY(party,worker)) WITHOUT ROWID;
    CREATE TABLE IF NOT EXISTS dining_rewards (
      worker TEXT PRIMARY KEY REFERENCES characters(id) ON DELETE CASCADE, party TEXT NOT NULL,
      percent INTEGER NOT NULL, until_ms INTEGER NOT NULL, remainder INTEGER NOT NULL DEFAULT 0
    );`);
  // Before the policy snapshot, a closed house could already have changed
  // relief for its next shift. Prefer the actual payroll for settled shifts.
  // Sealed days have their own receipts and are never recalculated.
  if(!db.prepare("SELECT 1 FROM pragma_table_info('trading_periods') WHERE name='npc_staff'").get())
    transaction(db,()=>db.exec(`ALTER TABLE trading_periods ADD COLUMN npc_staff INTEGER NOT NULL
        DEFAULT 0 CHECK(npc_staff IN (0,1));
      WITH paid AS (
        SELECT reference_id,MAX(category='npc-wages' AND amount_cents<0) relief FROM ledger_entries
        WHERE reference_type='shift' AND category IN ('shift-revenue','npc-wages')
          AND reference_id IN (SELECT shift FROM trading_periods) GROUP BY reference_id
      )
      UPDATE trading_periods SET npc_staff=(r.is_npc OR COALESCE(p.relief,r.npc_staff))
        FROM service_shifts s JOIN restaurants r ON r.id=s.restaurant_id LEFT JOIN paid p ON p.reference_id=s.id
        WHERE s.id=trading_periods.shift;`));
  // Older saves treated a table as one payer. Preserve any running buffs
  // while allowing two different workers to earn them at the same table.
  if(db.prepare("SELECT 1 FROM pragma_index_list('dining_rewards') WHERE origin='u'").get())
    transaction(db,()=>db.exec(`ALTER TABLE dining_rewards RENAME TO dining_rewards_solo;
      CREATE TABLE dining_rewards (
        worker TEXT PRIMARY KEY REFERENCES characters(id) ON DELETE CASCADE, party TEXT NOT NULL,
        percent INTEGER NOT NULL, until_ms INTEGER NOT NULL, remainder INTEGER NOT NULL DEFAULT 0
      );
      INSERT INTO dining_rewards SELECT * FROM dining_rewards_solo;
      DROP TABLE dining_rewards_solo;`));
}

// The roster and relief policy lock after prep. The storage label 'npc'
// alone is ambiguous since the same slot is vacant when relief is disabled.
export function trading(db:Database,shift:string,open:boolean,at=Date.now()){
  if(open)db.prepare(`INSERT OR IGNORE INTO trading_periods(shift,start_ms,slots,npc_staff)
    SELECT s.id,?,(SELECT count(*) FROM duty_slots WHERE service_shift_id=s.id AND staffing IN ('npc','player')),
      r.is_npc OR r.npc_staff
    FROM service_shifts s JOIN restaurants r ON r.id=s.restaurant_id
    WHERE s.id=? AND s.state='open' AND s.service_mode='open' AND s.door_locked=0 AND s.closes_at>?
    ON CONFLICT(shift,start_ms) DO UPDATE SET end_ms=NULL WHERE end_ms=excluded.start_ms`).run(at,shift,at);
  else db.prepare("UPDATE trading_periods SET end_ms=MAX(start_ms,?) WHERE shift=? AND end_ms IS NULL").run(at,shift);
}

// Close orphaned intervals before startup recovery releases old presences or
// advances the calendar. Use existing heartbeats, with no new tick writes.
export function recoverTrading(db:Database,now:number){
  db.prepare(`UPDATE trading_periods AS t SET end_ms=MAX(t.start_ms,MIN(?,MAX(
      COALESCE((SELECT MAX(last_seen_at) FROM shift_presences WHERE service_shift_id=t.shift),t.start_ms),
      COALESCE((SELECT MAX(end_ms) FROM staff_intervals WHERE shift=t.shift),t.start_ms))))
    WHERE t.end_ms IS NULL`).run(now);
}

export function resumeTrading(db:Database,now:number){
  for(const shift of db.prepare(`SELECT id FROM service_shifts WHERE state='open' AND service_mode='open'
    AND door_locked=0 AND closes_at>?`).all(now))trading(db,String(shift.id),true,now);
}

export function pauseTrading(db:Database,now:number){
  db.prepare("UPDATE trading_periods SET end_ms=MAX(start_ms,?) WHERE end_ms IS NULL").run(now);
}

type Period={shift:string,from:number,to:number,slots:number,npcStaff:boolean};
type Work={shift:string,from:number,to:number,worker:string};
// Sweep half-open intervals. Duplicate shifts, overlapping logins and reconnects
// cannot produce more than one share per person or one pool per restaurant.
export function dailyShares(open:Period[],work:Work[],place=1,venues=1){
  const times=new Map<number,Array<()=>void>>(),rooms=new Set<Period>(),workers=new Set<Work>();
  function intervals<T extends {from:number,to:number}>(items:T[],active:Set<T>){
    for(const item of items)if(item.to>item.from){
      for(const t of [item.from,item.to]){
        if(!times.has(t))times.set(t,[]);
        times.get(t)!.push(()=>t===item.from?active.add(item):active.delete(item));
      }
    }
  }
  intervals(open,rooms);
  intervals(work,workers);
  let tradingMs=0,totalMs=0,previous=0;
  const human=new Map<string,number>();
  for(const at of [...times.keys()].sort((a,b)=>a-b)){
    const dt=at-previous;
    if(rooms.size){
      tradingMs+=dt;
      const staff=new Set<string>();
      let covered=0;
      for(const room of rooms){
        if(room.npcStaff)covered=Math.max(covered,room.slots);
        for(const w of workers)if(room.shift===w.shift)staff.add(w.worker);
      }
      if(staff.size){
        // Each human takes one coworker's place when relief is on. Otherwise
        // vacancies contribute zero time, even between consecutive handoffs.
        const substitutes=Math.max(0,covered-staff.size);
        totalMs+=dt*(staff.size+substitutes);
        for(const id of staff)human.set(id,(human.get(id)??0)+dt);
      }
    }
    for(const fn of times.get(at)!)fn();
    previous=at;
  }
  const base=Math.min(100_000,Math.floor(10_000*tradingMs/HOUR));
  // First place (including ties) receives 100%, last receives 75%.
  const pool=Math.floor(base*(1-.25*(place-1)/Math.max(1,venues-1)));
  // A late login cannot cash in a day of empty employee slots. Even a
  // solo worker cannot draw more than the full hourly pool per hour worked.
  return {base,pool,totalMs,shares:[...human].map(([worker,ms])=>({
    worker,ms,cents:Math.floor(Math.min(pool*ms/totalMs,10_000*ms/HOUR))
  }))};
}

// A day is sealed in the same transaction as its credits. Open shifts that
// span midnight contribute only their overlap with each civil day.
export function settleDaily(db:Database,now:number){
  const today=worldDate(now).ordinal;
  transaction(db,()=>{
    const record=db.prepare("SELECT value FROM application_meta WHERE key='bonus_day'").get();
    const first=db.prepare("SELECT MIN(start_ms) t FROM trading_periods").get()?.t;
    const day0=record?Number(record.value):first==null?today:worldDate(Number(first)).ordinal;
    for(let day=day0;day<today;day++){
      const start=midnight(day),end=midnight(day+1);
      const periods=db.prepare(`SELECT t.shift,r.id house,r.region_id region,t.slots,t.npc_staff,MAX(t.start_ms,?) AS a,
        MIN(COALESCE(t.end_ms,?),s.closes_at,COALESCE(s.closed_at,?),?) AS b
        FROM trading_periods t JOIN service_shifts s ON s.id=t.shift JOIN restaurants r ON r.id=s.restaurant_id
        WHERE t.start_ms<? AND COALESCE(t.end_ms,?)>? AND s.closes_at>?`).all(start,end,end,end,end,end,start,start);
      if(!periods.length)continue;
      const scores=db.prepare(`SELECT r.id, r.region_id region, ROUND(AVG(v.rating),2) score
        FROM restaurant_reviews v JOIN restaurants r ON r.id=v.restaurant_id
        WHERE v.verified=1 AND v.created_at>=? AND v.created_at<? GROUP BY r.id`).all(start,end);
      const ranges=db.prepare(`SELECT worker,start_ms a,end_ms b FROM staff_intervals WHERE shift=? AND end_ms>? AND start_ms<?
        UNION ALL SELECT character_id,joined_at,MIN(last_seen_at+90000,?) FROM shift_presences
        WHERE service_shift_id=? AND kind='employee' AND left_at IS NULL AND joined_at<?`);
      const insert=db.prepare("INSERT OR IGNORE INTO daily_dividends VALUES(?,?,?,?,?,?,?,?,?,?)");
      for(const house of new Set(periods.map(p=>String(p.house)))){
        const list=periods.filter(p=>p.house===house),work:Work[]=[],open:Period[]=[];
        for(const {shift} of new Map(list.map(p=>[p.shift,p])).values()){
          for(const w of ranges.all(shift!,start,end,end,shift!,end))
            work.push({shift:String(shift),worker:String(w.worker),from:Number(w.a),to:Number(w.b)});
        }
        if(!work.length)continue;
        // An idle or training room cannot collect public funds.
        const traded=db.prepare(`SELECT 1 FROM service_tasks t JOIN service_shifts s ON t.service_shift_id=s.id
          WHERE s.restaurant_id=? AND t.activity_id='server-split-payment' AND t.state='completed'
          AND t.completed_at>=? AND t.completed_at<? LIMIT 1`).get(house,start,end);
        if(!traded)continue;
        for(const p of list)open.push({shift:String(p.shift),from:Number(p.a),to:Number(p.b),
          slots:Number(p.slots),npcStaff:Boolean(p.npc_staff)});
        const region=scores.filter(r=>r.region===list[0]!.region);
        const score=scores.find(r=>r.id===house)?.score;
        const place=1+region.filter(r=>Number(r.score)>Number(score??0)).length;
        const venues=region.length+Number(score==null);
        const {pool,shares,totalMs}=dailyShares(open,work,place,venues);
        for(const {worker,ms,cents} of shares){
          if(!cents || !insert.run(day,house,worker,place,venues,pool,ms/60000,totalMs/60000,cents,0).changes)continue;
          const due=creditShiftIncome(db,worker,cents);
          if(due)db.prepare("UPDATE daily_dividends SET contribution=? WHERE day=? AND house=? AND worker=?").run(due,day,house,worker);
        }
      }
    }
    db.prepare("INSERT OR REPLACE INTO application_meta(key,value) VALUES('bonus_day',?)").run(String(today));
    const boundary=midnight(today);
    db.prepare("DELETE FROM staff_intervals WHERE end_ms<=?").run(boundary);
    db.prepare(`DELETE FROM trading_periods WHERE end_ms<=? OR (end_ms IS NULL AND shift IN
      (SELECT id FROM service_shifts WHERE closes_at<=? OR closed_at<=?))`).run(boundary,boundary,boundary);
  });
}

export function bonusHistory(db:Database,id:string){
  return db.prepare(`SELECT d.*,r.name FROM daily_dividends d LEFT JOIN restaurants r ON r.id=d.house
    WHERE worker=? ORDER BY day DESC,house LIMIT 14`).all(id).map(({day,worker,...row})=>({...row,date:dateLabel(Number(day))}));
}
