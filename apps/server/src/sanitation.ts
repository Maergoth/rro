import {randomInt} from "node:crypto";
import {transaction} from "./database.js";
import type {Database} from "./types.js";
import {PREP_MS} from "./shift-prep.js";

const surfaces={
  prep:{name:"Prep counter",mess:"Food scraps",limit:28},
  pass:{name:"Kitchen pass",mess:"Sauce splashes",limit:30},
  drinks:{name:"Drink station",mess:"Sticky rings",limit:24},
  floor:{name:"Dining floor",mess:"Footprints",limit:76},
  restroom:{name:"Restroom sink",mess:"Splashes",limit:16},
  "restroom-supplies":{name:"Restroom supplies",mess:"Low supplies",limit:12},
  grill:{name:"Grill",mess:"Grease",limit:24},
  sink:{name:"Dish station",mess:"Residue",limit:14},
  host:{name:"Host stand",mess:"Fingerprints",limit:42},
} as const;
type Station=keyof typeof surfaces | `chairs:${string}` | `table:${string}`;
type Row={restaurant_id:string;station:Station;label:string;uses:number;supplies_json:string|null};
type Inspection={at:number;findings:string[];change:number;invoiceChange?:number;score:number};
type Shift={id:string;restaurant_id:string;opened_at:number;closes_at:number};
type Offer=(station:Station,name:string)=>void;
const HOUR=3600000;
const area=(key:Station,label="")=>key.startsWith("chairs:")
  ? {name:label+" chairs",mess:"Crumbs",limit:14}
  : key.startsWith("table:") ? {name:label+" tabletop",mess:"Food and drink stains",limit:1}
  : surfaces[key as keyof typeof surfaces];
const loss=(key:Station,uses:number)=>Math.min(3,Math.floor(uses/area(key).limit))*2;

// A room shares one reserve across its sinks. Older stores recorded only
// visits, which used one of each item. A staff wash leaves the roll alone.
const capacity=2*surfaces["restroom-supplies"].limit;
type Supplies={paper:number;towels:number;soap:number};
function remaining(r?:Row):Supplies{
  if(r?.supplies_json)return JSON.parse(r.supplies_json);
  const left=Math.max(0,capacity-Number(r?.uses??0));
  return {paper:left,towels:left,soap:left};
}
function restroom(stock?:Row,dirt?:Row){
  return {...remaining(stock),capacity,
    cleanliness:Math.max(0,100-Math.ceil(100*(dirt?.uses??0)/(3*surfaces.restroom.limit)))};
}
export function restroomState(db:Database,house:string){
  const data=db.prepare("SELECT * FROM station_soil WHERE restaurant_id=? AND station IN ('restroom','restroom-supplies')")
    .all(house) as Row[];
  return restroom(data.find(r=>r.station==="restroom-supplies"),data.find(r=>r.station==="restroom"));
}

export type RestroomSurface="restroom"|"restroom-supplies";
export function restroomWork(db:Database,house:string,surface:RestroomSurface){
  const row=db.prepare("SELECT * FROM station_soil WHERE restaurant_id=? AND station=?").get(house,surface) as Row|undefined;
  if(!row?.uses)return;
  const name=surfaces[surface].name;
  if(surface==="restroom")return {name,early:row.uses<surfaces.restroom.limit};
  const stock=remaining(row);
  const refill={paper:capacity-stock.paper,towels:capacity-stock.towels,soap:capacity-stock.soap};
  // Employee hand washing never consumes rolls, so a worker cannot
  // manufacture credit by washing and immediately topping up the cabinet.
  return {name,refill,early:refill.paper<surfaces["restroom-supplies"].limit};
}

export function outOfSoap(db:Database,house:string){
  return !restroomState(db,house).soap;
}

