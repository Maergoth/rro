import {randomBytes} from "node:crypto";
import {characterLook} from "./character-look.js";
import {depth,width} from "./district-lots.js";
import {styleShop} from "./style-shop.js";
import {ownedPaint} from "./vehicle-terms.js";
import {streetPlayer} from "./street-presence.js";
import {ApiError,type Database} from "./types.js";

type Body=Record<string,unknown>;
type Member={id:string,session:string,last:number,profile:{name:string,appearance:ReturnType<typeof characterLook>}};
type Ride={
  crew:string,token:string,region:string,vehicle:string,paintSeed:number,expires:number,checked:number,
  driver:Member,passenger?:Member,ended?:boolean,pose:ReturnType<typeof pose>,
  revision:number,controls:Record<string,number>
};
// Each database hosts a district directory. No persistent motion history,
// idle simulation, timers or per-frame work on unoccupied cars.
type Invitation={id:string;driver:string;driverSession:string;passenger:string;riderSession:string;name:string;
  vehicle:string;region:string;expires:number;error?:string};
type Directory={byCharacter:Map<string,Ride>;requests:Map<string,Invitation>};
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
  const invite=index?.requests.get(id);
  if(index&&invite)cancel(index,invite,"Ride cancelled.");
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
const ranges=new Map(Object.entries({radio:11,cue:18000000,fan:3,heat:4,glass0:2,glass1:2,door0:1,door1:1,lights:2,volume:10}));
const riderControls=["radio","cue","fan","heat","glass1","door1","volume"];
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

function cancel(index:Directory,request:Invitation,reason:string){
  if(index.requests.get(request.driver)===request)index.requests.delete(request.driver);
  request.error=reason;
}
function withinReach(db:Database,r:Invitation,now:number){
  const driver=streetPlayer(db,r.driver,now),person=streetPlayer(db,r.passenger,now);
  return now<r.expires&&driver?.mode==="car"&&driver.stopped&&driver.session===r.driverSession&&driver.vehicle===r.vehicle
    &&person?.mode==="foot"&&person.session===r.riderSession&&driver.regionId===r.region&&person.regionId===r.region
    &&Math.hypot(driver.x-person.x,driver.z-person.z)<=6;
}

