import {characterLook} from "./character-look.js";
import {depth,width} from "./district-lots.js";
import {styleShop} from "./style-shop.js";
import {ApiError,type Database} from "./types.js";

// Other players on the street are presentation only. Each client on the
// street reports its own position about once a second and hears back about
// players in its 40 m block or one of the eight blocks around it. Nothing is
// persisted, ticked or broadcast; an entry lapses a few seconds after its
// player stops reporting, and a departing client removes itself at once.
export const STREET_BLOCK=40;
export const STREET_STALE_MS=5000;
const PROFILE_MS=60_000;
const MODES=["foot","car","bike"] as const;
type Mode=typeof MODES[number];
type Entry={regionId:string;x:number;z:number;yaw:number;vx:number;vz:number;mode:Mode;vehicle:string;at:number};
type Profile={name:string;look:ReturnType<typeof characterLook>;at:number};
type Roster={entries:Map<string,Entry>;profiles:Map<string,Profile>};
const rosters=new WeakMap<Database,Roster>();

function roster(db:Database):Roster{
  let known=rosters.get(db);
  if(!known)rosters.set(db,known={entries:new Map(),profiles:new Map()});
  return known;
}

// The outer lane of a perimeter road runs just past the district edge.
function coordinate(value:unknown,limit:number){
  if(typeof value!=="number"||!Number.isFinite(value)||value<-20||value>limit+20)
    throw new ApiError(400,"Stay within this district.");
  return Math.min(limit,Math.max(0,value));
}
function bounded(value:unknown,limit:number){
  return typeof value==="number"&&Number.isFinite(value)?Math.max(-limit,Math.min(limit,value)):0;
}
const block=(n:number)=>Math.floor(n/STREET_BLOCK);

// Only the visible outfit and display name travel between players.
function profile(db:Database,cache:Map<string,Profile>,id:string,now:number){
  const known=cache.get(id);
  if(known&&now-known.at<PROFILE_MS)return known;
  const row=db.prepare("SELECT * FROM characters WHERE id=? AND retired_period IS NULL").get(id);
  if(!row){cache.delete(id);return null;}
  const fresh={name:String(row.name),look:characterLook(row,styleShop(db,id,String(row.active_role_id),false).equipped),at:now};
  cache.set(id,fresh);
  return fresh;
}

export function leaveStreet(db:Database,id:string){
  roster(db).entries.delete(id);
}

export function streetPresence(db:Database,id:string,body:Record<string,unknown>,now=Date.now()){
  const {entries,profiles}=roster(db);
  for(const [key,entry] of entries)if(now-entry.at>STREET_STALE_MS)entries.delete(key);
  if(body.leave===true){
    entries.delete(id);
    return {players:[],serverTime:now};
  }
  if(typeof body.regionId!=="string"||!db.prepare("SELECT 1 FROM regions WHERE id=?").get(body.regionId))
    throw new ApiError(404,"Unknown district.");
  const region=body.regionId,x=coordinate(body.x,width),z=coordinate(body.z,depth);
  // A worker inside a restaurant is not on the street, whatever a stale client says.
  if(db.prepare("SELECT 1 FROM shift_presences WHERE character_id=? AND left_at IS NULL").get(id)){
    entries.delete(id);
    return {players:[],serverTime:now};
  }
  // Watchers (a passenger, or someone looking out of a window) see the street
  // without appearing on it.
  if(body.watch===true)entries.delete(id);
  else{
    if(!MODES.includes(body.mode as Mode))throw new ApiError(400,"Choose walking, driving or cycling.");
    const vehicle=typeof body.vehicle==="string"&&/^[a-z0-9-]{1,64}$/.test(body.vehicle)?body.vehicle:"";
    entries.set(id,{regionId:region,x,z,yaw:bounded(body.yaw,4*Math.PI),vx:bounded(body.vx,60),vz:bounded(body.vz,60),
      mode:body.mode as Mode,vehicle,at:now});
  }
  // A client that already shows someone keeps their outfit; send it once.
  const known=new Set(Array.isArray(body.known)?body.known.filter((v):v is string=>typeof v==="string").slice(0,64):[]);
  const bx=block(x),bz=block(z),players=[];
  for(const [other,entry] of entries){
    if(other===id||entry.regionId!==region)continue;
    if(Math.abs(block(entry.x)-bx)>1||Math.abs(block(entry.z)-bz)>1)continue;
    const who=profile(db,profiles,other,now);
    if(!who){entries.delete(other);continue;}
    players.push({id:other,name:who.name,...(known.has(other)?{}:{look:who.look}),
      x:entry.x,z:entry.z,yaw:entry.yaw,vx:entry.vx,vz:entry.vz,mode:entry.mode,vehicle:entry.vehicle,ageMs:now-entry.at});
  }
  return {players,serverTime:now};
}
