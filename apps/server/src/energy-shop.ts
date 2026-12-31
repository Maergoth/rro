import {transaction} from "./database.js";
import {towHome,vehicle} from "./commute.js";
import {fuelSites} from "./district-lots.js";
import {atCounter,cityServices} from "./city-services.js";
import {cityPlayer,towToRelay,towToResidence} from "./city-presence.js";
import {readCar} from "./city-presence-store.js";
import {cityLot,isCityLot} from "./city-world.js";
import {inSharedRide} from "./shared-ride.js";
import {streetPlayer} from "./street-presence.js";
import {chargeVehicle} from "./vehicle-terms.js";
import {energyState,pumpPrice,recordMeters,snacks} from "./vehicle-energy.js";
import {servicePort} from "./vehicle-geometry.js";
import {handles,handleLifetime} from "./forecourt.js";
import {ApiError,type Database} from "./types.js";

type Body=Record<string,unknown>;

function mustBeOutside(db:Database,id:string,now:number){
  if(db.prepare(`SELECT 1 FROM shift_presences WHERE character_id=? AND left_at IS NULL
    UNION ALL SELECT 1 FROM home_visitors WHERE character_id=? AND expires_at>?`).get(id,id,now))
    throw new ApiError(409,"Finish your visit before requesting street service.");
}

function station(db:Database,id:string,session:string,body:Body,now:number){
  mustBeOutside(db,id,now);
  const city=cityPlayer(db,id,now);
  const peer=city??streetPlayer(db,id,now);
  if(!peer||peer.regionId!==body.regionId||peer.session!==session||("preview" in peer&&peer.preview))
    throw new ApiError(409,"Return to the station and try again.");
  if(peer.mode!=="foot")throw new ApiError(409,"Step out of your car first.");
  const place=city?cityServices(db,city.regionId).find(site=>site.id===body.stationId&&site.kind==="fuel"&&
    Math.abs(site.level-city.y)<.6&&(body.action!=="snack"||atCounter(city,site))):
    fuelSites(db,peer.regionId).find(site=>site.id===body.stationId);
  const {x,z}=body;
  if(!place||typeof x!=="number"||!Number.isFinite(x)||typeof z!=="number"||!Number.isFinite(z)||
     Math.hypot(peer.x-place.x,peer.z-place.z)>17||Math.hypot(peer.x-x,peer.z-z)>2)
    throw new ApiError(409,"Move closer to the station.");
  return {peer,place,city};
}

// A handle has no durable economic effect until release. Track a short
// handshake rather than sending tank updates every frame. Lost sessions
// expire lazily and a server restart leaves both tank and wallet intact.
let generation=0;

