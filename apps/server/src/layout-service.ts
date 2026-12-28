import {createHash} from "node:crypto";
import {commercialSite,checkCommercialPlan,writeCommercialPlan} from "./commercial-site.js";
import {STOREY} from "./commercial-walk.js";
import {groundItem} from "./parking.js";
import {crossesWall,dimensions,fits,markWall,wallSpan} from "./construction-geometry.js";
import {amenities,facilitiesRecorded,furnishFacilities} from "./facilities.js";
import {applyVenueRooms,venueRooms} from "./venue-rooms.js";
import {equipmentShop,purchaseEquipment} from "./equipment.js";
import {barSections} from "./dining-tables.js";
import {trimDrawer,type DrawerKind} from "./drawers.js";
import {drawerKind,drawerSpace,ranked,rarity} from "./equipment-ranks.js";
import {dispenser,softDrinkCapacity} from "./soft-drinks.js";
import {physicalPlan,readShell,serviceShell} from "./floor-shell.js";
import {recoveryLayout} from "./recovery-spots.js";
import {classic,legacyRoomPlan,previousHall,roomPlan,type StarterObject} from "./room-plans.js";
import {expandVenue,venueBar,venueFormat,type VenueFormat} from "./npc-venues.js";
export {defaultFurnishings} from "./room-plans.js";
import { assertApplianceIdle, kitchenCapacity } from "./burners.js";
import {activeDishMachine} from "./dish-machine.js";
import { placeHouse } from "./opponents.js";
import {businessParcel,requireSign} from "./property-sign.js";
import { buildRate, debt, property, purchaseSpec } from "./plots.js";
import { frontage } from "./supplier.js";
import {posLayout} from "./pos.js";
import {cleaningBays,openingChecklist} from "./opening.js";
import {restaurantMenu} from "./menu.js";
import {recordMenuUpkeep} from "./menu-upkeep.js";
import {monthlyUpkeep} from "./house-upkeep.js";
import {floorAccess,serviceEdges} from "./floor-visits.js";
import {wallFixtures} from "./room-lighting.js";
import { bayOptions, checkBuilding, changeLot, changeMount, lotProps, lotSize, objectLimit, outdoorLimit, parking } from "./parking.js";
import type { ContentRegistry } from "./content.js";
import { newId, transaction } from "./database.js";
import {prepareOnce} from "./statements.js";
import {collisionMap} from "./movement.js";
import { aggregateFurnitureEffects, type FurnitureEffectsSummary } from "./furniture-effects.js";
import { ApiError, type AuthenticatedAccount, type Database, type FurnitureDefinition } from "./types.js";
import {staffDirectory} from "./staff.js";
import {loadEmployeeRoster} from "./employee-roster.js";
type CellInput = { x: number; y: number };
type RoomBounds={id:string;build_width:number;build_height:number};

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

function fixtureLevel(value:unknown,wholeLot:boolean){
  if(value===undefined)return 0;
  if(typeof value!=="number" || !Number.isInteger(value) || value<0 || value>(wholeLot?3:0))
    throw new ApiError(400,"Select a valid storey in the restaurant plan.");
  return value;
}

const activeRestaurant=prepareOnce("SELECT * FROM restaurants WHERE id = ? AND status = 'active'");
function restaurantRow(db: Database, restaurantId: string): any {
  const row = activeRestaurant(db).get(restaurantId);
  if (!row) throw new ApiError(404, "Restaurant not found.");
  return row;
}

function assertOwner(db: Database, restaurantId: string, account: AuthenticatedAccount): any {
  const row = restaurantRow(db, restaurantId);
  if (row.owner_character_id !== account.characterId) throw new ApiError(403, "Only this restaurant's owner can change its layout.");
  return row;
}

function requireLegacyEditor(db:Database,id:string){
  if(commercialSite(db,id))throw new ApiError(409,"This building uses a whole-lot plan. Reopen the studio.");
}

function ensureInside(row: RoomBounds, x: number, y: number, width = 1, height = 1): void {
  if (!fits(row.build_width,row.build_height,x,y,width,height)) {
    throw new ApiError(400, "The placement must remain inside the restaurant footprint.");
  }
}

function occupiedCells(db: Database, registry: ContentRegistry, restaurantId: string, exceptId?: string,level=0) {
  // The owner of each footprint distinguishes a wall between two pieces
  // from a wall through the middle of a piece. Count slide targets too.
  const occupied = new Map<string,number>();
  let piece=0;
  const rows = db.prepare("SELECT * FROM object_instances WHERE restaurant_id = ? AND level=? AND id <> ?").all(restaurantId,level,exceptId ?? "") as any[];
  for (const row of rows) {
    const definition = ranked(registry.furnitureById.get(row.definition_id),row.equipment_rank);
    if (!definition) continue;
    const size = dimensions(definition, row.rotation);
    piece++;
    for (let y = row.grid_y; y < row.grid_y + size.height; y += 1) {
      for (let x = row.grid_x; x < row.grid_x + size.width; x += 1) occupied.set(`${x}:${y}`,piece);
    }
  }
  for(const row of db.prepare(`SELECT o.definition_id,o.equipment_rank,o.rotation,t.x,t.y FROM active_table_slides t
      JOIN object_instances o ON t.object_id=o.id WHERE t.restaurant_id=? AND o.level=?`).all(restaurantId,level)){
    const def=ranked(registry.furnitureById.get(String(row.definition_id)),Number(row.equipment_rank));
    if(!def)continue;
    const d=dimensions(def,Number(row.rotation));
    piece++;
    for(let y=0;y<d.height;y++)for(let x=0;x<d.width;x++)occupied.set(`${Number(row.x)+x}:${Number(row.y)+y}`,piece);
  }
  return occupied;
}

function assertClear(db: Database, registry: ContentRegistry, room: RoomBounds, x: number, y: number, width: number, height: number, exceptId?: string,level=0): void {
  const restaurantId=room.id;
  // A worker can step into an otherwise valid preview between aim and click.
  // Recheck the live floor at commit time, including the movement clearance.
  if(db.prepare(`SELECT 1 FROM shift_presences p JOIN service_shifts s ON s.id=p.service_shift_id
    WHERE s.restaurant_id=? AND s.state IN ('crew-call','open','closing') AND p.left_at IS NULL
    AND ABS(p.elevation-?)<.2 AND p.position_x>? AND p.position_x<? AND p.position_y>? AND p.position_y<? LIMIT 1`)
    .get(restaurantId,level*STOREY,x-.2,x+width+.2,y-.2,y+height+.2))
    throw new ApiError(409,"Someone is standing there. Wait for them to move.");
  // Upper walls and flooring are in the complete plan. The final pass checks
  // them together with all equipment after moves and swaps have settled.
  if(level)return;
  const occupied = occupiedCells(db, registry, restaurantId, exceptId);
  if(db.prepare(`SELECT 1 FROM floor_cells WHERE restaurant_id=? AND grid_x>=? AND grid_x<? AND grid_y>=? AND grid_y<?
      AND (walkable=0 OR room_tag='restroom') LIMIT 1`).get(restaurantId,x,x+width,y,y+height))
    throw new ApiError(409,"Keep the restroom and supply station clear.");
  for(const c of connections(db,restaurantId)){
    for (const [cx,cy] of [[c.x,c.y],[c.nx,c.ny]] as const){
      if(cx>=x && cx<x+width && cy>=y && cy<y+height)throw new ApiError(409,"Keep both sides of a section door clear.");
    }
  }
  const doors=new Set<number>(),cuts=new Set<number>();
  const walls=db.prepare(`SELECT grid_x x,grid_y y,edge,opening_type FROM wall_edges
    WHERE restaurant_id=? AND grid_x BETWEEN ? AND ? AND grid_y BETWEEN ? AND ?`)
    .all(restaurantId,x-1,x+width,y-1,y+height) as {x:number;y:number;edge:string;opening_type:string}[];
  for(const wall of walls){
    const span=wallSpan(room.build_width,room.build_height,wall.x,wall.y,wall.edge);
    if(span)markWall(doors,cuts,span,["door","service-door","arch"].includes(wall.opening_type));
  }
  let overlap=false;
  for (let cy = y; cy < y + height; cy += 1) {
    for (let cx = x; cx < x + width; cx += 1) {
      const index=cy*room.build_width+cx;
      if(doors.has(index))throw new ApiError(409,"Keep both sides of a door clear.");
      if(crossesWall(cuts,room.build_width,index,cx>x,cy>y))throw new ApiError(409,"Furniture cannot cross a wall.");
      if (occupied.has(`${cx}:${cy}`)) overlap=true;
    }
  }
  if(overlap)throw new ApiError(409, "That footprint overlaps another object.");
}