function useSupplies(db:Database,house:string,amount:number,offer:Offer,wash=false){
  const station="restroom-supplies";
  const current=db.prepare("SELECT * FROM station_soil WHERE restaurant_id=? AND station=?").get(house,station) as Row|undefined;
  const stock=remaining(current);
  if(!wash)stock.paper=Math.max(0,stock.paper-amount);
  stock.towels=Math.max(0,stock.towels-amount);
  stock.soap=Math.max(0,stock.soap-amount);
  const prior=Number(current?.uses??0);
  const uses=Math.max(prior,capacity-Math.min(stock.paper,stock.towels,stock.soap));
  db.prepare(`INSERT INTO station_soil(restaurant_id,station,label,uses,supplies_json) VALUES (?,?,'',?,?)
    ON CONFLICT(restaurant_id,station) DO UPDATE SET uses=excluded.uses,supplies_json=excluded.supplies_json`)
    .run(house,station,uses,JSON.stringify(stock));
  penalize(db,house,station,offer,uses,prior,"");
}

export function useBasin(db:Database,house:string,offer:Offer){
  useSupplies(db,house,1,offer,true);
}

export function useRestroom(db:Database,house:string,offer:Offer,visits:number){
  useStation(db,house,"restroom",offer,visits);
  useStation(db,house,"restroom-supplies",offer,visits);
}

export function inUse(db:Database,id:string,station:unknown){
  if(typeof station!=="string" || !/^(chairs|table):/.test(station))return false;
  const table=station.slice(station.indexOf(":")+1);
  return !!db.prepare(`SELECT 1 FROM (SELECT party_id,object_id FROM party_tables UNION ALL
    SELECT party_id,object_id FROM party_group_tables WHERE ordinal>0) pt JOIN parties p ON pt.party_id=p.id
    WHERE p.service_shift_id=? AND pt.object_id=? AND p.departed_at IS NULL AND p.state<>'walked-out'
    UNION ALL SELECT 1 FROM training_tables WHERE service_shift_id=? AND object_id=? LIMIT 1`)
    .get(id,table,id,table);
}

export function chairLoss(db:Database,house:string,tableObjectId:string){
  const key=`chairs:${tableObjectId}` as const;
  const r=db.prepare("SELECT uses FROM station_soil WHERE restaurant_id=? AND station=?").get(house,key);
  return loss(key,Number(r?.uses??0));
}

export function dirtyTable(db:Database,house:string,object:string){
  return !!db.prepare("SELECT 1 FROM station_soil WHERE restaurant_id=? AND station=? AND uses>=1")
    .get(house,"table:"+object);
}

function report(db:Database,id:string):Inspection|undefined {
  const row=db.prepare(`SELECT result_json FROM sanitation_visits
    WHERE shift_id=? AND visited_at IS NOT NULL ORDER BY hour DESC LIMIT 1`).get(id);
  return row?JSON.parse(String(row.result_json)):undefined;
}

// A failure halves the house's appeal until the next successful visit or
// one real day. A clean but empty room cannot reverse a warning or change the bill.
export const WARNING_MS=86400000;
export function inspectionDraw(until:unknown,now:number){
  return Number(until)>now ? 0.5 : 1;
}
function invoiceChange(db:Database,id:string){
  const adjustment=db.prepare(`SELECT json_extract(result_json,'$.change') AS delta FROM sanitation_visits
    WHERE shift_id=? AND visited_at IS NOT NULL AND json_extract(result_json,'$.change')<>0
    ORDER BY hour DESC LIMIT 1`).get(id);
  return Number(adjustment?.delta??0);
}

export function inspectionCleaning(db:Database,id:string,base:number){
  const delta=invoiceChange(db,id);
  return Math.round(base*(100+delta)/100);
}

function rows(db:Database,house:string){
  return db.prepare("SELECT * FROM station_soil WHERE restaurant_id=? ORDER BY station").all(house) as Row[];
}