function dispenser(db:Database,id:string,session:string,body:Body,now:number,energy:ReturnType<typeof energyState>){
  const {peer,place,city}=station(db,id,session,body,now);
  const {revision,sku,meters,kind,capacity,rangeMeters,flowMeters}=energy;
  if(body.revision!==revision||body.meters!==meters)throw new ApiError(409,"Fuel reading changed. Pick up the handle again.");
  if(!meters)throw new ApiError(409,"Your vehicle is already full.");
  if(kind!==body.connector)throw new ApiError(409,kind==="electric"?"Use the green charger.":"Use the red gas pump.");
  const parked=city?readCar(db).get(id,sku,peer.regionId,city.revision):
    db.prepare("SELECT x,z,yaw FROM street_parking WHERE character_id=? AND sku=? AND region_id=?")
    .get(id,sku,peer.regionId);
  const x=Number(parked?.x),z=Number(parked?.z),yaw=Number(parked?.yaw),lane=Math.sign(x-place.x);
  if(!parked||!lane||lane!==body.lane||Math.abs(x-place.x-lane*3.7)>2.15)
    throw new ApiError(409,"Park in the lane alongside this dispenser.");
  const {px,pz,side,dx,fx,fz,reach}=servicePort({x,z,yaw},sku,place,lane,kind==="electric");
  if(reach>5.4501)throw new ApiError(409,"Hose out of reach. Move the car closer to the dispenser.");
  let active=handles.get(db);
  if(!active)handles.set(db,active=new Map());
  for(const [user,h] of active)if(now-h.at>handleLifetime)active.delete(user);
  const socket=JSON.stringify([peer.regionId,place.id,lane,kind]);
  const keyFor=(stamp:number,reading:number)=>JSON.stringify([peer.regionId,place.id,lane,sku,x,z,yaw,stamp,reading]);
  const key=keyFor(revision,meters);
  if(body.action==="nozzle"){
    if(Math.hypot(peer.x-px-side*.224,peer.z-pz)>2.1||(peer.x-px)*side<0)throw new ApiError(409,"Reach for the handle from your lane.");
    for(const [user,h] of active){
      if(user===id||h.socket!==socket)continue;
      const owner=cityPlayer(db,user,now)??streetPlayer(db,user,now);
      if(owner?.session===h.session&&owner.mode==="foot"&&owner.regionId===peer.regionId&&Math.hypot(owner.x-px,owner.z-pz)<7)
        throw new ApiError(409,"Another driver is using this handle.");
      active.delete(user);
    }
    active.set(id,{session,key,socket,lease:++generation,at:now,place:place.id,region:peer.regionId,
      lane,electric:kind==="electric",sku,x,z,yaw});
    return;
  }
  const handle=active.get(id);
  if(!handle||handle.session!==session||handle.key!==key||handle.lease!==body.lease)
    throw new ApiError(409,"Pick up the handle again.");
  if(Math.hypot(peer.x-fx,peer.z-fz)>2.55||((peer.x-x)*Math.cos(yaw)-(peer.z-z)*Math.sin(yaw))*dx<.65)
    throw new ApiError(409,"Stand beside your car's filler port.");
  if(body.action==="pump"){
    handle.started=handle.at=now;
    return;
  }
  const amount=body.addMeters;
  if(handle.started===undefined||typeof amount!=="number"||!Number.isSafeInteger(amount)||amount<=0||
    amount>meters||amount>Math.floor((now-handle.started)*flowMeters/1000))
    throw new ApiError(409,"Check the pump reading and squeeze again.");
  const price=pumpPrice(kind,capacity,rangeMeters,amount);
  if(price!==body.priceCents)throw new ApiError(409,"Check the pump price again.");
  chargeVehicle(db,id,price);
  db.prepare("UPDATE vehicle_energy SET revision=revision+1,meters=meters-? WHERE character_id=? AND sku=?").run(amount,id,sku);
  delete handle.started;
  handle.key=keyFor(revision+1,meters-amount);
  handle.at=now;
  return price;
}

function requestTow(db:Database,id:string,session:string,body:Body,now:number,sku:string){
  mustBeOutside(db,id,now);
  const city=cityPlayer(db,id,now);
  if(body.destination!==undefined&&body.destination!=="relay"&&body.destination!=="home")
    throw new ApiError(400,"Choose a tow destination.");
  if(city||body.city){
    if(!city||city.session!==session||city.regionId!==body.regionId||city.mode!=="foot"||body.driving===true||inSharedRide(db,id,now))
      throw new ApiError(409,"Park and step out of your car before calling a tow.");
    return body.destination==="home"?towToResidence(db,id,sku,body.homeLot,now):towToRelay(db,id,sku,now);
  }
  if(body.destination!==undefined)throw new ApiError(409,"Reopen roadside service in the current region.");
  const peer=streetPlayer(db,id,now);
  const {regionId}=body;
  // Parking clears the old driver report before the first foot report
  // arrives. The persistent street return point covers that interval.
  if(typeof regionId!=="string"||body.driving===true||inSharedRide(db,id,now)||
    (peer?(peer.session!==session||peer.regionId!==regionId||peer.mode!=="foot"):
      !db.prepare(`SELECT 1 FROM district_returns WHERE character_id=? AND kind='street'
        AND region_id=? AND vehicle=''`).get(id,regionId)))
    throw new ApiError(409,"Step out of the vehicle before requesting a tow.");
  return towHome(db,id,regionId,sku,false);
}

function atCityOutlet(db:Database,id:string,sku:string,session:string,now:number){
  const walker=cityPlayer(db,id,now);
  if(!walker||walker.session!==session||walker.mode!=="foot")return false;
  const parked=readCar(db).get(id,sku,walker.regionId,walker.revision);
  if(!parked||Math.hypot(walker.x-Number(parked.x),walker.z-Number(parked.z))>3.5)return false;
  const lot=db.prepare("SELECT lot FROM residential_sites WHERE character_id=? AND region_id=?").get(id,walker.regionId)?.lot;
  if(!isCityLot(lot))return false;
  const site=cityLot(walker.regionId,lot);
  const inside=(x:number,z:number)=>x>=site.x&&z>=site.z&&x<=site.x+site.width&&z<=site.z+site.depth;
  return Math.abs(walker.y-site.padCm*.01)<.6&&inside(walker.x,walker.z)&&inside(Number(parked.x),Number(parked.z));
}

