import {amenities,facilitiesRecorded,furnishFacilities} from "./facilities.js";
import {recoveryLayout} from "./recovery-spots.js";
import {classic,legacyRoomPlan,roomPlan,type StarterObject} from "./room-plans.js";
export {defaultFurnishings} from "./room-plans.js";
import { assertApplianceIdle, kitchenCapacity } from "./burners.js";
import {activeDishMachine} from "./dish-machine.js";
import { placeHouse } from "./opponents.js";
import { buildRate, debt, property, purchaseSpec } from "./plots.js";
import { frontage } from "./supplier.js";
import {restaurantMenu} from "./menu.js";
import {recordMenuUpkeep} from "./menu-upkeep.js";
import { bayOptions, checkBuilding, changeLot, changeMount, lotProps, lotSize, parking } from "./parking.js";
import type { ContentRegistry } from "./content.js";
import { newId, transaction } from "./database.js";
import { aggregateFurnitureEffects, type FurnitureEffectsSummary } from "./furniture-effects.js";
import { ApiError, type AuthenticatedAccount, type Database, type FurnitureDefinition } from "./types.js";

type CellInput = { x: number; y: number };

function integer(value: unknown, label: string): number {
  const result = Number(value);
  if (!Number.isInteger(result)) throw new ApiError(400, `${label} must be an integer.`);
  return result;
}

function normalizeRotation(value: unknown): number {
  const result = integer(value ?? 0, "rotation");
  if (![0, 90, 180, 270].includes(result)) throw new ApiError(400, "Rotation must be 0, 90, 180, or 270 degrees.");
  return result;
}

function dimensions(definition: FurnitureDefinition, rotation: number): { width: number; height: number } {
  return rotation === 90 || rotation === 270
    ? { width: definition.height, height: definition.width }
    : { width: definition.width, height: definition.height };
}

function restaurantRow(db: Database, restaurantId: string): any {
  const row = db.prepare("SELECT * FROM restaurants WHERE id = ? AND status = 'active'").get(restaurantId);
  if (!row) throw new ApiError(404, "Restaurant not found.");
  return row;
}

function assertOwner(db: Database, restaurantId: string, account: AuthenticatedAccount): any {
  const row = restaurantRow(db, restaurantId);
  if (row.owner_character_id !== account.characterId) throw new ApiError(403, "Only this restaurant's owner can change its layout.");
  return row;
}

function ensureInside(row: any, x: number, y: number, width = 1, height = 1): void {
  if (x < 0 || y < 0 || x + width > row.build_width || y + height > row.build_height) {
    throw new ApiError(400, "The placement must remain inside the restaurant footprint.");
  }
}

function occupiedCells(db: Database, registry: ContentRegistry, restaurantId: string, exceptId?: string): Set<string> {
  const occupied = new Set<string>();
  const rows = db.prepare("SELECT * FROM object_instances WHERE restaurant_id = ? AND id <> ?").all(restaurantId, exceptId ?? "") as any[];
  for (const row of rows) {
    const definition = registry.furnitureById.get(row.definition_id);
    if (!definition) continue;
    const size = dimensions(definition, row.rotation);
    for (let y = row.grid_y; y < row.grid_y + size.height; y += 1) {
      for (let x = row.grid_x; x < row.grid_x + size.width; x += 1) occupied.add(`${x}:${y}`);
    }
  }
  for(const row of db.prepare(`SELECT o.definition_id,o.rotation,t.x,t.y FROM active_table_slides t
      JOIN object_instances o ON t.object_id=o.id WHERE t.restaurant_id=?`).all(restaurantId)){
    const def=registry.furnitureById.get(String(row.definition_id));
    if(!def)continue;
    const d=dimensions(def,Number(row.rotation));
    for(let y=0;y<d.height;y++)for(let x=0;x<d.width;x++)occupied.add(`${Number(row.x)+x}:${Number(row.y)+y}`);
  }
  return occupied;
}

function assertClear(db: Database, registry: ContentRegistry, restaurantId: string, x: number, y: number, width: number, height: number, exceptId?: string): void {
  const occupied = occupiedCells(db, registry, restaurantId, exceptId);
  if(db.prepare(`SELECT 1 FROM floor_cells WHERE restaurant_id=? AND grid_x>=? AND grid_x<? AND grid_y>=? AND grid_y<?
      AND (walkable=0 OR room_tag='restroom') LIMIT 1`).get(restaurantId,x,x+width,y,y+height))
    throw new ApiError(409,"Keep the restroom and supply station clear.");
  for(const c of connections(db,restaurantId)){
    for (const [cx,cy] of [[c.x,c.y],[c.nx,c.ny]] as const){
      if(cx>=x && cx<x+width && cy>=y && cy<y+height)throw new ApiError(409,"Keep both sides of a section door clear.");
    }
  }
  const inside=(cx:number,cy:number)=>cx>=x && cx<x+width && cy>=y && cy<y+height;
  const walls=db.prepare(`SELECT grid_x x,grid_y y,edge,opening_type FROM wall_edges
    WHERE restaurant_id=? AND grid_x BETWEEN ? AND ? AND grid_y BETWEEN ? AND ?`)
    .all(restaurantId,x-1,x+width,y-1,y+height) as {x:number;y:number;edge:string;opening_type:string}[];
  for(const wall of walls){
    const a=inside(wall.x,wall.y);
    const b=inside(wall.x+(wall.edge==="east"?1:wall.edge==="west"?-1:0),wall.y+(wall.edge==="south"?1:wall.edge==="north"?-1:0));
    if((a||b) && ["door","service-door","arch"].includes(wall.opening_type))
      throw new ApiError(409,"Keep both sides of a door clear.");
    if(a&&b)throw new ApiError(409,"Furniture cannot cross a wall.");
  }
  for (let cy = y; cy < y + height; cy += 1) {
    for (let cx = x; cx < x + width; cx += 1) {
      if (occupied.has(`${cx}:${cy}`)) throw new ApiError(409, "That footprint overlaps another object.");
    }
  }
}

// The first version of this room had its range under the future restroom.
const furnished=classic.objects.map<StarterObject>(o=>o[0]==="range"?["range",16,3,0]:o);
const original:StarterObject[]=[
  ["host-stand",2,2,0],["table-two",3,6,0],["table-four",8,5,0],["table-two",4,11,0],
  ["service-station",11,10,0],["range",16,3,0],["prep",16,8,0],["pass",15,12,0],
  ["dish-machine",20,11,90],["plants",1,13,0],
];