// The first version of this room had its range under the future restroom.
const furnished=classic.objects.map<StarterObject>(o=>o[0]==="range"?["range",16,3,0]:o);
const original:StarterObject[]=[
  ["host-stand",2,2,0],["table-two",3,6,0],["table-four",8,5,0],["table-two",4,11,0],
  ["service-station",11,10,0],["range",16,3,0],["prep",16,8,0],["pass",15,12,0],
  ["dish-machine",20,11,90],["plants",1,13,0],
];

function placeInterior(db:Database,id:string,now:number,plan:typeof classic,old:string[],fixturesOnly=false,split=14){
  // Refit the included terminals after renovating a stock kitchen.
  if(old.length)db.prepare("DELETE FROM object_instances WHERE restaurant_id=? AND id GLOB 'pos_*'").run(id);
  const move=db.prepare("UPDATE object_instances SET grid_x=?,grid_y=?,rotation=?,updated_at=?,definition_id=? WHERE id=?");
  const insert=db.prepare("INSERT INTO object_instances (id,restaurant_id,definition_id,grid_x,grid_y,rotation,placed_at,updated_at) VALUES (?,?,?,?,?,?,?,?)");
  for(const [i,[sku,x,y,r]] of plan.objects.entries()){
    if(old[i])move.run(x,y,r,now,sku,old[i]!);
    else insert.run(newId("object"),id,sku,x,y,r,now,now);
  }
  if(plan===classic || fixturesOnly)return;
  db.prepare("UPDATE floor_cells SET surface_id=?,updated_at=? WHERE restaurant_id=? AND room_tag='dining'").run(plan.floor,now,id);
  db.prepare(`UPDATE wall_edges SET wall_style_id=?,updated_at=?,
    opening_type=CASE WHEN edge=? AND (CASE WHEN edge='west' THEN grid_y ELSE grid_x END) % 14 BETWEEN 5 AND 9
      THEN 'window' ELSE opening_type END
    WHERE restaurant_id=? AND grid_x<? AND edge IN ('west','north','south')`).run(plan.wall,now,plan.windows,id,split);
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
  const objects=db.prepare("SELECT * FROM object_instances WHERE restaurant_id=? AND id NOT GLOB 'pos_*'").all(id);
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
  const keep=originalFixtures(db,id,legacyRoomPlan(concept,style));
  if(keep)placeInterior(db,id,Date.now(),roomPlan(concept,style),keep,true);
}

function originalFixtures(db:Database,id:string,prior:typeof classic){
  const objects=db.prepare("SELECT * FROM object_instances WHERE restaurant_id=? AND id NOT GLOB 'pos_*'").all(id);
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
  return keep;
}

function furnish(db:Database,restaurantId:string,now:number,existing=false,plan=classic,format?:VenueFormat) {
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
  const split=format?.split??14,height=format?.height??16;
  if(format){
    // A renovated room keeps the original tables, station history and wear.
    const retained=db.prepare("SELECT id,definition_id FROM object_instances WHERE restaurant_id=? AND id NOT GLOB 'pos_*' ORDER BY placed_at").all(restaurantId);
    for(const [sku] of plan.objects){
      let index=retained.findIndex(o=>o.definition_id===(sku==="dish-machine-high-temp"?"dish-machine":sku));
      if(index<0 && sku==="service-station")index=retained.findIndex(o=>o.definition_id==="espresso");
      if(index<0 && sku==="bar-pair")index=retained.findIndex(o=>o.definition_id==="table-two");
      old.push(index<0?"":String(retained.splice(index,1)[0]!.id));
    }
    if(retained.length)throw new Error("Missing placement for an existing fixture at "+restaurantId);
  }
  const wall=db.prepare(`INSERT INTO wall_edges (id,restaurant_id,grid_x,grid_y,edge,wall_style_id,opening_type,rotation,updated_at)
    VALUES (?,?,?,?,'east','painted-plaster',?,90,?)`);
  const doors=format?[7,8,14,15,height-9,height-8]:[7,8];
  for(let y=0;y<height;y++)wall.run(newId("wall"),restaurantId,split-1,y,doors.includes(y)?"service-door":"solid",now);
  placeInterior(db,restaurantId,now,plan,old,false,split);
  furnishFacilities(db,restaurantId,now,false,split);
  if(format)applyVenueRooms(db,restaurantId,now,format);
  if(format)db.prepare("INSERT OR IGNORE INTO application_meta(key,value) VALUES(?,'1')").run("hall-kitchen-v2/"+restaurantId);
  if(format)db.prepare("INSERT OR IGNORE INTO application_meta(key,value) VALUES(?,'1')").run("hall-dining-v1/"+restaurantId);
  if(format && venueBar(format.cuisine))
    db.prepare("INSERT OR IGNORE INTO application_meta(key,value) VALUES(?,'1'),(?,'1')")
      .run("hall-bar-v1/"+restaurantId,"hall-seats-v1/"+restaurantId);
  if(!existing)db.prepare("INSERT OR IGNORE INTO application_meta(key,value) VALUES(?,'1'),(?,'1')")
    .run("dining-room-v3/"+restaurantId,"kitchen-v4/"+restaurantId);
}

// Refit only unedited first-generation NPC halls, after the last active
// shift. Keep fixture IDs, wear, table history, and the included terminals.
function refitHall(db:Database,id:string,format:VenueFormat,concept:string,style:string){
  const key="hall-kitchen-v2/"+id;
  if(db.prepare("SELECT 1 FROM application_meta WHERE key=?").get(key) ||
    db.prepare("SELECT 1 FROM service_shifts WHERE restaurant_id=? AND state<>'closed' LIMIT 1").get(id))return;
  const prior=previousHall(format);
  const furniture=db.prepare("SELECT * FROM object_instances WHERE restaurant_id=? AND id NOT GLOB 'pos_*'").all(id);
  if(furniture.length!==prior.length || furniture.some(o=>o.primary_color || o.secondary_color || o.equipment_rank!==1))return;
  const at=(o:Record<string,unknown>,[sku,x,y,r]:StarterObject)=>
    o.definition_id===sku && o.grid_x===x && o.grid_y===y && o.rotation===r;
  if(!prior.every(p=>furniture.some(o=>at(o,p))))return;
  const tiles=db.prepare("SELECT COUNT(*) n,COUNT(DISTINCT updated_at) stamps FROM floor_cells WHERE restaurant_id=?").get(id);
  const walls=db.prepare("SELECT COUNT(*) n,COUNT(DISTINCT updated_at) stamps FROM wall_edges WHERE restaurant_id=?").get(id);
  if(tiles?.n!==format.width*format.height || tiles.stamps!==1 ||
    walls?.n!==2*format.width+3*format.height+8 || walls.stamps!==1)return;
  // The bar adds a new fixture rather than trading away an existing station.
  const next=roomPlan(concept,style,format,true,true).objects.filter(([sku])=>sku!=="bar-well");
  const replacements=next.filter(p=>!furniture.some(o=>at(o,p)));
  const moving=furniture.filter(o=>!next.some(p=>at(o,p)));
  const changes=replacements.map(([sku,x,y,r])=>{
    let i=moving.findIndex(o=>o.definition_id===sku);
    if(i<0 && sku==="service-station")i=moving.findIndex(o=>o.definition_id==="water-station");
    return {sku,x,y,r,objectId:i>=0?moving.splice(i,1)[0]!.id:null};
  });
  if(changes.some(c=>!c.objectId) || moving.some(o=>o.definition_id!=="water-station" && o.definition_id!=="espresso"))return;
  transaction(db,()=>{
    const now=Date.now();
    const move=db.prepare("UPDATE object_instances SET definition_id=?,grid_x=?,grid_y=?,rotation=?,updated_at=? WHERE id=?");
    for(const {sku,x,y,r,objectId} of changes)move.run(sku,x,y,r,now,String(objectId));
    for(const o of moving)db.prepare("DELETE FROM object_instances WHERE id=?").run(String(o.id));
    applyVenueRooms(db,id,now,format);
    db.prepare("DELETE FROM application_meta WHERE key IN (?,?)").run("hall-bar-v1/"+id,"hall-seats-v1/"+id);
    db.prepare("DELETE FROM application_meta WHERE key=?").run("hall-dining-v1/"+id);
    db.prepare("INSERT INTO application_meta(key,value) VALUES(?,'1')").run(key);
  });
}

