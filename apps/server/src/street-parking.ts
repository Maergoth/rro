import {businessLots,cityParking,depth,location,parcelLots,PUBLIC_WALK,seed,shopShape,width} from "./district-lots.js";
import {overlaps,vehicleAt,type Body} from "./vehicle-geometry.js";
import {cityStreet} from "./parking-ground.js";
import {prepareOnce} from "./statements.js";
import {ApiError,type Database} from "./types.js";

type Site={id:string,kind:string,x:number,z:number,facing:number,shopShape?:string,parkingLot?:ReturnType<typeof location>};
type Pose={x:number,z:number,yaw:number};
type Stop=Pose&{sku:string,character_id:string,region_id:string,lot_id:string|null,bay:number|null,
  tow_at:number|null,towed_at:number|null};
export const TOW_DELAY=10*60_000;

// Each restaurant owns the rear strip of its reserved parcel. The east bank
// has two rows of three separated by the promenade and bench. Match
// public_parking.gd. Client-supplied poses never define a space.
function onSite(site:Site){
  if(site.kind==="dealer")return 0;
  if(site.kind==="restaurant")return site.shopShape==="block"||site.shopShape==="wide"?4:2;
  return 6;
}
function bays(site:Site){
  return onSite(site)+(site.parkingLot?6:0);
}

export function publicBay(site:Site,bay:number){
  const pier=site.kind==="fishing";
  if(!Number.isInteger(bay)||bay<0||bay>=bays(site))throw new ApiError(400,"Choose a marked parking space.");
  // Keep every old bay number. The additional plot has four spaces
  // opening onto its side street and two facing the other street.
  if(site.kind==="parking"||site.parkingLot&&bay>=onSite(site)){
    const {x,z,facing}=site.parkingLot??site,i=site.parkingLot?bay-onSite(site):bay,inward=x%40<20?1:-1;
    const side=i<4;
    return {kind:"lot",placeId:site.id,bay,
      x:x+inward*(side?-.85:5+3.2*(i-4)),
      z:z-facing*(side?-1.8+3.2*i:-.85),
      yaw:side?inward*Math.PI/2:facing>0?Math.PI:0};
  }
  if(site.kind==="fuel"||site.kind==="clinic"){
    const sign=bay<3?-1:1;
    return {kind:"lot",placeId:site.id,bay,x:site.x+10.85*sign,z:site.z+13.2+3.2*(bay%3),yaw:-sign*Math.PI/2};
  }
  const deep=site.shopShape==="block"||site.shopShape==="deep";
  const x=site.x+(!pier&&bay>=2?(site.x%40<20?20:-20):0);
  const east=pier||x%40>20;
  return {kind:"lot",placeId:site.id,bay,
    x:pier?site.x+21.2:x+(east?0.85:-0.85),
    z:pier?site.z-1.3+3.2*bay+(bay>=3?6.6:0):site.z-site.facing*(5.15+3.2*(bay%2)+(deep?14:0)),
    yaw:east?-Math.PI/2:Math.PI/2};
}

function restaurants(db:Database,region:string){
  const city=db.prepare("SELECT capacity FROM regions WHERE id=?").get(region)!;
  return businessLots(region,Number(city.capacity));
}

// Use the indexed four addresses of this block, even if a legacy home
// includes an attached yard. Never trust the client's claimed lot size.
const neighbours=prepareOnce(`SELECT s.lot,p.shape FROM residential_sites s
  LEFT JOIN residential_parcels p ON p.site_id=s.site_id
  WHERE s.region_id=? AND s.lot IN (?,?,?,?)`);
function restaurant(db:Database,region:string,id:string,lot:number):Site{
  const taken=new Set<number>();
  for(const row of neighbours(db).all(region,...parcelLots(lot,"block")))
    for(const cell of parcelLots(Number(row.lot),row.shape))taken.add(cell);
  return {id,kind:"restaurant",...location(lot),shopShape:shopShape(lot,taken)};
}

