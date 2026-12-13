import {ApiError,type Database} from "./types.js";
import {addressPoint,distanceSquared,weeklyListings} from "./market-sites.js";

export const PROTECTION_WINS=3;
export function victories(db:Database,house:string){
  return Number(db.prepare("SELECT COUNT(DISTINCT rival_id) AS n FROM rival_attempts WHERE house_id=? AND won=1").get(house)?.n??0);
}

// Ten licenses per operator expansion. Their stable IDs are independent of
// both their street locations and the construction grid inside a restaurant.
export const ADDRESS_COLUMNS=10;
function address(db:Database,region:string,requested:unknown,listedOnly:boolean){
  const capacity=Number(db.prepare("SELECT capacity FROM regions WHERE id=?").get(region)?.capacity??0);
  const used=new Set(db.prepare("SELECT cell FROM district_sites WHERE region_id=?").all(region).map(r=>Number(r.cell)));
  const sale=listedOnly?weeklyListings(region,capacity,used).listed:null;
  const valid=(i:number)=>Number.isInteger(i)&&i>=0&&i<capacity&&!used.has(i)&&(!sale||sale.has(i));
  if(requested!==undefined){
    if(typeof requested!=="number"||!valid(requested))throw new ApiError(409,"Site unavailable. Refresh the district and pick another address.");
    return requested;
  }
  for(let i=0;i<capacity;i++)if(valid(i))return i;
  throw new ApiError(409,"No available listings in this region.");
}
export function freeAddress(db:Database,region:string,requested?:unknown){
  return address(db,region,requested,true);
}
export function placeHouse(db:Database,id:string,region:string,requested?:unknown){
  const cell=freeAddress(db,region,requested);
  db.prepare("INSERT INTO district_sites(restaurant_id,region_id,cell) VALUES (?,?,?)").run(id,region,cell);
  return cell;
}
export function syncSites(db:Database){
  db.exec("DELETE FROM district_sites WHERE restaurant_id IN (SELECT id FROM restaurants WHERE status<>'active')");
  const missing=db.prepare(`SELECT r.id,r.region_id,r.is_npc FROM restaurants r LEFT JOIN district_sites s ON s.restaurant_id=r.id
    WHERE s.restaurant_id IS NULL AND r.status='active' ORDER BY r.region_id,r.is_npc DESC,r.id`).all();
  for(const row of missing){
    const region=String(row.region_id);
    let wanted:number|undefined;
    if(row.is_npc){
      const n=Number(db.prepare("SELECT capacity FROM regions WHERE id=?").get(region)!.capacity);
      const used=new Set(db.prepare("SELECT cell FROM district_sites WHERE region_id=?").all(region).map(r=>r.cell));
      // Stagger pairs of venues on alternating streets.
      for(let start=0;start<n;start+=5){
        const cell=start+(Math.floor(start/10)%2?3:1);
        if(cell<n&&!used.has(cell)){wanted=cell;break;}
      }
    }
    // Migration and world seeding restore existing titles before any sales.
    const cell=address(db,region,wanted,false);
    db.prepare("INSERT INTO district_sites(restaurant_id,region_id,cell) VALUES (?,?,?)").run(row.id!,region,cell);
  }
}
export function district(db:Database,region:string){
  return db.prepare(`SELECT d.cell,r.id,r.name,r.concept,r.rating,r.is_npc AS npc,
    EXISTS(SELECT 1 FROM service_shifts s WHERE s.restaurant_id=r.id AND s.state='open' AND s.service_mode='open' AND s.closes_at>?) AS serving
    FROM district_sites d JOIN restaurants r ON r.id=d.restaurant_id
    WHERE d.region_id=? AND r.status='active' ORDER BY d.cell`).all(Date.now(),region);
}
export function opposition(db:Database,region:string,house="",preview?:number){
  const roster=db.prepare(`SELECT r.id,r.name,d.cell,
    EXISTS(SELECT 1 FROM rival_attempts a WHERE a.house_id=? AND a.rival_id=r.id AND won=1) AS cleared
    FROM restaurants r JOIN district_sites d ON d.restaurant_id=r.id
    WHERE r.region_id=? AND r.is_npc=1 AND r.status='active' ORDER BY d.cell`).all(house,region);
  const origin=db.prepare("SELECT cell FROM district_sites WHERE restaurant_id=?").get(house);
  const site=origin?Number(origin.cell):freeAddress(db,region,preview);
  const point=addressPoint(region,site);
  const distance=(n:number)=>distanceSquared(point,addressPoint(region,n));
  const ordered=roster.sort((a,b)=>distance(Number(a.cell))-distance(Number(b.cell))||Number(a.cell)-Number(b.cell));
  const remaining=ordered.filter(r=>!r.cleared);
  const nearby=remaining.concat(ordered.filter(r=>r.cleared)).slice(0,3);
  const wins=house?victories(db,house):0;
  const target=remaining[0];
  return {site,wins,total:roster.length,nearby,protected:wins<PROTECTION_WINS,
    target:target?{id:String(target.id),name:String(target.name),quality:Math.min(85,70+5*wins)}:null};
}