// Only add a freestanding well to a stock NPC hall between shifts. Leave
// custom furniture, occupied sites, edited approach cells and dividers alone.
function refitBar(db:Database,id:string,format:VenueFormat,concept:string,style:string){
  const key="hall-bar-v1/"+id;
  if(!venueBar(format.cuisine) || db.prepare("SELECT 1 FROM application_meta WHERE key=?").get(key) ||
     db.prepare("SELECT 1 FROM service_shifts WHERE restaurant_id=? AND state<>'closed' LIMIT 1").get(id) ||
     !db.prepare("SELECT 1 FROM application_meta WHERE key=?").get("hall-kitchen-v2/"+id))return;
  const prior=!db.prepare("SELECT 1 FROM application_meta WHERE key=?").get("hall-dining-v1/"+id);
  const priorBar=!db.prepare("SELECT 1 FROM application_meta WHERE key=?").get("hall-seats-v1/"+id);
  const plan=roomPlan(concept,style,format,prior,priorBar).objects;
  const [,x,y,r]=plan.find(([sku])=>sku==="bar-well")!;
  const fixed=db.prepare("SELECT * FROM object_instances WHERE restaurant_id=? AND id NOT GLOB 'pos_*'").all(id);
  if(fixed.length!==plan.length-1 || fixed.some(o=>o.equipment_rank!==1 || o.primary_color || o.secondary_color ||
      !plan.some(([sku,px,py,rot])=>sku!=="bar-well" && o.definition_id===sku && o.grid_x===px && o.grid_y===py && o.rotation===rot)))return;
  const clear=db.prepare(`SELECT COUNT(*) n FROM floor_cells WHERE restaurant_id=? AND walkable=1 AND room_tag='dining'
      AND grid_x BETWEEN ? AND ? AND grid_y BETWEEN ? AND ?`).get(id,x,x+3,y-1,y+2);
  if(clear?.n!==16 || db.prepare(`SELECT 1 FROM wall_edges WHERE restaurant_id=? AND grid_x BETWEEN ? AND ? AND grid_y BETWEEN ? AND ?
      UNION ALL SELECT 1 FROM object_instances WHERE restaurant_id=? AND grid_x BETWEEN ? AND ? AND grid_y BETWEEN ? AND ?`)
      .get(id,x,x+3,y-1,y+2,id,x,x+3,y-1,y+2))return;
  transaction(db,()=>{
    const now=Date.now();
    db.prepare(`INSERT INTO object_instances(id,restaurant_id,definition_id,grid_x,grid_y,rotation,placed_at,updated_at)
      VALUES(?,?,'bar-well',?,?,?,?,?)`).run(newId("object"),id,x,y,r,now,now);
    db.prepare("INSERT INTO application_meta(key,value) VALUES(?,'1')").run(key);
  });
}

// Only exchange seating on the original floor between shifts. Preserve the
// object IDs used by table history and never replace an edited or ranked set.
function refitDining(db:Database,registry:ContentRegistry,id:string,format:VenueFormat,concept:string,style:string){
  const key="hall-dining-v1/"+id,seats="hall-seats-v1/"+id;
  const versions=db.prepare("SELECT key FROM application_meta WHERE key IN (?,?)").all(key,seats);
  const priorDining=!versions.some(v=>v.key===key);
  const priorBar=venueBar(format.cuisine) && !versions.some(v=>v.key===seats);
  if((!priorDining && !priorBar) ||
    db.prepare("SELECT 1 FROM service_shifts WHERE restaurant_id=? AND state<>'closed' LIMIT 1").get(id))return;
  const prior=roomPlan(concept,style,format,priorDining,priorBar).objects;
  const next=roomPlan(concept,style,format).objects;
  const fixed=db.prepare("SELECT * FROM object_instances WHERE restaurant_id=? AND id NOT GLOB 'pos_*'").all(id);
  if(fixed.length!==prior.length || fixed.some(o=>o.equipment_rank!==1 || o.primary_color || o.secondary_color))return;
  const clear=db.prepare(`SELECT COUNT(*) n FROM floor_cells WHERE restaurant_id=? AND walkable=1 AND room_tag='dining'
    AND grid_x BETWEEN ? AND ? AND grid_y BETWEEN ? AND ?`);
  const obstruction=db.prepare(`SELECT 1 FROM wall_edges WHERE restaurant_id=? AND grid_x BETWEEN ? AND ? AND grid_y BETWEEN ? AND ?
    UNION ALL SELECT 1 FROM object_instances WHERE restaurant_id=? AND id GLOB 'pos_*' AND grid_x BETWEEN ? AND ? AND grid_y BETWEEN ? AND ?`);
  const changes:{replacement:string,px:number,py:number,rotation:number,id:string}[]=[];
  for(const [i,[sku,x,y,r]] of prior.entries()){
    const old=fixed.find(o=>o.definition_id===sku && o.grid_x===x && o.grid_y===y && o.rotation===r);
    if(!old)return;
    const [replacement,px,py,rotation]=next[i]!;
    if(replacement===sku && px===x && py===y && rotation===r)continue;
    const {width,height}=registry.furnitureById.get(replacement)!;
    const aisle=barSections.has(replacement)?1:0;
    const bounds=[id,px,px+width-1,py-aisle,py+height-1+aisle];
    if(clear.get(...bounds)?.n!==width*(height+aisle*2) || obstruction.get(...bounds,...bounds))return;
    changes.push({replacement,px,py,rotation,id:String(old.id)});
  }
  transaction(db,()=>{
    const move=db.prepare("UPDATE object_instances SET definition_id=?,grid_x=?,grid_y=?,rotation=?,updated_at=? WHERE id=?");
    for(const c of changes)move.run(c.replacement,c.px,c.py,c.rotation,Date.now(),c.id);
    const stamp=db.prepare("INSERT OR IGNORE INTO application_meta(key,value) VALUES(?,'1')");
    if(priorDining)stamp.run(key);
    if(priorBar)stamp.run(seats);
  });
}

// Upgrade previously visited NPC addresses before the district board is
// shown. Unvisited sites already have their new dimensions from seedWorld.
export function upgradeVenueLayouts(db:Database,registry:ContentRegistry){
  for(const {id} of db.prepare(`SELECT id FROM restaurants r WHERE is_npc=1 AND owner_character_id IS NULL
    AND build_width=24 AND build_height=16 AND status='active'
    AND EXISTS(SELECT 1 FROM floor_cells WHERE restaurant_id=r.id)
    AND NOT EXISTS(SELECT 1 FROM service_shifts WHERE restaurant_id=r.id AND state<>'closed')
    AND NOT EXISTS(SELECT 1 FROM restaurant_plots WHERE restaurant_id=r.id)`).all())
    if(venueFormat(String(id)))ensureLayout(db,registry,String(id));
}

