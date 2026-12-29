import {randomBytes} from "node:crypto";
import {characterLook} from "./character-look.js";
import {depth,width} from "./district-lots.js";
import {equippedStyles} from "./style-shop.js";
import {streetPlayer,watchingStreet} from "./street-presence.js";
import {cityPlayer} from "./city-presence.js";
import {ApiError,type Database} from "./types.js";

type Body=Record<string,unknown>;
type Member={id:string,session:string,last:number,profile:{name:string,appearance:ReturnType<typeof characterLook>}};
type Ride={
  city?:boolean,
  token:string,region:string,vehicle:string,paintSeed:number,checked:number,
  driver:Member,passenger:Member,ended?:boolean,pose:ReturnType<typeof pose>,
  revision:number,controls:Record<string,number>
};
// Each database hosts a district directory. No persistent motion history,
// idle simulation, timers or per-frame work on unoccupied cars.
type Invitation={id:string;driver:string;driverSession:string;passenger:string;riderSession:string;name:string;
  pickup?:{x:number;y:number;z:number};
  vehicle:string;region:string;expires:number;error?:string;city?:boolean};
type Directory={byCharacter:Map<string,Ride>;requests:Map<string,Invitation>};
const directories=new WeakMap<Database,Directory>();
const timeout=10_000;
const boardingRadius=6;
function forget(index:Directory,r:Ride){
  for(const person of [r.driver,r.passenger])
    if(index.byCharacter.get(person.id)===r)index.byCharacter.delete(person.id);
}
function expired(r:Ride,now:number){
  return now-r.driver.last>=timeout||now-r.passenger.last>=timeout;
}
export function inSharedRide(db:Database,id:string,now:number){
  const ride=directories.get(db)?.byCharacter.get(id);
  return !!ride&&!ride.ended&&!expired(ride,now);
}
// For passive street views only. A seated passenger cannot point the
// observer at another venue by changing their report or hiding watch mode.
export function streetViewpoint(db:Database,id:string,session:string,now:number){
  const ride=directories.get(db)?.byCharacter.get(id);
  if(ride?.passenger.id===id&&!ride.city&&!ride.ended&&!expired(ride,now)){
    if(ride.passenger.session!==session||!watchingStreet(db,id,session,ride.region,now))return;
    // Stationary drivers keep sending heartbeats but omit unchanged poses.
    return {regionId:ride.region,x:ride.pose.x,z:ride.pose.z};
  }
  const person=streetPlayer(db,id,now);
  if(person?.session===session)return person;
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
  const appearance=characterLook(p,equippedStyles(db,id));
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
    ...(data.energyPercent===undefined?{}:{energyPercent:coordinate("energyPercent",0,100)}),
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
function participant(db:Database,id:string,now:number,city=false){
  if(!city)return streetPlayer(db,id,now);
  const p=cityPlayer(db,id,now);
  if(!p||p.visiting||p.connected||p.homePose||p.landing)return;
  return {...p,preview:!!p.trial,stopped:Math.abs(p.speed)<=.05};
}
function withinReach(db:Database,r:Invitation,now:number,sample?:ReturnType<typeof pose>){
  const driver=participant(db,r.driver,now,r.city),person=participant(db,r.passenger,now,r.city);
  return now<r.expires&&driver?.mode==="car"&&driver.stopped&&!driver.preview&&driver.session===r.driverSession&&driver.vehicle===r.vehicle
    &&person?.mode==="foot"&&person.session===r.riderSession&&driver.regionId===r.region&&person.regionId===r.region
    &&(!r.city||Math.abs(driver.y-person.y)<.9)
    &&Math.hypot(driver.x-person.x,driver.z-person.z)<=boardingRadius
    &&(!sample||Math.hypot(sample.x-person.x,sample.z-person.z)<=boardingRadius);
}

// Consent requests travel with the existing presence report. No directory
// polling, keys, group membership, private account data or extra world tick.
export function rideNotice(db:Database,id:string,session:string,now=Date.now(),city=false){
  const index=directories.get(db);
  if(!index)return;
  const ride=index.byCharacter.get(id);
  if(ride&&!ride.city&&!city&&!ride.ended&&!expired(ride,now)){
    const driver=ride.driver.id===id;
    if((driver?ride.driver:ride.passenger).session===session)return {
      token:ride.token,vehicle:ride.vehicle,paintSeed:ride.paintSeed,driverId:ride.driver.id,driver,
      damage:streetPlayer(db,ride.driver.id,now)?.damage,
      peer:driver?ride.passenger.profile:ride.driver.profile,pose:ride.pose,revision:ride.revision,controls:ride.controls};
  }
  const r=index.requests.get(id);
  if(!r||!!r.city!==city||session!==(r.driver===id?r.driverSession:r.riderSession))return;
  // A cold cockpit can outlast a visible street pose. Keep only the
  // passenger's pending request while they stand at the stopped car.
  // Explicit departures cancel it. Acceptance still checks both live poses.
  if(id===r.passenger&&r.pickup&&!r.error&&now<r.expires&&!cityPlayer(db,r.driver,now)){
    const p=participant(db,id,now,true);
    if(p?.mode==="foot"&&p.session===r.riderSession&&p.regionId===r.region&&Math.abs(p.y-r.pickup.y)<.9
      &&Math.hypot(p.x-r.pickup.x,p.z-r.pickup.z)<=boardingRadius)return {request:r.id,waiting:true};
  }
  if(!r.error&&!withinReach(db,r,now))cancel(index,r,now>=r.expires?"Ride request expired.":"You’re no longer at the same stopped car.");
  if(id===r.driver)return r.error?undefined:{request:r.id,name:r.name,seconds:Math.ceil((r.expires-now)/1000)};
  if(r.error){
    index.requests.delete(id);
    return {request:r.id,error:r.error};
  }
  return {request:r.id,waiting:true};
}
function directRequest(db:Database,index:Directory,id:string,session:string,body:Body,now:number,city=false){
  const {operation,regionId,driverId}=body;
  if(operation==="request"){
    for(const [key,pending] of index.requests)if(pending.expires<=now||pending.error&&key===id)index.requests.delete(key);
    for(const ride of index.byCharacter.values())if(expired(ride,now))forget(index,ride);
    if(typeof driverId!=="string"||id===driverId||typeof regionId!=="string")throw new ApiError(400,"Choose a nearby driver.");
    const driver=participant(db,driverId,now,city);
    if(!driver||driver.mode!=="car"||!driver.vehicle||driver.vehicle.includes("bike"))throw new ApiError(409,"That driver has left.");
    if(index.byCharacter.has(id)||index.byCharacter.has(driverId)||index.requests.has(driverId)||index.requests.has(id))
      throw new ApiError(409,"That seat is already taken or reserved.");
    const r:Invitation={id:randomBytes(12).toString("hex"),driver:driverId,driverSession:driver.session,vehicle:driver.vehicle,
      passenger:id,riderSession:session,region:regionId,name:"",expires:now+20_000,city};
    if(!withinReach(db,r,now)||!active(db,id,session,now)||!active(db,driverId,driver.session,now,driver.vehicle))
      throw new ApiError(409,"Stand beside a stopped car to request a ride.");
    if(city)r.pickup={x:driver.x,y:driver.y,z:driver.z};
    r.name=String(db.prepare("SELECT name FROM characters WHERE id=?").get(id)!.name);
    index.requests.set(id,r);
    index.requests.set(driverId,r);
    return {request:r.id,waiting:true};
  }
  const r=index.requests.get(id);
  if(!r||!!r.city!==city||r.error||r.id!==body.request||r.region!==regionId)throw new ApiError(409,"That ride request has ended.");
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
  const driver=participant(db,id,now,city);
  if(city&&!driver)throw new ApiError(409,"That driver has left.");
  const sample=city?{x:driver!.x,z:driver!.z,yaw:driver!.yaw,at:now,speed:0,steer:0,locked:false}:pose(body.pose,now);
  if(!withinReach(db,r,now,sample)||!driver||sample.locked||Math.abs(sample.speed)>.05||
    Math.hypot(sample.x-driver.x,sample.z-driver.z)>1||index.byCharacter.has(id)||index.byCharacter.has(r.passenger)||
    !active(db,id,session,now,r.vehicle)||!active(db,r.passenger,r.riderSession,now)){
    cancel(index,r,"Seat no longer available.");
    throw new ApiError(409,"Seat no longer available.");
  }
  const ride:Ride={city,region:r.region,vehicle:r.vehicle,paintSeed:driver.paintSeed,token:randomBytes(12).toString("hex"),
    checked:now,driver:profile(db,id,session,now),passenger:profile(db,r.passenger,r.riderSession,now),
    pose:sample,revision:1,controls:{radio:0,cue:0,fan:0,heat:2,glass0:0,glass1:0,door0:0,door1:0,lights:0,volume:5}};
  if(!city)inputs(ride,body,true,now);
  for(const key of [id,r.passenger]){
    index.requests.delete(key);
    index.byCharacter.set(key,ride);
  }
  return city?{accepted:true}:rideNotice(db,id,session,now)!;
}

// Both street systems share one invitation and seat directory. The regional
// car has an authoritative presence, so never open a second pose channel.
export function cityConsent(db:Database,id:string,session:string,regionId:string,action:unknown,now:number){
  const {operation,driverId,request}=fields(action);
  if(typeof operation!=="string"||!["request","accept","decline","cancel"].includes(operation))throw new ApiError(400,"Choose a ride action.");
  if(!directories.has(db))directories.set(db,{byCharacter:new Map(),requests:new Map()});
  directRequest(db,directories.get(db)!,id,session,{operation,driverId,request,regionId},now,true);
}

export function citySeat(db:Database,id:string,now:number){
  const index=directories.get(db),ride=index?.byCharacter.get(id);
  if(!index||!ride?.city)return;
  if(expired(ride,now)||(now-ride.checked>=1000&&(
      !active(db,ride.driver.id,ride.driver.session,now,ride.vehicle)||
      !active(db,ride.passenger.id,ride.passenger.session,now)))){
    forget(index,ride);
    return;
  }
  if(now-ride.checked>=1000)ride.checked=now;
  return ride;
}

export function withdrawCitySeat(db:Database,id:string){
  const index=directories.get(db);
  if(index?.byCharacter.get(id)?.city||index?.requests.get(id)?.city)withdrawRide(db,id);
}
export function sharedRide(db:Database,id:string,session:string,body:Body,now=Date.now()){
  if(!directories.has(db))directories.set(db,{byCharacter:new Map(),requests:new Map()});
  const index=directories.get(db)!;
  const {operation,regionId}=body;
  if(operation==="request"||operation==="accept"||operation==="decline"||operation==="cancel")
    return directRequest(db,index,id,session,body,now);
  if(operation!=="leave"&&operation!=="sync")throw new ApiError(400,"Unknown ride action.");
  const r=index.byCharacter.get(id);
  if(!r||r.city||r.token!==body.token||r.region!==regionId)throw new ApiError(409,"This ride has ended.");
  const driver=r.driver.id===id,person=driver?r.driver:r.passenger;
  if(person.session!==session)throw new ApiError(403,"Resume this ride from your original session.");
  if(expired(r,now)||(now-r.checked>1000&&!r.ended&&(
      !active(db,r.driver.id,r.driver.session,now,r.vehicle) || !active(db,r.passenger.id,r.passenger.session,now)))){
    forget(index,r);
    throw new ApiError(409,"This ride has ended.");
  }
  if(now-r.checked>1000)r.checked=now;
  if(operation==="leave"){
    if(!r.ended){
      // One final curb position if the driver got out between two polls.
      if(driver&&body.pose)r.pose=pose(body.pose,now);
      r.ended=true;
      index.byCharacter.delete(id);
    }else forget(index,r);
    return {ended:true};
  }
  if(r.ended){
    forget(index,r);
    return driver?{ended:true}:{ended:true,pose:r.pose};
  }
  person.last=now;
  inputs(r,body,driver,now);
  return {
    ...(!driver&&body.lastPose!==r.pose.at?{pose:r.pose}:{}),
    ...(body.revision!==r.revision||body.controls!==undefined?{revision:r.revision,controls:r.controls}:{})
  };
}
