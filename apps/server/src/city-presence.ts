import {encounters,visibleEvents,type Activity} from "./street-encounters.js";
import {randomUUID} from "node:crypto";
import {ApiError,type Database} from "./types.js";
import {transaction} from "./database.js";
import {CITY_REVISION,cityLot,cityRestaurant,getCity,isCityLot,type CityLot} from "./city-world.js";
import {cityCarGround,cityWater,occupiedCurbs,streetParking} from "./city-ground.js";
import {cityDeck,cityServices} from "./city-services.js";
import {handles,handleLifetime,visibleStop} from "./forecourt.js";
import {energyState,recordMeters} from "./vehicle-energy.js";
import {cityCourt,cityGuestBodies} from "./city-guest-parking.js";
import {ensureCityPresence,latestCity,nearbyCars,readCar,readReturn,resumeCity,saveCar,saveReturn} from "./city-presence-store.js";
import {vehicle} from "./commute.js";
import {overlaps,vehicleAt,type Body} from "./vehicle-geometry.js";
import {characterLook} from "./character-look.js";
import {equippedStyles} from "./style-shop.js";
import {sleepAddress} from "./home-occupancy.js";
import {wakePosition} from "./home-sleep.js";
import {cityWakePoint} from "./city-home-frame.js";
import {leaveCityVisit,syncCityVisit} from "./home-visits.js";
import {homePose,visibleHomePose,type HomePose} from "./city-home-pose.js";
import type {ContentRegistry} from "./content.js";
import {trialDisplay,vehicleDamage} from "./dealership.js";
import {cityConsent,citySeat,rideNotice,withdrawCitySeat} from "./shared-ride.js";

// Guest parking uses the live car in place of its saved disconnect point.
// A dealership loaner leaves the driver's personal vehicle where it was.
export function cityDrivers(db:Database,region:string,now:number){
  const drivers=new Map<string,Entry>();
  for(const [id,p] of roster(db)){
    if(p.mode==="car"&&p.regionId===region&&cityPlayer(db,id,now))drivers.set(id,p);
  }
  return drivers;
}

// The client stops at the last dry position. Check water along the leading
// wheel track and a full car length beyond it on the active vector survey.
function openWater(city:City,car:Body,speed:number){
  const s=Math.sin(car.yaw),c=Math.cos(car.yaw);
  return [-.5,0,.5].some(side=>[.5,.75,1,1.25,1.5].every(f=>{
    const d=-Math.sign(speed)*(car.length*f+.38);
    return cityWater(city,{x:car.x+c*car.width*side+s*d,z:car.z-s*car.width*side+c*d});
  }));
}

function recover(db:Database,id:string,city:City,driver:Entry){
  const guests=cityGuestBodies(db,city.region,driver.at);
  const stations=cityServices(db,city.region).filter(s=>s.kind==="fuel")
    .sort((a,b)=>distance(a,driver)-distance(b,driver));
  for(const station of stations)for(const side of [-1,1])for(let i=0;i<3;i++){
    const slot={x:station.x+side*10.85,z:station.z+13.2+i*3.2,yaw:-side*Math.PI*.5};
    const walker:Entry={...driver,...ON_FOOT,x:station.x+side*7,z:station.z+8,
      y:station.level,yaw:slot.yaw,mode:"foot"};
    if(!clearOfCars(db,id,city,walker,driver.at,null))continue;
    cityCarGround(city,vehicleAt(slot,driver.vehicle),true);
    if(!claim(db,id,city,driver.vehicle,slot,driver.at,guests))continue;
    checkpoint(db,id,walker);
    return {walker,recovery:{parking:slot,station:station.branchName,
      spawn:{x:walker.x,z:walker.z,y:walker.y,yaw:walker.yaw}}};
  }
  throw new ApiError(409,"Every Relay tow space is occupied. Back up and try again.");
}

type City=ReturnType<typeof getCity>;
type Input=Record<string,unknown>;
type Position={x:number,z:number,yaw:number};
type Pose=Position&{y:number};
type Car=Position&{id:string,vehicle:string,paintSeed:number,damage:number};
type Entry=Pose&{
  session:string,journey:string|undefined,regionId:string,revision:string,at:number,credit:number,checkpoint:number,
  name:string,look:ReturnType<typeof characterLook>,mode:"foot"|"car"|"passenger",vehicle:string,
  street?:Activity,
  pickup?:Pose,landing?:{reason:string;at:number},
  delivery?:Position&{token:string,vehicle:string},
  paintSeed:number,damage:number,speed:number,reported:boolean,visiting?:boolean,
  connected?:boolean,trigger?:boolean,homePose?:HomePose,
  trial?:{shop:string,bay:number,x:number,z:number,level:number}
};
// A lost response can be retried until the next movement. Do not move a
// player twice or apply a second repair bill for the same contact.
const receipts=new WeakMap<Entry,{id:string;result:{repair:ReturnType<typeof vehicleDamage>;recovery?:ReturnType<typeof recover>["recovery"]|undefined}}>();
const keyReceipts=new WeakMap<Entry,{token:string;action:"trial"|"returnTrial";display?:ReturnType<typeof trialDisplay>}>();
const rosters=new WeakMap<Database,Map<string,Entry>>();
const ON_FOOT={vehicle:"",paintSeed:0,damage:0,speed:0};
const STALE=8000,VIEW=160,CREDIT=12;
const distance=(a:{x:number,z:number},b:{x:number,z:number})=>Math.hypot(a.x-b.x,a.z-b.z);
function roster(db:Database){
  let list=rosters.get(db);
  if(!list)rosters.set(db,list=new Map());
  return list;
}

export function cityPlayer(db:Database,id:string,now=Date.now()){
  const p=roster(db).get(id);
  return p?.reported&&p.revision===CITY_REVISION&&now>=p.at&&now-p.at<=STALE?p:undefined;
}