const utilityRows=`SELECT u.*,p.lot FROM (
  SELECT region_id,'fuel-'||branch id,'fuel' kind,first_lot FROM district_fuel
  UNION ALL SELECT region_id,'clinic-'||branch,'clinic',first_lot FROM district_clinics
  UNION ALL SELECT region_id,'pier-'||pier,'fishing',first_lot FROM district_quays
  UNION ALL SELECT region_id,CASE WHEN branch=0 THEN 'car-shop' ELSE 'car-shop-'||(branch+1) END,'dealer',first_lot FROM district_dealers
  ) u LEFT JOIN district_parking p ON p.region_id=u.region_id AND p.place_id=u.id
  WHERE u.region_id=?`;
const utilities=prepareOnce(utilityRows);
const utilityAt=prepareOnce(utilityRows+" AND u.id=?");
function utility(row:Record<string,unknown>):Site{
  const p=location(Number(row.first_lot));
  return {id:String(row.id),kind:String(row.kind),...p,x:row.kind==="fishing"?p.x:p.x+10,
    ...(row.lot===null?{}:{parkingLot:location(Number(row.lot))})};
}
function siteAt(db:Database,region:string,id:string):Site|undefined{
  if(id.startsWith("public-")){
    const row=db.prepare("SELECT lot FROM district_parking WHERE region_id=? AND place_id=?").get(region,id);
    return row?cityParking(Number(row.lot)):undefined;
  }
  if(/^(?:fuel-|clinic-|pier-|car-shop)/.test(id)){
    const row=utilityAt(db).get(region,id);
    return row?utility(row):undefined;
  }
  const row=db.prepare("SELECT cell FROM district_sites WHERE region_id=? AND restaurant_id=?").get(region,id);
  if(row)return restaurant(db,region,id,restaurants(db,region)[Number(row.cell)]!);
}

const used=prepareOnce(`SELECT lot_id,bay FROM street_parking WHERE region_id=? AND lot_id IS NOT NULL
  AND NOT (character_id=? AND sku=?)`);
export function takenBays(db:Database,region:string,id:string,sku:string){
  const masks=new Map<string,number>();
  for(const row of used(db).all(region,id,sku)){
    const key=String(row.lot_id);
    masks.set(key,(masks.get(key)??0)|(1<<Number(row.bay)));
  }
  return masks;
}

// A party arrives together. Use a stable mix of walkers and drivers, and
// never give a player dining party an extra vehicle. No new simulation tick,
// vehicle records or network identities are needed to occupy a real space.
const visiting=prepareOnce(`SELECT d.cell,d.restaurant_id,p.id,p.size
  FROM district_sites d JOIN service_shifts s ON s.restaurant_id=d.restaurant_id
  JOIN parties p INDEXED BY active_visit_deadlines ON p.service_shift_id=s.id
  WHERE d.region_id=? AND s.state IN ('open','closing') AND p.departed_at IS NULL
    AND p.state<>'walked-out' AND p.party_kind='npc' AND p.guest_character_id IS NULL
  ORDER BY p.created_at,p.id`);
const publicLots=prepareOnce("SELECT lot FROM district_parking WHERE region_id=? AND place_id LIKE 'public-%' ORDER BY lot");
type GuestStop=Pose&{placeId:string;bay:number;paint:number};
type GuestSpace=readonly [string,number,number];
type ParkingView={at:number,stops:GuestStop[],windows:Map<string,GuestSpace[]>};
const customers=new WeakMap<Database,Map<string,ParkingView>>();
function sharedLots(db:Database,region:string){
  return publicLots(db).all(region).map(row=>cityParking(Number(row.lot)));
}