function placeInterior(db:Database,id:string,now:number,plan:typeof classic,old:string[],fixturesOnly=false){
  const move=db.prepare("UPDATE object_instances SET grid_x=?,grid_y=?,rotation=?,updated_at=? WHERE id=?");
  const insert=db.prepare("INSERT INTO object_instances (id,restaurant_id,definition_id,grid_x,grid_y,rotation,placed_at,updated_at) VALUES (?,?,?,?,?,?,?,?)");
  for(const [i,[sku,x,y,r]] of plan.objects.entries()){
    if(old[i])move.run(x,y,r,now,old[i]!);
    else insert.run(newId("object"),id,sku,x,y,r,now,now);
  }
  if(plan===classic || fixturesOnly)return;
  db.prepare("UPDATE floor_cells SET surface_id=?,updated_at=? WHERE restaurant_id=? AND room_tag='dining'").run(plan.floor,now,id);
  db.prepare(`UPDATE wall_edges SET wall_style_id=?,updated_at=?,
    opening_type=CASE WHEN edge=? AND (CASE WHEN edge='west' THEN grid_y ELSE grid_x END) BETWEEN 5 AND 9
      THEN 'window' ELSE opening_type END
    WHERE restaurant_id=? AND grid_x<14 AND edge IN ('west','north','south')`).run(plan.wall,now,plan.windows,id);
}

// Older saves may have already opened these NPC restaurants. Only change
// the untouched standard room, between shifts, and never a player's build.
function renovateNpc(db:Database,id:string,plan:typeof classic){
  const key="dining-room-v3/"+id;
  if(db.prepare("SELECT 1 FROM service_shifts WHERE restaurant_id=? AND state<>'closed' LIMIT 1").get(id))return;
  if(!db.prepare("INSERT OR IGNORE INTO application_meta(key,value) VALUES(?,'1')").run(key).changes || plan===classic)return;
  const rooms=db.prepare("SELECT COUNT(*) n,COUNT(DISTINCT updated_at) stamps FROM floor_cells WHERE restaurant_id=?").get(id);
  const walls=db.prepare("SELECT COUNT(*) n,COUNT(DISTINCT updated_at) stamps FROM wall_edges WHERE restaurant_id=?").get(id);
  if(rooms?.n!==384 || rooms.stamps!==1 || walls?.n!==104 || walls.stamps!==1)return;
  const objects=db.prepare("SELECT * FROM object_instances WHERE restaurant_id=?").all(id);
  if(objects.length!==classic.objects.length)return;
  const old:string[]=[];
  for(const [sku,x,y,r] of classic.objects){
    const match=objects.find(o=>o.definition_id===sku && o.grid_x===x && o.grid_y===y && o.rotation===r);
    if(!match || match.primary_color || match.secondary_color)return;
    old.push(String(match.id));
  }
  placeInterior(db,id,Date.now(),plan,old);
}

// Upgrade only an exact, previously generated dining room. A restaurant can
// have years of wear and repairs, so compare placements rather than item dates.
function renovateKitchen(db:Database,id:string,concept:string,style:string){
  if(db.prepare("SELECT 1 FROM service_shifts WHERE restaurant_id=? AND state<>'closed' LIMIT 1").get(id))return;
  if(!db.prepare("INSERT OR IGNORE INTO application_meta(key,value) VALUES(?,'1')").run("kitchen-v4/"+id).changes)return;
  const prior=legacyRoomPlan(concept,style);
  const objects=db.prepare("SELECT * FROM object_instances WHERE restaurant_id=?").all(id);
  if(objects.length!==prior.objects.length)return;
  const keep:string[]=[];
  for(const [sku,x,y,r] of prior.objects){
    const obj=objects.find(o=>o.definition_id===sku && o.grid_x===x && o.grid_y===y && o.rotation===r);
    if(!obj || obj.primary_color || obj.secondary_color)return;
    keep.push(String(obj.id));
  }
  if(db.prepare("SELECT 1 FROM object_fittings f JOIN object_instances o ON o.id=f.object_id WHERE o.restaurant_id=? LIMIT 1").get(id))return;
  const tiles=db.prepare("SELECT * FROM floor_cells WHERE restaurant_id=?").all(id);
  const walls=db.prepare("SELECT * FROM wall_edges WHERE restaurant_id=?").all(id);
  if(tiles.length!==384 || walls.length!==104)return;
  for(const tile of tiles){
    const x=Number(tile.grid_x),y=Number(tile.grid_y);
    const tag=x<14?"dining":x<18 && y<4?"restroom":x<16 && y<6?"janitor":y>=10?"storage":"kitchen";
    if(tile.room_tag!==tag || tile.walkable!==Number(tag!=="janitor" && (tag!=="restroom" || x<16))
       || tile.surface_id!==(x<14?prior.floor:tag==="restroom"?"quarry-tile":"rubber-kitchen"))return;
  }
  for(const w of walls){
    const x=Number(w.grid_x),y=Number(w.grid_y),edge=String(w.edge);
    const outside=edge==="west" && x===0 || edge==="east" && x===23 ||
      edge==="north" && y===0 || edge==="south" && y===15;
    const divider=edge==="east" && x===13;
    const restroom=edge==="east" && x===17 && y<4 || edge==="south" && y===3 && x>=14 && x<18;
    if(!outside && !divider && !restroom)return;
    const win=edge==="west"?y:x;
    const opening=outside && edge==="north" && x===2 || divider && (y===1 || y===2)?"door":
      divider && (y===7 || y===8) || outside && edge==="east" && y===2?"service-door":
      outside && prior.windows===edge && win>=5 && win<=9?"window":"solid";
    if(w.opening_type!==opening || w.wall_style_id!==(restroom?"subway-tile":outside && x<14?prior.wall:"painted-plaster"))return;
  }
  placeInterior(db,id,Date.now(),roomPlan(concept,style),keep,true);
}

