import {sleepAddress} from "./home-occupancy.js";
import {latestCity} from "./city-presence-store.js";
import {CITY_REVISION} from "./city-world.js";
import {vehicleAppearance} from "./vehicle-terms.js";
import {characterLook} from "./character-look.js";
import {depth,width} from "./district-lots.js";
import {departStop,guestParking,streetStop} from "./street-parking.js";
import {equippedStyles} from "./style-shop.js";
import {parkedAtPump,visibleStop} from "./forecourt.js";
import {ApiError,type Database} from "./types.js";

// Other players on the street are presentation only. Each client on the
// street reports its own position about once a second and hears back about
// players in its 40 m block or one of the eight blocks around it. Presence
// lapses in seconds. Only the owner's return point survives a disconnect.
export const STREET_BLOCK=40;
export const STREET_STALE_MS=5000;
const PROFILE_MS=60_000;
const MODES=["foot","car","bike"] as const;
type Mode=typeof MODES[number];
type Entry={regionId:string;x:number;y:number;z:number;yaw:number;vx:number;vz:number;mode:Mode;vehicle:string;paintSeed:number;damage:number;preview:boolean;at:number;
  session:string;stopped:boolean;stationary:boolean;checkpoint:number;dirty:boolean;watch:boolean;forecourt?:ReturnType<typeof parkedAtPump>};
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
  const fresh={name:String(row.name),look:characterLook(row,equippedStyles(db,id)),at:now};
  cache.set(id,fresh);
  return fresh;
}

export function streetPlayer(db:Database,id:string,now:number){
  const entry=roster(db).entries.get(id);
  return entry&&!entry.watch&&now-entry.at<=STREET_STALE_MS?entry:undefined;
}

// A passenger's report proves a current street view, never a location for
// interactions. Only the matching driver's ride can supply that position.
export function watchingStreet(db:Database,id:string,session:string,region:string,now:number){
  const entry=roster(db).entries.get(id);
  return !!entry?.watch&&entry.session===session&&entry.regionId===region&&now-entry.at<=STREET_STALE_MS;
}

function checkpoint(db:Database,id:string,entry:Entry){
  // Only update an existing street visit. Never replace a newer indoor
  // arrival or change legal parking because a delayed packet arrived.
  if(entry.dirty)db.prepare(`UPDATE district_returns SET x=?,y=?,z=?,yaw=?,vehicle=?,site_id=''
    WHERE character_id=? AND kind='street' AND region_id=?`).run(entry.x,entry.y||null,entry.z,entry.yaw,entry.vehicle,id,entry.regionId);
  entry.dirty=false;
  entry.checkpoint=entry.at;
}

export function leaveStreet(db:Database,id:string,session?:string){
  const {entries}=roster(db);
  const entry=entries.get(id);
  if(!entry||session&&session!==entry.session)return;
  checkpoint(db,id,entry);
  entries.delete(id);
}

export function returnLocation(db:Database,id:string){
  const current=roster(db).entries.get(id);
  if(current?.dirty)checkpoint(db,id,current);
  const shift=db.prepare(`SELECT s.id AS shiftId,p.kind AS role,p.role_id AS roleId,s.restaurant_id AS siteId,r.region_id AS regionId
    FROM shift_presences p JOIN service_shifts s ON s.id=p.service_shift_id JOIN restaurants r ON r.id=s.restaurant_id
    WHERE p.character_id=? AND p.left_at IS NULL AND s.state IN ('open','crew-call','closing')`).get(id);
  const city=latestCity(db,id,CITY_REVISION);
  if(shift)return {kind:"restaurant",...shift,...(city===shift.regionId?{city:true}:{})};
  // A chosen bed takes priority at character spawn, but never interrupts
  // a running shift or dining session. Street door entry is independent.
  const bed=sleepAddress(db,id);
  if(bed)return bed;
  if(city)return {kind:"city",regionId:city,siteId:""};
  const prior=db.prepare("SELECT kind,region_id AS regionId,site_id AS siteId FROM district_returns WHERE character_id=?").get(id);
  if(!prior)return {};
  if(prior.kind==="home"){
    const home=db.prepare(`SELECT s.character_id AS ownerId FROM residential_sites s WHERE s.site_id=? AND
      (s.character_id=? OR EXISTS (SELECT 1 FROM home_access WHERE owner_id=s.character_id AND visitor_id=? AND invite_until IS NULL))
      AND (s.character_id=? OR (SELECT count(*) FROM home_visitors WHERE owner_id=s.character_id
        AND character_id<>s.character_id AND character_id<>? AND expires_at>?)<8)`).get(prior.siteId!,id,id,id,id,Date.now());
    // Do not consume a new invitation, or reenter a revoked or moved home.
    return home?{...prior,...home}:{};
  }
  if(prior.kind==="restaurant"&&!db.prepare("SELECT 1 FROM district_sites WHERE restaurant_id=?").get(prior.siteId!))return {};
  return prior;
}

