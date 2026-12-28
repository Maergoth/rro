import type {Database,SeasonalEventDefinition} from "./types.js";
import {activeEvents,adjustedDemand} from "./calendar.js";
import type {ContentRegistry} from "./content.js";
import {getFurnitureEffects} from "./layout-service.js";
import {impact,property} from "./plots.js";
import {district} from "./opponents.js";
import {businessAddress} from "./city-world.js";
import {mealTraffic,menuProfile} from "./meal-periods.js";
import {regionalTime,waveBudget} from "./regional-time.js";
import {inspectionDraw} from "./sanitation.js";
import {advertisingBoost} from "./advertising.js";
import {seatingNow} from "./shift-prep.js";
import {addressPoint,distanceSquared,heightKm,localDraw,lotProfile,marketHub,neighborhood,pressure,radiusKm,weeklyListings,widthKm} from "./market-sites.js";
import {competitionBand,estimatedBuyoutCents,propertyCards,reputationGrade} from "./market-card.js";

export function marketTerms(row:Record<string,unknown>,events:SeasonalEventDefinition[]) {
  const resources:Record<string,number>=JSON.parse(String(row.resources_json));
  for(const event of events)for(const key of Object.keys(resources))
    resources[key]=Math.max(0,Math.min(100,resources[key]!+(event.modifiers[key]??0)));
  return {id:String(row.id),demand:adjustedDemand(Number(row.demand),events),costIndex:Number(row.cost_index),resources};
}

// The map previews a fully trading district. Actual service only competes
// with the houses taking customers during the same wave.
export function districtOverview(db:Database,reg:ContentRegistry,row:Record<string,unknown>,events:SeasonalEventDefinition[],now=Date.now()) {
  const terms=marketTerms(row,events),capacity=Number(row.capacity);
  const roster=district(db,terms.id);
  const streets=marketTerms(row,[]);
  const byCell=new Map(roster.map(r=>[Number(r.cell),r]));
  const values=propertyCards(db,reg,terms.id,terms.demand,now);
  const rivals=roster.map(r=>({...addressPoint(terms.id,Number(r.cell)),rating:Number(r.rating)}));
  const {listed,refreshAt}=weeklyListings(terms.id,capacity,new Set(rivals.map(r=>r.cell)),now);
  const cells=Array.from({length:capacity},(_,cell)=>{
    const area=neighborhood(terms,cell);
    const lot=lotProfile(streets,cell),shop=byCell.get(cell);
    const competition=pressure(area,rivals);
    const point={...area,address:businessAddress(terms.id,cell),competition,forSale:listed.has(cell),lotScore:lot.lotScore};
    if(!shop)return {...point,featuredPlot:lot.featuredPlot};
    const value=values.get(String(shop.id))!;
    const traffic=mealTraffic(value.profile,area);
    const pace={breakfast:traffic.breakfast.label,lunch:traffic.lunch.label,dinner:traffic.dinner.label};
    return {...point,pace,competitionBand:competitionBand(competition),reputationGrade:reputationGrade(Number(shop.rating)),
      propertyValueCents:estimatedBuyoutCents(value,lot,Number(shop.rating)),priceCents:value.profile.priceCents};
  });
  return {...terms,capacity,service:regionalTime(terms.id,now),market:{hub:marketHub(terms.id),widthKm,heightKm,radiusKm,cells,refreshAt},
    sites:roster.map(r=>{
      const location=cells[Number(r.cell)]!;
      return {...r,address:location.address,location};
    })};
}

// One regional wave per five real minutes. Each quiet NPC restaurant needs
// only one counter. The next wave overwrites it on that restaurant's first draw.
export const WAVE_MS=300_000;
export const MAX_EXISTING_VISIT_MS=8*60_000;
const idleNpc=`r.is_npc=1 AND r.status='active' AND NOT EXISTS (
  SELECT 1 FROM service_shifts s WHERE s.restaurant_id=r.id AND s.state IN ('crew-call','open','closing'))`;