const hasFloor=prepareOnce("SELECT 1 FROM floor_cells WHERE restaurant_id = ? LIMIT 1");
export function ensureLayout(db: Database, registry: ContentRegistry, restaurantId: string, nested=false): void {
  const row = restaurantRow(db, restaurantId);
  if(!row.build_width||!row.build_height)return;
  // A cleared deed must stay empty, even if it used to hold a furnished diner.
  if(commercialSite(db,restaurantId))return;
  const existing = hasFloor(db).get(restaurantId);
  if (existing) {
    if(row.is_npc && !row.owner_character_id && row.build_width>24){
      const format=venueFormat(restaurantId,row.build_width);
      if(format && format.height===row.build_height){
        refitHall(db,restaurantId,format,row.concept,row.style);
        refitBar(db,restaurantId,format,row.concept,row.style);
        refitDining(db,registry,restaurantId,format,row.concept,row.style);
      }
    }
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
      const windows="street-windows-v1/"+restaurantId;
      const keys=db.prepare("SELECT key FROM application_meta WHERE key IN (?,?,?)")
        .all("dining-room-v3/"+restaurantId,"kitchen-v4/"+restaurantId,windows);
      if(!keys.some(t=>t.key==="dining-room-v3/"+restaurantId))
        transaction(db,()=>renovateNpc(db,restaurantId,legacyRoomPlan(row.concept,row.style)));
      if(!keys.some(t=>t.key==="kitchen-v4/"+restaurantId))
        transaction(db,()=>renovateKitchen(db,restaurantId,row.concept,row.style));
      if(!keys.some(t=>t.key===windows) && legacyRoomPlan(row.concept,row.style)===classic &&
        !db.prepare("SELECT 1 FROM service_shifts WHERE restaurant_id=? AND state<>'closed'").get(restaurantId)){
        transaction(db,()=>{
          const previous={...roomPlan(row.concept,row.style),windows:null};
          if(originalFixtures(db,restaurantId,previous))
            db.prepare(`UPDATE wall_edges SET opening_type='window',updated_at=? WHERE restaurant_id=?
              AND grid_y=0 AND edge='north' AND grid_x BETWEEN 5 AND 9 AND opening_type='solid'`).run(Date.now(),restaurantId);
          db.prepare("INSERT OR IGNORE INTO application_meta(key,value) VALUES(?,'1')").run(windows);
        });
      }
      // Two prior plans had an extra drinks fixture right beside the
      // service station. Reuse its bay and identity for linen storage.
      if(db.prepare("SELECT 1 FROM object_instances WHERE restaurant_id=? AND definition_id='espresso'").get(restaurantId)
          && !db.prepare("SELECT 1 FROM service_shifts WHERE restaurant_id=? AND state<>'closed' LIMIT 1").get(restaurantId)){
        const previous=roomPlan(row.concept,row.style,undefined,true);
        const keep=originalFixtures(db,restaurantId,previous);
        const unit=keep?.[previous.objects.findIndex(o=>o[0]==="espresso")];
        if(unit)db.prepare("UPDATE object_instances SET definition_id='linen-storage',updated_at=? WHERE id=?").run(Date.now(),unit);
      }
      const format=venueFormat(restaurantId);
      if(format && !db.prepare("SELECT 1 FROM service_shifts WHERE restaurant_id=? AND state<>'closed'").get(restaurantId)
        && originalFixtures(db,restaurantId,roomPlan(row.concept,row.style))){
        transaction(db,()=>{
          if(!expandVenue(db,restaurantId,format))return;
          db.prepare("DELETE FROM wall_edges WHERE restaurant_id=?").run(restaurantId);
          db.prepare("DELETE FROM floor_cells WHERE restaurant_id=?").run(restaurantId);
          db.prepare("DELETE FROM application_meta WHERE key IN (?,?)").run("dining-room-v2/"+restaurantId,"facilities-1/"+restaurantId);
          ensureLayout(db,registry,restaurantId,true);
        });
      }
    }
    return;
  }
  const now = Date.now();
  const format=row.is_npc && !row.owner_character_id?venueFormat(restaurantId,row.build_width):undefined;
  const floor = db.prepare("INSERT INTO floor_cells (restaurant_id, grid_x, grid_y, surface_id, room_tag, walkable, updated_at) VALUES (?, ?, ?, ?, ?, 1, ?)");
  const wall = db.prepare("INSERT INTO wall_edges (id, restaurant_id, grid_x, grid_y, edge, wall_style_id, opening_type, rotation, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)");
  const seed=()=>{
    for (let y = 0; y < row.build_height; y += 1) {
      for (let x = 0; x < row.build_width; x += 1) {
        const kitchen = x >= (format?.split??Math.floor(row.build_width * 0.62));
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
      row.is_npc && !row.owner_character_id?roomPlan(row.concept,row.style,format):legacyRoomPlan(row.concept,row.style),format);
  };
  if(nested)seed();else transaction(db,seed);
}

