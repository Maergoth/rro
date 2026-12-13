import type {Database} from "./types.js";
import {activeEvents,adjustedDemand} from "./calendar.js";
import type {ContentRegistry} from "./content.js";
import {getFurnitureEffects} from "./layout-service.js";
import {impact,property} from "./plots.js";

// One regional wave per five real minutes. The parties table is the durable receipt.
// Counting historical arrivals prevents a departure, shift close or restart refilling the pool.
export const WAVE_MS=300_000;
export function regionalMarket(db:Database,reg:ContentRegistry,region:string,now=Date.now()){
  const start=Math.floor(now/WAVE_MS)*WAVE_MS;
  const demand=Number(db.prepare("SELECT demand FROM regions WHERE id=?").get(region)?.demand??0);
  const budget=24+Math.floor(adjustedDemand(demand,activeEvents(reg,now))*.6);
  const arrivals=db.prepare(`SELECT s.restaurant_id AS restaurant, SUM(p.size) AS covers
      FROM service_shifts s JOIN restaurants r ON s.restaurant_id=r.id JOIN parties p ON p.service_shift_id=s.id
      WHERE r.region_id=? AND p.party_kind='npc' AND p.created_at>=? AND p.created_at<? GROUP BY s.restaurant_id`)
      .all(region,start,start+WAVE_MS);
  const served=new Map(arrivals.map(row=>[String(row.restaurant),Number(row.covers)]));
  const used=Array.from(served.values()).reduce((a,b)=>a+b,0);
  const live=db.prepare(`SELECT r.id,r.rating,r.sanitation,s.id AS shift,
      (SELECT COUNT(*) FROM parties p WHERE p.service_shift_id=s.id AND p.departed_at IS NULL) AS active
      FROM restaurants r JOIN service_shifts s ON r.id=s.restaurant_id
      WHERE r.region_id=? AND r.status='active' AND s.state='open' AND s.closes_at>? ORDER BY r.id`).all(region,now);
  const candidates=live.map(row=>{
    const id=String(row.id);
    const venue=getFurnitureEffects(db,reg,id);
    const rating=Number(row.rating)*.72+venue.restaurantRating*.28;
    const site=impact(property(db,id));
    const weight=Math.max(.01,rating*rating*(.5+Number(row.sanitation)/200)*site.arrivalRate*(1+.025*site.access));
    return {id,shift:String(row.shift),covers:served.get(id)??0,eligible:Number(row.active)<8,weight};
  });
  const total=candidates.reduce((sum,c)=>sum+c.weight,0);
  const places=candidates.map(c=>({...c,share:Math.round(1000*c.weight/total)/10,
    // Largest deficit first gives small houses a turn without rerolling the market.
    deficit:(used+3)*c.weight/total-c.covers}));
  const next=places.filter(c=>c.eligible).sort((a,b)=>b.deficit-a.deficit)[0];
  return {budget,used,served,remaining:Math.max(0,budget-used),resetsAt:start+WAVE_MS,places,next:used<budget?next:undefined};
}