export function requireCitySign(db:Database,id:string,session:string,region:string,lot:number,now=Date.now()){
  const player=cityPlayer(db,id,now),site=cityLot(region,lot);
  if(!player||player.session!==session||player.regionId!==region||player.mode!=="foot"||
      Math.abs(player.y-site.padCm*.01)>1.5||Math.hypot(player.x-site.sign[0],player.z-site.sign[1])>3.5)
    throw new ApiError(409,"Walk to the For Sale sign at this address first.");
}

function checkpoint(db:Database,id:string,p:Entry){
  // A disconnect mid-drive leaves the car and driver at the last legal
  // stop. Never make a parked car out of a transient position in traffic.
  if(p.mode==="foot"&&p.reported){
    saveReturn(db).run(id,p.regionId,p.revision,p.x,p.y,p.z,p.yaw);
    p.checkpoint=p.at;
  }
}

export function leaveCity(db:Database,id:string,session?:string){
  const list=roster(db),p=list.get(id);
  if(!p||session!==undefined&&p.session!==session)return;
  checkpoint(db,id,p);
  withdrawCitySeat(db,id);
  if(handles.get(db)?.get(id)?.session===p.session)handles.get(db)?.delete(id);
  if(p.visiting)leaveCityVisit(db,id);
  list.delete(id);
}

function cars(db:Database,id:string,city:City,p:Position,range:number,now:number){
  const rows=nearbyCars(db).all(city.region,city.revision,p.x-range,p.x+range,p.z-range,p.z+range,id);
  return (rows as Car[]).filter(car=>{
    const owner=cityPlayer(db,car.id,now);
    return owner?.regionId!==city.region||owner.mode!=="car"||!!owner.trial||owner.vehicle!==car.vehicle;
  });
}

function atDoor(p:Position,car:Body){
  const dx=p.x-car.x,dz=p.z-car.z,c=Math.cos(car.yaw),s=Math.sin(car.yaw);
  const gap=Math.abs(dx*c-dz*s)-car.width/2;
  return gap>=.28&&gap<=1.3&&Math.abs(dx*s+dz*c)<=1.2;
}

function clearOfCars(db:Database,id:string,city:City,p:Position,now:number,own:Car|null){
  const others=cars(db,id,city,p,6,now);
  if(own)others.push(own);
  return !others.some(other=>overlaps({...p,width:.56,length:.56},vehicleAt(other,other.vehicle)));
}

function nearby(db:Database,id:string,city:City,p:Entry){
  const players=[];
  const away=[];
  const parked=cars(db,id,city,p,VIEW,p.at);
  for(const [other,q] of roster(db)){
    const ageMs=p.at-q.at;
    if(other===id||q.mode==="passenger"||!q.reported||q.regionId!==p.regionId||q.revision!==p.revision||ageMs>STALE)continue;
    if(distance(p,q)>VIEW){
      // Keep a distant loaner's bay clear without sending its location.
      if(q.trial&&distance(p,q.trial)<=VIEW)away.push({shop:q.trial.shop,bay:q.trial.bay});
      continue;
    }
    const {x,y,z,yaw,mode,name,look,vehicle,paintSeed,damage,speed}=q;
    let forecourt;
    const lease=mode==="foot"&&handles.get(db)?.get(other);
    if(lease){
      const car=parked.find(row=>row.id===other);
      const site=car&&cityServices(db,city.region).find(row=>row.id===lease.place);
      if(car&&site)forecourt=visibleStop(db,other,p.at,q,{...car,station:site.id,sx:site.x,sz:site.z,
        lane:Math.sign(car.x-site.x),connected:!!q.connected,trigger:!!q.trigger});
    }
    const activity=p.visiting&&q.homePose?visibleHomePose(db,id,other,q.homePose,p.at):undefined;
    const streetEvents=visibleEvents(q.street,p.at);
    players.push({...(streetEvents?.length?{streetEvents}:{}),id:other,x,y,z,yaw,mode,name,look,vehicle,paintSeed,damage,speed,ageMs,forecourt,
      ...(mode==="car"&&!q.trial&&Math.abs(speed)<=.05?
        (citySeat(db,other,p.at)?{occupied:true}:{stopped:true}):{}),
      ...(q.trial?{display:{shop:q.trial.shop,bay:q.trial.bay}}:{}),
      ...(activity?{homePose:activity}:{})});
  }
  const seat=citySeat(db,id,p.at);
  const ride=seat?{driver:seat.driver.id===id,driverId:seat.driver.id,
    name:(seat.driver.id===id?seat.passenger:seat.driver).profile.name}:rideNotice(db,id,p.session,p.at,true);
  // The owner renders a local car instead of an entry in parked. Repeat a
  // changed stop until acknowledged, but never replay it over a newer stop.
  if(p.delivery){
    const d=p.delivery;
    const saved=readCar(db).get(id,d.vehicle,city.region,city.revision);
    if(p.mode==="car"&&!p.trial||!saved||saved.x!==d.x||saved.z!==d.z||saved.yaw!==d.yaw||vehicle(db,id).sku!==d.vehicle)
      delete p.delivery;
  }
  return {players,parked,serverTime:p.at,...(away.length?{away}:{}),...(ride?{ride}:{}),
    ...(p.delivery?{carDelivery:p.delivery}:{}),
    ...(p.landing?{rideExit:{...p.landing,x:p.x,y:p.y,z:p.z,yaw:p.yaw}}:{}),
    ...(p.homePose&&exclusiveFixture(p.homePose)?{seatedObject:p.homePose.objectId}:{})};
}

function exclusiveFixture(pose:HomePose){
  return pose.kind==="sit"||pose.kind==="shower"||pose.kind==="bath";
}