// Consent requests travel with the existing presence report. No directory
// polling, keys, group membership, private account data or extra world tick.
export function rideNotice(db:Database,id:string,session:string,now=Date.now()){
  const index=directories.get(db);
  if(!index)return;
  const ride=index.byCharacter.get(id);
  if(ride&&!ride.crew&&!ride.ended&&!expired(ride,now)&&ride.passenger){
    const driver=ride.driver.id===id;
    if((driver?ride.driver:ride.passenger).session===session)return {
      token:ride.token,vehicle:ride.vehicle,paintSeed:ride.paintSeed,driverId:ride.driver.id,driver,
      peer:driver?ride.passenger.profile:ride.driver.profile,pose:ride.pose,revision:ride.revision,controls:ride.controls};
  }
  const r=index.requests.get(id);
  if(!r||session!==(r.driver===id?r.driverSession:r.riderSession))return;
  if(!r.error&&!withinReach(db,r,now))cancel(index,r,now>=r.expires?"Ride request expired.":"You’re no longer at the same stopped car.");
  if(id===r.driver)return r.error?undefined:{request:r.id,name:r.name,seconds:Math.ceil((r.expires-now)/1000)};
  if(r.error){
    index.requests.delete(id);
    return {request:r.id,error:r.error};
  }
  return {request:r.id,waiting:true};
}
function directRequest(db:Database,index:Directory,id:string,session:string,body:Body,now:number){
  const {operation,regionId,driverId}=body;
  if(operation==="request"){
    for(const [key,pending] of index.requests)if(pending.expires<=now||pending.error&&key===id)index.requests.delete(key);
    for(const ride of index.byCharacter.values())if(expired(ride,now))forget(index,ride);
    if(typeof driverId!=="string"||id===driverId||typeof regionId!=="string")throw new ApiError(400,"Choose a nearby driver.");
    const driver=streetPlayer(db,driverId,now);
    if(!driver||driver.mode!=="car"||!driver.vehicle||driver.vehicle.includes("bike"))throw new ApiError(409,"That driver has left.");
    if(index.byCharacter.has(id)||index.byCharacter.has(driverId)||index.requests.has(driverId)||index.requests.has(id))
      throw new ApiError(409,"That seat is already taken or reserved.");
    const r:Invitation={id:randomBytes(12).toString("hex"),driver:driverId,driverSession:driver.session,vehicle:driver.vehicle,
      passenger:id,riderSession:session,region:regionId,name:"",expires:now+20_000};
    if(!withinReach(db,r,now)||!active(db,id,session,now)||!active(db,driverId,driver.session,now,driver.vehicle))
      throw new ApiError(409,"Stand beside a stopped car to request a ride.");
    r.name=String(db.prepare("SELECT name FROM characters WHERE id=?").get(id)!.name);
    index.requests.set(id,r);
    index.requests.set(driverId,r);
    return {request:r.id,waiting:true};
  }
  const r=index.requests.get(id);
  if(!r||r.error||r.id!==body.request||r.region!==regionId)throw new ApiError(409,"That ride request has ended.");
  if(operation==="cancel"){
    if(id!==r.passenger||session!==r.riderSession)throw new ApiError(403,"Only the requester can cancel.");
    cancel(index,r,"Ride cancelled.");
    index.requests.delete(id);
    return {ended:true};
  }
  if(r.driver!==id||r.driverSession!==session)throw new ApiError(403,"Only the driver can answer.");
  if(operation==="decline"){
    cancel(index,r,"The driver declined your request.");
    return {ended:true};
  }
  const sample=pose(body.pose,now),driver=streetPlayer(db,id,now);
  if(!withinReach(db,r,now)||!driver||sample.locked||Math.abs(sample.speed)>.05||
    Math.hypot(sample.x-driver.x,sample.z-driver.z)>1||index.byCharacter.has(id)||index.byCharacter.has(r.passenger)||
    !active(db,id,session,now,r.vehicle)||!active(db,r.passenger,r.riderSession,now)){
    cancel(index,r,"Seat no longer available.");
    throw new ApiError(409,"Seat no longer available.");
  }
  const ride:Ride={crew:"",region:r.region,vehicle:r.vehicle,paintSeed:ownedPaint(db,id,r.vehicle),token:randomBytes(12).toString("hex"),
    expires:r.expires,checked:now,driver:profile(db,id,session,now),passenger:profile(db,r.passenger,r.riderSession,now),
    pose:sample,revision:1,controls:{}};
  inputs(ride,body,true,now);
  for(const key of [id,r.passenger]){
    index.requests.delete(key);
    index.byCharacter.set(key,ride);
  }
  return rideNotice(db,id,session,now)!;
}
export function sharedRide(db:Database,id:string,session:string,body:Body,now=Date.now()){
  if(!directories.has(db))directories.set(db,{byCharacter:new Map(),requests:new Map()});
  const index=directories.get(db)!;
  const {operation,regionId}=body;
  if(operation==="request"||operation==="accept"||operation==="decline"||operation==="cancel")
    return directRequest(db,index,id,session,body,now);
  if(operation==="offer"||operation==="join"||operation==="nearby"){
    // Opportunistic cleanup only at admission, not in the stream loop.
    for(const pending of index.byCharacter.values())if(expired(pending,now))forget(index,pending);
    if(index.byCharacter.has(id))throw new ApiError(409,"You are already sharing a ride.");
    const request=index.requests.get(id);
    if(request&&!request.error&&request.expires>now)throw new ApiError(409,"Answer the ride request first.");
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
      const r:Ride={crew,token:randomBytes(12).toString("hex"),region:regionId,vehicle,paintSeed:ownedPaint(db,id,vehicle),expires:now+90_000,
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
    return {token:r.token,vehicle:r.vehicle,paintSeed:r.paintSeed,driverId:r.driver.id,peer:r.driver.profile,revision:r.revision,controls:r.controls,pose:r.pose};
  }
  const r=index.byCharacter.get(id);
  if(!r||r.token!==body.token||r.region!==regionId)throw new ApiError(409,"This ride has ended.");
  const driver=r.driver.id===id,person=driver?r.driver:r.passenger!;
  if(person.session!==session)throw new ApiError(403,"Resume this ride from your original session.");
  if(expired(r,now)||(now-r.checked>1000&&!r.ended&&(
      !active(db,r.driver.id,r.driver.session,now,r.vehicle) || r.crew&&crewOf(db,r.driver.id)!==r.crew ||
      (r.passenger&&(!active(db,r.passenger.id,r.passenger.session,now) || r.crew&&crewOf(db,r.passenger.id)!==r.crew))))){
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