function furnish(db:Database,restaurantId:string,now:number,existing=false,plan=classic) {
  const key="dining-room-v2/"+restaurantId;
  if(!db.prepare("INSERT OR IGNORE INTO application_meta(key,value) VALUES(?,'1')").run(key).changes)return;
  const old:string[]=[];
  if(existing){
    // Never rearrange an owner's custom floor. A pristine first-generation
    // room has its exact ten original objects, walls and a single seed time.
    const objects=db.prepare("SELECT * FROM object_instances WHERE restaurant_id=?").all(restaurantId);
    if(objects.length!==original.length)return;
    const stamp=objects[0]!.placed_at!;
    // Settlement can change wear and updated_at without moving anything.
    if(objects.some(o=>o.placed_at!==stamp))return;
    const walls=db.prepare("SELECT count(*) n FROM wall_edges WHERE restaurant_id=? AND updated_at=?").get(restaurantId,stamp);
    if(walls?.n!==80 || db.prepare("SELECT 1 FROM wall_edges WHERE restaurant_id=? AND updated_at<>? UNION ALL SELECT 1 FROM floor_cells WHERE restaurant_id=? AND updated_at<>? LIMIT 1")
      .get(restaurantId,stamp,restaurantId,stamp))return;
    for(const [id,x,y,r] of original){
      const match=objects.find(o=>o.definition_id===id && o.grid_x===x && o.grid_y===y && o.rotation===r);
      if(!match)return;
      old.push(String(match.id));
    }
  }
  const wall=db.prepare(`INSERT INTO wall_edges (id,restaurant_id,grid_x,grid_y,edge,wall_style_id,opening_type,rotation,updated_at)
    VALUES (?,?,13,?,'east','painted-plaster',?,90,?)`);
  for(let y=0;y<16;y++)wall.run(newId("wall"),restaurantId,y,y===7||y===8?"service-door":"solid",now);
  placeInterior(db,restaurantId,now,plan,old);
  furnishFacilities(db,restaurantId,now);
  if(!existing)db.prepare("INSERT OR IGNORE INTO application_meta(key,value) VALUES(?,'1'),(?,'1')")
    .run("dining-room-v3/"+restaurantId,"kitchen-v4/"+restaurantId);
}

export function ensureLayout(db: Database, registry: ContentRegistry, restaurantId: string, nested=false): void {
  const row = restaurantRow(db, restaurantId);
  if(!row.build_width||!row.build_height)return;
  const existing = db.prepare("SELECT 1 FROM floor_cells WHERE restaurant_id = ? LIMIT 1").get(restaurantId);
  if (existing) {
    if(row.build_width===24 && row.build_height===16 &&
      !db.prepare("SELECT 1 FROM application_meta WHERE key=?").get("dining-room-v2/"+restaurantId))
      transaction(db,()=>furnish(db,restaurantId,Date.now(),true));
    if(row.build_width===24 && row.build_height===16 && !facilitiesRecorded(db,restaurantId)){
      const saved=db.prepare("SELECT definition_id,grid_x,grid_y,rotation FROM object_instances WHERE restaurant_id=?").all(restaurantId);
      if(saved.length===furnished.length && furnished.every(([id,x,y,r])=>saved.some(o=>
        o.definition_id===id && o.grid_x===x && o.grid_y===y && o.rotation===r)))
        transaction(db,()=>furnishFacilities(db,restaurantId,Date.now(),true));
    }
    if(row.is_npc && !row.owner_character_id && row.build_width===24 && row.build_height===16){
      const keys=db.prepare("SELECT key FROM application_meta WHERE key IN (?,?)")
        .all("dining-room-v3/"+restaurantId,"kitchen-v4/"+restaurantId);
      if(!keys.some(t=>t.key==="dining-room-v3/"+restaurantId))
        transaction(db,()=>renovateNpc(db,restaurantId,legacyRoomPlan(row.concept,row.style)));
      if(!keys.some(t=>t.key==="kitchen-v4/"+restaurantId))
        transaction(db,()=>renovateKitchen(db,restaurantId,row.concept,row.style));
    }
    return;
  }
  const now = Date.now();
  const floor = db.prepare("INSERT INTO floor_cells (restaurant_id, grid_x, grid_y, surface_id, room_tag, walkable, updated_at) VALUES (?, ?, ?, ?, ?, 1, ?)");
  const wall = db.prepare("INSERT INTO wall_edges (id, restaurant_id, grid_x, grid_y, edge, wall_style_id, opening_type, rotation, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)");
  const seed=()=>{
    for (let y = 0; y < row.build_height; y += 1) {
      for (let x = 0; x < row.build_width; x += 1) {
        const kitchen = x >= Math.floor(row.build_width * 0.62);
        const storage = kitchen && y >= Math.floor(row.build_height * 0.68);
        floor.run(restaurantId, x, y, kitchen ? "rubber-kitchen" : "sealed-concrete", storage ? "storage" : kitchen ? "kitchen" : "dining", now);
      }
    }
    for (let x = 0; x < row.build_width; x += 1) {
      wall.run(newId("wall"), restaurantId, x, 0, "north", "painted-plaster", x === 2 ? "door" : "solid", 0, now);
      wall.run(newId("wall"), restaurantId, x, row.build_height - 1, "south", "painted-plaster", "solid", 180, now);
    }
    for (let y = 0; y < row.build_height; y += 1) {
      wall.run(newId("wall"), restaurantId, 0, y, "west", "painted-plaster", "solid", 270, now);
      wall.run(newId("wall"), restaurantId, row.build_width - 1, y, "east", "painted-plaster", y === 2 ? "service-door" : "solid", 90, now);
    }
    if(property(db,restaurantId).structure!=="Furnished")return;
    if(row.build_width>=24 && row.build_height>=16)furnish(db,restaurantId,now,false,
      row.is_npc && !row.owner_character_id?roomPlan(row.concept,row.style):legacyRoomPlan(row.concept,row.style));
  };
  if(nested)seed();else transaction(db,seed);
}

function connections(db:Database,id:string) {
  return db.prepare("SELECT x,y,edge,nx,ny FROM section_connections WHERE restaurant_id=? ORDER BY y,x,edge")
    .all(id) as Array<{x:number;y:number;nx:number;ny:number;edge:string}>;
}

export function editLot(db:Database,registry:ContentRegistry,account:AuthenticatedAccount,id:string,body:Record<string,unknown>){
  const costCents=transaction(db,()=>{
    assertOwner(db,id,account);
    const {costCents:cost,ref}=changeLot(db,registry,id,body);
    if(cost){
      if(!db.prepare("UPDATE restaurants SET treasury_cents=treasury_cents-? WHERE id=? AND treasury_cents>=?").run(cost,id,cost).changes)
        throw new ApiError(409,"Insufficient restaurant funds.");
      db.prepare(`INSERT INTO ledger_entries (id,restaurant_id,character_id,category,amount_cents,reference_type,reference_id,created_at)
        VALUES(?,?,?,?,?,'lot',?,?)`).run(newId("ledger"),id,account.characterId,
          body.action==="borrow"?"loan-draw":body.action==="repay"?"loan-payment":"construction",-cost,ref,Date.now());
    }
    return cost;
  });
  return {costCents,layout:getLayout(db,registry,id)};
}