// Called inside the allocator's transaction, with size capped to the wave remainder.
export function recordEstimate(db:Database,region:string,houseId:string,size:number,now=Date.now()){
  if(!Number.isSafeInteger(size) || size<=0)return false;
  const start=Math.floor(now/WAVE_MS)*WAVE_MS;
  return !!db.prepare(`INSERT INTO market_estimates(restaurant_id,region_id,wave_start,covers)
    SELECT r.id,r.region_id,?,? FROM restaurants r WHERE r.id=? AND r.region_id=? AND ${idleNpc}
    ON CONFLICT(restaurant_id) DO UPDATE SET wave_start=excluded.wave_start,
      covers=excluded.covers+CASE WHEN wave_start=excluded.wave_start THEN covers ELSE 0 END
    WHERE excluded.wave_start>=wave_start`).run(start,size,houseId,region).changes;
}

function nearbyIdle(db:Database,region:string,live:Record<string,unknown>[]){
  const rows=db.prepare(`SELECT r.id,r.rating,r.sanitation,r.inspection_warning_until,d.cell,
      r.concept,r.is_npc,r.build_width,m.mains_json,m.drinks_json,m.pricing,m.board_json
    FROM restaurants r JOIN district_sites d ON d.restaurant_id=r.id LEFT JOIN restaurant_menus m ON m.restaurant_id=r.id
    WHERE r.region_id=? AND ${idleNpc} ORDER BY d.cell`).all(region);
  const sites=rows.map(row=>({row,point:addressPoint(region,Number(row.cell))}));
  const selected=new Set<string>();
  for(const venue of live){
    const origin=addressPoint(region,Number(venue.cell));
    const nearest=sites.map(({row,point})=>({id:String(row.id),distance:distanceSquared(origin,point)}))
      .sort((a,b)=>a.distance-b.distance).slice(0,3);
    for(const rival of nearest)selected.add(rival.id);
  }
  // Shared neighbors compete only once, even if two venues are on the same street.
  return rows.filter(row=>selected.has(String(row.id)));
}

