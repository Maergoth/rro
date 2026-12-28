import {transaction} from "./database.js";
import {businessLots,streetAddress} from "./district-lots.js";
import {businessAddress} from "./city-world.js";
import {ApiError,type Database} from "./types.js";

// Only the office and Food app need these records. Don't attach the artwork
// or a player's favorites to the world, movement or shift snapshots.
export function installRestaurantLogos(db:Database){
  db.exec(`
    CREATE TABLE IF NOT EXISTS restaurant_logos(
      restaurant_id TEXT PRIMARY KEY REFERENCES restaurants(id) ON DELETE CASCADE,
      revision INTEGER NOT NULL, layers TEXT NOT NULL);
    CREATE TABLE IF NOT EXISTS favorite_restaurants(
      character_id TEXT NOT NULL REFERENCES characters(id) ON DELETE CASCADE,
      restaurant_id TEXT NOT NULL REFERENCES district_sites(restaurant_id) ON DELETE CASCADE,
      PRIMARY KEY(character_id,restaurant_id));
    CREATE INDEX IF NOT EXISTS restaurant_fans ON favorite_restaurants(restaurant_id);`);
}

export function restaurantLogo(db:Database,id:string){
  const row=db.prepare("SELECT revision,layers FROM restaurant_logos WHERE restaurant_id=?").get(id);
  return {revision:Number(row?.revision??0),layers:row?JSON.parse(String(row.layers)):[]};
}

const shapes=["circle","rectangle","triangle","star","hexagon","arch","heart","leaf"];
function inRange(n:unknown,min:number,max:number){
  return typeof n==="number" && Number.isInteger(n) && n>=min && n<=max;
}

export function saveRestaurantLogo(db:Database,id:string,owner:string,input:Record<string,unknown>){
  if(!db.prepare("SELECT 1 FROM restaurants WHERE id=? AND owner_character_id=? AND is_npc=0 AND status='active'").get(id,owner))
    throw new ApiError(403,"Only the owner can change the restaurant logo.");
  if(!Array.isArray(input.layers)||input.layers.length<1||input.layers.length>12)
    throw new ApiError(400,"Use 1 to 12 shapes in your logo.");
  const layers=JSON.stringify(input.layers.map(layer=>{
    if(!layer||typeof layer!=="object"||Array.isArray(layer)||Object.keys(layer).length!==7||
      !shapes.includes(layer.shape)||typeof layer.color!=="string"||!/^[0-9a-f]{6}$/i.test(layer.color)||
      !inRange(layer.x,0,100)||!inRange(layer.y,0,100)||!inRange(layer.width,4,100)||
      !inRange(layer.height,4,100)||!inRange(layer.angle,0,359))
      throw new ApiError(400,"Choose a valid shape, position, color and size for each layer.");
    return {shape:layer.shape,color:layer.color.toLowerCase(),x:layer.x,y:layer.y,
      width:layer.width,height:layer.height,angle:layer.angle};
  }));
  // Compare and swap protects a second copy of the editor. An identical
  // retry after a lost response is safe and doesn't advance the revision.
  transaction(db,()=>{
    const current=db.prepare("SELECT revision,layers FROM restaurant_logos WHERE restaurant_id=?").get(id);
    if(current?.layers===layers)return;
    if(input.revision!==(current?.revision??0))throw new ApiError(409,"Logo changed. Refresh the computer before saving.");
    db.prepare(`INSERT INTO restaurant_logos(restaurant_id,revision,layers) VALUES(?,1,?)
      ON CONFLICT(restaurant_id) DO UPDATE SET layers=excluded.layers,revision=revision+1`).run(id,layers);
  });
}

export function phoneFood(db:Database,me:string,input:Record<string,unknown>){
  const region=input.regionId??db.prepare("SELECT home_region_id FROM characters WHERE id=?").get(me)?.home_region_id;
  const city=typeof region==="string"&&db.prepare("SELECT capacity FROM regions WHERE id=?").get(region);
  if(!city)throw new ApiError(400,"Select a district to find restaurants.");
  if(input.action==="food-favorite"){
    const id=input.restaurantId;
    if(typeof id!=="string"||typeof input.favorite!=="boolean")
      throw new ApiError(400,"Choose a restaurant to add or remove.");
    if(!db.prepare(`SELECT 1 FROM district_sites d JOIN restaurants r ON r.id=d.restaurant_id
      WHERE r.id=? AND d.region_id=? AND r.status='active'`).get(id,region))
      throw new ApiError(409,"That restaurant is no longer listed. Refresh Food.");
    if(input.favorite)db.prepare("INSERT OR IGNORE INTO favorite_restaurants VALUES(?,?)").run(me,id);
    else db.prepare("DELETE FROM favorite_restaurants WHERE character_id=? AND restaurant_id=?").run(me,id);
    return {id,favorite:input.favorite};
  }
  const rows=db.prepare(`SELECT r.id,r.name,d.cell,r.rating,r.is_npc,l.layers,f.character_id IS NOT NULL AS favorite
    FROM district_sites d JOIN restaurants r ON r.id=d.restaurant_id
    LEFT JOIN restaurant_logos l ON l.restaurant_id=r.id
    LEFT JOIN favorite_restaurants f ON f.character_id=? AND f.restaurant_id=r.id
    WHERE d.region_id=? AND r.status='active' ORDER BY r.name COLLATE NOCASE,r.id`).all(me,region);
  return {restaurants:rows.map(row=>({
    kind:"restaurant",id:row.id,name:row.name,regionId:region,cell:row.cell,
    address:businessAddress(region,Number(row.cell))||streetAddress(businessLots(region,Number(city.capacity))[Number(row.cell)]!),
    rating:row.rating,isNpc:!!row.is_npc,logo:row.layers?JSON.parse(String(row.layers)):[],favorite:!!row.favorite
  }))};
}
