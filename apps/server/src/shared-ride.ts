import {randomBytes} from "node:crypto";
import {characterLook} from "./character-look.js";
import {depth,width} from "./district-lots.js";
import {styleShop} from "./style-shop.js";
import {ApiError,type Database} from "./types.js";

type Body=Record<string,unknown>;
type Member={id:string,session:string,last:number,profile:{name:string,appearance:ReturnType<typeof characterLook>}};
type Ride={
  crew:string,token:string,region:string,vehicle:string,expires:number,checked:number,
  driver:Member,passenger?:Member,ended?:boolean,pose:ReturnType<typeof pose>,
  revision:number,controls:Record<string,number>
};
// Each database hosts a district directory. No persistent motion history,
// idle simulation, timers or per-frame work on unoccupied cars.
type Directory={byCharacter:Map<string,Ride>};
const directories=new WeakMap<Database,Directory>();
const timeout=10_000;
const boardingRadius=12; // Includes a driveway, front path and adjoining curb.
function forget(index:Directory,r:Ride){
  for(const person of [r.driver,r.passenger])
    if(person&&index.byCharacter.get(person.id)===r)index.byCharacter.delete(person.id);
}
function expired(r:Ride,now:number){
  return now-r.driver.last>=timeout||(!r.passenger?now>=r.expires:now-r.passenger.last>=timeout);
}
export function withdrawRide(db:Database,id:string) {
  const index=directories.get(db);
  const ride=index?.byCharacter.get(id);
  if(index&&ride)forget(index,ride);
}
function profile(db:Database,id:string,session:string,last:number):Member{
  const p=db.prepare("SELECT * FROM characters WHERE id=?").get(id)!;
  const appearance=characterLook(p,styleShop(db,id,String(p.active_role_id),false).equipped);
  return {id,session,last,profile:{name:String(p.name),appearance}};
}
function active(db:Database,id:string,session:string,now:number,vehicle?:string){
  return !!db.prepare(`SELECT 1 FROM sessions WHERE id=? AND character_id=? AND expires_at>?
    AND NOT EXISTS (SELECT 1 FROM shift_presences WHERE character_id=? AND left_at IS NULL)
    AND NOT EXISTS (SELECT 1 FROM home_visitors WHERE character_id=? AND expires_at>?)
    AND (? IS NULL OR EXISTS (SELECT 1 FROM personal_vehicles WHERE character_id=? AND selected=1 AND sku=?))`)
    .get(session,id,now,id,id,now,vehicle??null,id,vehicle??null);
}
function fields(value:unknown){
  if(!value||typeof value!=="object"||Array.isArray(value))throw new ApiError(400,"Invalid car update.");
  return value as Body;
}
function crewOf(db:Database,id:string){
  return db.prepare("SELECT leader_id FROM crew_members WHERE character_id=?").get(id)?.leader_id;
}
// Just like parking, use the client's current street position. The server
// verifies both sessions, a common crew and a stationary car before boarding.
function atCurb(r:Ride,region:string,crew:string,id:string,body:Body,now:number) {
  if(r.passenger || r.ended || r.driver.id===id || r.region!==region || r.crew!==crew ||
    expired(r,now) || Math.abs(r.pose.speed)>.05 || r.pose.locked)return false;
  const {x,z}=body;
  return typeof x==="number" && typeof z==="number" && Number.isFinite(x) && Number.isFinite(z)
    && x>=-4 && x<=width+4 && z>=-4 && z<=depth+4 && Math.hypot(x-r.pose.x,z-r.pose.z)<=boardingRadius;
}
function pose(value:unknown,now:number){
  const data=fields(value);
  function coordinate(key:string,min:number,max:number){
    const v=data[key];
    if(typeof v!=="number"||!Number.isFinite(v)||v<min||v>max)throw new ApiError(400,"Invalid vehicle position.");
    return v;
  }
  // Cars can use either lane of the perimeter roads.
  const yaw=coordinate("yaw",-10000,10000);
  return {x:coordinate("x",-4,width+4),z:coordinate("z",-4,depth+4),yaw:Math.atan2(Math.sin(yaw),Math.cos(yaw)),
    speed:coordinate("speed",-100,200),steer:coordinate("steer",-1,1),locked:data.locked===true,at:now};
}
const ranges=new Map(Object.entries({radio:11,cue:18000000,fan:3,heat:4,glass0:1,glass1:1,door0:1,door1:1,lights:2}));
const riderControls=["radio","cue","fan","heat","glass1","door1"];
function inputs(r:Ride,body:Body,driver:boolean,now:number){
  if(!driver&&body.pose!==undefined)throw new ApiError(403,"Only the driver controls the vehicle.");
  const next=body.pose!==undefined?pose(body.pose,now):r.pose;
  const changes:Record<string,number>={};
  if(body.controls!==undefined){
    for(const [name,v] of Object.entries(fields(body.controls))){
      const max=ranges.get(name);
      if(max===undefined||typeof v!=="number"||!Number.isInteger(v)||v<0||v>max)
        throw new ApiError(400,"Invalid cabin control.");
      if(!driver&&!riderControls.includes(name))throw new ApiError(403,"That control belongs to the driver.");
      // Ignore a door request that crossed a departure on the wire.
      changes[name]=name.startsWith("door")&&(Math.abs(next.speed)>.05||next.locked)?0:v;
    }
  }
  if(Math.abs(next.speed)>.05||next.locked)changes.door0=changes.door1=0;
  r.pose=next;
  if(Object.keys(changes).some(k=>changes[k]!==r.controls[k])){
    Object.assign(r.controls,changes);
    r.revision++;
  }
}