export function editParking(db:Database,registry:ContentRegistry,account:AuthenticatedAccount,id:string,body:Record<string,unknown>){
  const costCents=transaction(db,()=>{
    assertOwner(db,id,account);
    const cost=changeMount(db,registry,id,body);
    if(cost)db.prepare(`INSERT INTO ledger_entries (id, restaurant_id, character_id, category, amount_cents, reference_type, reference_id, created_at)
      VALUES (?, ?, ?, 'construction', ?, 'parking', ?, ?)`).run(newId("ledger"),id,account.characterId,-cost,String(body.sku),Date.now());
    return cost;
  });
  return {costCents,layout:getLayout(db,registry,id)};
}

// Local metres, relative to the parent model. Only clear tabletops are eligible.
// A child inherits the parent's quarter turn and translation in the client.
const tabletopHeights=new Map([["table-four",.749],["walnut-four-top",.758]]);
function tableOptions(reg:ContentRegistry) {
  return reg.supplies.filter(i=>i.socket==="tabletop").flatMap(i=>i.variants.map(v=>({
    sku:v.key,name:`${i.name} · ${v.tier} ${v.style}`,priceCents:v.priceCents,
    form:v.stats.form!,function:v.stats.function!,upkeepCents:v.stats.upkeepCents!
  })));
}
export function editObjectFitting(db:Database,reg:ContentRegistry,account:AuthenticatedAccount,id:string,objectId:string,body:Record<string,unknown>){
  const costCents=transaction(db,()=>{
    assertOwner(db,id,account);
    const obj=db.prepare("SELECT definition_id FROM object_instances WHERE restaurant_id=? AND id=?").get(id,objectId);
    if(!obj)throw new ApiError(404,"Object not found.");
    if(body.slot!=="tabletop"||!tabletopHeights.has(String(obj.definition_id)))throw new ApiError(400,"No clear tabletop socket on that object.");
    const current=db.prepare("SELECT sku FROM object_fittings WHERE object_id=? AND slot='tabletop'").get(objectId);
    if(body.replaceSku!==undefined && (current?.sku??"")!==body.replaceSku)throw new ApiError(409,"This table has changed.");
    if(body.remove===true){
      if(!db.prepare("DELETE FROM object_fittings WHERE object_id=? AND slot='tabletop'").run(objectId).changes)
        throw new ApiError(409,"This socket is already empty.");
      return 0;
    }
    const chosen=tableOptions(reg).find(item=>item.sku===body.sku);
    if(!chosen)throw new ApiError(400,"Choose a compatible table accessory.");
    if(current && (body.replaceSku!==current.sku||current.sku===chosen.sku))
      throw new ApiError(409,"Remove the existing centerpiece first.");
    if(!db.prepare("UPDATE restaurants SET treasury_cents=treasury_cents-? WHERE id=? AND treasury_cents>=?").run(chosen.priceCents,id,chosen.priceCents).changes)
      throw new ApiError(409,"Insufficient restaurant funds.");
    db.prepare("INSERT INTO object_fittings VALUES(?,'tabletop',?) ON CONFLICT(object_id,slot) DO UPDATE SET sku=excluded.sku").run(objectId,chosen.sku);
    db.prepare(`INSERT INTO ledger_entries (id,restaurant_id,character_id,category,amount_cents,reference_type,reference_id,created_at)
      VALUES(?,?,?,'furniture',?,'fitting',?,?)`).run(newId("ledger"),id,account.characterId,-chosen.priceCents,chosen.sku,Date.now());
    return chosen.priceCents;
  });
  return {costCents,layout:getLayout(db,reg,id)};
}

export function getLayout(db: Database, registry: ContentRegistry, restaurantId: string, builder=true): Record<string, unknown> {
  ensureLayout(db, registry, restaurantId);
  const restaurant = restaurantRow(db, restaurantId);
  const entrance=db.prepare(`SELECT grid_x+0.5 x,grid_y+0.5 y,edge FROM wall_edges WHERE restaurant_id=?
    AND opening_type IN ('door','arch','service-door') AND ((edge='north' AND grid_y=0) OR (edge='west' AND grid_x=0)
      OR (edge='south' AND grid_y=?) OR (edge='east' AND grid_x=?))
    ORDER BY CASE opening_type WHEN 'door' THEN 0 WHEN 'arch' THEN 1 ELSE 2 END,grid_y,grid_x LIMIT 1`)
    .get(restaurantId,restaurant.build_height-1,restaurant.build_width-1);
  const layout={
    entrance:entrance??{},
    ...(!builder?{tableSlides:db.prepare("SELECT object_id AS id,x,y FROM active_table_slides WHERE restaurant_id=? ORDER BY object_id").all(restaurantId)}:{}),
    parking:parking(db,restaurantId),
    lot:lotSize(db,restaurantId),outside:lotProps(db,restaurantId),
    connections:connections(db,restaurantId),
    ...(builder?{kitchen:kitchenCapacity(db,registry,restaurantId),debtCents:debt(db,restaurantId),
      tableOptions:tableOptions(registry),frontage:frontage(db,restaurantId),parkingOptions:bayOptions(registry),treasuryCents:restaurant.treasury_cents}:{}),
    width: restaurant.build_width,
    height: restaurant.build_height,
    cellMeters: registry.content.construction.grid.cellMeters,
    cells: db.prepare("SELECT grid_x AS x, grid_y AS y, surface_id AS surfaceId, room_tag AS roomTag, walkable FROM floor_cells WHERE restaurant_id = ? ORDER BY grid_y, grid_x").all(restaurantId),
    walls: db.prepare("SELECT id, grid_x AS x, grid_y AS y, edge, wall_style_id AS wallStyleId, opening_type AS openingType, rotation FROM wall_edges WHERE restaurant_id = ? ORDER BY grid_y, grid_x").all(restaurantId),
    objects: db.prepare(`SELECT id, definition_id AS definitionId, grid_x AS x, grid_y AS y, rotation, state, wear,
      primary_color AS primaryColor, secondary_color AS secondaryColor,f.sku AS fitting FROM object_instances o
      LEFT JOIN object_fittings f ON o.id=f.object_id AND f.slot='tabletop' WHERE restaurant_id=? ORDER BY placed_at`)
      .all(restaurantId).map(({fitting,...obj})=>{
        const height=tabletopHeights.get(String(obj.definitionId));
        return height?{...obj,tabletop:{height,sku:fitting??""}}:obj;
      }),
    furnitureEffects: getFurnitureEffects(db, registry, restaurantId),
  };
  // The builder and live service select the same station when a room has
  // multiple machines. Moving or rotating one never creates extra capacity.
  const pit=builder?activeDishMachine(layout.objects as Array<{id:string;definitionId:string;state:string;wear:number}>):undefined;
  return {...layout,...amenities(layout,registry),...(!builder?recoveryLayout(layout,registry):{}),
    ...(pit?{activeDishMachineId:pit.id}:{})};
}

