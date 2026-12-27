import {location,parcelLots} from "./district-lots.js";
import {streetPlayer} from "./street-presence.js";
import {ApiError,type Database} from "./types.js";

export const snacks=[
  {id:"oat-bar",name:"Oat bar",priceCents:125,xp:12},
  {id:"citrus-cup",name:"Citrus cup",priceCents:225,xp:25},
  {id:"trail-mix",name:"Trail mix",priceCents:350,xp:40}
];

export function powertrain(sku:string){
  if(!sku||sku==="bike")return {kind:"none",rangeMeters:0,capacity:0} as const;
  if(sku.startsWith("comet-electric-fastback-"))return {kind:"electric",rangeMeters:18000,capacity:60} as const;
  return {kind:"gas",rangeMeters:24000,capacity:48} as const;
}

export function pumpPrice(kind:string,capacity:number,range:number,meters:number) {
  return range?Math.ceil(capacity*(kind==="electric"?35:95)*meters/range):0;
}

function meter(db:Database,id:string,sku:string){
  const saved=db.prepare("SELECT revision,meters FROM vehicle_energy WHERE character_id=? AND sku=?").get(id,sku);
  return {revision:Number(saved?.revision??0),meters:Number(saved?.meters??0)};
}

// Cumulative distance in the current tank makes periodic, park and late
// retry reports idempotent. Only a paid refill may move this number down.
export function recordMeters(db:Database,id:string,sku:string,body:Record<string,unknown>,parking=false){
  const {rangeMeters}=powertrain(sku);
  if(!rangeMeters)return;
  if(parking&&body.revision===undefined&&body.meters===undefined)return;
  const {revision,meters}=body;
  if(typeof revision!=="number"||!Number.isSafeInteger(revision)||revision<0||
     typeof meters!=="number"||!Number.isSafeInteger(meters)||meters<0||meters>rangeMeters)
    throw new ApiError(400,"Check your vehicle's fuel reading.");
  const saved=meter(db,id,sku);
  if(revision!==saved.revision){
    if(parking&&revision<saved.revision)return;
    throw new ApiError(409,"Your fuel reading changed. Check the gauge again.");
  }
  if(meters>saved.meters)db.prepare(`INSERT INTO vehicle_energy VALUES(?,?,?,?)
    ON CONFLICT(character_id,sku) DO UPDATE SET meters=excluded.meters`).run(id,sku,revision,meters);
}

function nearHome(db:Database,id:string,sku:string,now:number){
  const site=db.prepare(`SELECT s.lot,s.region_id,s.site_id,r.shape,p.region_id AS vehicle_region,p.x,p.z,p.garage_id,
    EXISTS(SELECT 1 FROM home_visitors WHERE character_id=? AND owner_id=s.character_id AND expires_at>?) AS inside
    FROM residential_sites s LEFT JOIN street_parking p ON p.character_id=? AND p.sku=?
    LEFT JOIN residential_parcels r ON r.site_id=s.site_id
    WHERE s.character_id=?`).get(id,now,id,sku,id);
  if(!site)return false;
  const home=location(Number(site.lot));
  // A rear or side bay can be farther from the front door than the curb.
  // Count only deeded squares. A corner plot does not own its fourth lot.
  const near=(x:number,z:number)=>Math.hypot(x-home.x,z-home.z)<=12||
    parcelLots(Number(site.lot),site.shape).some(lot=>{
      const cell=location(lot);
      return Math.abs(x-cell.x-(cell.x%40===10?3:-3))<=7&&Math.abs(z-cell.z+cell.facing*3)<=7;
    });
  const peer=streetPlayer(db,id,now);
  if(peer&&!site.inside){
    if(peer.regionId!==site.region_id||!near(peer.x,peer.z)||peer.preview)return false;
    if(peer.mode==="car")return peer.vehicle===sku&&peer.stationary;
    if(peer.mode!=="foot")return false;
  }else if(!site.inside)return false;
  return site.vehicle_region===site.region_id&&(site.garage_id===site.site_id||near(Number(site.x),Number(site.z)));
}

export function energyState(db:Database,id:string,sku:string,now:number){
  const {kind,rangeMeters,capacity}=powertrain(sku);
  const {revision,meters}=meter(db,id,sku);
  const wallet=db.prepare(`SELECT cash_cents,snack_id,EXISTS(SELECT 1 FROM residential_sites r JOIN player_housing h
    ON h.character_id=r.character_id WHERE r.character_id=c.id) AS home FROM characters c LEFT JOIN station_snacks s ON
    s.character_id=c.id AND s.shift_id IS NULL WHERE c.id=?`).get(id)!;
  const electric=kind==="electric";
  const fillCents=pumpPrice(kind,capacity,rangeMeters,meters);
  const homeCents=electric?Math.ceil(capacity*16*meters/rangeMeters):0;
  const cashCents=Number(wallet.cash_cents);
  const rescueCents=rangeMeters?Math.max(0,Math.min(1200,cashCents)):0;
  const rescuePercent=rangeMeters?(rescueCents===1200?15:5):0;
  return {sku,kind,revision,meters,rangeMeters,capacity,percent:rangeMeters?Math.round((1-meters/rangeMeters)*1000)/10:0,
    fillCents,unitCents:electric?35:95,flowMeters:electric?750:1200,homeCents,rescueCents,rescuePercent,towCents:rangeMeters?750:0,towDestination:wallet.home?"home":"Motor Row",cashCents,
    canCharge:electric&&nearHome(db,id,sku,now),snacks,snack:snacks.find(s=>s.id===wallet.snack_id)??null};
}

// The unique shift_commutes row marks the first successful employee
// clock-in. Reconnects, duty changes and customer visits do not spend a snack.
export function startSnack(db:Database,id:string,shift:string){
  db.prepare("UPDATE station_snacks SET shift_id=? WHERE character_id=? AND shift_id IS NULL").run(shift,id);
}

export function snackBonus(db:Database,id:string,shift:string){
  const row=db.prepare("DELETE FROM station_snacks WHERE character_id=? AND shift_id=? RETURNING snack_id").get(id,shift);
  return row?snacks.find(snack=>snack.id===row.snack_id)?.xp??0:0;
}