export function sharedRide(db:Database,id:string,session:string,body:Body,now=Date.now()){
  if(!directories.has(db))directories.set(db,{byCharacter:new Map()});
  const index=directories.get(db)!;
  const {operation,regionId}=body;
  if(operation==="offer"||operation==="join"||operation==="nearby"){
    // Opportunistic cleanup only at admission, not in the stream loop.
    for(const pending of index.byCharacter.values())if(expired(pending,now))forget(index,pending);
    if(index.byCharacter.has(id))throw new ApiError(409,"You are already sharing a ride.");
    if(typeof regionId!=="string"||!db.prepare("SELECT 1 FROM regions WHERE id=?").get(regionId))
      throw new ApiError(404,"Unknown district.");
    if(!active(db,id,session,now))throw new ApiError(409,"Step outside to share a ride.");
    const crew=crewOf(db,id);
    if(!crew || typeof crew!=="string")throw new ApiError(409,"Group up at a home first.");
    const nearby=(r:Ride)=>atCurb(r,regionId,crew,id,body,now) && crewOf(db,r.driver.id)===crew &&
      active(db,r.driver.id,r.driver.session,now,r.vehicle);
    if(operation==="nearby"){
      const rides=[];
      for(const r of index.byCharacter.values())if(nearby(r))rides.push({
        driverId:r.driver.id,name:r.driver.profile.name,vehicle:r.vehicle,
        distance:Math.round(Math.hypot(Number(body.x)-r.pose.x,Number(body.z)-r.pose.z))});
      return {rides:rides.sort((a,b)=>a.distance-b.distance || a.name.localeCompare(b.name))};
    }
    if(operation==="offer"){
      const vehicle=body.vehicle;
      if(typeof vehicle!=="string"||!vehicle||vehicle.includes("bike")||!active(db,id,session,now,vehicle))
        throw new ApiError(409,"Get in your selected car to offer a seat.");
      if(!db.prepare("SELECT 1 FROM crew_members WHERE leader_id=? AND character_id<>?").get(crew,id))
        throw new ApiError(409,"Invite a crew member at home first.");
      const r:Ride={crew,token:randomBytes(12).toString("hex"),region:regionId,vehicle,expires:now+90_000,
        checked:now,driver:profile(db,id,session,now),pose:pose(body.pose,now),
        revision:1,controls:{radio:0,cue:0,fan:0,heat:2,glass0:0,glass1:0,door0:0,door1:0,lights:0}};
      if(Math.abs(r.pose.speed)>.05||r.pose.locked)throw new ApiError(409,"Stop the car first.");
      inputs(r,body,true,now);
      index.byCharacter.set(id,r);
      return {waiting:true,token:r.token};
    }
    const r=typeof body.driverId==="string"?index.byCharacter.get(body.driverId):undefined;
    if(!r || !nearby(r))throw new ApiError(404,"No open seat here. Meet the driver at the curb.");
    r.passenger=profile(db,id,session,now);
    index.byCharacter.set(id,r);
    return {token:r.token,vehicle:r.vehicle,peer:r.driver.profile,revision:r.revision,controls:r.controls,pose:r.pose};
  }
  const r=index.byCharacter.get(id);
  if(!r||r.token!==body.token||r.region!==regionId)throw new ApiError(409,"This ride has ended.");
  const driver=r.driver.id===id,person=driver?r.driver:r.passenger!;
  if(person.session!==session)throw new ApiError(403,"Resume this ride from your original session.");
  if(expired(r,now)||(now-r.checked>1000&&!r.ended&&(
      !active(db,r.driver.id,r.driver.session,now,r.vehicle) || crewOf(db,r.driver.id)!==r.crew ||
      (r.passenger&&(!active(db,r.passenger.id,r.passenger.session,now) || crewOf(db,r.passenger.id)!==r.crew))))){
    forget(index,r);
    throw new ApiError(409,"This ride has ended.");
  }
  if(now-r.checked>1000)r.checked=now;
  if(operation==="leave"){
    if(r.passenger&&!r.ended){
      // One final curb position if the driver got out between two polls.
      if(driver&&body.pose)r.pose=pose(body.pose,now);
      r.ended=true;
      index.byCharacter.delete(id);
    }else forget(index,r);
    return {ended:true};
  }
  if(operation!=="sync")throw new ApiError(400,"Unknown ride action.");
  if(r.ended){
    forget(index,r);
    return driver?{ended:true}:{ended:true,pose:r.pose};
  }
  person.last=now;
  if(!r.passenger){
    if(body.pose){
      const sample=pose(body.pose,now);
      if(Math.abs(sample.speed)>.05 || sample.locked || Math.hypot(sample.x-r.pose.x,sample.z-r.pose.z)>.5){
        forget(index,r);
        return {ended:true};
      }
    }
    return {waiting:true};
  }
  inputs(r,body,driver,now);
  return {
    ...(driver&&body.needPeer===true?{peer:r.passenger.profile}:{}),
    ...(!driver&&body.lastPose!==r.pose.at?{pose:r.pose}:{}),
    ...(body.revision!==r.revision||body.controls!==undefined?{revision:r.revision,controls:r.controls}:{})
  };
}