const sectionEdges=prepareOnce("SELECT x,y,edge,nx,ny FROM section_connections WHERE restaurant_id=? ORDER BY y,x,edge");
function connections(db:Database,id:string) {
  return sectionEdges(db)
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

type RatingRow={definitionId:string;rank:number;wear:number;state:string;sku:string|null};
const layoutObjects=prepareOnce(`SELECT id, definition_id AS definitionId,equipment_rank AS rank, grid_x AS x, grid_y AS y, level, rotation, state, wear,
      primary_color AS primaryColor, secondary_color AS secondaryColor,o.drawer_kind AS drawer,f.sku AS fitting FROM object_instances o
      LEFT JOIN object_fittings f ON o.id=f.object_id AND f.slot='tabletop' WHERE restaurant_id=? ORDER BY placed_at`);
const layoutEntrance=prepareOnce(`SELECT grid_x+0.5 x,grid_y+0.5 y,edge FROM wall_edges WHERE restaurant_id=?
    AND opening_type IN ('door','arch','service-door') AND ((edge='north' AND grid_y=0) OR (edge='west' AND grid_x=0)
      OR (edge='south' AND grid_y=?) OR (edge='east' AND grid_x=?))
    ORDER BY CASE opening_type WHEN 'door' THEN 0 WHEN 'arch' THEN 1 ELSE 2 END,grid_y,grid_x LIMIT 1`);
const ratingObjects=prepareOnce(`SELECT definition_id AS definitionId,equipment_rank AS rank,wear,state,f.sku FROM object_instances o
    LEFT JOIN object_fittings f ON o.id=f.object_id AND f.slot='tabletop' WHERE restaurant_id=? AND o.id NOT GLOB 'pos_*' ORDER BY placed_at`);

export function streetEntrance(db:Database,id:string,height:number,width:number){
  return commercialSite(db,id)?.entrance??layoutEntrance(db).get(id,height-1,width-1);
}

// Read the same plan as the workers. No shift creation, simulation tick,
// subscription, seating, worker credentials or private management data.
export function streetDiningRoom(db:Database,registry:ContentRegistry,id:string){
  const row=restaurantRow(db,id);
  if(!row.build_width||!row.build_height)throw new ApiError(409,"This lot has no dining room yet.");
  const plan=getLayout(db,registry,id,false);
  const {restaurantId,entrance,width,height,floorTypes,cells,walls,objects,rooms,restroom,
    janitorDock,walkIn,dumpster,iceMachine,switches,tableSlides,toolBays}=plan;
  const mounts=wallFixtures(plan,floorAccess({...plan,walkToWork:true},registry.furnitureById));
  const restaurant={id,name:row.name,regionId:row.region_id,concept:row.concept,style:row.style,
    isNpc:!!row.is_npc&&!row.owner_character_id};
  // Only names and home roles are needed to reconstruct staff on the
  // street. Keep hiring data, contract IDs and account records private.
  const residents=restaurant.isNpc?staffDirectory(row).map(({name,roleId})=>({name,roleId})):
    Array.from(loadEmployeeRoster(db,id),([slot,person])=>({name:person.name,roleId:slot.split("/")[0]!}));
  return {restaurant,...(residents.length?{residents}:{}),lightLevel:row.light_level,layout:{restaurantId,entrance,width,height,
    floorTypes,cells,walls,objects,rooms,restroom,janitorDock,walkIn,dumpster,iceMachine,...mounts,switches,tableSlides,toolBays,
    ...(plan.site?{site:plan.site,parking:plan.parking,outside:plan.outside,
      lot:{width,height,obstacles:(plan.lot as ReturnType<typeof lotSize>).obstacles}}:{}),
    collision:collisionMap(plan,registry)}};
}

function readEquipment(db:Database,registry:ContentRegistry,restaurantId:string,outside:ReturnType<typeof lotProps>,
  drawerSlots?:{protein:number;produce:number}){
  const ratings:RatingRow[]=[];
  return {
    objects: layoutObjects(db)
      .all(restaurantId).map(({fitting,drawer,level,...obj})=>{
        // Broken hardware still holds stock. Match the shared drawer policy in drawers.ts.
        if(drawerSlots && (drawer==="protein" || drawer==="produce"))
          drawerSlots[drawer]=Math.max(drawerSlots[drawer],drawerSpace(Number(obj.rank)));
        const height=tabletopHeights.get(String(obj.definitionId));
        const def=ranked(registry.furnitureById.get(String(obj.definitionId)),Number(obj.rank));
        const placed={...obj,id:String(obj.id),definitionId:String(obj.definitionId),state:String(obj.state),wear:Number(obj.wear),
          x:Number(obj.x),y:Number(obj.y),rotation:Number(obj.rotation),...(level?{level:Number(level)}:{}),
          rank:Number(obj.rank),width:def?.width,height:def?.height,rarity:rarity(Number(obj.rank)),
          ...(dispenser(String(obj.definitionId))?{softDrinkCapacity:softDrinkCapacity(Number(obj.rank))}:{}),
          ...(height?{tabletop:{height,sku:fitting??""}}:{})};
        // Match the standalone rating query, including legacy terminals.
        if(!placed.id.startsWith("pos_"))ratings.push({definitionId:placed.definitionId,rank:placed.rank,
          state:placed.state,wear:placed.wear,sku:fitting==null?null:String(fitting)});
        return placed;
      }),
    furnitureEffects: furnitureSummary(registry,ratings,outside),
  };
}

// The existing floor shell is scoped to one connection, restaurant and
// transactional floor revision. The fixture stamp covers position, rank,
// wear and repairs. Tabletop fittings live in a separate table, and outdoor
// SKUs also affect ratings. Read both on every frame before reusing work.
const equipmentStamp=prepareOnce("SELECT stamp FROM temp.fixture_revision WHERE house=?");
const activeSlides=prepareOnce("SELECT object_id AS id,x,y FROM active_table_slides WHERE restaurant_id=? ORDER BY object_id");
const tabletopRows=prepareOnce(`SELECT f.object_id,f.sku FROM object_instances o
  JOIN object_fittings f ON o.id=f.object_id AND f.slot='tabletop'
  WHERE o.restaurant_id=? ORDER BY f.object_id`);
const serviceEquipment=new WeakMap<ReturnType<typeof serviceShell>,{
  registry:ContentRegistry;key:string;plan:ReturnType<typeof readEquipment>
}>();

function equipmentForFrame(db:Database,registry:ContentRegistry,id:string,
  shell:ReturnType<typeof serviceShell>,outside:ReturnType<typeof lotProps>){
  // On first use inside a transaction there may be no revision triggers.
  if(!shell.revision)return readEquipment(db,registry,id,outside);
  const key=JSON.stringify([equipmentStamp(db).get(id)?.stamp,tabletopRows(db).all(id),outside.map(p=>p.sku)]);
  let entry=serviceEquipment.get(shell);
  if(entry?.key!==key || entry.registry!==registry){
    entry={key,registry,plan:readEquipment(db,registry,id,outside)};
    serviceEquipment.set(shell,entry);
  }
  // Never expose cache references, even on the first read. posLayout may
  // append a legacy terminal and a live room can annotate its own fixtures.
  const {objects,furnitureEffects}=entry.plan;
  return {
    objects:objects.map(o=>o.tabletop?{...o,tabletop:{...o.tabletop}}:{...o}),
    furnitureEffects:structuredClone(furnitureEffects),
  };
}

// Purpose-built restroom and janitor facilities use only the floor tags.
// Custom rooms must still find a reachable free bay around current objects.
const fixedFacilities=new WeakMap<ReturnType<typeof serviceShell>,{
  cellMeters:number;facilities:ReturnType<typeof amenities>
}>();
function frameFacilities(shell:ReturnType<typeof serviceShell>,layout:Record<string,unknown>,registry:ContentRegistry){
  const cellMeters=registry.content.construction.grid.cellMeters;
  const saved=fixedFacilities.get(shell);
  if(saved?.cellMeters===cellMeters)return structuredClone(saved.facilities);
  const facilities=amenities(layout,registry);
  if(shell.revision && facilities.restroom)fixedFacilities.set(shell,{cellMeters,facilities:structuredClone(facilities)});
  return facilities;
}

export function getLayout(db: Database, registry: ContentRegistry, restaurantId: string, builder=true): Record<string, unknown> {
  ensureLayout(db, registry, restaurantId);
  const restaurant = restaurantRow(db, restaurantId);
  const site=commercialSite(db,restaurantId);
  const entrance=site?.entrance??layoutEntrance(db).get(restaurantId,restaurant.build_height-1,restaurant.build_width-1);
  const shell=builder?readShell(db,restaurantId):serviceShell(db,restaurantId);
  const drawerSlots={protein:drawerSpace(1),produce:drawerSpace(1)};
  const lot=lotSize(db,restaurantId),outside=lotProps(db,restaurantId);
  const layout={
    restaurantId,
    entrance:entrance??{},
    tableSlides:activeSlides(db).all(restaurantId),
    parking:parking(db,restaurantId),
    lot,outside:site?outside.map(p=>({...p,span:groundItem(registry,p.sku).span})):outside,
    ...(site?{site:builder?structuredClone(site):site}:{}),
    objectLimit:objectLimit(restaurant.build_width,restaurant.build_height),outdoorLimit:outdoorLimit(lot),
    connections:connections(db,restaurantId),
    ...(builder?{kitchen:kitchenCapacity(db,registry,restaurantId),debtCents:debt(db,restaurantId),
      tableOptions:tableOptions(registry),frontage:frontage(db,restaurantId),parkingOptions:bayOptions(registry),treasuryCents:restaurant.treasury_cents}:{}),
    width: restaurant.build_width,
    height: restaurant.build_height,
    cellMeters: registry.content.construction.grid.cellMeters,
    floorTypes:Object.fromEntries(registry.content.construction.surfaces.map(s=>[s.id,s.spaceType])),
    cells:shell.cells,walls:shell.walls,
    ...(builder?readEquipment(db,registry,restaurantId,outside,drawerSlots)
      :equipmentForFrame(db,registry,restaurantId,shell,outside)),
  };
  // The builder and live service select the same station when a room has
  // multiple machines. Moving or rotating one never creates extra capacity.
  const pit=builder?activeDishMachine(layout.objects):undefined;
  const pos=posLayout(db,registry,restaurantId,layout);
  // A legacy floor may have just received an included terminal from posLayout.
  if(builder)for(const obj of layout.objects){
    const def=ranked(registry.furnitureById.get(obj.definitionId),obj.rank);
    if(def)Object.assign(obj,{costCents:obj.rank===10 || obj.id.startsWith("pos_")?0:def.costCents,
      repairCostCents:def.repairCostCents??Math.round(def.costCents*.22),dishPit:def.dishPit,access:serviceEdges(def)});
  }
  const facilities=builder?amenities(layout,registry):frameFacilities(shell,layout,registry);
  const venue=facilities.restroom && facilities.restroom.width>4 && venueFormat(restaurantId,restaurant.build_width);
  if(venue)Object.assign(facilities,{rooms:venueRooms(venue)});
  const fittings=builder?{iceMachine:recoveryLayout(layout,registry).iceMachine}:physicalPlan(shell,registry,layout);
  const plan={...layout,pos,...facilities,...fittings} as unknown as Parameters<typeof openingChecklist>[3];
  const toolBays=cleaningBays(plan,!!restaurant.is_npc || property(db,restaurantId).structure==="Furnished",facilities.janitorDock);
  // Only include persistent plan data and inputs to the resale quote. The
  // shop rotation, cash balance and live positions are rechecked on commit.
  const draftVersion=builder?createHash("sha256").update(JSON.stringify([
    restaurantId,layout.width,layout.height,layout.connections,layout.cells,layout.walls,
    site,lot.obstacles,outside,layout.parking.map(b=>[b.index,b.space,b.front,b.side]),
    layout.objects.map(o=>[o.id,o.definitionId,o.x,o.y,o.level??0,o.rotation,o.rank,o.wear,o.tabletop?.sku])
  ])).digest("hex"):undefined;
  return {...layout,pos,...facilities,toolBays,...fittings,...(builder?{draftVersion,lotDraft:true,openingChecklist:openingChecklist(db,registry,restaurantId,plan,toolBays)}:{}),
    ...(builder && !restaurant.is_npc?{equipmentShop:{...equipmentShop(db,registry,restaurantId),drawerSlots,
      monthlyCents:monthlyUpkeep(db,registry,restaurantId)+(pos.tablets&&pos.autoRenew?pos.monthlyCents:0)}}:{}),
    ...(pit?{activeDishMachineId:pit.id}:{})};
}

export function getFurnitureEffects(db: Database, registry: ContentRegistry, restaurantId: string): FurnitureEffectsSummary {
  restaurantRow(db, restaurantId);
  const rows=ratingObjects(db).all(restaurantId) as RatingRow[];
  return furnitureSummary(registry,rows,lotProps(db,restaurantId));
}

function furnitureSummary(registry:ContentRegistry,rows:RatingRow[],outside:ReturnType<typeof lotProps>){
  const options=rows.some(row=>row.sku)?tableOptions(registry):[];
  const instances=rows.map(row=>{
    const fitting=options.find(v=>v.sku===row.sku);
    const edition=row.rank>1?ranked(registry.furnitureById.get(row.definitionId),row.rank):undefined;
    return {...row,...(edition?{edition}:{}),...(fitting?{fitting}:{})};
  });
  if(!outside.length)return aggregateFurnitureEffects(registry.content.furniture,instances);
  for(const prop of outside){
    instances.push({definitionId:prop.sku,sku:null,state:"operational",wear:0,rank:1});
  }
  const ground=registry.supplies.filter(i=>i.ground).flatMap(i=>i.variants.map(v=>({
    id:v.key,costCents:v.priceCents,width:0,height:0,upkeepCents:v.stats.upkeepCents!,
    stats:{ambience:v.stats.form!*.5,service:v.stats.function!*.5}
  })));
  return aggregateFurnitureEffects([...registry.content.furniture,...ground],instances);
}

export function foundRestaurant(db: Database, registry: ContentRegistry, account: AuthenticatedAccount, body: Record<string, unknown>, session?:string): Record<string, unknown> {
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
  if(session!==undefined)requireSign(db,account.characterId,session,regionId,businessParcel(db,regionId,body.site).lot);
  if(body.plotId!==undefined && body.ownerOptIn!==true)throw new ApiError(400,"Confirm ownership first.");
  const cost=body.finance===true?Math.ceil(plot.priceCents/5):plot.priceCents;
  const borrowed=plot.priceCents-cost;
  const character = db.prepare("SELECT cash_cents FROM characters WHERE id = ?").get(account.characterId) as any;
  if (character.cash_cents < cost) throw new ApiError(409, "Your shared balance cannot cover this property.");
  const id = newId("restaurant");
  const now = Date.now();
  transaction(db, () => {
    db.prepare("UPDATE characters SET cash_cents = cash_cents - ? WHERE id = ?").run(cost, account.characterId);
    db.prepare(`INSERT INTO restaurants
      (id, region_id, owner_character_id, name, concept, style, rating, sanitation, treasury_cents, build_width, build_height, generation, is_npc, opened_at)
      VALUES (?, ?, ?, ?, ?, ?, 3.5, 100, 800000, ?, ?, 1, 0, ?)`)
      .run(id, regionId, account.characterId, name, concept, style, plot.building[0]!,plot.building[1]!,now);
    placeHouse(db,id,regionId,body.site);
    db.prepare("INSERT INTO restaurant_plots VALUES(?,?,?)").run(id,JSON.stringify(plot),borrowed);
    recordMenuUpkeep(db,id,restaurantMenu(db,id),now);
    ensureLayout(db,registry,id,true);
  });
  return { id, name, regionId, concept, style, plotId:plot.id, debtCents:borrowed, foundingCostCents: cost };
}

// Actual cubicles and the janitor dock have structural tags that a paint brush cannot move.
const floorFinish=prepareOnce(`UPDATE floor_cells SET surface_id = ?,
  room_tag = CASE WHEN room_tag IN ('restroom','janitor') THEN room_tag ELSE ? END,
  updated_at = ? WHERE restaurant_id = ? AND grid_x = ? AND grid_y = ?`);

export function paintFloor(db: Database, registry: ContentRegistry, account: AuthenticatedAccount, restaurantId: string, body: Record<string, unknown>): Record<string, unknown> {
  const restaurant = assertOwner(db, restaurantId, account);
  requireLegacyEditor(db,restaurantId);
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
    const update = floorFinish(db);
    for (const cell of unique.values()) update.run(surfaceId,surface.spaceType,now,restaurantId,cell.x,cell.y);
    db.prepare("UPDATE restaurants SET treasury_cents = treasury_cents - ? WHERE id = ?").run(cost, restaurantId);
    db.prepare("INSERT INTO ledger_entries (id, restaurant_id, character_id, category, amount_cents, reference_type, reference_id, created_at) VALUES (?, ?, ?, 'construction', ?, 'surface', ?, ?)")
      .run(newId("ledger"), restaurantId, account.characterId, -cost, surfaceId, now);
  });
  return { costCents: cost, changed: unique.size, layout: getLayout(db, registry, restaurantId) };
}