// The accepted presence is the reservation. A retry by its owner is
// idempotent. A delayed heartbeat cannot reclaim a seat after standing.
function seatAvailable(db:Database,id:string,seat:HomePose,prior:Entry,p:Entry,take:boolean){
  const same=(pose?:HomePose)=>pose?.kind===seat.kind&&pose.objectId===seat.objectId&&
    pose.owner===seat.owner&&pose.floor===seat.floor&&pose.version===seat.version;
  const renewal=same(prior.homePose)&&p.at-prior.at<=STALE;
  if(renewal?(distance(prior,p)>.02||Math.abs(prior.y-p.y)>.02):!take)return false;
  for(const [other,q] of roster(db)){
    if(other!==id&&p.at-q.at<=STALE&&same(q.homePose)&&visibleHomePose(db,id,other,seat,p.at))return false;
  }
  return true;
}

export function displayInUse(db:Database,region:string,shop:string,bay:number,now:number){
  for(const q of roster(db).values()){
    if(q.regionId===region&&q.trial?.shop===shop&&q.trial.bay===bay&&now-q.at<=STALE)return true;
  }
  return false;
}

function pose(city:City,data:Input):Pose{
  const {x,y,z,yaw}=data;
  if(typeof x!=="number"||typeof y!=="number"||typeof z!=="number"||typeof yaw!=="number"||
    ![x,y,z,yaw].every(Number.isFinite)||y< -100||y>320||Math.abs(yaw)>Math.PI*4)
    throw new ApiError(400,"Send a valid position and direction.");
  if(cityWater(city,{x,z})&&!cityDeck(city,{x,y,z}))throw new ApiError(409,"Stay on land or on the bridge.");
  return {x,y,z,yaw:Math.atan2(Math.sin(yaw),Math.cos(yaw))};
}

export function doorstep(site:CityLot){
  const [x,z]=site.sign,dx=site.entrance[0]-site.centerX,dz=site.entrance[1]-site.centerZ;
  const yaw=Math.atan2(dx,dz);
  return {x:x+Math.sin(yaw)*1.6,z:z+Math.cos(yaw)*1.6,y:site.padCm*.01,yaw,ground:true};
}

function arrival(db:Database,id:string,city:City,data:Input,now:number,home?:CityLot){
  if(data.bed===true){
    const address=sleepAddress(db,id,now);
    if(address?.regionId===city.region){
      const unit=db.prepare(`SELECT s.lot,s.unit_floor,coalesce(d.design,'{}') AS design,
          json_array(json_extract(h.layout_json,'$.width'),json_extract(h.layout_json,'$.height'),
          json_extract(h.layout_json,'$.buildSite'),json_array_length(h.layout_json,'$.upperFloors')) AS plan
        FROM residential_sites s JOIN player_housing h USING(character_id)
        LEFT JOIN property_exteriors d ON d.home_id=s.site_id WHERE s.character_id=? AND s.site_id=?`)
        .get(address.ownerId,address.siteId);
      if(unit&&isCityLot(unit.lot)){
        const wake=wakePosition(db,id,address.ownerId);
        if(wake)return cityWakePoint(cityLot(city.region,unit.lot),wake,Number(unit.unit_floor),String(unit.plan),String(unit.design));
      }
    }
  }
  if(data.home===true&&home)return doorstep(home);
  if(typeof data.restaurantId==="string"&&data.restaurantId&&db.prepare(`SELECT 1 FROM shift_presences p
      JOIN service_shifts s ON s.id=p.service_shift_id WHERE p.character_id=? AND s.restaurant_id=? AND p.left_at BETWEEN ? AND ?`)
      .get(id,data.restaurantId,now-120000,now)){
    const {access}=cityRestaurant(db,city.region,data.restaurantId);
    const [x,z]=access.path.at(-1)!,[dx,dz]=access.doorNormal;
    return {x,z,y:0,yaw:Math.atan2(dx,dz),ground:true};
  }
  const last=readReturn(db).get(id,city.region,city.revision) as Pose|undefined;
  if(last&&(!cityWater(city,last)||cityDeck(city,last)))return {...last,ground:false};
  // An invalidated street checkpoint must never move a resident to a
  // stranger's apartment. Only visitors without a local deed use the hub.
  return doorstep(home??city.trip.unit);
}

function blocked(db:Database,id:string,city:City,car:Body,now:number){
  for(const [other,p] of roster(db)){
    if(other!==id&&p.regionId===city.region&&p.mode==="car"&&now-p.at<=STALE&&overlaps(car,vehicleAt(p,p.vehicle)))return true;
  }
  return cars(db,id,city,car,7,now).some(p=>overlaps(car,vehicleAt(p,p.vehicle)));
}

// A moving driver's recovery stop is not a reservation. If someone parks
// there, release it in the same transaction. On reconnect the original
// driver gets a free space instead of two cars materialising in one bay.
function claim(db:Database,id:string,city:City,sku:string,p:Position,now:number,guests:Body[],keepReturns=false){
  const car=vehicleAt(p,sku);
  if(guests.some(g=>overlaps(car,g))||blocked(db,id,city,car,now))return false;
  const old=nearbyCars(db).all(city.region,city.revision,p.x-7,p.x+7,p.z-7,p.z+7,id) as Car[];
  for(const stop of old)if(overlaps(car,vehicleAt(stop,stop.vehicle))){
    if(keepReturns)return false;
    db.prepare("DELETE FROM city_parking WHERE character_id=? AND region_id=? AND sku=?").run(stop.id,city.region,stop.vehicle);
  }
  saveCar(db).run(id,sku,city.region,city.revision,p.x,p.z,p.yaw);
  return true;
}

