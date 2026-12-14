import type {Database} from "./types.js";
import type {ContentRegistry} from "./content.js";
import {buildRate} from "./plots.js";
import {defaultFurnishings} from "./layout-service.js";
import {menuProfile} from "./meal-periods.js";

export function competitionBand(pressure:number){
  return pressure>=38?"High":pressure>=20?"Medium":"Low";
}

export function reputationGrade(rating:number){
  return rating>=4.5?"A":rating>=4?"B":rating>=3?"C":rating>=2?"D":"F";
}

// One aggregate per district, independent of the live customer allocator.
// No individual stock levels, balances, worker details or order history leave
// the server. The public property score includes only current holdings.
export function propertyCards(db:Database,reg:ContentRegistry,region:string,demand:number,now:number){
  const surfaces=new Map(reg.content.construction.surfaces.map(v=>[v.id,v.costCents]));
  const walls=new Map(reg.content.construction.wallStyles.map(v=>[v.id,v.costCents]));
  const supplies=new Map(reg.supplies.flatMap(s=>s.variants.map(v=>[v.key,v.priceCents] as const)));
  const values=new Map<string,number>();
  const furnished=new Set<string>();
  for(const row of db.prepare(`WITH shops AS (SELECT id FROM restaurants WHERE region_id=? AND status='active')
    SELECT restaurant_id,source,sku,COUNT(*) AS n FROM house_assets JOIN shops ON shops.id=restaurant_id
      WHERE released_at IS NULL GROUP BY restaurant_id,source,sku
    UNION ALL SELECT restaurant_id,'floor',surface_id,COUNT(*) FROM floor_cells JOIN shops ON shops.id=restaurant_id
      GROUP BY restaurant_id,surface_id
    UNION ALL SELECT restaurant_id,'wall',wall_style_id,COUNT(*) FROM wall_edges JOIN shops ON shops.id=restaurant_id
      GROUP BY restaurant_id,wall_style_id`).all(region)){
    const id=String(row.restaurant_id),sku=String(row.sku);
    if(row.source==="floor")furnished.add(id);
    const cost=row.source==="house_stock"?reg.roleEquipmentById.get(sku)?.priceCents
      :row.source==="object_instances"?reg.furnitureById.get(sku)?.costCents
      :row.source==="floor"?surfaces.get(sku):row.source==="wall"?walls.get(sku):supplies.get(sku);
    values.set(id,(values.get(id)??0)+(cost??0)*Number(row.n));
  }
  const cards=new Map<string,{propertyPoints:number,profile:ReturnType<typeof menuProfile>}>();
  const starter=defaultFurnishings(reg);
  for(const row of db.prepare(`SELECT r.id,r.concept,r.build_width,r.build_height,r.is_npc,
      m.mains_json,m.drinks_json,m.pricing,m.board_json,
      (SELECT SUM(portions*unit_cents) FROM protein_lots WHERE restaurant_id=r.id AND (expires_at IS NULL OR expires_at>?)) AS meats,
      (SELECT SUM(units*whole_cents) FROM protein_whole_lots WHERE restaurant_id=r.id AND (expires_at IS NULL OR expires_at>?)) AS cuts,
      (SELECT SUM(quantity*unit_cents) FROM ingredient_lots WHERE restaurant_id=r.id AND (expires_at IS NULL OR expires_at>?)) AS produce
    FROM restaurants r LEFT JOIN restaurant_menus m ON m.restaurant_id=r.id
    WHERE r.region_id=? AND r.status='active'`).all(now,now,now,region)){
    const id=String(row.id),w=Number(row.build_width),h=Number(row.build_height);
    let cents=w*h*buildRate+(values.get(id)??0)+Number(row.meats)+Number(row.cuts)+Number(row.produce);
    if(row.is_npc&&!furnished.has(id)&&w&&h){
      const front=Math.floor(w*.62),full=w>=24&&h>=16;
      cents+=h*(front*(surfaces.get("sealed-concrete")??0)+(w-front)*(surfaces.get("rubber-kitchen")??0));
      cents+=(walls.get("painted-plaster")??0)*(2*w+2*h+(full?16:0))+(full?starter:0);
      if(full)cents+=8*(walls.get("subway-tile")??0)+16*((surfaces.get("quarry-tile")??0)-(surfaces.get("rubber-kitchen")??0));
    }
    cards.set(id,{propertyPoints:Math.round(cents/10000),profile:menuProfile(row,demand)});
  }
  return cards;
}