export function getFurnitureEffects(db: Database, registry: ContentRegistry, restaurantId: string): FurnitureEffectsSummary {
  restaurantRow(db, restaurantId);
  const rows=db.prepare(`SELECT definition_id AS definitionId,wear,state,f.sku FROM object_instances o
    LEFT JOIN object_fittings f ON o.id=f.object_id AND f.slot='tabletop' WHERE restaurant_id=? ORDER BY placed_at`)
    .all(restaurantId) as Array<{definitionId:string;wear:number;state:string;sku:string|null}>;
  const options=rows.some(row=>row.sku)?tableOptions(registry):[];
  const instances=rows.map(row=>{
    const fitting=options.find(v=>v.sku===row.sku);
    return fitting?{...row,fitting}:row;
  });
  const outside=lotProps(db,restaurantId);
  if(!outside.length)return aggregateFurnitureEffects(registry.content.furniture,instances);
  for(const prop of outside){
    instances.push({definitionId:prop.sku,sku:null,state:"operational",wear:0});
  }
  const ground=registry.supplies.filter(i=>i.ground).flatMap(i=>i.variants.map(v=>({
    id:v.key,costCents:v.priceCents,width:0,height:0,upkeepCents:v.stats.upkeepCents!,
    stats:{ambience:v.stats.form!*.5,service:v.stats.function!*.5}
  })));
  return aggregateFurnitureEffects([...registry.content.furniture,...ground],instances);
}

export function foundRestaurant(db: Database, registry: ContentRegistry, account: AuthenticatedAccount, body: Record<string, unknown>): Record<string, unknown> {
  if (db.prepare("SELECT 1 FROM restaurants WHERE owner_character_id = ? AND status = 'active'").get(account.characterId)) throw new ApiError(409, "This character already owns an active restaurant.");
  const regionId = String(body.regionId ?? "");
  const region = db.prepare("SELECT * FROM regions WHERE id = ?").get(regionId) as any;
  if (!region) throw new ApiError(404, "Region not found.");
  const active = (db.prepare("SELECT COUNT(*) AS count FROM restaurants WHERE region_id = ? AND status = 'active'").get(regionId) as any).count as number;
  if (active >= region.capacity) throw new ApiError(409, "This region has no available restaurant licenses.");
  const name = String(body.name ?? "").replace(/[<>\u0000-\u001f]/g, "").trim().slice(0, 48);
  if (name.length < 3) throw new ApiError(400, "Restaurant name must be at least three characters.");
  const concept = registry.content.concepts.includes(String(body.concept)) ? String(body.concept) : (registry.content.concepts[0] ?? "Independent Restaurant");
  const style = registry.content.styles.includes(String(body.style)) ? String(body.style) : (registry.content.styles[0] ?? "Modern");
  const plot=purchaseSpec(body.plotId,account.characterId);
  if(body.plotId!==undefined && body.ownerOptIn!==true)throw new ApiError(400,"Confirm ownership first.");
  const cost=body.finance===true?Math.ceil(plot.priceCents/5):plot.priceCents;
  const borrowed=plot.priceCents-cost;
  const character = db.prepare("SELECT cash_cents FROM characters WHERE id = ?").get(account.characterId) as any;
  if (character.cash_cents < cost) throw new ApiError(409, "Your personal wallet cannot cover this property.");
  const id = newId("restaurant");
  const now = Date.now();
  transaction(db, () => {
    db.prepare("UPDATE characters SET cash_cents = cash_cents - ? WHERE id = ?").run(cost, account.characterId);
    db.prepare(`INSERT INTO restaurants
      (id, region_id, owner_character_id, name, concept, style, rating, sanitation, treasury_cents, build_width, build_height, generation, is_npc, opened_at)
      VALUES (?, ?, ?, ?, ?, ?, 3.5, 100, 800000, ?, ?, 1, 0, ?)`)
      .run(id, regionId, account.characterId, name, concept, style, plot.building[0]!,plot.building[1]!,now);
    placeHouse(db,id,regionId,body.site);
    db.prepare("UPDATE careers SET broke_months=0 WHERE character_id=?").run(account.characterId);
    db.prepare("INSERT INTO restaurant_plots VALUES(?,?,?)").run(id,JSON.stringify(plot),borrowed);
    recordMenuUpkeep(db,id,restaurantMenu(db,id),now);
    ensureLayout(db,registry,id,true);
  });
  return { id, name, regionId, concept, style, plotId:plot.id, debtCents:borrowed, foundingCostCents: cost };
}

