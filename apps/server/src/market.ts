import type {Database,SeasonalEventDefinition} from "./types.js";
import {activeEvents,adjustedDemand} from "./calendar.js";
import type {ContentRegistry} from "./content.js";
import {getFurnitureEffects} from "./layout-service.js";
import {impact,property} from "./plots.js";
import {district} from "./opponents.js";
import {regionalTime,waveBudget} from "./regional-time.js";
import {inspectionDraw} from "./sanitation.js";
import {seatingNow} from "./shift-prep.js";
import {addressPoint,heightKm,localDraw,marketHub,neighborhood,pressure,radiusKm,weeklyListings,widthKm} from "./market-sites.js";

export function marketTerms(row:Record<string,unknown>,events:SeasonalEventDefinition[]) {
  const resources:Record<string,number>=JSON.parse(String(row.resources_json));
  for(const event of events)for(const key of Object.keys(resources))
    resources[key]=Math.max(0,Math.min(100,resources[key]!+(event.modifiers[key]??0)));
  return {id:String(row.id),demand:adjustedDemand(Number(row.demand),events),costIndex:Number(row.cost_index),resources};
}

// The map previews a fully trading district. Actual service only competes
// with the houses taking customers during the same wave.
export function districtOverview(db:Database,row:Record<string,unknown>,events:SeasonalEventDefinition[],now=Date.now()) {
  const terms=marketTerms(row,events),capacity=Number(row.capacity);
  const roster=district(db,terms.id);
  const rivals=roster.map(r=>({...addressPoint(terms.id,Number(r.cell)),rating:Number(r.rating)}));
  const {listed,refreshAt}=weeklyListings(terms.id,capacity,new Set(rivals.map(r=>r.cell)),now);
  const cells=Array.from({length:capacity},(_,cell)=>{
    const area=neighborhood(terms,cell);
    return {...area,competition:pressure(area,rivals),forSale:listed.has(cell)};
  });
  return {...terms,capacity,service:regionalTime(terms.id,now),market:{hub:marketHub(terms.id),widthKm,heightKm,radiusKm,cells,refreshAt},
    sites:roster.map(r=>({...r,location:cells[Number(r.cell)]!}))};
}

// One regional wave per five real minutes. The parties table is the durable receipt.
// Counting historical arrivals prevents a departure, shift close or restart refilling the pool.
export const WAVE_MS=300_000;
export function regionalMarket(db:Database,reg:ContentRegistry,region:string,now=Date.now()){
  const start=Math.floor(now/WAVE_MS)*WAVE_MS;
  const row=db.prepare("SELECT * FROM regions WHERE id=?").get(region);
  const terms=marketTerms(row??{id:region,demand:0,cost_index:0,resources_json:"{}"},activeEvents(reg,now));
  const service=regionalTime(region,now);
  const budget=waveBudget(terms.demand,service.rush);
  const arrivals=db.prepare(`SELECT s.restaurant_id AS restaurant, SUM(p.size) AS covers
      FROM service_shifts s JOIN restaurants r ON s.restaurant_id=r.id JOIN parties p ON p.service_shift_id=s.id
      WHERE r.region_id=? AND p.party_kind='npc' AND p.created_at>=? AND p.created_at<? GROUP BY s.restaurant_id`)
      .all(region,start,start+WAVE_MS);
  const served=new Map(arrivals.map(row=>[String(row.restaurant),Number(row.covers)]));
  const used=Array.from(served.values()).reduce((a,b)=>a+b,0);
  const live=db.prepare(`SELECT r.id,r.rating,r.sanitation,r.inspection_warning_until,d.cell,s.id AS shift,s.seating_limit,s.last_seating_minutes,s.closes_at,m.pricing,
      (SELECT COUNT(*) FROM parties p WHERE p.service_shift_id=s.id AND p.departed_at IS NULL) AS active
      FROM restaurants r JOIN service_shifts s ON r.id=s.restaurant_id JOIN district_sites d ON d.restaurant_id=r.id
      LEFT JOIN restaurant_menus m ON m.restaurant_id=r.id WHERE r.region_id=? AND r.status='active' AND s.state='open' AND s.service_mode='open' AND s.closes_at>? ORDER BY r.id`).all(region,now);
  const rivals=live.map(r=>({...addressPoint(region,Number(r.cell)),rating:Number(r.rating)}));
  const candidates=live.map(row=>{
    const id=String(row.id);
    const venue=getFurnitureEffects(db,reg,id);
    const rating=Number(row.rating)*.72+venue.restaurantRating*.28;
    const site=impact(property(db,id));
    const area=neighborhood(terms,Number(row.cell));
    const location={...area,competition:pressure(area,rivals)};
    // Value draws a bigger share of the finite regional crowd.
    const appeal=row.pricing==="value"?1.15:1;
    const attraction=inspectionDraw(row.inspection_warning_until,now);
    const weight=attraction*Math.max(.01,appeal*rating*rating*(.5+Number(row.sanitation)/200)*site.arrivalRate*(1+.025*site.access)*localDraw(location));
    return {id,shift:String(row.shift),location,attraction,covers:served.get(id)??0,eligible:Number(row.active)<seatingNow(row,now).seatingLimit,weight};
  });
  // A sole flagged venue cannot normalize its way back up to 100% draw.
  // When every house is flagged the other half prefer to stay home.
  const districtDraw=candidates.some(c=>c.attraction===1)?1:.5;
  const total=candidates.reduce((sum,c)=>sum+c.weight,0)/districtDraw;
  const places=candidates.map(c=>({...c,share:Math.round(1000*c.weight/total)/10,
    // Largest deficit first gives small houses a turn without rerolling the market.
    deficit:(used+3)*c.weight/total-c.covers}));
  const next=places.filter(c=>c.eligible).sort((a,b)=>b.deficit-a.deficit)[0];
  return {service,budget,used,served,remaining:Math.max(0,budget-used),resetsAt:start+WAVE_MS,places,next:used<budget?next:undefined};
}