// Call once inside the transaction that posts the shift or unattended day.
// A projection, a closed date and an unpaid invoice leave every station alone.
export function applyPaidCleaning(db:Database,house:string,chargedCents:number){
  if(!(chargedCents>0))return;
  const soil=rows(db,house);
  if(!soil.length)return;
  const update=db.prepare("UPDATE station_soil SET uses=? WHERE restaurant_id=? AND station=?");
  let recovered=0;
  for(const r of soil){
    if(r.station==="restroom-supplies" || r.station==="restroom")continue;
    // SQLite keeps nonintegral values as REAL in this non-strict table.
    // Retain a fifth even for tiny loads. At six decimal places repeated
    // cleaning can still reach zero, without a permanent one-use floor.
    const remaining=Math.round(r.uses/5*1_000_000)/1_000_000;
    recovered+=loss(r.station,r.uses)-loss(r.station,remaining);
    if(remaining)update.run(remaining,house,r.station);
    else db.prepare("DELETE FROM station_soil WHERE restaurant_id=? AND station=?").run(house,r.station);
  }
  // Restore only cleared dirt thresholds. Incidents and unrelated costs stand.
  if(recovered)db.prepare("UPDATE restaurants SET sanitation=MIN(100,sanitation+?) WHERE id=?").run(recovered,house);
}

export function walkAreas(db:Database,house:string,id:string){
  const soil=new Map(rows(db,house).map(r=>[r.station,r]));
  const active=new Map(db.prepare(`SELECT id,json_extract(context_json,'$.surface') surface FROM service_tasks
    WHERE service_shift_id=? AND state IN ('open','claimed') AND json_extract(context_json,'$.surface') IS NOT NULL`)
    .all(id).map(t=>[t.surface,String(t.id)]));
  const all=new Set<Station>([...Object.keys(surfaces) as Station[],...soil.keys()]);
  return Array.from(all,station=>{
    const row=soil.get(station),{name:label,mess}=area(station,row?.label);
    const uses=row?.uses??0;
    return {station,label,mess,uses:Math.ceil(uses),loss:loss(station,uses),inUse:inUse(db,id,station),taskId:active.get(station)??""};
  }).sort((a,b)=>b.loss-a.loss || b.uses-a.uses);
}

export function sanitationState(db:Database,house:string,id:string){
  const soil=rows(db,house);
  const stations=soil.map(r=>{
    const {name,mess}=area(r.station,r.label);
    const amount=loss(r.station,r.uses);
    return {key:r.station,name,mess:r.station==="restroom-supplies" && amount>=4?"Out of soap":mess,loss:amount};
  }).filter(s=>s.loss>0).sort((a,b)=>b.loss-a.loss);
  return {stations,visit:report(db,id)??null,
    restroom:restroom(soil.find(r=>r.station==="restroom-supplies"),soil.find(r=>r.station==="restroom"))};
}

// Resume only work still over its threshold. A removed table takes its dirt with it.
export function reopenSurfaces(db:Database,house:string,offer:Offer){
  for(const r of rows(db,house)){
    if(/^(chairs|table):/.test(r.station) && !db.prepare("SELECT 1 FROM object_instances WHERE id=? AND restaurant_id=?")
        .get(r.station.slice(r.station.indexOf(":")+1),house)){
      wipeStation(db,house,r.station);
      continue;
    }
    if(loss(r.station,r.uses))offer(r.station,area(r.station,r.label).name);
  }
}

export function useStation(db:Database,house:string,station:Station,offer:Offer,amount=1,label=""){
  if(!(amount>0))return;
  if(station==="restroom-supplies")return useSupplies(db,house,amount,offer);
  const row=db.prepare(`INSERT INTO station_soil(restaurant_id,station,uses,label) VALUES (?,?,?,?)
    ON CONFLICT(restaurant_id,station) DO UPDATE SET uses=uses+excluded.uses,label=excluded.label RETURNING uses`)
    .get(house,station,amount,label)!;
  penalize(db,house,station,offer,Number(row.uses),Number(row.uses)-amount,label);
}

