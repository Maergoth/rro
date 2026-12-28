import {prepareOnce} from "./statements.js";
import type {Database} from "./types.js";

export const visitorLimit=8;

// A character has exactly one source of furniture bonuses. Living at the
// deed address is implicit until the character sleeps at another address.
// Count persistent residents including offline ones, never current visitors.
export const residentCountSQL=`(
  (SELECT count(*) FROM home_sleep p WHERE p.owner_id=h.character_id)
  + (NOT EXISTS(SELECT 1 FROM home_sleep p WHERE p.character_id=h.character_id))
)`;

const residentInfo=prepareOnce(`SELECT ${residentCountSQL} AS residents,h.bonuses_json,
    coalesce(b.owner_id,h.character_id) AS owner
  FROM player_housing h LEFT JOIN home_sleep b ON b.character_id=h.character_id
  WHERE h.character_id=? AND h.tenure IS NOT NULL`);
export function houseShares(db:Database,owner:string){
  const row=residentInfo(db).get(owner);
  const residents=Number(row?.residents??0);
  const totals=JSON.parse(String(row?.bonuses_json??"{}")) as Record<string,number>;
  const bonuses:Record<string,number>={};
  if(residents)for(const [stat,value] of Object.entries(totals))bonuses[stat]=value/residents;
  return {residents,bonuses,livesElsewhere:row!=null&&row.owner!==owner};
}

const findSpawn=prepareOnce(`SELECT b.owner_id AS ownerId,s.region_id AS regionId,s.site_id AS siteId
  FROM home_sleep b JOIN residential_sites s ON s.character_id=b.owner_id
  WHERE b.character_id=? AND (b.owner_id=b.character_id OR (
    EXISTS(SELECT 1 FROM home_access a WHERE a.owner_id=b.owner_id AND a.visitor_id=b.character_id AND a.invite_until IS NULL)
    AND (SELECT count(*) FROM home_visitors v WHERE v.owner_id=b.owner_id AND v.character_id<>v.owner_id
        AND v.character_id<>b.character_id AND v.expires_at>?)<${visitorLimit}))`);
export function sleepAddress(db:Database,id:string,now=Date.now()){
  const row=findSpawn(db).get(id,now);
  if(!row)return;
  return {kind:"home",ownerId:String(row.ownerId),regionId:String(row.regionId),siteId:String(row.siteId),bed:true};
}