const putWall=prepareOnce(`INSERT INTO wall_edges (id, restaurant_id, grid_x, grid_y, edge, wall_style_id, opening_type, rotation, updated_at)
  VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
  ON CONFLICT(restaurant_id, grid_x, grid_y, edge) DO UPDATE SET wall_style_id = excluded.wall_style_id, opening_type = excluded.opening_type, rotation = excluded.rotation, updated_at = excluded.updated_at`);
const adjacentDock=prepareOnce(`SELECT 1 FROM floor_cells WHERE restaurant_id=? AND room_tag IN ('restroom','janitor')
  AND ((grid_x=? AND grid_y=?) OR (grid_x=? AND grid_y=?))`);
function wallAccess(db:Database,room:RoomBounds,doors:ReturnType<typeof connections>,x:number,y:number,edge:string,opening:string){
  const span=wallSpan(room.build_width,room.build_height,x,y,edge);
  if(!span)throw new ApiError(400,"Unknown wall edge.");
  const passage=["door","service-door","arch"].includes(opening);
  if(!passage && !["solid","window","erase"].includes(opening))throw new ApiError(400,"Unknown wall opening.");
  for(const c of doors){
    if(x===c.nx && y===c.ny && span.reverse===c.edge)throw new ApiError(409,"Edit this section door from its original side.");
    if(x===c.x && y===c.y && edge===c.edge && !passage)throw new ApiError(409,"A section connection must stay open.");
  }
  if(adjacentDock(db).get(room.id,x,y,span.nx,span.ny))throw new ApiError(409,"Keep the restroom entrance and supply station accessible.");
  return {...span,passage};
}

export function upsertWall(db: Database, registry: ContentRegistry, account: AuthenticatedAccount, restaurantId: string, body: Record<string, unknown>): Record<string, unknown> {
  const restaurant = assertOwner(db, restaurantId, account);
  requireLegacyEditor(db,restaurantId);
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
    wallAccess(db,restaurant,doors,cx,cy,edge,opening);
    const current=existing.get(restaurantId,cx,cy,edge);
    if(current?.wall_style_id!==styleId || current.opening_type!==opening)sections.push({cx,cy});
  }
  if (!sections.length)throw new ApiError(409,"This wall is already in place.");
  const costCents=style.costCents*sections.length;
  if (restaurant.treasury_cents < costCents) throw new ApiError(409, "Restaurant treasury cannot cover this wall purchase.");
  const now = Date.now();
  return transaction(db, () => {
    const put=putWall(db);
    for (const {cx,cy} of sections)put.run(newId("wall"),restaurantId,cx,cy,edge,styleId,opening,normalizeRotation(body.rotation),now);
    db.prepare("UPDATE restaurants SET treasury_cents = treasury_cents - ? WHERE id = ?").run(costCents, restaurantId);
    db.prepare("INSERT INTO ledger_entries (id, restaurant_id, character_id, category, amount_cents, reference_type, reference_id, created_at) VALUES (?, ?, ?, 'construction', ?, 'wall', ?, ?)")
      .run(newId("ledger"), restaurantId, account.characterId, -costCents, styleId, now);
    const layout=getLayout(db,registry,restaurantId);
    assertBarSeating(layout);
    return {costCents,changed:sections.length,layout};
  });
}

function installPiece(db:Database,registry:ContentRegistry,account:AuthenticatedAccount,restaurant:RoomBounds,body:Record<string,unknown>,now:number,wholeLot=false){
  const restaurantId=restaurant.id;
  const base = registry.furnitureById.get(String(body.definitionId ?? ""));
  if (!base) throw new ApiError(400, "Unknown furniture definition.");
  const x = integer(body.x, "x");
  const y = integer(body.y, "y");
  const rotation = normalizeRotation(body.rotation);
  const id = newId("object");
  const limit=objectLimit(restaurant.build_width,restaurant.build_height);
  const level=fixtureLevel(body.level,wholeLot);
  if(Number(db.prepare("SELECT count(*) AS n FROM object_instances WHERE restaurant_id=? AND level=?").get(restaurantId,level)!.n)>=limit)
    throw new ApiError(409,"This floor holds up to "+limit+" indoor pieces. Expand or remove a piece first.");
  const {definition,rank,costCents}=purchaseEquipment(db,restaurantId,base,body,now);
  const size = dimensions(definition, rotation);
  ensureInside(restaurant, x, y, size.width, size.height);
  assertClear(db, registry, restaurant, x, y, size.width, size.height,undefined,level);
  const drawer=drawerKind(base);
  db.prepare(`INSERT INTO object_instances
    (id, restaurant_id, definition_id, grid_x, grid_y, rotation, primary_color, secondary_color, placed_at, updated_at,equipment_rank,drawer_kind,level)
    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`)
    .run(id, restaurantId, definition.id, x, y, rotation, body.primaryColor ? String(body.primaryColor) : null, body.secondaryColor ? String(body.secondaryColor) : null, now, now,rank,drawer,level);
  db.prepare("INSERT INTO ledger_entries (id, restaurant_id, character_id, category, amount_cents, reference_type, reference_id, created_at) VALUES (?, ?, ?, 'furniture', ?, 'object', ?, ?)")
    .run(newId("ledger"), restaurantId, account.characterId, -costCents, id, now);
  return {id,costCents};
}

export function placeObject(db: Database, registry: ContentRegistry, account: AuthenticatedAccount, restaurantId: string, body: Record<string, unknown>): Record<string, unknown> {
  const restaurant = assertOwner(db, restaurantId, account);
  requireLegacyEditor(db,restaurantId);
  return transaction(db, () => {
    const {id,costCents}=installPiece(db,registry,account,restaurant,body,Date.now());
    if (costCents>0 && restaurant.treasury_cents < costCents) throw new ApiError(409, "Restaurant treasury cannot cover this purchase.");
    db.prepare("UPDATE restaurants SET treasury_cents = treasury_cents - ? WHERE id = ?").run(costCents, restaurantId);
    const layout=getLayout(db,registry,restaurantId);
    assertBarSeating(layout);
    return {id,costCents,layout};
  });
}