export function recordOpponent(db:Database,shift:string,house:string,plan:ReturnType<typeof opposition>,needed:number){
  if(!plan.target)return;
  db.prepare("INSERT INTO rival_attempts (shift_id,house_id,rival_id,threshold,needed) VALUES (?,?,?,?,?)")
    .run(shift,house,plan.target.id,plan.target.quality,needed);
}

// This runs in the same transaction as financial settlement. Only jobs completed
// by a worker count. A guest-only rehearsal can never clear a local opponent.
export function settleOpponent(db:Database,shift:string){
  const match=db.prepare("SELECT threshold,needed FROM rival_attempts WHERE shift_id=? AND won IS NULL").get(shift);
  if(!match)return;
  const totals=db.prepare(`SELECT COUNT(*) AS n,AVG(1.0*score_total/action_count) AS q
    FROM service_tasks WHERE service_shift_id=? AND state='completed' AND claimed_by_character_id IS NOT NULL AND action_count>0`).get(shift)!;
  const reviewed=db.prepare(`SELECT 1 FROM restaurant_reviews v JOIN parties p ON p.id=v.party_id
    WHERE p.service_shift_id=? LIMIT 1`).get(shift);
  const won=Number(match.needed)>0 && Number(totals.n)>=Number(match.needed)
    && Math.round(Number(totals.q))>=Number(match.threshold) && !!reviewed;
  db.prepare("UPDATE rival_attempts SET won=? WHERE shift_id=? AND won IS NULL").run(Number(won),shift);
}

export function houseChallenge(db:Database,house:string){
  const record=db.prepare(`SELECT a.threshold AS quality,a.needed,a.won,r.name FROM rival_attempts a
    JOIN restaurants r ON r.id=a.rival_id WHERE a.house_id=? ORDER BY a.rowid DESC LIMIT 1`).get(house);
  const wins=victories(db,house);
  return {wins,protected:protectedHouse(db,house),record:record??null};
}

export function protectedHouse(db:Database,id:string){
  return db.prepare("SELECT is_npc FROM restaurants WHERE id=?").get(id)?.is_npc===0 && victories(db,id)<PROTECTION_WINS;
}

// Operator capability only. Compare-and-swap makes a repeated command harmless.
export function expandDistrict(db:Database,region:string,expected:number,rows:number){
  const capacity=expected+ADDRESS_COLUMNS*rows;
  if(!Number.isSafeInteger(expected)||expected<=0||!Number.isSafeInteger(rows)||rows<=0||capacity>10000)
    throw new ApiError(400,"Add whole rows of ten, up to 10,000 addresses per district.");
  const result=db.prepare("UPDATE regions SET capacity=? WHERE id=? AND capacity=?").run(capacity,region,expected);
  if(!result.changes)throw new ApiError(409,"Unknown district or capacity changed. Check the map and try again.");
  return capacity;
}