// The two parallel spaces face the venue, clear of the doors, corner
// crossings, light post at 20 m and access drives on the cross street.
// Negative numbers are for the curb only and cannot be claimed as a lot.
function parallel(site:Site,side:number){
  return {placeId:site.id,bay:-1-side,x:Math.floor(site.x/40)*40+12+side*16,
    z:site.z+site.facing*6,yaw:site.facing<0?-Math.PI/2:Math.PI/2};
}
function touchesCurb(a:Pose,b:Pose){
  return Math.abs(a.x-b.x)<5.4 && Math.abs(a.z-b.z)<2.6;
}
const stopped=prepareOnce("SELECT x,z,yaw,sku,character_id FROM street_parking WHERE region_id=? AND lot_id IS NULL AND garage_id IS NULL");
const guestBody=(p:Pose)=>({...p,length:5.19,width:2.38});
function allocate(db:Database,region:string){
  const stops:GuestStop[]=[];
  const groups=visiting(db).all(region);
  if(!groups.length)return stops;
  const land=restaurants(db,region),publicSites=sharedLots(db,region),masks=takenBays(db,region,"","");
  const curbCars=(stopped(db).all(region) as Stop[]).map(s=>vehicleAt(s,s.sku));
  const venues=new Map<string,{site:Site,shared:Site[],kerbs:ReturnType<typeof parallel>[]}>();
  for(const group of groups){
    const key=seed(String(group.id));
    if(key%100>=(Number(group.size)>2?85:62))continue;
    const id=String(group.restaurant_id);
    let venue=venues.get(id);
    if(!venue){
      const lot=land[Number(group.cell)];
      if(lot===undefined)continue;
      const site=restaurant(db,region,id,lot);
      const distance=(s:Site)=>Math.hypot(s.x-site.x,s.z-site.z);
      const shared=publicSites.filter(s=>distance(s)<=PUBLIC_WALK).sort((a,b)=>distance(a)-distance(b));
      const sides=onSite(site)===4?[0,1]:[site.x%40<20?0:1];
      const kerbs=sides.map(i=>parallel(site,i)).filter(p=>!curbCars.some(s=>overlaps(guestBody(p),s)));
      venues.set(id,venue={site,shared,kerbs});
    }
    const {site,shared,kerbs}=venue;
    const paint=1+(key>>>8)%65535;
    // Favour municipal parking when available. A nearby restaurant's own
    // spaces are still an option for guests with limited walking range.
    const prefer=(key>>>9)%6;
    if(kerbs.length && prefer<2){
      stops.push({...kerbs.splice(key%kerbs.length,1)[0]!,paint});
      continue;
    }
    let parked=false;
    for(const target of prefer<4?[...shared,site]:[site,...shared]){
      const count=bays(target),taken=masks.get(target.id)??0;
      if(taken===(1<<count)-1)continue;
      for(let n=0;n<count;n++){
        const bay=(n+key)%count;
        if(taken&(1<<bay))continue;
        const pose=publicBay(target,bay);
        if(curbCars.some(s=>overlaps(guestBody(pose),s)))continue;
        masks.set(target.id,taken|(1<<bay));
        stops.push({...pose,paint});
        parked=true;
        break;
      }
      if(parked)break;
    }
    if(!parked&&kerbs.length)stops.push({...kerbs.pop()!,paint});
  }
  return stops;
}
// Only presence and window views reuse the district allocation. All writes
// (including tow destinations) check the live occupancy in their transaction.
function parkingView(db:Database,region:string,now:number){
  let cache=customers.get(db);
  if(!cache)customers.set(db,cache=new Map());
  let row=cache.get(region);
  if(!row||now<row.at||now-row.at>=1500)cache.set(region,row={at:now,stops:allocate(db,region),windows:new Map()});
  return row;
}
export function guestParking(db:Database,region:string,near?:{x:number,z:number},now?:number){
  const stops=now===undefined?allocate(db,region):parkingView(db,region,now).stops;
  return stops.filter(s=>!near||Math.hypot(near.x-s.x,near.z-s.z)<160)
    .map(s=>[s.placeId,s.bay,s.paint] as const);
}
const frontageCell=prepareOnce("SELECT cell FROM district_sites WHERE region_id=? AND restaurant_id=?");
// A seated guest or worker no longer sends street presence. Keep that
// window current via the existing shift frame, without a second simulation.
export function windowParking(db:Database,region:string,venue:string,now:number){
  const view=parkingView(db,region,now);
  const current=view.windows.get(venue);
  if(current)return current;
  const address=view.stops.length?frontageCell(db).get(region,venue):undefined;
  const lot=address?restaurants(db,region)[Number(address.cell)]:undefined;
  const slots=lot===undefined?[]:guestParking(db,region,location(lot),now);
  view.windows.set(venue,slots);
  return slots;
}
const carsNear=prepareOnce(`SELECT x,z,yaw,sku FROM street_parking WHERE region_id=?
  AND x BETWEEN ? AND ? AND z BETWEEN ? AND ? AND garage_id IS NULL AND NOT(character_id=? AND sku=?)`);