function assertTableEmpty(db: Database, objectId: string) {
  if(db.prepare("SELECT 1 FROM training_tables WHERE object_id=?").get(objectId))
    throw new ApiError(409,"Wait for training to end before changing this table.");
  if(db.prepare(`SELECT 1 FROM (SELECT party_id,object_id FROM party_tables UNION ALL
      SELECT party_id,object_id FROM party_group_tables WHERE ordinal>0) t JOIN parties p ON p.id=t.party_id
    JOIN service_shifts s ON s.id=p.service_shift_id WHERE t.object_id=? AND s.state IN ('open','closing')
    AND p.departed_at IS NULL AND p.state<>'walked-out' LIMIT 1`).get(objectId))
    throw new ApiError(409,"Wait for the guests to leave before changing this table.");
}

// Use the same access graph as the host. Do this before committing any
// purchase, sale or rearrangement that could strand stools or seal the aisle.
function assertBarSeating(layout:Record<string,unknown>){
  const checklist=layout.openingChecklist as ReturnType<typeof openingChecklist>;
  const seats=checklist.items.find(i=>i.id==="bar-seating");
  if(seats?.fix)throw new ApiError(409,"Bar seating must connect end to end with a well, face the same way and have clear aisles.");
}

// Waiting drinks have no well assigned yet. Keep one reachable, including its pickup aisle.
function assertBarCoverage(db:Database,house:string,layout:Record<string,unknown>){
  const checklist=layout.openingChecklist as ReturnType<typeof openingChecklist>;
  if(!checklist.items.some(i=>i.id==="bar" && i.have>0) && db.prepare(`SELECT 1 FROM bar_glasses g
    JOIN service_shifts s ON s.id=g.shift_id WHERE s.restaurant_id=? AND s.state IN ('crew-call','open','closing')
    AND g.status='waiting' LIMIT 1`).get(house))throw new ApiError(409,"Keep a working bar for pending drink orders.");
}

function editablePiece(db:Database,registry:ContentRegistry,restaurantId:string,objectId:string){
  const object = db.prepare("SELECT * FROM object_instances WHERE id = ? AND restaurant_id = ?").get(objectId, restaurantId) as any;
  if (!object) throw new ApiError(404, "Placed object not found.");
  const definition = ranked(registry.furnitureById.get(object.definition_id),object.equipment_rank);
  assertApplianceIdle(db,restaurantId,objectId,definition);
  assertTableEmpty(db,objectId);
  return {object,definition};
}

function removePiece(db:Database,registry:ContentRegistry,restaurantId:string,objectId:string){
  const {object,definition}=editablePiece(db,registry,restaurantId,objectId);
  const refund = objectId.startsWith("pos_") || object.equipment_rank===10?0:Math.max(0, Math.round((definition?.costCents ?? 0) * 0.4 * (1 - object.wear / 150)));
  db.prepare("DELETE FROM object_instances WHERE id = ?").run(objectId);
  return {object,definition,refund};
}

const reposition=prepareOnce("UPDATE object_instances SET grid_x = ?, grid_y = ?, rotation = ?, level = ?, updated_at = ? WHERE id = ?");
export function moveObject(db: Database, registry: ContentRegistry, account: AuthenticatedAccount, restaurantId: string, objectId: string, body: Record<string, unknown>): Record<string, unknown> {
  const restaurant = assertOwner(db, restaurantId, account);
  requireLegacyEditor(db,restaurantId);
  const {definition}=editablePiece(db,registry,restaurantId,objectId);
  if (!definition) throw new ApiError(409, "This object's content definition is unavailable.");
  const x = integer(body.x, "x");
  const y = integer(body.y, "y");
  const rotation = normalizeRotation(body.rotation);
  const size = dimensions(definition, rotation);
  ensureInside(restaurant, x, y, size.width, size.height);
  assertClear(db, registry, restaurant, x, y, size.width, size.height, objectId);
  return transaction(db,()=>{
    reposition(db).run(x,y,rotation,fixtureLevel(body.level,false),Date.now(),objectId);
    const layout=getLayout(db,registry,restaurantId);
    assertBarSeating(layout);
    if(definition.id==="bar-well")assertBarCoverage(db,restaurantId,layout);
    return {id:objectId,layout};
  });
}

export function repairPrice(definition:FurnitureDefinition,object:{wear:number,state:string}) {
  const wear=Math.max(0,Math.min(100,Number(object.wear)||0));
  if(wear===0 && object.state==="operational")return 0;
  const full=Math.max(1,Math.round(definition.repairCostCents??definition.costCents*.22));
  return Math.max(1,Math.round(full*(object.state==="broken"?1:Math.max(.05,wear/100))));
}

// Use the same stock, footprint, and ledger rules as the builder. Keep the
// installed identity so existing tickets, fittings and upkeep remain attached.
export function upgradeObject(db:Database,reg:ContentRegistry,account:AuthenticatedAccount,house:string,
  objectId:string,body:Record<string,unknown>,permissions:readonly string[]=[]) {
  const restaurant=permissions.includes("equipment")?restaurantRow(db,house):assertOwner(db,house,account);
  transaction(db,()=>{
    const obj=db.prepare("SELECT * FROM object_instances WHERE restaurant_id=? AND id=?").get(house,objectId);
    if(!obj || objectId.startsWith("pos_"))throw new ApiError(404,"Installed equipment not found.");
    const base=reg.furnitureById.get(String(obj.definition_id));
    if(!base)throw new ApiError(404,"Equipment definition unavailable.");
    if(typeof body.rank!=="number"||body.rank<=Number(obj.equipment_rank))throw new ApiError(409,"Choose a higher equipment rank.");
    assertApplianceIdle(db,house,objectId,base);
    assertTableEmpty(db,objectId);
    const now=Date.now(),current=ranked(base,Number(obj.equipment_rank));
    const {definition,rank,costCents}=purchaseEquipment(db,house,base,body,now);
    if(current.width!==definition.width||current.height!==definition.height){
      if(db.prepare("SELECT 1 FROM service_shifts WHERE restaurant_id=? AND state IN ('crew-call','open','closing')").get(house))
        throw new ApiError(409,"Install larger equipment between shifts.");
      const {width,height}=dimensions(definition,Number(obj.rotation)),x=Number(obj.grid_x),y=Number(obj.grid_y);
      ensureInside(restaurant,x,y,width,height);
      assertClear(db,reg,restaurant,x,y,width,height,objectId,Number(obj.level));
    }
    if(costCents && !db.prepare("UPDATE restaurants SET treasury_cents=treasury_cents-? WHERE id=? AND treasury_cents>=?")
      .run(costCents,house,costCents).changes)throw new ApiError(409,"Insufficient restaurant funds.");
    db.prepare("UPDATE object_instances SET equipment_rank=?,wear=0,state='operational',updated_at=? WHERE id=?").run(rank,now,objectId);
    db.prepare(`INSERT INTO ledger_entries(id,restaurant_id,character_id,category,amount_cents,reference_type,reference_id,created_at)
      VALUES(?,?,?,'furniture',?,'object',?,?)`).run(newId("ledger"),house,account.characterId,-costCents,objectId,now);
    if(current.width!==definition.width || current.height!==definition.height){
      const plan=getLayout(db,reg,house);
      if(plan.site)checkCommercialPlan(db,house,plan,reg);
      assertBarSeating(plan);
    }
  });
}

export function repairObject(db: Database, registry: ContentRegistry, account: AuthenticatedAccount, restaurantId: string, objectId: string, permissions:readonly string[]=[]): Record<string, unknown> {
  const restaurant = permissions.includes("equipment")?restaurantRow(db,restaurantId):assertOwner(db, restaurantId, account);
  const object = db.prepare("SELECT * FROM object_instances WHERE id = ? AND restaurant_id = ?").get(objectId, restaurantId) as any;
  if (!object) throw new ApiError(404, "Placed object not found.");
  const definition = ranked(registry.furnitureById.get(object.definition_id),object.equipment_rank);
  if (!definition) throw new ApiError(409, "This object's content definition is unavailable.");
  const cost=repairPrice(definition,object);
  if (!cost) throw new ApiError(409, "This object does not need repair.");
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
  requireLegacyEditor(db,restaurantId);
  return transaction(db, () => {
    const {object,definition,refund}=removePiece(db,registry,restaurantId,objectId);
    if(object.drawer_kind)trimDrawer(db,restaurantId,object.drawer_kind);
    db.prepare("UPDATE restaurants SET treasury_cents = treasury_cents + ? WHERE id = ?").run(refund, restaurantId);
    const layout=getLayout(db,registry,restaurantId);
    if(definition?.id==="bar-well" || barSections.has(String(object.definition_id)))assertBarSeating(layout);
    if(definition?.id==="bar-well")assertBarCoverage(db,restaurantId,layout);
    return {refundCents:refund,layout};
  });
}