function ownCar(db:Database,id:string,city:City,now:number,firstAddress?:Position):Car|null{
  const {sku,paintSeed,damage}=vehicle(db,id);
  if(!sku||sku==="bike")return null;
  const identity={id,vehicle:sku,paintSeed,damage};
  const saved=readCar(db).get(id,sku,city.region,city.revision) as Position|undefined;
  if(saved&&!blocked(db,id,city,vehicleAt(saved,sku),now)){
    // A sale or remodel can put a locked door across an old checkpoint.
    // Resume at a public space if the saved garage is no longer usable.
    try{
      validateGarage(db,id,city,vehicleAt(saved,sku));
      return {...saved,...identity};
    }catch(error){if(!(error instanceof ApiError))throw error;}
  }
  // The two forward bays match city_venue.gd. Overflow follows the curb
  // parallel to the same public walk, never through the middle of a lane.
  const {path}=city.trip.access,[x,z]=path[0]!;
  const bays=cityCourt(city.trip),spots=[...bays.slice(4),...bays.slice(0,4)];
  const guests=cityGuestBodies(db,city.region,now);
  const side=/^(gb|jp)-/.test(city.region)?-1:1;
  const fronts=occupiedCurbs(db,city);
  if(!saved&&firstAddress)spots.unshift(...streetParking(city,firstAddress,side,65,true,fronts));
  spots.push(...streetParking(city,{x,z},side,105,true,fronts));
  for(const spot of spots){
    const car=vehicleAt(spot,sku);
    try{cityCarGround(city,car,true);}
    catch(error){if(error instanceof ApiError)continue;throw error;}
    if(transaction(db,()=>claim(db,id,city,sku,spot,now,guests)))return {...identity,...spot};
  }
  throw new ApiError(409,"There is no free parking near the public court.");
}

function begin(db:Database,id:string,session:string,city:City,data:Input,now:number){
  if(data.journey!==undefined&&(typeof data.journey!=="string"||!data.journey||data.journey.length>80))
    throw new ApiError(400,"Choose a valid trip.");
  const who=db.prepare(`SELECT c.*,s.lot AS residence_lot FROM characters c
    LEFT JOIN residential_sites s ON s.character_id=c.id AND s.region_id=?
    WHERE c.id=? AND c.retired_period IS NULL`).get(city.region,id);
  if(!who)throw new ApiError(403,"Choose an active character.");
  leaveCity(db,id);
  const home=isCityLot(who.residence_lot)?cityLot(city.region,who.residence_lot):undefined;
  const spawn={...arrival(db,id,city,data,now,home),mode:"foot" as const};
  const atAddress=data.home===true||home!==undefined||latestCity(db,id,city.revision)===city.region;
  const selected=ownCar(db,id,city,now,atAddress?spawn:undefined);
  if(!clearOfCars(db,id,city,spawn,now,selected)){
    // The kerb may have filled while this character was away.
    for(const angle of [0,Math.PI/2,Math.PI,-Math.PI/2]){
      const point={...spawn,x:spawn.x+Math.sin(angle)*3.25,z:spawn.z+Math.cos(angle)*3.25};
      if(cityWater(city,point)||!clearOfCars(db,id,city,point,now,selected))continue;
      Object.assign(spawn,point,{ground:true});
      break;
    }
  }
  const p:Entry={...spawn,...ON_FOOT,name:String(who.name),look:characterLook(who,equippedStyles(db,id)),
    session,journey:data.journey,regionId:city.region,revision:city.revision,credit:CREDIT,at:now,checkpoint:0,reported:false};
  roster(db).set(id,p);
  return {spawn,vehicle:selected,energy:selected?energyState(db,id,selected.vehicle,now):undefined,...nearby(db,id,city,p)};
}

function walkerInBay(db:Database,region:string,car:Body,now:number){
  for(const p of roster(db).values()){
    if(p.regionId===region&&p.mode==="foot"&&now-p.at<=STALE&&overlaps({...p,width:.56,length:.56},car))return true;
  }
  return false;
}

// Run inside checkout. Choose a marked handover space, retaining every
// other player's parking and never putting the buyer under the new car.
export function dealerDelivery(db:Database,id:string,sku:string,region:string,site:{x:number;z:number},now:number){
  const city=getCity(region),guests=cityGuestBodies(db,region,now);
  for(let n=0;n<4;n++)for(const side of [-1,1]){
    const target={x:site.x+side*18,z:site.z-3+3.5*n,yaw:-side*Math.PI*.5};
    const car=vehicleAt(target,sku);
    cityCarGround(city,car,true);
    if(!walkerInBay(db,region,car,now)&&claim(db,id,city,sku,target,now,guests))return target;
  }
  throw new ApiError(409,"The pickup bays are full. Wait for a space to clear before collecting your car.");
}

type GarageDoor={x:number,y:number,width?:number,depth?:number};

// Match the half-metre building grid, including streets running north/south.
function builtGarage(site:CityLot,width:number,height:number,door:GarageDoor){
  const side=site.facing,cx=site.x+site.width/2,cz=site.z+site.depth/2;
  const span=door.width??8,depth=door.depth??14;
  const dx=(door.x+span*.5-width*.5)*.5*side,dz=(door.y-depth*.5-height*.5)*.5*side;
  return {x:cx+(site.lateral?dz:dx),z:cz+(site.lateral?-dx:dz),
    yaw:site.lateral?Math.PI/2:0,width:span*.5,length:depth*.5};
}

function homeBay(site:CityLot,plan:string,design:string){
  const [custom,width,height,door]=JSON.parse(plan) as [boolean,number,number,GarageDoor|null];
  if(custom)return door?builtGarage(site,width,height,door):undefined;
  const manor=site.model==="manor";
  if(!manor&&(site.model!=="house"||site.hasGarage===false||(site.lateral?site.depth:site.width)<21.1))return;
  // HomeFacade.entry_offset + DRIVE, mirrored to the inner wing at a manor.
  const across=site.lateral?-site.centerZ:site.centerX,along=site.lateral?site.centerX:site.centerZ;
  const inner=((across%40+40)%40)<20?1:-1;
  const garden=JSON.parse(design) as {garageSide?:string,grounds?:string};
  const turn=garden.garageSide==="left"?-site.facing:garden.garageSide==="right"?site.facing:manor?-inner:inner;
  const extra=manor&&(!garden.grounds||garden.grounds==="lawn")?7:0;
  const x=across+(3+extra)*inner+(5+extra)*turn,z=along-5*site.facing;
  return {x:site.lateral?z:x,z:site.lateral?-x:z,yaw:site.lateral?Math.PI/2:0,width:3.78,length:6};
}