function occupied(db:Database,region:string,id:string,sku:string,car:Body){
  const near=carsNear(db).all(region,car.x-6,car.x+6,car.z-6,car.z+6,id,sku) as Stop[];
  return near.some(p=>overlaps(car,vehicleAt(p,p.sku))) ||
    allocate(db,region).some(p=>overlaps(car,guestBody(p)));
}
export function checkStop(db:Database,region:string,id:string,sku:string,car:Body){
  if(occupied(db,region,id,sku,car))throw new ApiError(409,"Another vehicle is here. Leave more space.");
}

// Manual exits keep the actual pose. The centre must be inside the marked
// bay and the wheels aligned, whether the driver backed in or drove in.
function aligned(slot:Pose,pose:Pose){
  const side=Math.abs(Math.sin(slot.yaw))>.5;
  return Math.abs(pose.x-slot.x)<=(side?.85:.55)&&Math.abs(pose.z-slot.z)<=(side?.55:.85)
    &&Math.abs(Math.sin(pose.yaw-slot.yaw))<=.24;
}
export function checkedBay(db:Database,region:string,id:string,sku:string,input:Record<string,unknown>){
  const site=typeof input.placeId==="string"&&siteAt(db,region,input.placeId);
  if(!site||typeof input.bay!=="number")throw new ApiError(400,"Choose a public lot in this district.");
  const slot=publicBay(site,input.bay);
  const {x,z,yaw}=input;
  if(typeof x!=="number"||typeof z!=="number")throw new ApiError(400,"Move into the marked space.");
  if(input.stopped===true){
    if(typeof yaw!=="number"||!aligned(slot,{x,z,yaw}))throw new ApiError(400,"Line up inside the marked space.");
    Object.assign(slot,{x,z,yaw:Math.atan2(Math.sin(yaw),Math.cos(yaw))});
  }else if(Math.hypot(x-slot.x,z-slot.z)>.01)throw new ApiError(400,"Move into the marked space.");
  if(occupied(db,region,id,sku,vehicleAt(slot,sku))||
    db.prepare(`SELECT 1 FROM street_parking WHERE region_id=? AND lot_id=? AND bay=?
    AND NOT (character_id=? AND sku=?)`).get(region,slot.placeId,slot.bay,id,sku)){
    // A second arrival may win the space while the first is pulling in.
    // Keep the late driver at this address without displacing the winner.
    if(input.curbIfTaken===true){
      const point=freeCurb(db,region,id,sku,slot);
      if(point)return {...point,kind:"street",placeId:"",bay:null};
    }
    throw new ApiError(409,"Space taken. Choose another bay or park by the curb.");
  }
  return slot;
}

const axis=(n:number)=>40*Math.round(n/40);
// Curb extensions occupy the inside edge of the public sidewalk reserve.
// In the city, through lanes have their full width even with cars on both sides.
export function curbOffset(x:number,z:number){
  return cityStreet(x,z)?4:2.8;
}
export function inTravelLane({x,z,yaw}:Pose){
  const dx=Math.abs(x-axis(x)),dz=Math.abs(z-axis(z));
  // A parallel stop at the kerb is legal, including minor steering error.
  // Turning across the road leaves the nose or tail over the travel lane.
  return Math.min(dx,dz)<2.55||Math.min(dx,dz)<=4&&Math.abs(dx<dz?Math.sin(yaw):Math.cos(yaw))>.22;
}