export function regionalMarket(db:Database,reg:ContentRegistry,region:string,now=Date.now(),estimate=false){
  const start=Math.floor(now/WAVE_MS)*WAVE_MS;
  const row=db.prepare("SELECT * FROM regions WHERE id=?").get(region);
  const terms=marketTerms(row??{id:region,demand:0,cost_index:0,resources_json:"{}"},activeEvents(reg,now));
  const service=regionalTime(region,now);
  const budget=waveBudget(terms.demand,service.rush);
  // Tables already seated when an idle house becomes live consume demand
  // once, in the wave which materialized them. Keep the indexed timestamp
  // range bounded even when this district has years of service history.
  const arrivals=db.prepare(`SELECT s.restaurant_id AS restaurant, SUM(p.size) AS covers
      FROM service_shifts s JOIN restaurants r ON s.restaurant_id=r.id JOIN parties p ON p.service_shift_id=s.id
      WHERE r.region_id=? AND p.party_kind='npc' AND p.created_at>=? AND p.created_at<?
      AND MAX(p.created_at,s.opened_at)>=? AND s.opened_at<? GROUP BY s.restaurant_id`)
      .all(region,start-MAX_EXISTING_VISIT_MS,start+WAVE_MS,start,start+WAVE_MS);
  const served=new Map(arrivals.map(row=>[String(row.restaurant),Number(row.covers)]));
  // Keep both sources even if a rival has since opened, closed or left the shortlist.
  const estimated=new Map<string,number>();
  for(const row of db.prepare("SELECT restaurant_id,covers FROM market_estimates WHERE region_id=? AND wave_start=?").all(region,start)){
    const id=String(row.restaurant_id),covers=Number(row.covers);
    estimated.set(id,covers);
    served.set(id,(served.get(id)??0)+covers);
  }
  const used=Array.from(served.values()).reduce((a,b)=>a+b,0);
  const live=db.prepare(`SELECT r.id,r.rating,r.sanitation,r.inspection_warning_until,d.cell,s.id AS shift,s.seating_limit,s.last_seating_minutes,s.opened_at,s.closes_at,s.manual_close,s.door_locked,
      r.concept,r.is_npc,r.build_width,m.mains_json,m.drinks_json,m.pricing,m.board_json,
      a.active_cents,a.renew_at,
      (SELECT MAX(p.created_at) FROM parties p WHERE p.service_shift_id=s.id AND p.party_kind='npc') AS lastArrival,
      (SELECT COUNT(*) FROM parties p WHERE p.service_shift_id=s.id AND p.departed_at IS NULL AND p.state<>'walked-out') AS active
      FROM restaurants r JOIN service_shifts s ON r.id=s.restaurant_id JOIN district_sites d ON d.restaurant_id=r.id
      LEFT JOIN restaurant_advertising a ON a.restaurant_id=r.id AND a.owner_id=r.owner_character_id AND r.is_npc=0
      LEFT JOIN restaurant_menus m ON m.restaurant_id=r.id WHERE r.region_id=? AND r.status='active' AND s.state='open' AND s.service_mode='open' AND s.closes_at>? ORDER BY r.id`).all(region,now);
  const venues=estimate && live.length ? live.concat(nearbyIdle(db,region,live)) : live;
  const rivals=venues.map(r=>({...addressPoint(region,Number(r.cell)),rating:Number(r.rating)}));
  const candidates=venues.map(row=>{
    const id=String(row.id);
    const idle=row.shift===undefined;
    // Idle rivals use public menu, rating, neighborhood and inspection history only.
    let rating=Number(row.rating),draw=1,capacityScale=1;
    if(!idle){
      const effects=getFurnitureEffects(db,reg,id);
      rating=rating*.72+effects.restaurantRating*.28;
      // A larger dining room can admit more groups concurrently, but still
      // competes for the same pool of guests and uses normal meal durations.
      capacityScale=Math.min(6,Math.max(1,effects.serviceModifiers.seats/40));
      const site=impact(property(db,id));
      draw=(row.pricing==="value"?1.15:1)*site.arrivalRate*(1+.025*site.access);
    }
    const area=neighborhood(terms,Number(row.cell));
    const location={...area,competition:pressure(area,rivals)};
    const pace=service.period==="off"?{draw:1,intervalSeconds:90}:
      mealTraffic(menuProfile(row,terms.demand),area)[service.period];
    // A lone venue still benefits between walk-ins. The shared wave, check
    // average, host admission limits and kitchen pacing never increase.
    const reach=Number(row.renew_at)>now?1+advertisingBoost(Number(row.active_cents))/100:1;
    draw*=pace.draw*Math.sqrt(capacityScale)*reach;
    const nextWalkInAt=row.lastArrival==null?0:Number(row.lastArrival)+Math.round(pace.intervalSeconds*1000/(capacityScale*reach));
    const attraction=inspectionDraw(row.inspection_warning_until,now);
    const weight=attraction*Math.max(.01,draw*rating*rating*(.5+Number(row.sanitation)/200)*localDraw(location));
    const seating=idle?null:seatingNow(row,now);
    const eligible=!seating || seating.seatingLimit===8 || Number(row.active)<seating.seatingLimit;
    return {id,shift:idle?"":String(row.shift),estimated:idle,location,attraction,covers:served.get(id)??0,eligible,
      lastSeatingReached:seating?.lastSeatingReached??false,weight,nextWalkInAt};
  });
  // A sole flagged venue cannot normalize its way back up to 100% draw.
  // When every house is flagged the other half prefer to stay home.
  const districtDraw=candidates.some(c=>c.attraction===1)?1:.5;
  const total=candidates.reduce((sum,c)=>sum+c.weight,0)/districtDraw;
  const places=candidates.map(c=>({...c,share:Math.round(1000*c.weight/total)/10,
    // Largest deficit first gives small houses a turn without rerolling the market.
    deficit:(used+3)*c.weight/total-c.covers}));
  const next=places.filter(c=>c.eligible).sort((a,b)=>b.deficit-a.deficit)[0];
  return {service,budget,used,served,estimated,remaining:Math.max(0,budget-used),resetsAt:start+WAVE_MS,places,next:used<budget?next:undefined};
}