type DraftRow=Record<string,unknown>;
function draftRows(value:unknown,max:number):DraftRow[]{
  if(value===undefined)return [];
  if(!Array.isArray(value) || value.length>max || value.some(row=>!row || typeof row!=="object" || Array.isArray(row)))
    throw new ApiError(400,"Invalid layout changes. Send each changed piece or section only once.");
  return value;
}

function draftFloor(db:Database,registry:ContentRegistry,room:RoomBounds,cells:DraftRow[],now:number){
  const seen=new Set<string>();
  const original=db.prepare("SELECT surface_id FROM floor_cells WHERE restaurant_id=? AND grid_x=? AND grid_y=?");
  const update=floorFinish(db);
  let cost=0;
  for(const cell of cells){
    const x=integer(cell.x,"x"),y=integer(cell.y,"y"),key=x+":"+y;
    ensureInside(room,x,y);
    if(seen.has(key))throw new ApiError(400,"Send each changed floor cell only once.");
    seen.add(key);
    const surface=registry.content.construction.surfaces.find(item=>item.id===cell.surfaceId);
    if(!surface)throw new ApiError(400,"Unknown floor surface.");
    const current=original.get(room.id,x,y);
    if(!current)throw new ApiError(409,"This floor changed. Refresh the layout.");
    if(current.surface_id===surface.id)continue;
    update.run(surface.id,surface.spaceType,now,room.id,x,y);
    cost+=surface.costCents;
  }
  return cost;
}

function draftWalls(db:Database,registry:ContentRegistry,room:RoomBounds,walls:DraftRow[],now:number){
  const id=room.id,doors=connections(db,id),seen=new Set<string>();
  const occupied=occupiedCells(db,registry,id);
  const existing=db.prepare("SELECT id,wall_style_id,opening_type FROM wall_edges WHERE restaurant_id=? AND grid_x=? AND grid_y=? AND edge=?");
  const remove=db.prepare("DELETE FROM wall_edges WHERE id=? AND restaurant_id=?");
  let cost=0;
  for(const wall of walls){
    const x=integer(wall.x,"x"),y=integer(wall.y,"y"),edge=String(wall.edge??""),opening=String(wall.openingType??"solid");
    ensureInside(room,x,y);
    const {nx,ny,reverse,cut,passage}=wallAccess(db,room,doors,x,y,edge,opening);
    const a=x+":"+y,b=nx+":"+ny;
    const key=cut===null?a+"/"+edge:String(cut);
    if(seen.has(key))throw new ApiError(400,"Send each changed wall only once.");
    seen.add(key);
    const current=existing.get(id,x,y,edge);
    if(!current && existing.get(id,nx,ny,reverse))throw new ApiError(409,"Edit this wall from its original side.");
    if(opening==="erase"){
      if(cut===null)throw new ApiError(409,"Keep the outside wall. Use a doorway instead.");
      if(current)remove.run(current.id!,id);
      continue;
    }
    const style=registry.content.construction.wallStyles.find(item=>item.id===wall.wallStyleId);
    if(!style)throw new ApiError(400,"Unknown wall style.");
    const rotation=normalizeRotation(wall.rotation);
    if(current?.wall_style_id===style.id && current.opening_type===opening)continue;
    if(passage && (occupied.has(a)||occupied.has(b)))throw new ApiError(409,"Keep both sides of a door clear.");
    if(occupied.has(a) && occupied.get(a)===occupied.get(b))throw new ApiError(409,"Furniture cannot cross a wall.");
    putWall(db).run(newId("wall"),id,x,y,edge,style.id,opening,rotation,now);
    cost+=style.costCents;
  }
  if(!streetEntrance(db,id,room.build_height,room.build_width))throw new ApiError(409,"Keep an entrance from the street.");
  return cost;
}

// The client sends the final edit for each cell, shared edge and existing
// object. A swap or a bar reconfiguration need only be valid once complete.
export function commitLayoutDraft(db:Database,registry:ContentRegistry,account:AuthenticatedAccount,id:string,body:DraftRow){
  return transaction(db,()=>{
    const room:RoomBounds=assertOwner(db,id,account);
    const site=body.site!==undefined;
    if(site){
      const lot=lotSize(db,id);
      room.build_width=lot.width;
      room.build_height=lot.height;
    }else requireLegacyEditor(db,id);
    const area=room.build_width*room.build_height;
    if(!area)throw new ApiError(409,"Build a room before editing the interior.");
    const cells=draftRows(body.cells,area);
    const walls=draftRows(body.walls,area*2+room.build_width+room.build_height);
    const objects=draftRows(body.objects,objectLimit(room.build_width,room.build_height)*(site?8:2));
    const base=getLayout(db,registry,id);
    if(!body.draftVersion || body.draftVersion!==base.draftVersion)
      throw new ApiError(409,"The layout changed. Reopen the builder before applying this plan.");
    if(site&&(cells.length||walls.length))throw new ApiError(400,"Send the complete floor plan or changes to the old room, not both.");
    if(!site && !cells.length && !walls.length && !objects.length)return {layout:base,costCents:0};

    const now=Date.now(),seen=new Set<string>(),drawers=new Set<DrawerKind>();
    const moved=[],purchases=[];
    let costCents=0;
    for(const row of objects){
      if(row.action==="place"){purchases.push(row);continue;}
      if(row.action!=="sell" && row.action!=="move")throw new ApiError(400,"Unknown furniture action.");
      const objectId=String(row.objectId??"");
      if(!objectId || seen.has(objectId))throw new ApiError(400,"Identify each changed piece once.");
      seen.add(objectId);
      if(row.action==="sell"){
        const {object,refund}=removePiece(db,registry,id,objectId);
        if(object.drawer_kind)drawers.add(object.drawer_kind);
        if(refund)db.prepare(`INSERT INTO ledger_entries (id,restaurant_id,character_id,category,amount_cents,reference_type,reference_id,created_at)
          VALUES (?,?,?,'furniture',?,'object',?,?)`).run(newId("ledger"),id,account.characterId,refund,objectId,now);
        costCents-=refund;
        continue;
      }
      const {object,definition}=editablePiece(db,registry,id,objectId);
      if(!definition)throw new ApiError(409,"This object's content definition is unavailable.");
      const x=integer(row.x,"x"),y=integer(row.y,"y"),rotation=normalizeRotation(row.rotation);
      const level=fixtureLevel(row.level===undefined?object.level:row.level,site);
      if(object.grid_x===x && object.grid_y===y && object.rotation===rotation && object.level===level)continue;
      const {width,height}=dimensions(definition,rotation);
      ensureInside(room,x,y,width,height);
      reposition(db).run(x,y,rotation,level,now,objectId);
      moved.push({x,y,width,height,objectId,level});
    }

    const finishes=site?writeCommercialPlan(db,registry,id,base,body.site,now)
      :(cells.length?draftFloor(db,registry,room,cells,now):0)+(walls.length?draftWalls(db,registry,room,walls,now):0);
    if(finishes)db.prepare(`INSERT INTO ledger_entries (id,restaurant_id,character_id,category,amount_cents,reference_type,reference_id,created_at)
      VALUES (?,?,?,'construction',?,'layout',?,?)`).run(newId("ledger"),id,account.characterId,-finishes,String(base.draftVersion),now);
    costCents+=finishes;
    for(const m of moved)assertClear(db,registry,room,m.x,m.y,m.width,m.height,m.objectId,m.level);
    for(const row of purchases)costCents+=installPiece(db,registry,account,room,row,now,site).costCents;
    for(const kind of drawers)trimDrawer(db,id,kind);
    if(costCents && !db.prepare(`UPDATE restaurants SET treasury_cents=treasury_cents-?
        WHERE id=? AND (?<0 OR treasury_cents>=?)`).run(costCents,id,costCents,costCents).changes)
      throw new ApiError(409,"Restaurant treasury cannot cover this plan.");
    const layout=getLayout(db,registry,id);
    if(site)checkCommercialPlan(db,id,layout,registry);
    if(site || walls.length || objects.length){
      assertBarSeating(layout);
      assertBarCoverage(db,id,layout);
    }
    return {layout,costCents};
  });
}

export function expandRestaurant(db: Database, registry: ContentRegistry, account: AuthenticatedAccount, restaurantId: string, body: Record<string, unknown>): Record<string, unknown> {
  const restaurant = assertOwner(db, restaurantId, account);
  requireLegacyEditor(db,restaurantId);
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
      blocked.set(`${p.x}:${p.y}`,-1);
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