function curb({x,z}:Pose){
  const beside=(n:number,limit:number,offset:number)=>axis(n)+(axis(n)===0||axis(n)<limit&&n>axis(n)?offset:-offset);
  const along=(n:number)=>Math.floor(n/40)*40+Math.max(8,Math.min(32,n%40));
  if(Math.abs(x-axis(x))<Math.abs(z-axis(z))){
    const side=beside(x,width,curbOffset(axis(x),along(z)));
    return {x:side,z:along(z),yaw:side>axis(x)?0:Math.PI};
  }
  const side=beside(z,depth,curbOffset(along(x),axis(z)));
  return {x:along(x),z:side,yaw:side>axis(z)?-Math.PI/2:Math.PI/2};
}

// A late arrival, release or tow can coincide with another car's fallback.
// Try its preferred curb first, then the closest clear place on this block.
// Five vehicles fit along each side, outside the crossing clearance.
const obstruction=prepareOnce(`SELECT 1 FROM street_parking
  WHERE region_id=? AND x BETWEEN ? AND ? AND z BETWEEN ? AND ?
    AND NOT (character_id=? AND sku=?) LIMIT 1`);
function freeCurb(db:Database,region:string,id:string,sku:string,source:Pose){
  const guests=allocate(db,region).filter(s=>s.bay<0);
  const clear=(pose:Pose)=>!guests.some(s=>touchesCurb(s,pose))&&
    !obstruction(db).get(region,pose.x-5.4,pose.x+5.4,pose.z-5.4,pose.z+5.4,id,sku);
  const first=curb(source);
  if(clear(first))return first;
  const bx=Math.min(width-40,Math.floor(source.x/40)*40),bz=Math.min(depth-40,Math.floor(source.z/40)*40);
  let best:Pose|undefined,distance=Infinity;
  function consider(x:number,z:number,yaw:number){
    const d=Math.hypot(x-source.x,z-source.z);
    if(d<distance && clear({x,z,yaw})){best={x,z,yaw};distance=d;}
  }
  for(let radius=0;radius<Math.max(width,depth);radius+=40){
    for(let x=bx-radius;x<=bx+radius;x+=40)for(let z=bz-radius;z<=bz+radius;z+=40){
      if(x<0||x>=width||z<0||z>=depth||Math.max(Math.abs(x-bx),Math.abs(z-bz))!==radius)continue;
      for(let offset=8;offset<=32;offset+=6){
        consider(x+offset,z+curbOffset(x+offset,z),-Math.PI/2);
        consider(x+offset,z+40-curbOffset(x+offset,z+40),Math.PI/2);
        consider(x+curbOffset(x,z+offset),z+offset,0);
        consider(x+40-curbOffset(x+40,z+offset),z+offset,Math.PI);
      }
    }
    if(best)return best;
  }
}

function nearbyBay(db:Database,stop:Stop){
  const region=stop.region_id;
  const masks=takenBays(db,region,stop.character_id,stop.sku);
  for(const s of allocate(db,region))if(s.bay>=0)masks.set(s.placeId,(masks.get(s.placeId)??0)|(1<<s.bay));
  let best=40,slot:ReturnType<typeof publicBay>|undefined;
  function consider(site:Site){
    const lot=site.parkingLot;
    if(Math.hypot(stop.x-site.x,stop.z-site.z)>best+32&&(!lot||Math.hypot(stop.x-lot.x,stop.z-lot.z)>best+9))return;
    const used=masks.get(site.id)??0;
    for(let i=0;i<bays(site);i++){
      if(used&(1<<i))continue;
      const option=publicBay(site,i),d=Math.hypot(stop.x-option.x,stop.z-option.z);
      if(d<best){best=d;slot=option;}
    }
  }
  for(const row of utilities(db).all(region))consider(utility(row));
  for(const site of sharedLots(db,region))consider(site);
  const lots=restaurants(db,region);
  for(const r of db.prepare("SELECT restaurant_id,cell FROM district_sites WHERE region_id=?").all(region)){
    const lot=lots[Number(r.cell)]!,p=location(lot);
    if(Math.hypot(stop.x-p.x,stop.z-p.z)<=best+32)
      consider(restaurant(db,region,String(r.restaurant_id),lot));
  }
  return slot;
}

