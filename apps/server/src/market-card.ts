import type {Database} from "./types.js";
import {invoiceDefinition} from "./equipment-ranks.js";
import type {ContentRegistry} from "./content.js";
import {buildRate,landValueCents,type Plot} from "./plots.js";
import {classic,defaultFurnishings,roomPlan} from "./room-plans.js";
import {roomValue} from "./venue-rooms.js";
import {venueFormat} from "./npc-venues.js";
import {menuProfile} from "./meal-periods.js";
import {commercialSite} from "./commercial-site-record.js";

export function competitionBand(pressure:number){
  return pressure>=38?"High":pressure>=20?"Medium":"Low";
}

export function reputationGrade(rating:number){
  return rating>=4.5?"A":rating>=4?"B":rating>=3?"C":rating>=2?"D":"F";
}

type Appraisal={plot:Plot|null,building:number,contents:number,sales:number};

// Game valuation only. Keep cash, debt and operating history private.
// Goodwill rewards reputation and the last 30 days of settled business.
// Buying stock or markup alone cannot increase the goodwill component.
export function estimatedBuyoutCents(value:Appraisal,lot:{featuredPlot:number,lotScore:number},rating:number){
  const premises=landValueCents(value.plot,lot.featuredPlot,lot.lotScore)+value.building;
  const reputation=Math.max(0,Math.min(1,(rating-1)/4));
  const goodwill=value.building?reputation*(.20*premises+Math.min(.30*premises,.10*value.sales)):0;
  return 100*Math.round((premises+value.contents+goodwill)/100);
}

// One aggregate per district, independent of the live customer allocator.
export function propertyCards(db:Database,reg:ContentRegistry,region:string,demand:number,now:number){
  const surfaces=new Map(reg.content.construction.surfaces.map(v=>[v.id,v.costCents]));
  const walls=new Map(reg.content.construction.wallStyles.map(v=>[v.id,v.costCents]));
  const supplies=new Map(reg.supplies.flatMap(s=>s.variants.map(v=>[v.key,v.priceCents] as const)));
  const values=new Map<string,number>();
  const floorCount=new Map<string,number>();
  const furnished=new Set<string>();
  for(const row of db.prepare(`WITH shops AS (SELECT id FROM restaurants WHERE region_id=? AND status='active')
    SELECT restaurant_id,source,sku,COUNT(*) AS n FROM house_assets JOIN shops ON shops.id=restaurant_id
      WHERE released_at IS NULL GROUP BY restaurant_id,source,sku
    UNION ALL SELECT restaurant_id,'floor',surface_id,COUNT(*) FROM floor_cells JOIN shops ON shops.id=restaurant_id
      GROUP BY restaurant_id,surface_id
    UNION ALL SELECT restaurant_id,'wall',wall_style_id,COUNT(*) FROM wall_edges JOIN shops ON shops.id=restaurant_id
      GROUP BY restaurant_id,wall_style_id`).all(region)){
    const id=String(row.restaurant_id),sku=String(row.sku);
    if(row.source==="floor"){
      furnished.add(id);
      floorCount.set(id,(floorCount.get(id)??0)+Number(row.n));
    }
    const cost=row.source==="house_stock"?reg.roleEquipmentById.get(sku)?.priceCents
      :row.source==="object_instances"?invoiceDefinition(reg.furnitureById,sku)?.costCents
      :row.source==="floor"?surfaces.get(sku):row.source==="wall"?walls.get(sku):supplies.get(sku);
    values.set(id,(values.get(id)??0)+(cost??0)*Number(row.n));
  }
  const cards=new Map<string,Appraisal&{profile:ReturnType<typeof menuProfile>}>();
  for(const row of db.prepare(`SELECT r.id,r.concept,r.style,r.build_width,r.build_height,r.is_npc,p.site_json,
      EXISTS(SELECT 1 FROM commercial_sites cs WHERE cs.restaurant_id=r.id) custom_lot,
      m.mains_json,m.drinks_json,m.pricing,m.board_json,
      (SELECT TOTAL(amount_cents) FROM ledger_entries WHERE restaurant_id=r.id
        AND category IN ('shift-revenue','npc-sales') AND created_at>? AND created_at<=?) AS sales,
      (SELECT SUM(portions*unit_cents) FROM protein_lots WHERE restaurant_id=r.id AND (expires_at IS NULL OR expires_at>?)) AS meats,
      (SELECT SUM(units*whole_cents) FROM protein_whole_lots WHERE restaurant_id=r.id AND (expires_at IS NULL OR expires_at>?)) AS cuts,
      (SELECT SUM(quantity*unit_cents) FROM ingredient_lots WHERE restaurant_id=r.id AND (expires_at IS NULL OR expires_at>?)) AS produce
    FROM restaurants r LEFT JOIN restaurant_menus m ON m.restaurant_id=r.id
    LEFT JOIN restaurant_plots p ON p.restaurant_id=r.id
    WHERE r.region_id=? AND r.status='active'`).all(now-30*86400000,now,now,now,now,region)){
    const id=String(row.id),w=Number(row.build_width),h=Number(row.build_height);
    let cents=(values.get(id)??0)+Number(row.meats)+Number(row.cuts)+Number(row.produce);
    if(row.is_npc&&!furnished.has(id)&&w&&h){
      const format=venueFormat(id,w);
      const front=format?.split??Math.floor(w*.62),full=w>=24&&h>=16;
      const plan=full?roomPlan(String(row.concept),String(row.style),format):classic;
      const diningWalls=2*front+h;
      cents+=h*(front*(surfaces.get(plan.floor)??0)+(w-front)*(surfaces.get("rubber-kitchen")??0));
      cents+=diningWalls*(walls.get(plan.wall)??0);
      cents+=(walls.get("painted-plaster")??0)*(2*w+2*h-diningWalls+(full?format?.height??16:0))+(full?defaultFurnishings(reg,plan):0);
      if(full)cents+=8*(walls.get("subway-tile")??0)+16*((surfaces.get("quarry-tile")??0)-(surfaces.get("rubber-kitchen")??0));
      if(format)cents+=roomValue(format,plan.floor,walls,surfaces);
    }
    const plan=row.custom_lot?commercialSite(db,id):undefined;
    let area=plan?(floorCount.get(id)??0):w*h;
    if(plan){
      for(const upper of plan.upper){
        area+=upper.cells.length;
        for(const c of upper.cells)cents+=surfaces.get(c.surfaceId)??0;
        for(const w of upper.walls)cents+=walls.get(w.wallStyleId)??0;
      }
    }
    cards.set(id,{plot:row.site_json?JSON.parse(String(row.site_json)):null,building:area*buildRate,
      contents:cents,sales:Math.max(0,Number(row.sales)),profile:menuProfile(row,demand)});
  }
  return cards;
}