function requireFreeCar(db:Database,id:string,walker:Entry,now:number){
  if(walker.mode!=="foot"||walker.trial||walker.landing||citySeat(db,id,now))
    throw new ApiError(409,"Wait until the player is on foot and out of any shared ride.");
  const handle=handles.get(db)?.get(id);
  if(walker.connected||handle&&now-handle.at<=handleLifetime)
    throw new ApiError(409,"Return the fuel nozzle or charging cable first.");
}

// Only server-surveyed bays are candidates. Never invent a position on a
// lawn, move the player, or displace another driver's recovery stop.
function deliverNear(db:Database,id:string,city:City,sku:string,now:number,point:{x:number,z:number},garage?:Body){
  const prior=readCar(db).get(id,sku,city.region,city.revision) as Position|undefined;
  if(!prior)throw new ApiError(409,"No saved parking for this car in the current region.");
  const range=110;
  const spots=streetParking(city,point,/^(gb|jp)-/.test(city.region)?-1:1,range,true,occupiedCurbs(db,city));
  for(const venue of city.venues){
    const [x,z]=venue.access.path[0]!;
    if(distance(point,{x,z})<range+40)spots.push(...cityCourt(venue).filter(s=>distance(point,s)<=range));
  }
  spots.sort((a,b)=>distance(a,point)-distance(b,point));
  if(garage)spots.unshift(garage);
  const guests=cityGuestBodies(db,city.region,now);
  for(const spot of spots){
    const car=vehicleAt(spot,sku);
    if(spot===garage&&(car.width+.6>garage.width||car.length+.2>garage.length))continue;
    if(walkerInBay(db,city.region,car,now))continue;
    try{cityCarGround(city,car,true);}
    catch(error){if(error instanceof ApiError)continue;throw error;}
    if(distance(prior,spot)<.5)throw new ApiError(409,"The car is already parked here.");
    if(!claim(db,id,city,sku,spot,now,guests,true))continue;
    return {cityParking:{x:spot.x,z:spot.z,yaw:spot.yaw},garage:spot===garage};
  }
  throw new ApiError(409,"No free parking within 110 m. The car stayed where it was.");
}

export function bringCityCar(db:Database,id:string,now=Date.now()){
  const walker=cityPlayer(db,id,now);
  if(!walker)throw new ApiError(409,"The player must be in the world with a current location.");
  requireFreeCar(db,id,walker,now);
  const {sku}=vehicle(db,id);
  if(!sku||sku==="bike")throw new ApiError(409,"The player has no car selected.");
  const city=getCity(walker.regionId);
  const {cityParking}=transaction(db,()=>deliverNear(db,id,city,sku,now,walker));
  walker.delivery={...cityParking,vehicle:sku,token:randomUUID()};
  return Math.round(distance(walker,cityParking));
}

// The quoted lot guards against a move between review and confirmation.
// Only the player's own current deed or lease determines the destination.
export function towToResidence(db:Database,id:string,sku:string,lot:unknown,now:number){
  const walker=cityPlayer(db,id,now);
  if(!walker)throw new ApiError(409,"Step outside to call a tow.");
  requireFreeCar(db,id,walker,now);
  const city=getCity(walker.regionId);
  const home=db.prepare(`SELECT s.lot,s.unit_floor,coalesce(d.design,'{}') AS design,
      json_extract(h.layout_json,'$.buildSite','$.width','$.height','$.garage') AS plan
    FROM residential_sites s JOIN player_housing h USING(character_id)
    LEFT JOIN property_exteriors d ON d.home_id=s.site_id WHERE s.character_id=? AND s.region_id=?`).get(id,city.region);
  if(!home||!isCityLot(home.lot)||home.lot!==lot)
    throw new ApiError(409,"Check your current home in this region and request the tow again.");
  const site=cityLot(city.region,home.lot);
  const bay=home.unit_floor===0?homeBay(site,String(home.plan),String(home.design)):undefined;
  if(bay)bay.yaw+=site.facing>0?Math.PI:0;
  const [x,z]=site.sign;
  const result=deliverNear(db,id,city,sku,now,{x,z},bay);
  return {cityParking:result.cityParking,stationName:(result.garage?"your garage at ":"parking near ")+site.address};
}

// Called inside the same transaction as the roadside payment. Keep both
// ends of a tow on the current street survey and leave the walker in place.
export function towToRelay(db:Database,id:string,sku:string,now:number){
  const walker=cityPlayer(db,id,now);
  if(!walker||walker.mode!=="foot")throw new ApiError(409,"Park before calling a tow.");
  requireFreeCar(db,id,walker,now);
  const city=getCity(walker.regionId);
  const station=cityServices(db,city.region).filter(s=>s.kind==="fuel").sort((a,b)=>distance(a,walker)-distance(b,walker))[0];
  if(!station)throw new ApiError(409,"No Relay station in this area.");
  const guests=cityGuestBodies(db,city.region,now);
  const prior=readCar(db).get(id,sku,city.region,city.revision) as Position|undefined;
  for(const side of [-1,1])for(let i=0;i<3;i++){
    const target={x:station.x+10.85*side,z:station.z+13.2+3.2*i,yaw:-side*Math.PI*.5};
    if(prior&&distance(prior,target)<.5)throw new ApiError(409,"Your car is already parked here.");
    const car=vehicleAt(target,sku);
    if(walkerInBay(db,city.region,car,now))continue;
    cityCarGround(city,car,true);
    if(!claim(db,id,city,sku,target,now,guests))continue;
    handles.get(db)?.delete(id);
    return {cityParking:target,stationName:"Relay · "+station.branchName};
  }
  throw new ApiError(409,"There are no free spaces at this station.");
}