// One guarded UPDATE moves only the unattended vehicle. In particular a
// visitor, worker, passenger or angler keeps their own exact return point.
function relocate(db:Database,stop:Stop,towed:boolean){
  const bay=towed?nearbyBay(db,stop):undefined;
  const slot=bay??freeCurb(db,stop.region_id,stop.character_id,stop.sku,stop);
  if(!slot)return;
  db.prepare(`UPDATE street_parking SET x=?,z=?,yaw=?,lot_id=?,bay=?,towed_at=?,tow_at=NULL
    WHERE character_id=? AND sku=? AND region_id=? AND tow_at IS ? AND x=? AND z=?`)
    .run(slot.x,slot.z,slot.yaw,bay?.placeId??null,bay?.bay??null,towed?stop.tow_at:null,
      stop.character_id,stop.sku,stop.region_id,stop.tow_at,stop.x,stop.z);
}

const due=prepareOnce("SELECT * FROM street_parking WHERE tow_at<=? ORDER BY tow_at LIMIT 32");
export function towDueCars(db:Database,now:number){
  for(const stop of due(db).all(now) as Stop[])relocate(db,stop,true);
}

const saved=prepareOnce("SELECT * FROM street_parking WHERE character_id=? AND sku=? AND region_id=?");
export function streetStop(db:Database,id:string,sku:string,region:string,now:number){
  const read=()=>saved(db).get(id,sku,region) as (Stop&{garage_id:string|null})|undefined;
  let stop=read();
  if(!stop)return;
  if(stop.tow_at!==null&&now>=stop.tow_at){relocate(db,stop,true);stop=read()!;}
  // A closed restaurant may have been replaced by ordinary scenery.
  if(stop.lot_id){
    const site=siteAt(db,region,stop.lot_id);
    if(!site||stop.bay===null||stop.bay>=bays(site)){
      relocate(db,stop,false);
      stop=read()!;
    }else{
      // When an adjoining legacy deed is vacated the restaurant can take
      // the whole block. Move a saved car with its numbered space.
      const slot=publicBay(site,stop.bay);
      if(!aligned(slot,stop)){
        db.prepare("UPDATE street_parking SET x=?,z=?,yaw=? WHERE character_id=? AND sku=?")
          .run(slot.x,slot.z,slot.yaw,id,sku);
        stop=read()!;
      }
    }
  }
  const {x,z,yaw,garage_id,lot_id,bay,tow_at,towed_at}=stop;
  return {x,z,yaw,kind:garage_id?"garage":lot_id?"lot":"street",placeId:garage_id??lot_id??"",
    ...(lot_id?{bay}:{}),...(tow_at?{towAt:tow_at}:{}),...(towed_at?{towedAt:towed_at}:{})};
}

// Only check a driver on boarding or leaving a lot. Ordinary legal street
// parking is an independent fallback and does not change during a drive.
export function departStop(db:Database,id:string,sku:string,region:string,now:number,x:number,z:number){
  const stop=saved(db).get(id,sku,region) as Stop|undefined;
  if(!stop)return;
  if(stop.tow_at!==null)relocate(db,stop,now>=stop.tow_at);
  else if(stop.lot_id&&Math.hypot(x-stop.x,z-stop.z)>4)relocate(db,stop,false);
}
