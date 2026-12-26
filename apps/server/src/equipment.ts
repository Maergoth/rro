import {randomInt} from "node:crypto";
import type {ContentRegistry} from "./content.js";
import {details,ranked,rarity} from "./equipment-ranks.js";
import {dispenser} from "./soft-drinks.js";
import {diningSets} from "./dining-tables.js";
import {serviceEdges} from "./floor-visits.js";
import {ApiError,type Database,type FurnitureDefinition} from "./types.js";
export {cleaningBonus} from "./equipment-ranks.js";

const interval=8*60*60*1000;
// Roll a category first so adding new table sizes doesn't halve the
// chance of earning kitchen equipment.
const tablePrizes=["table-four",...diningSets.map(d=>d.id)];
const prizes=["mop-bucket","vacuum","broom","prep","range","dish-machine","pass","service-station","host-stand",tablePrizes,"booth","espresso","bain-marie","bar-well"];
const windowId=(now:number)=>Math.floor(now/interval);

export function equipmentRank(db:Database,house:string,id:string){
  return Number(db.prepare(`SELECT MAX(equipment_rank) AS rank FROM object_instances
    WHERE restaurant_id=? AND definition_id=? AND state<>'broken' AND wear<100`).get(house,id)?.rank??0);
}

// The same SKU appears at the same price to all players. Stagger shipments
// by SKU, so every rank cycles in without requiring a separately saved shop.
function saleRanks(id:string,window:number){
  let hash=0;
  for(const c of id)hash=(hash*31+c.charCodeAt(0))>>>0;
  const seq=hash+window,ranks=[1];
  if(seq%2===0)ranks.push(2+Math.floor(seq/2)%3);
  // Keep the ten-line upgrade available between rotating shipments.
  if(dispenser(id))ranks.push(5);
  if(seq%4===1){
    const rank=5+Math.floor(seq/4)%3;
    if(!ranks.includes(rank))ranks.push(rank);
  }
  if(seq%8===3)ranks.push(8+Math.floor(seq/8)%2);
  return ranks;
}
function key(id:string,rank:number,window:number){
  return id+"@"+rank+(rank===1 || rank===10?"":"."+window);
}

function offer(base:FurnitureDefinition,rank:number,window:number,stock:number|null){
  const def=ranked(base,rank);
  return {definitionId:base.id,rank,rarity:rarity(rank),offerId:key(base.id,rank,window),
    width:def.width,height:def.height,upkeepCents:def.upkeepCents,ratings:def.ratings,access:serviceEdges(def),
    burners:def.burners??0,...(def.dishPit?{dishPit:def.dishPit}:{}),
    costCents:rank===10?0:def.costCents,stock,owned:rank===10?stock:0,...details(def,rank)};
}

export function equipmentShop(db:Database,reg:ContentRegistry,house:string,now=Date.now()){
  const window=windowId(now);
  const sold=new Set(db.prepare(`SELECT definition_id FROM equipment_purchases WHERE restaurant_id=? AND rotation=?`)
    .all(house,window).map(r=>r.definition_id));
  const awards=new Map(db.prepare(`SELECT definition_id,COUNT(*) n FROM equipment_rewards
    WHERE restaurant_id=? AND definition_id IS NOT NULL AND claimed_at IS NULL GROUP BY definition_id`)
    .all(house).map(r=>[r.definition_id,Number(r.n)]));
  const offers=[];
  for(const base of reg.content.furniture){
    for(const rank of saleRanks(base.id,window))
      offers.push(offer(base,rank,window,rank>=8?(sold.has(base.id)?0:1):null));
    if(awards.has(base.id))offers.push(offer(base,10,window,awards.get(base.id)!));
  }
  return {offers,refreshAt:(window+1)*interval};
}

// Called inside the placement transaction. A failed placement rolls back stock.
// An omitted offer ID is supported only for legacy purchases of rank one.
export function purchaseEquipment(db:Database,house:string,base:FurnitureDefinition,body:Record<string,unknown>,now:number){
  const rank=body.rank===undefined?1:body.rank;
  if(typeof rank!=="number" || !Number.isInteger(rank) || rank<1 || rank>10)
    throw new ApiError(400,"Choose an equipment rank from 1 to 10.");
  const window=windowId(now);
  if((rank!==1 || body.offerId!==undefined) && body.offerId!==key(base.id,rank,window))
    throw new ApiError(409,"That offer has changed. Refresh the shop.");
  if(rank===10){
    const result=db.prepare(`UPDATE equipment_rewards SET claimed_at=? WHERE shift_id=(
      SELECT shift_id FROM equipment_rewards WHERE restaurant_id=? AND definition_id=? AND claimed_at IS NULL ORDER BY shift_id LIMIT 1)`)
      .run(now,house,base.id);
    if(!result.changes)throw new ApiError(409,"Earn that item as a shift reward first.");
  }else{
    if(!saleRanks(base.id,window).includes(rank))throw new ApiError(409,"That edition is not in the shop.");
    if(rank>=8 && !db.prepare(`INSERT OR IGNORE INTO equipment_purchases(restaurant_id,rotation,definition_id) VALUES(?,?,?)`)
      .run(house,window,base.id).changes)throw new ApiError(409,"That limited edition has sold out.");
  }
  const definition=ranked(base,rank);
  return {definition,rank,costCents:rank===10?0:definition.costCents};
}

// Roll once per eligible paid shift, recording misses too so a second
// worker clocking out or retrying cannot roll again for the same house.
export function rollEquipmentReward(db:Database,house:string,shift:string,roll:(max:number)=>number=randomInt){
  const prize=roll(25)===0?prizes[roll(prizes.length)]!:null;
  const id=Array.isArray(prize)?prize[roll(prize.length)]!:prize;
  const taken=db.prepare(`INSERT OR IGNORE INTO equipment_rewards(shift_id,restaurant_id,definition_id)
    SELECT s.id,s.restaurant_id,? FROM service_shifts s JOIN restaurants r ON r.id=s.restaurant_id
    WHERE s.id=? AND s.restaurant_id=? AND r.is_npc=0 AND r.owner_character_id IS NOT NULL`).run(id,shift,house);
  return taken.changes && id?{definitionId:id,rank:10,rarity:rarity(10)}:null;
}
