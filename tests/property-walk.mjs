import {freeAddress} from "../dist/server/opponents.js";
import {location} from "../dist/server/district-lots.js";
import {authenticateSession} from "../dist/server/auth.js";
import {ensureResidence,housing} from "../dist/server/housing.js";
import {cityLot} from "../dist/server/city-world.js";
import {cityPresence} from "../dist/server/city-presence.js";
export function atSign(regionId,lot){
  const p=location(lot);
  return {action:"presence",mode:"foot",regionId,x:p.x+(lot%2?-1.38:1.38),z:p.z+4.5*p.facing,yaw:0};
}

// Complete the same two on-foot reports as a family/guest arrival.
// Allow time from the regional spawn without changing the test clock.
export function walkToFamily(db,player,host=player){
  const ownerId=host.account.characterId,id=player.account.characterId;
  const session=player.sessionId??authenticateSession(db,player.sessionToken).sessionId;
  const now=Date.now();
  ensureResidence(db,ownerId,now);
  const {home}=housing(db,ownerId);
  const regionId=home.regionId,site=cityLot(regionId,home.parcel.lot);
  const body={regionId,revision:site.revision};
  cityPresence(db,id,session,{...body,action:"start",home:id===ownerId},now-1800000);
  const inner=site.centerX%40<20?1:-1;
  const step=(depth,at)=>cityPresence(db,id,session,{...body,action:"presence",mode:"foot",
    x:site.centerX+.8*inner+.25*site.facing,z:site.centerZ-(1.5+depth)*site.facing,y:site.padCm*.01+.055,yaw:0},at);
  step(-.5,now-500);
  step(.5,now);
  return body;
}

export async function visitListing(db,regionId,api){
  const site=freeAddress(db,regionId);
  const {lot}=await api("commute/parcel?regionId="+regionId+"&cell="+site);
  await api("commute",atSign(regionId,lot));
  return site;
}