// An indoor observer reads the same public nine-block roster as an outdoor
// player. Never register the observer, checkpoint them or disclose passengers.
export function nearbyStreetPlayers(db:Database,id:string,region:string,x:number,z:number,knownIds:unknown,now:number){
  const {entries,profiles}=roster(db);
  const known=new Set(Array.isArray(knownIds)?knownIds.slice(0,64).filter((v):v is string=>typeof v==="string"):[]);
  const bx=block(x),bz=block(z),players=[];
  for(const [other,entry] of entries){
    if(other===id||entry.regionId!==region||entry.watch||now-entry.at>STREET_STALE_MS)continue;
    if(Math.abs(block(Math.max(0,entry.x))-bx)>1||Math.abs(block(Math.max(0,entry.z))-bz)>1)continue;
    const who=profile(db,profiles,other,now);
    if(!who){entries.delete(other);continue;}
    players.push({id:other,name:who.name,...(known.has(other)?{}:{look:who.look}),
      x:entry.x,z:entry.z,...(entry.y?{y:entry.y}:{}),yaw:entry.yaw,vx:entry.vx,vz:entry.vz,mode:entry.mode,vehicle:entry.vehicle,
      ...(entry.stopped?{stopped:true}:{}),...(entry.paintSeed?{paintSeed:entry.paintSeed}:{}),
      ...(entry.damage?{damage:entry.damage}:{}),ageMs:now-entry.at,
      ...(entry.forecourt?{forecourt:visibleStop(db,other,now,entry,entry.forecourt)}:{})});
  }
  return players;
}