function penalize(db:Database,house:string,station:Station,offer:Offer,uses:number,before:number,label:string){
  const prior=loss(station,before),delta=loss(station,uses)-prior;
  if(!delta)return;
  db.prepare("UPDATE restaurants SET sanitation=MAX(0,sanitation-?) WHERE id=?").run(delta,house);
  if(!prior)offer(station,area(station,label).name);
}

export function wipeStation(db:Database,house:string,station:Station){
  const row=db.prepare("DELETE FROM station_soil WHERE restaurant_id=? AND station=? RETURNING uses")
    .get(house,station);
  if(!row)return 0;
  const recover=loss(station,Number(row.uses));
  const before=Number(db.prepare("SELECT sanitation FROM restaurants WHERE id=?").get(house)!.sanitation);
  const restored=Math.min(100-before,recover);
  db.prepare("UPDATE restaurants SET sanitation=sanitation+? WHERE id=?").run(restored,house);
  return restored;
}

// Only the server ever sees the schedule. One draw for each booked hour.
// Storing a null appointment is deliberate. Reconnecting cannot reroll it.
export function inspectionTick(db:Database,shift:Shift,now:number){
  if(now<shift.opened_at || now>=shift.closes_at)return false;
  const hour=Math.floor((now-shift.opened_at)/HOUR);
  const start=shift.opened_at+hour*HOUR;
  let slot=db.prepare("SELECT due_at,visited_at FROM sanitation_visits WHERE shift_id=? AND hour=?").get(shift.id,hour);
  if(!slot){
    const earliest=start+(hour===0?PREP_MS:0);
    const end=Math.min(start+HOUR,shift.closes_at);
    const due=end>earliest && randomInt(100)<65 ? randomInt(earliest,end) : null;
    slot=db.prepare("INSERT INTO sanitation_visits(shift_id,hour,due_at) VALUES(?,?,?) RETURNING due_at,visited_at")
      .get(shift.id,hour,due)!;
  }
  if(slot.visited_at!==null || slot.due_at===null || now<Number(slot.due_at))return false;
  return transaction(db,()=>{
    const state=sanitationState(db,shift.restaurant_id,shift.id);
    const findings:string[]=[];
    for(const s of state.stations)if(s.loss>=4)findings.push(s.name);
    // A fresh spill or an ordinary working rack does not fail an inspection.
    const outstanding=db.prepare(`SELECT DISTINCT json_extract(context_json,'$.cleanup') issue
      FROM service_tasks WHERE service_shift_id=? AND state IN ('open','claimed') AND created_at<=?
      AND json_extract(context_json,'$.cleanup') IN ('spills','maintenance','trash')`).all(shift.id,now-30000);
    for(const r of outstanding){
      if(r.issue==="spills")findings.push("Unresolved spill");
      if(r.issue==="maintenance")findings.push("Unresolved repair");
      if(r.issue==="trash" && Number(db.prepare("SELECT trash FROM shift_cleanup WHERE shift_id=?").get(shift.id)?.trash)>=24)
        findings.push("Overflowing waste");
    }
    const score=Number(db.prepare("SELECT sanitation FROM restaurants WHERE id=?").get(shift.restaurant_id)!.sanitation);
    const active=db.prepare(`SELECT 1 FROM parties WHERE service_shift_id=?
      AND departed_at IS NULL AND state NOT IN ('departed','walked-out') LIMIT 1`).get(shift.id);
    const change=findings.length?50:active?-25:0;
    const visit:Inspection={at:now,findings,change,score};
    if(!change)visit.invoiceChange=invoiceChange(db,shift.id);
    const recorded=db.prepare(`UPDATE sanitation_visits SET visited_at=?,result_json=?
      WHERE shift_id=? AND hour=? AND visited_at IS NULL`).run(now,JSON.stringify(visit),shift.id,hour).changes;
    if(recorded && change!==0)db.prepare("UPDATE restaurants SET inspection_warning_until=? WHERE id=?")
      .run(change>0?now+WARNING_MS:0,shift.restaurant_id);
    return !!recorded;
  });
}