function validateGarage(db:Database,id:string,city:City,car:Body){
  const c=Math.abs(Math.cos(car.yaw)),s=Math.abs(Math.sin(car.yaw));
  const halfWidth=(c*car.width+s*car.length)/2,halfDepth=(s*car.width+c*car.length)/2;
  function check(bay:Body,facing:number,owned:boolean,trim:number){
    if(!overlaps(car,bay))return;
    if(!owned)throw new ApiError(403,"Use your own garage or park outside.");
    // The entrance is open toward the street. A car can stop partway
    // through it as long as the rotated body clears both posts and back.
    const lateral=bay.yaw===Math.PI/2;
    const across=lateral?Math.abs(bay.z-car.z)+halfDepth:Math.abs(bay.x-car.x)+halfWidth;
    const back=lateral?(bay.x-car.x)*facing+halfWidth:(bay.z-car.z)*facing+halfDepth;
    if(across>bay.width/2-trim||back>bay.length/2-.09)
      throw new ApiError(409,"Keep the car clear of the garage walls.");
  }
  // Read only the indexed ground-floor dimensions and door. Empty land,
  // gardens and driveways outside the actual door carry no parking rule.
  const plots=db.prepare(`SELECT s.character_id,s.lot,
      json_extract(h.layout_json,'$.buildSite','$.width','$.height','$.garage') AS plan
    FROM residential_sites s JOIN player_housing h USING(character_id)
    WHERE s.region_id=? AND s.lot>=100000 AND s.unit_floor=0`).all(city.region);
  const rebuilt=new Set<number>();
  for(const row of plots){
    if(!row.plan)continue;
    const [custom,width,height,door]=JSON.parse(String(row.plan));
    if(!custom)continue;
    const site=cityLot(city.region,Number(row.lot)),side=site.facing;
    rebuilt.add(site.lot);
    if(!door)continue;
    const bay=builtGarage(site,width,height,door);
    check(bay,side,row.character_id===id,bay.width*.03);
  }
  // city_garden.gd mirrors the garage into the inner wing of each manor.
  // The entrance is 3.42 m wide and the rear wall is 6 m behind it.
  for(const site of city.lots){
    if(site.model!=="manor"||rebuilt.has(site.lot))continue;
    const x=site.centerX+(site.centerX%40<20?-2:2),z=site.centerZ-site.facing*5;
    const bay={x,z,yaw:0,width:3.78,length:6};
    if(!overlaps(car,bay))continue;
    const own=db.prepare("SELECT 1 FROM residential_sites WHERE character_id=? AND region_id=? AND lot=?").get(id,city.region,site.lot);
    check(bay,site.facing,!!own,.18);
  }
}

function coordinates(p:Pose):Pose{
  return {x:p.x,y:p.y,z:p.z,yaw:p.yaw};
}

function dropOff(db:Database,id:string,rider:Entry,point:Pose,now:number,reason:string){
  const p:Entry={...rider,...coordinates(point),...ON_FOOT,mode:"foot",at:now,credit:CREDIT,landing:{at:now,reason}};
  delete p.pickup;
  checkpoint(db,id,p);
  roster(db).set(id,p);
  withdrawCitySeat(db,id);
  return p;
}

// The rider shares the car's one physical footprint. Exiting needs a second
// free door position, including clearance from the rider's own parked car.
function passengerDoor(db:Database,city:City,car:Entry,now:number,driverExit?:Pose){
  const guests=cityGuestBodies(db,city.region,now);
  const {width}=vehicleAt(car,car.vehicle);
  const c=Math.cos(car.yaw),s=Math.sin(car.yaw);
  const right=driverExit&&(driverExit.x-car.x)*c-(driverExit.z-car.z)*s>0?-1:1;
  for(const side of [right,-right])for(const f of [0,-.85,.85]){
    const d=side*(width/2+.65);
    const p={x:car.x+c*d+s*f,z:car.z-s*d+c*f,y:car.y,yaw:car.yaw};
    if(driverExit&&distance(driverExit,p)<.75)continue;
    if(cityWater(city,p)&&!cityDeck(city,p))continue;
    const person={...p,width:.6,length:.6};
    if(!blocked(db,"",city,person,now)&&!guests.some(g=>overlaps(g,person)))return p;
  }
  throw new ApiError(409,"Leave space beside a door for your passenger.");
}

function follow(rider:Entry,car:Entry){
  Object.assign(rider,coordinates(car),{speed:car.speed,damage:car.damage});
}

// Accept and drive on the same presence channel as single-player cars.
// A rider cannot move, bill, duplicate or park the driver's vehicle.
function passengerReport(db:Database,id:string,city:City,p:Entry,data:Input,now:number){
  if(data.action!=="presence"||data.mode==="car"||data.odometer)
    throw new ApiError(409,"Only the driver can control the car.");
  const seat=citySeat(db,id,now);
  const car=seat&&cityPlayer(db,seat.driver.id,now);
  if(!seat||!car||car.mode!=="car"||car.session!==seat.driver.session||car.vehicle!==seat.vehicle)
    return nearby(db,id,city,dropOff(db,id,p,p.pickup!,now,"disconnected"));
  if(data.ride){
    if((data.ride as Input).operation!=="leave")throw new ApiError(409,"You're already riding.");
    if(Math.abs(car.speed)>.05)throw new ApiError(409,"Wait for the driver to stop.");
    return nearby(db,id,city,dropOff(db,id,p,passengerDoor(db,city,car,now),now,"left"));
  }
  p.at=seat.passenger.last=now;
  follow(p,car);
  return nearby(db,id,city,p);
}

// A passenger's first cockpit draw can outlast public pose visibility.
// Only an accepted seat can retain the rider until citySeat expires.
// A driver's report never refreshes the rider's clock or public pose.
function seatPassenger(db:Database,seat:NonNullable<ReturnType<typeof citySeat>>,now:number){
  const {id,session}=seat.passenger;
  const rider=roster(db).get(id);
  if(!rider?.reported||rider.session!==session||rider.revision!==CITY_REVISION||
    rider.regionId!==seat.region||now<rider.at)return;
  if(rider.mode==="passenger"&&rider.pickup)return rider;
  return rider.mode==="foot"&&now-rider.at<=STALE?rider:undefined;
}