export function paintFloor(db: Database, registry: ContentRegistry, account: AuthenticatedAccount, restaurantId: string, body: Record<string, unknown>): Record<string, unknown> {
  const restaurant = assertOwner(db, restaurantId, account);
  const surfaceId = String(body.surfaceId ?? "");
  const surface = registry.content.construction.surfaces.find((item) => item.id === surfaceId);
  if (!surface) throw new ApiError(400, "Unknown floor surface.");
  const input = Array.isArray(body.cells) ? body.cells : [];
  if (input.length > 4096) throw new ApiError(400, "Select at most 4096 floor cells.");
  const unique = new Map<string, CellInput>();
  // A single stroke buys the entire rectangle or nothing, including large floors.
  if (body.area !== undefined) {
    if (input.length || !body.area || typeof body.area !== "object") throw new ApiError(400,"Choose a single floor area.");
    const area = body.area as Record<string,unknown>;
    const left=integer(area.x,"x"), top=integer(area.y,"y"), w=integer(area.width,"width"), h=integer(area.height,"height");
    if(w<1 || h<1) throw new ApiError(400,"Select a positive floor area.");
    ensureInside(restaurant,left,top,w,h);
    for(let y=top;y<top+h;y++)for(let x=left;x<left+w;x++)unique.set(`${x}:${y}`,{x,y});
    const existing=db.prepare("SELECT grid_x,grid_y FROM floor_cells WHERE restaurant_id=? AND surface_id=?").all(restaurantId,surfaceId);
    for(const row of existing)unique.delete(`${row.grid_x}:${row.grid_y}`);
    if (!unique.size) throw new ApiError(409,"That area already has this flooring.");
  }
  for (const value of input as any[]) {
    const cell = { x: integer(value.x, "cell x"), y: integer(value.y, "cell y") };
    ensureInside(restaurant, cell.x, cell.y);
    unique.set(`${cell.x}:${cell.y}`, cell);
  }
  if (!unique.size) throw new ApiError(400, "Select at least one floor cell.");
  const cost = surface.costCents * unique.size;
  if (restaurant.treasury_cents < cost) throw new ApiError(409, "Restaurant treasury cannot cover this floor purchase.");
  const now = Date.now();
  transaction(db, () => {
    const update = db.prepare("UPDATE floor_cells SET surface_id = ?, room_tag = CASE WHEN room_tag IN ('restroom','janitor') OR ? IN ('restroom','janitor') THEN room_tag ELSE COALESCE(?, room_tag) END, updated_at = ? WHERE restaurant_id = ? AND grid_x = ? AND grid_y = ?");
    for (const cell of unique.values()) update.run(surfaceId, body.roomTag ? String(body.roomTag).slice(0, 20) : null, body.roomTag ? String(body.roomTag).slice(0, 20) : null, now, restaurantId, cell.x, cell.y);
    db.prepare("UPDATE restaurants SET treasury_cents = treasury_cents - ? WHERE id = ?").run(cost, restaurantId);
    db.prepare("INSERT INTO ledger_entries (id, restaurant_id, character_id, category, amount_cents, reference_type, reference_id, created_at) VALUES (?, ?, ?, 'construction', ?, 'surface', ?, ?)")
      .run(newId("ledger"), restaurantId, account.characterId, -cost, surfaceId, now);
  });
  return { costCents: cost, changed: unique.size, layout: getLayout(db, registry, restaurantId) };
}

export function upsertWall(db: Database, registry: ContentRegistry, account: AuthenticatedAccount, restaurantId: string, body: Record<string, unknown>): Record<string, unknown> {
  const restaurant = assertOwner(db, restaurantId, account);
  const x = integer(body.x, "x");
  const y = integer(body.y, "y");
  ensureInside(restaurant, x, y);
  const edge = String(body.edge ?? "");
  if (!["north", "east", "south", "west"].includes(edge)) throw new ApiError(400, "Unknown wall edge.");
  const styleId = String(body.wallStyleId ?? "");
  const style = registry.content.construction.wallStyles.find((item) => item.id === styleId);
  if (!style) throw new ApiError(400, "Unknown wall style.");
  const opening = String(body.openingType ?? "solid");
  if (!["solid", "door", "service-door", "window", "arch"].includes(opening)) throw new ApiError(400, "Unknown wall opening.");
  const length=integer(body.length??1,"wall length");
  if(length<1 || length>64)throw new ApiError(400,"Choose 1–64 wall segments.");
  const across=edge==="north"||edge==="south";
  ensureInside(restaurant,x,y,across?length:1,across?1:length);
  const doors=connections(db,restaurantId);
  const sections:{cx:number;cy:number}[]=[];
  const existing=db.prepare("SELECT wall_style_id,opening_type FROM wall_edges WHERE restaurant_id=? AND grid_x=? AND grid_y=? AND edge=?");
  for (let i=0;i<length;i++){
    const cx=x+(across?i:0), cy=y+(across?0:i);
    for(const c of doors){
      const back=c.edge==="east"?"west":"north";
      if(cx===c.nx && cy===c.ny && edge===back) throw new ApiError(409,"Edit this section door from its original side.");
      if(cx===c.x && cy===c.y && edge===c.edge && !["door","service-door","arch"].includes(opening))
        throw new ApiError(409,"A section connection must stay open.");
    }
    const nx=cx+(edge==="east"?1:edge==="west"?-1:0);
    const ny=cy+(edge==="south"?1:edge==="north"?-1:0);
    if(db.prepare(`SELECT 1 FROM floor_cells WHERE restaurant_id=? AND room_tag IN ('restroom','janitor')
      AND ((grid_x=? AND grid_y=?) OR (grid_x=? AND grid_y=?))`).get(restaurantId,cx,cy,nx,ny))
      throw new ApiError(409,"Keep the restroom entrance and supply station accessible.");
    const current=existing.get(restaurantId,cx,cy,edge);
    if(current?.wall_style_id!==styleId || current.opening_type!==opening)sections.push({cx,cy});
  }
  if (!sections.length)throw new ApiError(409,"This wall is already in place.");
  const costCents=style.costCents*sections.length;
  if (restaurant.treasury_cents < costCents) throw new ApiError(409, "Restaurant treasury cannot cover this wall purchase.");
  const now = Date.now();
  transaction(db, () => {
    const put=db.prepare(`INSERT INTO wall_edges (id, restaurant_id, grid_x, grid_y, edge, wall_style_id, opening_type, rotation, updated_at)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(restaurant_id, grid_x, grid_y, edge) DO UPDATE SET wall_style_id = excluded.wall_style_id, opening_type = excluded.opening_type, rotation = excluded.rotation, updated_at = excluded.updated_at`);
    for (const {cx,cy} of sections)put.run(newId("wall"),restaurantId,cx,cy,edge,styleId,opening,normalizeRotation(body.rotation),now);
    db.prepare("UPDATE restaurants SET treasury_cents = treasury_cents - ? WHERE id = ?").run(costCents, restaurantId);
    db.prepare("INSERT INTO ledger_entries (id, restaurant_id, character_id, category, amount_cents, reference_type, reference_id, created_at) VALUES (?, ?, ?, 'construction', ?, 'wall', ?, ?)")
      .run(newId("ledger"), restaurantId, account.characterId, -costCents, styleId, now);
  });
  return { costCents, changed:sections.length, layout: getLayout(db, registry, restaurantId) };
}