export function energyShop(db:Database,id:string,session:string,body:Body,now=Date.now()){
  return transaction(db,()=>{
    const {action}=body;
    if(action==="return-handle"){
      // Idempotent even after a disconnect. A delayed reply or second
      // click can never return a newly picked up nozzle.
      const active=handles.get(db),handle=active?.get(id);
      if(handle?.session===session&&handle.lease===body.lease)active!.delete(id);
      return {ok:true};
    }
    const {sku}=vehicle(db,id);
    const state=()=>{
      const result=energyState(db,id,sku,now);
      if(result.kind==="electric"&&(body.city||cityPlayer(db,id,now)))
        result.canCharge=atCityOutlet(db,id,sku,session,now);
      return result;
    };
    if(action==="view")return {energy:state()};
    if(action!=="snack"&&action!=="consume"&&action!=="tow"&&action!=="nozzle"&&action!=="pump"&&action!=="fill"&&action!=="charge"&&action!=="rescue")
      throw new ApiError(400,"Choose a station service.");
    if(body.sku!==sku)throw new ApiError(409,"Your selected vehicle changed.");
    if(action==="snack"){
      station(db,id,session,body,now);
      const snack=snacks.find(s=>s.id===body.snackId);
      if(!snack)throw new ApiError(400,"Choose a listed snack.");
      if(body.priceCents!==undefined&&body.priceCents!==snack.priceCents)throw new ApiError(409,"Check the snack price again.");
      // A snack from a previous, abandoned shift may be replaced once
      // the character is outside. Never replace a pending bonus.
      if(!db.prepare(`INSERT INTO station_snacks(character_id,snack_id) VALUES(?,?)
        ON CONFLICT(character_id) DO UPDATE SET snack_id=excluded.snack_id,shift_id=NULL
        WHERE station_snacks.shift_id IS NOT NULL`).run(id,snack.id).changes)
        throw new ApiError(409,"You already have a snack for your next shift.");
      chargeVehicle(db,id,snack.priceCents);
      return {energy:state(),paidCents:snack.priceCents};
    }
    if(!sku||sku==="bike")throw new ApiError(409,"Select a car first.");
    if(action==="nozzle"||action==="pump"||action==="fill"){
      const energy=state();
      const paidCents=dispenser(db,id,session,body,now,energy);
      if(action==="nozzle")return {energy,lease:handles.get(db)!.get(id)!.lease};
      return paidCents===undefined?{energy}:{energy:state(),paidCents};
    }
    recordMeters(db,id,sku,body);
    const energy=state();
    if(action==="consume")return {energy};
    if(energy.meters!==body.meters)throw new ApiError(409,"Refresh the fuel gauge and try again.");
    let paidCents=0,meters=0;
    let tow:ReturnType<typeof requestTow>|undefined;
    if(action==="tow"){
      paidCents=energy.towCents;
      meters=energy.meters;
      tow=requestTow(db,id,session,body,now,sku);
    }else if(action==="rescue"){
      if(energy.meters<energy.rangeMeters)throw new ApiError(409,"Emergency service is for empty vehicles.");
      if(body.rescuePercent!==undefined&&body.rescuePercent!==energy.rescuePercent)
        throw new ApiError(409,"Check the emergency top-up amount again.");
      paidCents=energy.rescueCents;
      meters=energy.rangeMeters*(100-energy.rescuePercent)/100;
    }else{
      if(!energy.meters)throw new ApiError(409,"Your vehicle is already full.");
      if(body.city||cityPlayer(db,id,now))mustBeOutside(db,id,now);
      if(!energy.canCharge)throw new ApiError(409,"Bring your electric car home to charge it.");
      paidCents=energy.homeCents;
    }
    if(body.priceCents!==undefined&&body.priceCents!==paidCents)throw new ApiError(409,"Check the service price again.");
    if(paidCents)chargeVehicle(db,id,paidCents);
    db.prepare(`INSERT INTO vehicle_energy VALUES(?,?,?,?)
      ON CONFLICT(character_id,sku) DO UPDATE SET revision=excluded.revision,meters=excluded.meters`)
      .run(id,sku,energy.revision+1,meters);
    return {energy:state(),paidCents,...tow};
  });
}