export function streetPresence(db:Database,id:string,body:Record<string,unknown>,now=Date.now(),session=""){
  const {entries}=roster(db);
  for(const [key,entry] of entries)if(now-entry.at>STREET_STALE_MS)leaveStreet(db,key);
  if(body.leave===true){
    leaveStreet(db,id,session);
    return {players:[],serverTime:now};
  }
  if(typeof body.regionId!=="string"||!db.prepare("SELECT 1 FROM regions WHERE id=?").get(body.regionId))
    throw new ApiError(404,"Unknown district.");
  const region=body.regionId,x=coordinate(body.x,width),z=coordinate(body.z,depth);
  // A worker inside a restaurant is not on the street, whatever a stale client says.
  if(db.prepare(`SELECT 1 FROM shift_presences WHERE character_id=? AND left_at IS NULL
    UNION ALL SELECT 1 FROM home_visitors WHERE character_id=? AND expires_at>?`).get(id,id,now)){
    entries.delete(id);
    return {players:[],serverTime:now};
  }
  // Watchers (a passenger, or someone looking out of a window) see the street
  // without appearing on it.
  const watch=body.watch===true;
  let fallback:ReturnType<typeof streetStop>;
  if(watch&&body.passenger!==true)leaveStreet(db,id,session);
  else{
    if(!MODES.includes(body.mode as Mode))throw new ApiError(400,"Choose walking, driving or cycling.");
    const vehicle=!watch&&body.mode!=="foot"&&typeof body.vehicle==="string"&&/^[a-z0-9-]{1,64}$/.test(body.vehicle)?body.vehicle:"";
    const prior=entries.get(id),yaw=bounded(body.yaw,4*Math.PI);
    // The front doorstep reuses the exterior already loaded from a window.
    // That transition has no second "start" call. Only activate a return
    // marker after confirming the visit really ended (see checks above).
    if(!prior&&body.outside===true)db.prepare(`INSERT INTO district_returns(character_id,kind,region_id) VALUES(?,'street',?)
      ON CONFLICT(character_id) DO UPDATE SET kind='street',region_id=excluded.region_id`).run(id,region);
    // Keep outer lanes intact for returning drivers while clamping the
    // lookup itself to the grid at the district boundary.
    const lane=(key:string,at:number,limit:number)=>body.mode!=="foot"&&typeof body[key]==="number"
      &&(at===0||at===limit)&&Math.abs(body[key]-at)<=4?body[key]:at;
    const px=lane("laneX",x,width),pz=lane("laneZ",z,depth);
    // A repair can be made with a passenger on board. Only advertise
    // stopped cars for ride requests if the passenger seat is available.
    const stationary=body.stopped===true&&body.mode==="car";
    const stopped=stationary&&body.seat!==false;
    // A test drive can show a different delivery of a car the driver already
    // owns. Its preview paint never changes the garage or the return point.
    const preview=body.mode==="car"&&typeof body.previewPaint==="number"&&Number.isInteger(body.previewPaint)
      &&body.previewPaint>0&&body.previewPaint<=65535;
    if(vehicle&&!preview&&(prior?.vehicle!==vehicle||prior.preview||body.leavingLot===true||body.towAt))
      departStop(db,id,vehicle,region,now,px,pz);
    if(vehicle&&!preview&&(body.leavingLot===true||body.towAt))
      fallback=streetStop(db,id,vehicle,region,now);
    const {paintSeed,damage}=!vehicle||body.mode!=="car"||preview?{paintSeed:preview?Number(body.previewPaint):0,damage:0}:
      prior?.vehicle===vehicle&&prior.mode==="car"&&!prior.preview&&prior.session===session?prior:vehicleAppearance(db,id,vehicle);
    const y=body.mode==="foot"?Math.max(0,bounded(body.y,72)):0;
    const entry:Entry={regionId:region,x:Math.max(-4,px),y,z:Math.max(-4,pz),yaw,vx:stationary?0:bounded(body.vx,60),vz:stationary?0:bounded(body.vz,60),
      mode:body.mode as Mode,vehicle,paintSeed,damage,preview,at:now,session,watch,stopped,stationary,
      checkpoint:prior?.checkpoint??0,dirty:!prior||prior.dirty||prior.x!==px||prior.y!==y||prior.z!==pz||prior.yaw!==yaw||prior.vehicle!==vehicle};
    if(!watch&&entry.mode==="foot"&&body.forecourt)entry.forecourt=parkedAtPump(db,id,region,body,x,z);
    entries.set(id,entry);
    if(!prior||prior.mode!==entry.mode||prior.watch!==watch||now-entry.checkpoint>=20_000)checkpoint(db,id,entry);
  }
  const players=nearbyStreetPlayers(db,id,region,x,z,body.known,now);
  const keys=body.access===true?db.prepare(`SELECT s.site_id FROM home_access a JOIN residential_sites s ON s.character_id=a.owner_id
      WHERE a.visitor_id=? AND s.region_id=? AND (a.invite_until IS NULL OR a.invite_until>?) ORDER BY s.lot`).all(id,region,now).map(r=>r.site_id):null;
  // The normal one-second report is also the acknowledgement channel for
  // a pending tow. No owner data goes into the public players array.
  const parking=typeof body.towAt==="number"&&now>=body.towAt&&typeof body.parkedSku==="string"&&body.parkedSku.length<=64
    ?streetStop(db,id,body.parkedSku,region,now):undefined;
  return {players,serverTime:now,...(body.parkingCheck===true?{guestParking:guestParking(db,region,{x,z},now)}:{}),
    ...(keys?{keys}:{}),...(parking?.towedAt===body.towAt&&parking?{parking}:{}),
    ...(fallback?{fallback}:{})};
}