export function placeObject(db: Database, registry: ContentRegistry, account: AuthenticatedAccount, restaurantId: string, body: Record<string, unknown>): Record<string, unknown> {
  const restaurant = assertOwner(db, restaurantId, account);
  const definition = registry.furnitureById.get(String(body.definitionId ?? ""));
  if (!definition) throw new ApiError(400, "Unknown furniture definition.");
  const x = integer(body.x, "x");
  const y = integer(body.y, "y");
  const rotation = normalizeRotation(body.rotation);
  const size = dimensions(definition, rotation);
  ensureInside(restaurant, x, y, size.width, size.height);
  assertClear(db, registry, restaurantId, x, y, size.width, size.height);
  if (restaurant.treasury_cents < definition.costCents) throw new ApiError(409, "Restaurant treasury cannot cover this purchase.");
  const id = newId("object");
  const now = Date.now();
  transaction(db, () => {
    db.prepare(`INSERT INTO object_instances
      (id, restaurant_id, definition_id, grid_x, grid_y, rotation, primary_color, secondary_color, placed_at, updated_at)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`)
      .run(id, restaurantId, definition.id, x, y, rotation, body.primaryColor ? String(body.primaryColor) : null, body.secondaryColor ? String(body.secondaryColor) : null, now, now);
    db.prepare("UPDATE restaurants SET treasury_cents = treasury_cents - ? WHERE id = ?").run(definition.costCents, restaurantId);
    db.prepare("INSERT INTO ledger_entries (id, restaurant_id, character_id, category, amount_cents, reference_type, reference_id, created_at) VALUES (?, ?, ?, 'furniture', ?, 'object', ?, ?)")
      .run(newId("ledger"), restaurantId, account.characterId, -definition.costCents, id, now);
  });
  return { id, costCents: definition.costCents, layout: getLayout(db, registry, restaurantId) };
}

function assertTableEmpty(db: Database, objectId: string) {
  if(db.prepare("SELECT 1 FROM training_tables WHERE object_id=?").get(objectId))
    throw new ApiError(409,"Wait for training to end before changing this table.");
  if(db.prepare(`SELECT 1 FROM (SELECT party_id,object_id FROM party_tables UNION ALL
      SELECT party_id,object_id FROM party_group_tables WHERE ordinal>0) t JOIN parties p ON p.id=t.party_id
    JOIN service_shifts s ON s.id=p.service_shift_id WHERE t.object_id=? AND s.state='open'
    AND p.departed_at IS NULL AND p.state<>'walked-out' LIMIT 1`).get(objectId))
    throw new ApiError(409,"Wait for the guests to leave before changing this table.");
}

export function moveObject(db: Database, registry: ContentRegistry, account: AuthenticatedAccount, restaurantId: string, objectId: string, body: Record<string, unknown>): Record<string, unknown> {
  const restaurant = assertOwner(db, restaurantId, account);
  const object = db.prepare("SELECT * FROM object_instances WHERE id = ? AND restaurant_id = ?").get(objectId, restaurantId) as any;
  if (!object) throw new ApiError(404, "Placed object not found.");
  const definition = registry.furnitureById.get(object.definition_id);
  if (!definition) throw new ApiError(409, "This object's content definition is unavailable.");
  assertApplianceIdle(db,restaurantId,objectId,definition);
  assertTableEmpty(db,objectId);
  const x = integer(body.x, "x");
  const y = integer(body.y, "y");
  const rotation = normalizeRotation(body.rotation);
  const size = dimensions(definition, rotation);
  ensureInside(restaurant, x, y, size.width, size.height);
  assertClear(db, registry, restaurantId, x, y, size.width, size.height, objectId);
  db.prepare("UPDATE object_instances SET grid_x = ?, grid_y = ?, rotation = ?, updated_at = ? WHERE id = ?").run(x, y, rotation, Date.now(), objectId);
  return { id: objectId, layout: getLayout(db, registry, restaurantId) };
}

export function repairObject(db: Database, registry: ContentRegistry, account: AuthenticatedAccount, restaurantId: string, objectId: string): Record<string, unknown> {
  const restaurant = assertOwner(db, restaurantId, account);
  const object = db.prepare("SELECT * FROM object_instances WHERE id = ? AND restaurant_id = ?").get(objectId, restaurantId) as any;
  if (!object) throw new ApiError(404, "Placed object not found.");
  const definition = registry.furnitureById.get(object.definition_id);
  if (!definition) throw new ApiError(409, "This object's content definition is unavailable.");
  const wear = Math.max(0, Math.min(100, Number(object.wear) || 0));
  const broken = object.state === "broken" || wear >= 100;
  if (!broken && wear <= 0 && object.state === "operational") throw new ApiError(409, "This object does not need repair.");
  const fullRepairCost = Math.max(1, Math.round(definition.repairCostCents ?? definition.costCents * 0.22));
  const repairFraction = broken ? 1 : Math.max(0.05, wear / 100);
  const cost = Math.max(1, Math.round(fullRepairCost * repairFraction));
  if (restaurant.treasury_cents < cost) throw new ApiError(409, "Restaurant treasury cannot cover this repair.");
  const now = Date.now();
  transaction(db, () => {
    db.prepare("UPDATE restaurants SET treasury_cents = treasury_cents - ? WHERE id = ?").run(cost, restaurantId);
    db.prepare("UPDATE object_instances SET state = 'operational', wear = 0, updated_at = ? WHERE id = ? AND restaurant_id = ?").run(now, objectId, restaurantId);
    db.prepare("INSERT INTO ledger_entries (id, restaurant_id, character_id, category, amount_cents, reference_type, reference_id, created_at) VALUES (?, ?, ?, 'furniture-repair', ?, 'object', ?, ?)")
      .run(newId("ledger"), restaurantId, account.characterId, -cost, objectId, now);
  });
  return { id: objectId, costCents: cost, state: "operational", wear: 0, layout: getLayout(db, registry, restaurantId) };
}

export function sellObject(db: Database, registry: ContentRegistry, account: AuthenticatedAccount, restaurantId: string, objectId: string): Record<string, unknown> {
  assertOwner(db, restaurantId, account);
  const object = db.prepare("SELECT * FROM object_instances WHERE id = ? AND restaurant_id = ?").get(objectId, restaurantId) as any;
  if (!object) throw new ApiError(404, "Placed object not found.");
  const definition = registry.furnitureById.get(object.definition_id);
  assertApplianceIdle(db,restaurantId,objectId,definition);
  assertTableEmpty(db,objectId);
  const refund = Math.max(0, Math.round((definition?.costCents ?? 0) * 0.4 * (1 - object.wear / 150)));
  transaction(db, () => {
    db.prepare("DELETE FROM object_instances WHERE id = ?").run(objectId);
    db.prepare("UPDATE restaurants SET treasury_cents = treasury_cents + ? WHERE id = ?").run(refund, restaurantId);
  });
  return { refundCents: refund, layout: getLayout(db, registry, restaurantId) };
}

