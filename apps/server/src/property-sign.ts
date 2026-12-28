import {businessLots,location} from "./district-lots.js";
import {freeAddress} from "./opponents.js";
import {streetPlayer} from "./street-presence.js";
import {ApiError,type Database} from "./types.js";
import {businessAddress,cityBusinesses,cityLot,isCityLot} from "./city-world.js";
import {cityPlayer,requireCitySign} from "./city-presence.js";

export function businessParcel(db:Database,region:string,cell:unknown){
  if(typeof cell!=="number"||!Number.isSafeInteger(cell)||cell<0)throw new ApiError(400,"Select a listed restaurant address.");
  const city=db.prepare("SELECT capacity FROM regions WHERE id=?").get(region);
  if(!city)throw new ApiError(404,"Unknown district.");
  const selected=freeAddress(db,region,cell);
  return {lot:businessLots(region,Number(city.capacity))[selected]!,address:businessAddress(region,selected)};
}

// Identical to StreetRealty.sign_at. Never accept a point from the checkout
// payload, and never let a passenger or a second login lend its position.
export function requireSign(db:Database,id:string,session:string,region:unknown,lot?:number,now=Date.now()){
  if(typeof region==="string"&&isCityLot(lot))return requireCitySign(db,id,session,region,lot,now);
  const here=cityPlayer(db,id,now);
  if(here&&here.session===session&&here.regionId===region&&here.mode==="foot"){
    const site=cityBusinesses(db,here.regionId,now).commercial.find(p=>p.lot===lot);
    if(site&&Math.hypot(here.x-site.sign[0],here.z-site.sign[1])<=3.5)return;
    throw new ApiError(409,"Stand by the restaurant sign before buying the site.");
  }
  const walker=streetPlayer(db,id,now);
  if(lot!==undefined&&walker?.session===session&&walker.regionId===region&&walker.mode==="foot"&&walker.y<=.3){
    const p=location(lot);
    const x=p.x+(lot%2?-1.38:1.38),z=p.z+p.facing*5.48;
    // 3.45 m reticle reach plus rounding of the reported foot position.
    if(Math.hypot(walker.x-x,walker.z-z)<=3.5)return;
  }
  throw new ApiError(409,"Walk to the For Sale sign at this address first.");
}

// A sign can be out on the public frontage. Building and admitting
// visitors require the player's own fresh position on the deed itself.
export function requireCityGround(db:Database,id:string,session:string,region:string,lot:number,now=Date.now()){
  const site=cityLot(region,lot),walker=cityPlayer(db,id,now);
  if(!walker||walker.session!==session||walker.regionId!==region||walker.mode!=="foot"||
    walker.x<site.x||walker.x>=site.x+site.width||walker.z<site.z||walker.z>=site.z+site.depth)
    throw new ApiError(409,"Walk onto this property first.");
  return {site,walker};
}