function driverReport(db:Database,id:string,car:Entry){
  const seat=citySeat(db,id,car.at);
  if(!seat)return;
  const rider=seatPassenger(db,seat,car.at);
  if(!rider||car.vehicle!==seat.vehicle){
    withdrawCitySeat(db,id);
    return;
  }
  if(rider.mode==="foot"){
    checkpoint(db,seat.passenger.id,rider);
    rider.pickup=coordinates(rider);
    rider.mode="passenger";
  }
  seat.driver.last=car.at;
  follow(rider,car);
}

function park(db:Database,id:string,city:City,driver:Entry,data:Input){
  if(typeof data.speed!=="number"||Math.abs(driver.speed)>.2)throw new ApiError(409,"Stop before getting out.");
  const car=vehicleAt(driver,driver.vehicle);
  cityCarGround(city,car,true);
  validateGarage(db,id,city,car);
  if(!data.exit||typeof data.exit!=="object")throw new ApiError(400,"Choose a clear exit beside the car.");
  const exit=pose(city,data.exit as Input);
  if(!atDoor(exit,car)||Math.abs(driver.y-exit.y)>.8)
    throw new ApiError(409,"Step out beside a car door.");
  const walker:Entry={...driver,...exit,...ON_FOOT,mode:"foot"};
  const seat=citySeat(db,id,driver.at);
  const rider=seat&&seatPassenger(db,seat,driver.at);
  const second=rider&&passengerDoor(db,city,driver,driver.at,exit);
  transaction(db,()=>{
    const guests=cityGuestBodies(db,city.region,driver.at);
    if(!claim(db,id,city,driver.vehicle,car,driver.at,guests))throw new ApiError(409,"Another car is already parked here.");
    if(!clearOfCars(db,id,city,exit,driver.at,null))throw new ApiError(409,"Leave space beside the door to get out.");
    checkpoint(db,id,walker);
    if(seat&&rider&&second)dropOff(db,seat.passenger.id,rider,second,driver.at,"parked");
  });
  withdrawCitySeat(db,id);
  return walker;
}