export function expandRestaurant(db: Database, registry: ContentRegistry, account: AuthenticatedAccount, restaurantId: string, body: Record<string, unknown>): Record<string, unknown> {
  const restaurant = assertOwner(db, restaurantId, account);
  ensureLayout(db,registry,restaurantId);
  if ((body.fromWidth!==undefined && body.fromWidth!==restaurant.build_width) || (body.fromHeight!==undefined && body.fromHeight!==restaurant.build_height))
    throw new ApiError(409,"The room changed. Reopen the studio to refresh the estimate.");
  function recordBuild(width:number,height:number,amount:number) {
    db.prepare(`INSERT INTO ledger_entries (id, restaurant_id, character_id, category, amount_cents, reference_type, reference_id, created_at)
      VALUES (?, ?, ?, 'construction', ?, 'building', ?, ?)`)
      .run(newId("ledger"),restaurantId,account.characterId,-amount,`${width}x${height}`,Date.now());
  }
  if(restaurant.build_width===0){
    const w=integer(body.width,"width"), h=integer(body.height,"height");
    if(w<8||h<8)throw new ApiError(400,"A starter room needs at least 4 × 4 metres.");
    const costCents=w*h*buildRate;
    transaction(db,()=>{
      checkBuilding(db,registry,restaurantId,w,h);
      if(!db.prepare("UPDATE restaurants SET build_width=?,build_height=?,treasury_cents=treasury_cents-? WHERE id=? AND treasury_cents>=? AND build_width=0").run(w,h,costCents,restaurantId,costCents).changes)
        throw new ApiError(409,"Choose a smaller or more affordable first room.");
      ensureLayout(db,registry,restaurantId,true);
      recordBuild(w,h,costCents);
    });
    return {costCents,layout:getLayout(db,registry,restaurantId)};
  }
  const addWidth = integer(body.addWidth ?? 0, "addWidth");
  const addHeight = integer(body.addHeight ?? 0, "addHeight");
  if (addWidth < 0 || addHeight < 0 || addWidth + addHeight < 1 || addWidth > 12 || addHeight > 12) throw new ApiError(400, "An add-on may extend width and/or height by 1–12 cells.");
  const width = restaurant.build_width + addWidth;
  const height = restaurant.build_height + addHeight;
  if (width > 64 || height > 64) throw new ApiError(400, "V1 restaurants are limited to a 64×64 footprint.");
  const newCells = width * height - restaurant.build_width * restaurant.build_height;
  checkBuilding(db,registry,restaurantId,width,height);
  const cost = newCells * buildRate;
  if (restaurant.treasury_cents < cost) throw new ApiError(409, "Restaurant treasury cannot cover this add-on.");
  const now = Date.now();
  transaction(db, () => {
    db.prepare("UPDATE restaurants SET build_width = ?, build_height = ?, treasury_cents = treasury_cents - ? WHERE id = ?").run(width, height, cost, restaurantId);
    const insert = db.prepare("INSERT INTO floor_cells (restaurant_id, grid_x, grid_y, surface_id, room_tag, walkable, updated_at) VALUES (?, ?, ?, 'sealed-concrete', 'unassigned', 1, ?)");
    for (let y = 0; y < height; y += 1) {
      for (let x = 0; x < width; x += 1) {
        if (x >= restaurant.build_width || y >= restaurant.build_height) insert.run(restaurantId, x, y, now);
      }
    }
    // Extend east first. The south strip then spans the whole new width.
    const blocked=occupiedCells(db,registry,restaurantId);
    for(const p of db.prepare("SELECT grid_x AS x,grid_y AS y FROM floor_cells WHERE restaurant_id=? AND walkable=0").all(restaurantId))
      blocked.add(`${p.x}:${p.y}`);
    const put=db.prepare(`INSERT INTO wall_edges(id,restaurant_id,grid_x,grid_y,edge,wall_style_id,opening_type,rotation,updated_at)
      VALUES(?,?,?,?,?,'painted-plaster',?,?,?) ON CONFLICT(restaurant_id,grid_x,grid_y,edge) DO NOTHING`);
    const edge=(x:number,y:number,direction:string,opening="solid")=>
      put.run(newId("wall"),restaurantId,x,y,direction,opening,["north","east","south","west"].indexOf(direction)*90,now);
    function connect(side:"east"|"south",length:number){
      const east=side==="east";
      const candidates=[];
      const read=db.prepare("SELECT opening_type FROM wall_edges WHERE restaurant_id=? AND grid_x=? AND grid_y=? AND edge=?");
      for(let i=0;i<length;i++){
        const x=east?restaurant.build_width-1:i, y=east?i:restaurant.build_height-1;
        edge(x,y,side);
        const kind=String(read.get(restaurantId,x,y,side)?.opening_type);
        const passable=["door","arch","service-door"].includes(kind);
        const nx=x+Number(east), ny=y+Number(!east);
        if(!blocked.has(`${x}:${y}`)&&!blocked.has(`${nx}:${ny}`)){
          const score=(passable?0:length)+(kind==="window"?length:0)+Math.abs(i-(length-1)/2);
          candidates.push({x,y,nx,ny,score,passable});
        }
        edge(east?width-1:x,east?y:height-1,side,passable?kind:"solid");
      }
      const best=candidates.sort((a,b)=>a.score-b.score)[0];
      if(!best)throw new ApiError(409,`Clear one cell along the ${side} wall for a connecting door.`);
      if(!best.passable)db.prepare(`UPDATE wall_edges SET opening_type='door',updated_at=?
        WHERE restaurant_id=? AND grid_x=? AND grid_y=? AND edge=?`).run(now,restaurantId,best.x,best.y,side);
      db.prepare("INSERT INTO section_connections VALUES(?,?,?,?,?,?)").run(restaurantId,best.x,best.y,side,best.nx,best.ny);
    }
    if(addWidth){
      connect("east",restaurant.build_height);
      for(let x=restaurant.build_width;x<width;x++){
        edge(x,0,"north"); edge(x,restaurant.build_height-1,"south");
      }
    }
    if(addHeight){
      connect("south",width);
      for(let y=restaurant.build_height;y<height;y++){
        edge(0,y,"west"); edge(width-1,y,"east");
      }
    }
    recordBuild(width,height,cost);
  });
  return { width, height, costCents: cost, layout: getLayout(db, registry, restaurantId) };
}
