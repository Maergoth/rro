import {businessLots,depth,location,parcelLots,shopShape,width} from "./district-lots.js";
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
  if(site.parkingLot&&bay>=onSite(site)){
    const {x,z,facing}=site.parkingLot,i=bay-onSite(site),inward=x%40<20?1:-1;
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
  if(db.prepare(`SELECT 1 FROM street_parking WHERE region_id=? AND lot_id=? AND bay=?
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
export function inTravelLane({x,z,yaw}:Pose){
  const dx=Math.abs(x-axis(x)),dz=Math.abs(z-axis(z));
  // A parallel stop at the kerb is legal, including minor steering error.
  // Turning across the road leaves the nose or tail over the travel lane.
  return Math.min(dx,dz)<2.55||Math.abs(dx<dz?Math.sin(yaw):Math.cos(yaw))>.22;
}

function curb({x,z}:Pose){
  const beside=(n:number,limit:number)=>axis(n)+(axis(n)===0||axis(n)<limit&&n>axis(n)?2.8:-2.8);
  const along=(n:number)=>Math.floor(n/40)*40+Math.max(8,Math.min(32,n%40));
  if(Math.abs(x-axis(x))<Math.abs(z-axis(z))){
    const side=beside(x,width);
    return {x:side,z:along(z),yaw:side>axis(x)?0:Math.PI};
  }
  const side=beside(z,depth);
  return {x:along(x),z:side,yaw:side>axis(z)?-Math.PI/2:Math.PI/2};
}

// A late arrival, release or tow can coincide with another car's fallback.
// Try its preferred curb first, then the closest clear place on this block.
// Five vehicles fit along each side, outside the crossing clearance.
const obstruction=prepareOnce(`SELECT 1 FROM street_parking
  WHERE region_id=? AND x BETWEEN ? AND ? AND z BETWEEN ? AND ?
    AND NOT (character_id=? AND sku=?) LIMIT 1`);
function freeCurb(db:Database,region:string,id:string,sku:string,source:Pose){
  const clear=({x,z}:Pose)=>!obstruction(db).get(region,x-5.4,x+5.4,z-5.4,z+5.4,id,sku);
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
        consider(x+offset,z+2.8,-Math.PI/2);
        consider(x+offset,z+37.2,Math.PI/2);
        consider(x+2.8,z+offset,0);
        consider(x+37.2,z+offset,Math.PI);
      }
    }
    if(best)return best;
  }
}

function nearbyBay(db:Database,stop:Stop){
  const region=stop.region_id;
  const masks=takenBays(db,region,stop.character_id,stop.sku);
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
