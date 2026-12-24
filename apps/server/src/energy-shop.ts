import {transaction} from "./database.js";
import {towHome,vehicle} from "./commute.js";
import {fuelSites} from "./district-lots.js";
import {inSharedRide} from "./shared-ride.js";
import {streetPlayer} from "./street-presence.js";
import {chargeVehicle} from "./vehicle-terms.js";
import {energyState,recordMeters,snacks} from "./vehicle-energy.js";
import {ApiError,type Database} from "./types.js";

type Body=Record<string,unknown>;

function mustBeOutside(db:Database,id:string,now:number){
  if(db.prepare(`SELECT 1 FROM shift_presences WHERE character_id=? AND left_at IS NULL
    UNION ALL SELECT 1 FROM home_visitors WHERE character_id=? AND expires_at>?`).get(id,id,now))
    throw new ApiError(409,"Finish your visit before requesting street service.");
}

function station(db:Database,id:string,session:string,body:Body,now:number){
  mustBeOutside(db,id,now);
  const peer=streetPlayer(db,id,now);
  if(!peer||peer.regionId!==body.regionId||peer.session!==session||peer.preview)
    throw new ApiError(409,"Return to the station and try again.");
  const fuel=body.action==="fill";
  if(fuel?(peer.mode!=="car"||!peer.stationary||peer.vehicle!==body.sku):peer.mode!=="foot")
    throw new ApiError(409,fuel?"Stop your own car beside the pumps.":"Walk to the station shop first.");
  const place=fuelSites(db,peer.regionId).find(site=>site.id===body.stationId);
  const {x,z}=body;
  if(!place||typeof x!=="number"||!Number.isFinite(x)||typeof z!=="number"||!Number.isFinite(z)||
     Math.hypot(peer.x-place.x,peer.z-place.z)>(fuel?7:17)||Math.hypot(peer.x-x,peer.z-z)>2)
    throw new ApiError(409,"Move closer to the station.");
}

function requestTow(db:Database,id:string,session:string,body:Body,now:number,sku:string){
  mustBeOutside(db,id,now);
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

export function energyShop(db:Database,id:string,session:string,body:Body,now=Date.now()){
  return transaction(db,()=>{
    const {action}=body;
    const {sku}=vehicle(db,id);
    const state=()=>energyState(db,id,sku,now);
    if(action==="view")return {energy:state()};
    if(action!=="snack"&&action!=="consume"&&action!=="tow"&&action!=="fill"&&action!=="charge"&&action!=="rescue")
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
    recordMeters(db,id,sku,body);
    const energy=state();
    if(action==="consume")return {energy};
    if(energy.meters!==body.meters)throw new ApiError(409,"Refresh the fuel gauge and try again.");
    let paidCents=0,meters=0;
    let tow:ReturnType<typeof towHome>|undefined;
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
      if(action==="fill"){
        station(db,id,session,body,now);
        paidCents=energy.fillCents;
      }else{
        if(!energy.canCharge)throw new ApiError(409,"Bring your electric car home to charge it.");
        paidCents=energy.homeCents;
      }
    }
    if(body.priceCents!==undefined&&body.priceCents!==paidCents)throw new ApiError(409,"Check the service price again.");
    if(paidCents)chargeVehicle(db,id,paidCents);
    db.prepare(`INSERT INTO vehicle_energy VALUES(?,?,?,?)
      ON CONFLICT(character_id,sku) DO UPDATE SET revision=excluded.revision,meters=excluded.meters`)
      .run(id,sku,energy.revision+1,meters);
    return {energy:state(),paidCents,...tow};
  });
}