export function cityPresence(db:Database,id:string,session:string,data:Input,now=Date.now(),registry?:ContentRegistry){
  if(typeof data.regionId!=="string")throw new ApiError(400,"Choose a region.");
  const city=getCity(data.regionId);
  if(data.revision!==city.revision&&(data.action!=="start"||data.revision!==undefined))
    throw new ApiError(409,"The street layout changed. Reopen your character to load the new map.");
  ensureCityPresence(db);
  const list=roster(db);
  for(const [other,p] of list)if(now-p.at>1800000)leaveCity(db,other);
  if(data.action==="start")return begin(db,id,session,city,data,now);
  const prior=list.get(id);
  if(data.action==="leave"){
    // A client can open the same address again before an old HTTP exit
    // arrives. The old scene no longer owns this session's current trip.
    if(prior?.regionId===city.region&&prior.journey===data.journey)leaveCity(db,id,session);
    return {players:[],parked:[],serverTime:now};
  }
  if(!["presence","park","trial","returnTrial","incident"].includes(String(data.action)))throw new ApiError(400,"Choose a travel action.");
  if(!prior||prior.journey!==data.journey||prior.revision!==city.revision||prior.regionId!==city.region||prior.session!==session||now<prior.at)
    throw new ApiError(409,"Reopen your character before moving.");
  if(prior.delivery&&data.carDeliveryAck===prior.delivery.token)delete prior.delivery;
  if(prior.mode==="passenger")return passengerReport(db,id,city,prior,data,now);
  if(prior.landing){
    if(data.rideAck!==prior.landing.at){
      prior.at=now;
      return nearby(db,id,city,prior);
    }
    delete prior.landing;
  }
  const token=typeof data.keyToken==="string"&&data.keyToken.length<=80?data.keyToken:"";
  if(token){
    const receipt=keyReceipts.get(prior);
    if(receipt?.token===token&&receipt.action===data.action)
      return {...nearby(db,id,city,prior),...(receipt.display?{display:receipt.display}:{})};
  }
  if(data.action==="incident"){
    const receipt=receipts.get(prior);
    if(receipt&&receipt.id===data.incidentId)return {...nearby(db,id,city,prior),...receipt.result};
    if(prior.trial||prior.mode!=="car"||data.mode!=="car"||data.vehicle!==prior.vehicle)
      throw new ApiError(409,"Only the driver of the selected car can report a collision.");
  }
  if(data.action==="trial"){
    if(!registry||prior.mode!=="foot"||prior.visiting||handles.get(db)?.has(id))
      throw new ApiError(409,"Finish what you're doing before taking the wheel.");
    const car=trialDisplay(db,registry,id,city.region,data,now,session);
    const bounds=vehicleAt(car,car.vehicle);
    cityCarGround(city,bounds,false);
    if(blocked(db,id,city,bounds,now))throw new ApiError(409,"Wait for this display bay to clear.");
    checkpoint(db,id,prior);
    const driver:Entry={...prior,...car,mode:"car",speed:0,damage:0,at:now};
    list.set(id,driver);
    if(token)keyReceipts.set(driver,{token,action:"trial",display:car});
    return {...nearby(db,id,city,driver),display:car};
  }
  if(data.action==="returnTrial"&&!prior.trial)throw new ApiError(409,"There is no test drive to return.");
  const point=pose(city,data);
  const mode=data.action==="park"?"car":data.mode;
  if(mode!=="car"&&mode!=="foot")throw new ApiError(400,"Choose walking or driving.");
  const travel=distance(prior,point),elapsed=(now-prior.at)*.001;
  const credit=prior.credit+elapsed*(prior.mode==="car"?35:9)-travel;
  if(credit<0)throw new ApiError(409,"Stay near your last position.");
  let p:Entry={...prior,...point,reported:true,mode,credit:Math.min(credit,CREDIT),at:now};
  if(data.action==="incident"){
    const token=data.incidentId;
    if(typeof token!=="string"||!token||token.length>80)throw new ApiError(400,"Choose a valid incident.");
    const sku=prior.vehicle,car=vehicleAt(point,sku),speed=data.speed;
    if(!registry||vehicle(db,id).sku!==sku)
      throw new ApiError(409,"Only the driver of the selected car can report a collision.");
    if(typeof speed!=="number"||!Number.isFinite(speed)||Math.abs(speed)>35||Math.abs(speed)<2)
      throw new ApiError(400,"Invalid impact speed.");
    const variant=registry.supplies.find(item=>item.bay==="personal"&&item.variants.some(v=>v.key===sku))?.variants.find(v=>v.key===sku);
    if(!variant)throw new ApiError(404,"Unknown vehicle.");
    cityCarGround(city,car,false);
    const wet=data.flood===true;
    if(wet&&(Math.abs(speed)<7||!openWater(city,car,speed)))
      throw new ApiError(409,"The car stopped at the bank. No flood damage was added.");
    const result=transaction(db,()=>{
      const tow=wet?recover(db,id,city,p):undefined;
      const repair=vehicleDamage(db,registry,id,sku,variant.priceCents,Math.abs(speed)*2.23694,wet,now);
      return {tow,repair};
    });
    p=result.tow?.walker??{...p,damage:result.repair.damage,speed:0};
    list.set(id,p);
    if(result.tow){
      const seat=citySeat(db,id,now);
      const rider=seat&&seatPassenger(db,seat,now);
      if(seat&&rider)dropOff(db,seat.passenger.id,rider,{...p,z:p.z+1.15},now,"flooded");
      withdrawCitySeat(db,id);
    }else driverReport(db,id,p);
    const response={repair:result.repair,recovery:result.tow?.recovery};
    receipts.set(p,{id:token,result:response});
    return {...nearby(db,id,city,p),...response};
  }
  if(prior.trial){
    // A trial car is a live observer pose only. Keep the owner's parked
    // car, mileage and saved position untouched throughout the drive.
    const site=prior.trial;
    if(mode!=="car"||data.vehicle!==prior.vehicle||data.action==="park"||data.odometer)
      throw new ApiError(409,"Return the display car at its dealership.");
    const speed=data.speed;
    if(typeof speed!=="number"||!Number.isFinite(speed)||Math.abs(speed)>35)throw new ApiError(400,"Choose a valid driving speed.");
    p.speed=speed;
    const body=vehicleAt(point,p.vehicle);
    cityCarGround(city,body,false);
    if(data.action==="returnTrial"){
      if(Math.abs(speed)>.2||Math.abs(point.x-site.x)>13.57||point.z-site.z<4||point.z-site.z>34.4||Math.abs(point.y-site.level)>.75)
        throw new ApiError(409,"Stop inside the original dealership before handing back the keys.");
      if(!data.exit||typeof data.exit!=="object")throw new ApiError(400,"Choose a clear exit beside the car.");
      const exit=pose(city,data.exit as Input);
      if(!atDoor(exit,body)||Math.abs(point.y-exit.y)>.8||!clearOfCars(db,id,city,exit,now,null))
        throw new ApiError(409,"Leave space beside the door to get out.");
      p={...p,...exit,...ON_FOOT,mode:"foot"};
      delete p.trial;
      checkpoint(db,id,p);
      if(token)keyReceipts.set(p,{token,action:"returnTrial"});
    }
  }else if(mode==="car"){
    const {sku,paintSeed,damage}=vehicle(db,id);
    if(!sku||sku==="bike"||sku!==data.vehicle||prior.mode==="car"&&sku!==prior.vehicle)
      throw new ApiError(409,"Your selected car changed. Reopen your character to refresh it.");
    const speed=data.speed??0;
    if(typeof speed!=="number"||!Number.isFinite(speed)||Math.abs(speed)>35)throw new ApiError(400,"Choose a valid driving speed.");
    if(prior.mode==="foot"){
      const own=readCar(db).get(id,sku,city.region,city.revision) as Position|undefined;
      if(data.action==="park"||!own||!atDoor(prior,vehicleAt(own,sku))||distance(own,point)>.35)
        throw new ApiError(409,"Walk up to your car before driving.");
      checkpoint(db,id,prior);
    }
    p={...p,vehicle:sku,paintSeed,damage,speed};
    if(data.odometer&&typeof data.odometer==="object")
      recordMeters(db,id,sku,data.odometer as Input,true);
    if(data.action==="park")p=park(db,id,city,p,data);
    else cityCarGround(city,vehicleAt(p,sku),false);
  }else{
    if(prior.mode==="car")throw new ApiError(409,"Stop and get out of the car first.");
    p.connected=data.connected===true;
    p.trigger=p.connected&&data.trigger===true;
    if(!prior.reported){
      transaction(db,()=>{
        checkpoint(db,id,p);
        resumeCity(db).run(id,city.region);
      });
    }else if(now-prior.checkpoint>=15000)checkpoint(db,id,p);
  }
  p.visiting=syncCityVisit(db,id,p,!!prior.visiting);
  const activity=p.visiting?homePose(db,id,data.homePose,prior.homePose,now):undefined;
  if(activity&&(!exclusiveFixture(activity)||seatAvailable(db,id,activity,prior,p,data.takeSeat===true)))p.homePose=activity;
  else delete p.homePose;
  list.set(id,p);
  if(data.ride&&data.action==="presence"){
    if(handles.get(db)?.has(id))throw new ApiError(409,"Return the nozzle first.");
    cityConsent(db,id,session,city.region,data.ride,now);
  }
  if(p.mode==="car")driverReport(db,id,p);
  const streetAck=encounters(db,id,prior,p,data.streetEvents);
  const reply=nearby(db,id,city,p);
  return streetAck?{...reply,streetAck}:reply;
}
