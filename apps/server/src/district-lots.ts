import {randomUUID} from "node:crypto";
import {inflateSync} from "node:zlib";
import {addressPoint} from "./market-sites.js";
import {coastlines,frontages,roadEdges,roadNames,samples,waterways} from "./district-water.js";
import {bankRoads} from "./fishing-bank.js";
import {prepareOnce} from "./statements.js";
import {ApiError,type Database} from "./types.js";
import {cityLot,isCityLot,serviceAddress} from "./city-world.js";

// One lot per 20 m square. Roads straddle alternate seams. The 12 x 9 km
// market map fits into a shorter drive without changing its axes or addresses.
export const width=3000,depth=2240,chunkSize=160;
const cols=width/20,rows=depth/20,count=cols*rows;
export function location(lot:number) {
  const x=10+20*(lot%cols),z=10+20*Math.floor(lot/cols);
  return {x,z,facing:z%40===10?-1:1};
}
// The old compressed map and the full-scale survey use different origins.
// A numeric deed alone never identifies its building on the fresh atlas.
export function residencePoint(region:string,lot:number) {
  if(!isCityLot(lot))return location(lot);
  const place=cityLot(region,lot);
  return {x:place.centerX,z:place.centerZ,facing:place.facing};
}
// Homes face the nearest east/west street. Each block has two front lots
// per side, with odd numbers along the south sidewalk. Never number by
// sale order or owner, so filling and vacating lots cannot rename a house.
const streets=["Alder","Bay","Cedar","Dogwood","Elm","Fox","Grove","Hazel","Ivy","Juniper",
  "King","Linden","Maple","North","Oak","Park","Quarry","Rose","Spruce"];
type Streets=Record<number,[number,string]>;
const namedRoads=new Map<string,Streets>();
function frontEdge(lot:number){
  return Math.floor((Math.floor(lot/cols)+1)/2)*(cols/2+1)+Math.floor((lot%cols)/2);
}
function streetNames(region:string):Streets{
  if(!namedRoads.has(region)){
    const raw=roadNames[region];
    namedRoads.set(region,raw?JSON.parse(inflateSync(Buffer.from(raw,"base64")).toString()):{});
  }
  return namedRoads.get(region)!;
}
export function streetAddress(lot:number,region?:string,saved?:unknown) {
  // Atlas deeds follow the current survey. Only the older compact map
  // used a street name fixed at purchase time.
  if(region&&isCityLot(lot))return cityLot(region,lot).address;
  if(typeof saved==="string")return saved;
  const {x,z,facing}=location(lot);
  const street=(z+facing*10)/40;
  const n=101+2*Math.floor(x/20)+Number(facing>0);
  const road=region?streetNames(region)[frontEdge(lot)]:undefined;
  if(road)return `${n+road[0]} ${road[1]}`;
  return `${n} ${streets[street%streets.length]} ${["Street","Avenue","Road"][Math.floor(street/streets.length)]}`;
}
export function areaAt(x:number,z:number) {
  const distance=Math.hypot(x/width-.5,z/depth-.5);
  return distance<.21?"city":distance<.42?"suburb":"country";
}
// The regional atlas covers 12 km in 3 km of street travel. The public
// road and walk take the outside 6 m on each edge of a 40 m street block.
// This leaves four 14 m squares, each 56 m across on the regional map.
export const parcelSizes=[
  {shape:"single",name:"Standard",across:1,back:1},
  {shape:"wide",name:"Wide",across:2,back:1},
  {shape:"deep",name:"Deep",across:1,back:2},
  {shape:"corner",name:"L-shaped",across:2,back:2},
  {shape:"block",name:"Full block",across:2,back:2}
].map(p=>{
  const squares=p.shape==="corner"?3:p.across*p.back;
  return {...p,squares,widthM:56*p.across,depthM:56*p.back,acres:Math.round(100*56*56*squares/4046.8564224)/100};
});
export function parcelSize(shape:unknown){
  const size=parcelSizes.find(s=>s.shape===shape);
  if(!size)throw new ApiError(400,"Select a listed lot size.");
  return size;
}
export function parcelAt(lot:number,shape:unknown,address?:unknown,region?:string){
  const size=parcelSize(shape);
  if(region&&isCityLot(lot)){
    const site=cityLot(region,lot);
    if(shape!==site.shape)throw new ApiError(400,"Use the surveyed boundary on the sale sign.");
    return {...size,lot,address:site.address,id:site.id,revision:site.revision,
      ...(site.tower?{tower:true,stories:site.stories}:{}),...(site.paved?{paved:true}:{}),
      name:Math.round(site.width*100)/100+" × "+site.depth+" m",sign:site.sign,
      widthM:site.width,depthM:site.depth,acres:Math.round(site.width*site.depth/4046.8564224*100)/100};
  }
  if(!Number.isInteger(lot)||lot<0||lot>=count)throw new ApiError(400,"Choose a valid street address.");
  return {...size,lot,address:typeof address==="string"?address:streetAddress(lot)};
}
export function requestedParcel(raw:unknown,region?:unknown){
  if(raw===undefined)return undefined;
  if(!raw||typeof raw!=="object"||Array.isArray(raw))throw new ApiError(400,"Choose a vacant lot on the map.");
  const {lot,shape,revision,id}=raw as Record<string,unknown>;
  if(typeof lot!=="number")throw new ApiError(400,"Choose a valid street address.");
  const parcel=parcelAt(lot,shape,undefined,typeof region==="string"?region:undefined);
  if("revision" in parcel){
    if(revision!==parcel.revision||(id!==undefined&&id!==parcel.id))
      throw new ApiError(409,"This regional plan changed. Check the sale sign again.");
  }else if(revision!==undefined)throw new ApiError(409,"Choose a current street address.");
  return parcel;
}
// Grow inwards from any corner. Every cell shares a road-bounded block,
// including when the selected address is at the edge of the district.
export function parcelLots(lot:number,shape:unknown){
  if(!shape||shape==="single")return [lot];
  const side=lot%2?-1:1,back=Math.floor(lot/cols)%2?-cols:cols;
  if(shape==="wide")return [lot,lot+side];
  if(shape==="deep")return [lot,lot+back];
  if(shape==="corner")return [lot,lot+side,lot+back];
  return [lot,lot+side,lot+back,lot+side+back];
}
export function occupiedHomes(db:Database,region:string,taken:Set<number>){
  for(const row of db.prepare(`SELECT s.lot,p.shape FROM residential_sites s
    LEFT JOIN residential_parcels p ON p.site_id=s.site_id WHERE s.region_id=? AND s.lot<?`).all(region,count)){
    for(const lot of parcelLots(Number(row.lot),row.shape))taken.add(lot);
  }
}
export function seed(key:string) {
  let value=2166136261;
  for(let i=0;i<key.length;i++)value=Math.imul(value^key.charCodeAt(i),16777619);
  return (value^(value>>>16))>>>0;
}
// Stable street architecture. Listings rotate independently of the building
// so revisiting a neighbourhood never swaps a resident's house underneath it.
export function buildingAt(region:string,lot:number):[number,number,number]|undefined{
  const r=seed(region+"/"+lot),area=districts[lot]!;
  if(r%100>={city:94,suburb:62,country:23}[area])return;
  return [lot,(r>>>16)%10,area==="city"?3+(r>>>8)%3:area==="country"?1:1+(r>>>8)%2];
}
export function streetModel(style:number,stories:number){
  if(style===9)return "";
  if(stories>=3)return style%2?"loft":"studio";
  return (stories===1?["studio","loft","cottage","ranch"]:["townhouse","estate","gallery","manor"])[style%4]!;
}
export function listedToday(region:string,lot:number,now:number){
  return listingPhase(region,lot)===Math.floor(now/86400000)%4;
}
function listingPhase(region:string,lot:number){
  const block=lot-lot%2-Math.floor(lot/cols)%2*cols;
  // Almost every city frontage has a building. Staggering the four deeds
  // can make a whole block impossible to buy on any day of the cycle.
  // Outlying lots keep the staggered sales around their vacant land.
  const stagger=districts[lot]==="city"?0:seed("side/"+lot)%2;
  return (4-(seed(region+"/homes/"+block)+stagger)%4)%4;
}
export function isApartment(model:unknown,area:unknown){
  return area==="city"&&(model==="studio"||model==="loft");
}
// The public lobby is floor zero. The door belongs to the address, not the
// resident: listing, lease, sale and subsequent edits must agree on its landing.
export function apartmentUnit(model:unknown,area:unknown,region:string,lot:number,levels=1,savedFloor=0){
  if(!isApartment(model,area))return;
  if(isCityLot(lot))return {apartmentFloor:savedFloor||1,apartmentStories:cityLot(region,lot).stories};
  const shell=Math.max(3,buildingAt(region,lot)?.[2]??3);
  const apartmentFloor=savedFloor||1+seed(region+"/landing/"+lot)%(shell-1);
  // Existing plans may extend above the original roof. Keep their own floor
  // numbers relative to the private entrance, including beds and visitors.
  return {apartmentFloor,apartmentStories:Math.max(shell,apartmentFloor+levels)};
}
export function residentialFeatures(model:unknown,area:unknown,region:string,lot:number,levels=1,savedFloor=0){
  const apartment=apartmentUnit(model,area,region,lot,levels,savedFloor);
  return {hasGarage:!apartment&&model!=="plot"&&model!=="loft"&&
    (!isCityLot(lot)||cityLot(region,lot).hasGarage!==false),...apartment};
}

// The lobby is public. Every other landing can hold one separate lease
// or deed. Offer the traditional seeded flat first on an empty address.
function unitFloors(region:string,lot:number,occupied:ReadonlySet<number>){
  const first=apartmentUnit("studio","city",region,lot)!;
  const floors=Array.from({length:first.apartmentStories-1},(_,i)=>i+1);
  return [first.apartmentFloor,...floors.filter(n=>n!==first.apartmentFloor)].filter(n=>!occupied.has(n));
}

export function apartmentVacancies(db:Database,region:string,lot?:number){
  const sites=new Map<number,{model:string;address:string;occupied:Set<number>}>();
  const where=lot===undefined?" AND s.lot<"+count:" AND s.lot=?";
  const read=db.prepare(`SELECT s.lot,s.address,s.unit_floor,h.listing_id FROM residential_sites s
    JOIN player_housing h USING(character_id) WHERE s.region_id=? AND s.unit_floor>0${where}`);
  for(const row of lot===undefined?read.all(region):read.all(region,lot)){
    const address=Number(row.lot);
    let site=sites.get(address);
    if(!site){
      site={model:String(row.listing_id),address:streetAddress(address,region,row.address),occupied:new Set()};
      sites.set(address,site);
    }
    site.occupied.add(Number(row.unit_floor));
  }
  const available=new Map<number,{model:string;address:string;floors:number[]}>();
  for(const [address,site] of sites){
    const floors=unitFloors(region,address,site.occupied);
    if(floors.length)available.set(address,{model:site.model,address:site.address,floors});
  }
  return available;
}
const reserved=new Map<string,number[]>();
export function businessLots(region:string,capacity:number){
  const saved=reserved.get(region);
  if(saved&&saved.length===capacity)return saved;
  // Reserve vacant business addresses as well. A sale, closing or opening
  // cannot move a neighbour or overwrite a player's residential address.
  const used=new Set<number>(),lots:number[]=[];
  for(let cell=0;cell<capacity;cell++){
    const site=addressPoint(region,cell);
    const ix=Math.floor(site.x*cols),iz=Math.floor(site.y*rows);
    let best=-1,score=Infinity;
    for(let radius=0;radius<=Math.max(cols,rows)&&Math.max(0,radius-.5)**2<=score;radius++){
      for(let a=Math.max(0,ix-radius);a<=Math.min(cols-1,ix+radius);a++)
        for(let b=Math.max(0,iz-radius);b<=Math.min(rows-1,iz+radius);b++){
          if(Math.max(Math.abs(a-ix),Math.abs(b-iz))!==radius||used.has(a+cols*b))continue;
          const d=(a+.5-site.x*cols)**2+(b+.5-site.y*rows)**2;
          if(d<score){best=a+cols*b;score=d;}
        }
    }
    if(best<0)throw new ApiError(409,"No free business address in this region.");
    lots.push(best);
    // All surveyed market pins already occupy distinct blocks. Keep that
    // invariant when adding future addresses without renumbering a deed.
    for(const lot of parcelLots(best,"block"))used.add(lot);
  }
  reserved.set(region,lots);
  return lots;
}

// Reserve buildable land separately from the address used by every map,
// receipt and GPS pin. No home sale can consume a restaurant's future room.
export function businessLand(lots:number[]){
  return lots.flatMap(lot=>parcelLots(lot,"block"));
}

// Older homes may own one or more neighbouring squares, including gardens
// whose deed is on the opposite corner. Use only a contiguous rectangle.
export function shopShape(lot:number,taken:ReadonlySet<number>){
  const [,side,back,corner]=parcelLots(lot,"block");
  if(!taken.has(back!))return taken.has(side!)||taken.has(corner!)?"deep":"block";
  return taken.has(side!)?"single":"wide";
}

// Keep Motor Row's original entrance. Pick one seeded target in each outer
// quadrant, moving to the nearest free whole block if a target is occupied.
// Never re-roll an address when a neighbour sells or an owner returns.
function dealerBlock(n:number){return [n,n+1,n+cols,n+cols+1];}
const savedLots=prepareOnce("SELECT place_id,lot FROM district_parking WHERE region_id=?");
function occupiedNeighbours(db:Database,region:string,taken:Set<number>){
  occupiedHomes(db,region,taken);
  for(const row of savedLots(db).all(region))taken.add(Number(row.lot));
}
export function dealerSites(db:Database,region:string,capacity:number){
  const sites=db.prepare("SELECT first_lot FROM district_dealers WHERE region_id=? ORDER BY branch")
    .all(region).map(row=>Number(row.first_lot));
  if(sites.length===5)return sites;
  const taken=new Set([...businessLots(region,capacity),...sites.flatMap(dealerBlock)]);
  occupiedNeighbours(db,region,taken);
  const angle=seed("dealer/"+region)/0x100000000*2*Math.PI;
  for(let branch=sites.length;branch<5;branch++){
    const fraction=(axis:string)=>.12+.18*seed(`dealer/${region}/${branch}/${axis}`)/0x100000000;
    const u=fraction("x"),v=fraction("z");
    const targetX=cols*(branch===0?.5+.13*Math.cos(angle):branch%2?u:1-u);
    const targetZ=rows*(branch===0?.5+.13*Math.sin(angle):branch<=2?v:1-v);
    let best=-1,score=Infinity;
    for(let z=2;z<rows-2;z+=2)for(let x=2;x<cols-2;x+=2){
      if(branch&&((x+1>cols/2)!==(branch%2===0)||(z+.5>rows/2)!==(branch>2)))continue;
      const distance=(x+1-targetX)**2+(z+1-targetZ)**2;
      if(distance>=score||!streetFront(region,x+z*cols)||dealerBlock(x+z*cols).some(n=>taken.has(n)))continue;
      if(sites.some(n=>(x-n%cols)**2+(z-Math.floor(n/cols))**2<=16**2))continue;
      best=x+z*cols;
      score=distance;
    }
    if(best<0)break;
    db.prepare("INSERT INTO district_dealers(region_id,branch,first_lot) VALUES(?,?,?)").run(region,branch,best);
    sites.push(best);
    for(const lot of dealerBlock(best))taken.add(lot);
  }
  return sites;
}

export function dealerLots(db:Database,region:string,capacity:number){
  return dealerSites(db,region,capacity).flatMap(dealerBlock);
}

const waterMask=new Map(Object.entries(waterways).map(([id,bits])=>[id,Buffer.from(bits,"base64")]));
const entranceMask=new Map(Object.entries(frontages).map(([id,bits])=>[id,Buffer.from(bits,"base64")]));
const banks=new Map<string,Buffer>();
export function streetFront(region:string,lot:number){
  const mask=entranceMask.get(region);
  return !mask||!!(mask[lot>>3]!&(1<<(lot%8)));
}

// Casting and vehicle recovery share the renderer's shoreline samples.
function bankMask(region:string){
  let mask=banks.get(region);
  if(!mask){
    mask=inflateSync(Buffer.from(coastlines[region]!,"base64"));
    banks.set(region,mask);
  }
  return mask;
}

// The water atlas includes the river under a bridge. Exclude its road
// deck and shoulders. Recovery allows 1 cm for a rounded water entry.
const bridges=new Map<string,Buffer>();
function bridgeMask(region:string){
  let edges=bridges.get(region);
  if(!edges){
    edges=inflateSync(Buffer.from(roadEdges[region]!,"base64"));
    bridges.set(region,edges);
  }
  return edges;
}
export function openWater(region:string,x:number,z:number){
  return exposedWater(region,x,z);
}
export function streetNetwork(region:string,fronts:ReadonlyMap<number,number>){
  return bankRoads(bridgeMask(region),width/40,fronts);
}

// A flooded car needs two wet samples on the current map. A driveway or
// protected foundation may have covered the surveyed water since launch.
export function floodedRoad(region:string,x:number,z:number,entryX:number,entryZ:number,fronts:ReadonlyMap<number,number>){
  let roads:Buffer|undefined;
  const network=(base:Buffer)=>roads??=bankRoads(base,width/40,fronts);
  const protectedLot=(u:number,v:number)=>u>=0&&u<width&&v>=0&&v<depth&&fronts.has(Math.floor(u/40)+Math.floor(v/40)*(width/40));
  if(protectedLot(x,z)||protectedLot(entryX,entryZ)||!exposedWater(region,x,z,network))return false;
  // Pre-upgrade builds sampled a float32 Vector2. Permit that exact old
  // rounding only at the first wet point. Never widen the water boundary
  // at the car itself or alter any bridge/road distance.
  return exposedWater(region,entryX,entryZ,network)||exposedWater(region,entryX,entryZ,network,true);
}
function exposedWater(region:string,x:number,z:number,shore?:(base:Buffer)=>Buffer,vectorSample=false){
  if(!coastlines[region]||!roadEdges[region]||!Number.isFinite(x)||!Number.isFinite(z)||
      x< -16||z< -16||x>width+16||z>depth+16)return false;
  // Keep the entire perimeter road and pavement dry. Beyond that a driver
  // can submerge a full vehicle before leaving the streamed band.
  const outside=Math.max(-x,-z,x-width,z-depth);
  if(outside>0)return outside>6.36;
  const scale=samples/40;
  const sample=(n:number,size:number)=>Math.max(0,Math.min(size*scale-1,
    Math.floor(vectorSample?Math.fround(Math.fround(n)*Math.fround(scale)):n*scale)));
  const i=sample(x,width)+sample(z,depth)*width*scale;
  if(!(bankMask(region)[i>>3]!&(1<<(i%8))))return false;
  const edges=shore?shore(bridgeMask(region)):bridgeMask(region);
  const col=Math.max(0,Math.min(width/40-1,Math.floor(x/40)));
  const row=Math.max(0,Math.min(depth/40-1,Math.floor(z/40)));
  const stride=width/40+1,node=col+stride*row,u=x-col*40,v=z-row*40;
  const top=edges[node]!,right=edges[node+1]!,bottom=edges[node+stride]!;
  const r=shore?6.36:6.35;
  // The walk extends 1.1 m around junctions and road ends. Match the
  // client's round caps for bank checks without changing tow eligibility.
  if(shore&&Math.min(u,40-u)**2+Math.min(v,40-v)**2<=(r+1.1)**2){
    const cx=col+Number(u>20),cz=row+Number(v>20),corner=cx+stride*cz;
    const out=edges[corner]!,east=!!(out&1),south=!!(out&2);
    const west=cx>0&&!!(edges[corner-1]!&1),north=cz>0&&!!(edges[corner-stride]!&2);
    const diagonal=out&12||cz>0&&((cx>0&&edges[corner-stride-1]!&4)||(cx<stride-1&&edges[corner-stride+1]!&8));
    if(diagonal||west!==east||north!==south||west&&north)return false;
  }
  return !((top&1&&v<=r)||(top&2&&u<=r)||(right&2&&40-u<=r)||(bottom&1&&40-v<=r)||
    (top&4&&Math.abs(u-v)<=r*Math.SQRT2)||(right&8&&Math.abs(u+v-40)<=r*Math.SQRT2));
}

// Match district_roads.gd. A wet map sample can extend under an entire
// road. A walker must be dry and reach exposed water within one metre.
const d=Math.SQRT1_2;
const shoreProbes=[[1,0],[-1,0],[0,1],[0,-1],[d,d],[-d,d],[d,-d],[-d,-d]] as const;
export function nearShore(region:string,x:number,z:number,resolve?:()=>ReadonlyMap<number,number>){
  if(!coastlines[region]||x<0||z<0||x>=width||z>=depth)return false;
  // Resolve protected lots and their road approaches once, and only if
  // a wet sample is actually in reach.
  let fronts:ReadonlyMap<number,number>|undefined,roads:Buffer|undefined;
  function shore(base:Buffer){
    if(!resolve)return base;
    if(!roads)roads=bankRoads(base,width/40,fronts=resolve());
    return roads;
  }
  const dry=(u:number,v:number)=>fronts?.has(Math.floor(u/40)+Math.floor(v/40)*(width/40));
  return !exposedWater(region,x,z,shore)&&shoreProbes.some(([a,b])=>
    exposedWater(region,x+a,z+b,shore)&&!dry(x,z)&&!dry(x+a,z+b));
}
export function naturalWater(region:string,x:number,z:number){
  const i=Math.floor(z/40)*(cols/2)+Math.floor(x/40);
  return x>=0&&z>=0&&x<width&&z<depth&&!!((waterMask.get(region)?.[i>>3]??0)&1<<(i%8));
}

// Reserve three permanent public waterfronts. Pick existing canals first,
// skipping all addresses already reserved by a player, business or dealer.
export function fishingSites(db:Database,region:string,capacity:number){
  const sites=db.prepare("SELECT first_lot FROM district_quays WHERE region_id=? ORDER BY pier")
    .all(region).map(r=>Number(r.first_lot));
  if(sites.length===3)return sites;
  const taken=new Set([...businessLots(region,capacity),...dealerLots(db,region,capacity),...sites.flatMap(dealerBlock)]);
  occupiedNeighbours(db,region,taken);
  for(const [u,v] of [[.5,.5],[.2,.23],[.8,.77]].slice(sites.length) as [number,number][]){
    let best=-1,score=Infinity;
    for(let z=2;z<rows-2;z+=2)for(let x=2;x<cols-2;x+=2){
      const lot=x+z*cols;
      const wet=naturalWater(region,x*20,z*20);
      const onBank=wet&&!naturalWater(region,x*20,z*20-40);
      const cost=(x+1-u*cols)**2+(z+1-v*rows)**2+(onBank?0:wet?10000:20000);
      if(cost>=score||dealerBlock(lot).some(n=>taken.has(n)))continue;
      best=lot;
      score=cost;
    }
    if(best<0)break;
    db.prepare("INSERT INTO district_quays VALUES(?,?,?)").run(region,sites.length,best);
    sites.push(best);
    for(const n of dealerBlock(best))taken.add(n);
  }
  return sites;
}
// Reserve a dry, street-facing block in each catchment. Persist choices so a
// vacated deed can never move a forecourt or strand a car parked beside it.
export function fuelSites(db:Database,region:string,capacity?:number){
  return serviceSites(db,region,capacity,false);
}
export function clinicSites(db:Database,region:string,capacity?:number){
  fuelSites(db,region,capacity);
  return serviceSites(db,region,capacity,true);
}
function serviceSites(db:Database,region:string,capacity:number|undefined,clinic:boolean){
  const table=clinic?"district_clinics":"district_fuel";
  const targets=clinic?[[.46,.45],[.72,.69],[.25,.31]] as const:[[.5,.5],[.21,.23],[.79,.23],[.21,.77],[.79,.77]] as const;
  const sites=db.prepare(`SELECT first_lot FROM ${table} WHERE region_id=? ORDER BY branch`)
    .all(region).map(r=>Number(r.first_lot));
  if(sites.length<targets.length){
    const n=capacity??Number(db.prepare("SELECT capacity FROM regions WHERE id=?").get(region)?.capacity);
    if(!n)throw new ApiError(404,"Unknown fuel district.");
    const used=new Set([...businessLand(businessLots(region,n)),...dealerLots(db,region,n),
      ...fishingSites(db,region,n).flatMap(dealerBlock),...sites.flatMap(dealerBlock)]);
    occupiedNeighbours(db,region,used);
    const other=clinic?"district_fuel":"district_clinics";
    for(const site of db.prepare(`SELECT first_lot FROM ${other} WHERE region_id=?`).all(region))
      for(const lot of dealerBlock(Number(site.first_lot)))used.add(lot);
    for(const [u,v] of targets.slice(sites.length)){
      let best=-1,score=Infinity;
      for(let z=2;z<rows-2;z+=2)for(let x=2;x<cols-2;x+=2){
        const lot=x+z*cols,d=(x+1-u*cols)**2+(z+1-v*rows)**2;
        if(d>=score||!streetFront(region,lot)||dealerBlock(lot).some(k=>used.has(k)))continue;
        if(naturalWater(region,x*20,z*20))continue;
        best=lot;score=d;
      }
      if(best<0)break;
      db.prepare(`INSERT INTO ${table} VALUES(?,?,?)`).run(region,sites.length,best);
      sites.push(best);
      for(const lot of dealerBlock(best))used.add(lot);
    }
  }
  return sites.map((firstLot,branch)=>{
    const p=location(firstLot);
    const branchName=(clinic?["Central","Southeast","Northwest"]:["Central","Northwest","Northeast","Southwest","Southeast"])[branch]!;
    const kind=clinic?"clinic":"fuel";
    return {id:kind+"-"+branch,kind,firstLot,branchName,name:(clinic?"Clinic · ":"Fuel & charge · ")+branchName,
      address:serviceAddress(region,kind,branch)||streetAddress(firstLot),x:p.x+10,z:p.z,facing:-1,
      area:areaAt(p.x+10,p.z),accessible:true,lit:true,mine:false,style:2,stories:1};
  });
}

export function fishingPier(lot:number,pier:number){
  const p=location(lot);
  return {id:"pier-"+pier,kind:"fishing",pier,name:["Tide & Timber · Tackle","Heron Quay","Lantern Basin"][pier]!,
    address:streetAddress(lot),...p,area:areaAt(p.x,p.z),accessible:true,lit:true,mine:false,style:0,stories:1};
}
export function carShop(first:number,branch=0){
  const p=location(first);
  const branchName=["Motor Row","Northwest Motors","Northeast Motors","Southwest Motors","Southeast Motors"][branch]!;
  return {id:branch?`car-shop-${branch+1}`:"car-shop",kind:"dealer",branchName,name:"Car shop · "+branchName,
    address:streetAddress(first),x:p.x+10,z:p.z,facing:-1,
    area:areaAt(p.x+10,p.z),accessible:true,lit:true,mine:false,style:0,stories:1};
}

// Some quays face undeveloped shoreline without a surveyed house frontage.
// Check the actual 14 m square before connecting it to the public street.
// Do not occupy a canal, bridge or the path of a diagonal road.
function dryCorner(region:string,lot:number){
  const p=location(lot);
  if(naturalWater(region,p.x,p.z))return false;
  const col=Math.floor(p.x/40),row=Math.floor(p.z/40),node=col+row*(cols/2+1);
  const edges=bridgeMask(region);
  if(edges[node]!&4||edges[node+1]!&8)return false;
  const shore=bankMask(region);
  for(let x=Math.round(6*samples/40);x<samples/2;x++)for(let z=Math.round(6*samples/40);z<samples/2;z++){
    const u=col*samples+(lot%2?samples-1-x:x);
    const v=row*samples+(p.facing>0?samples-1-z:z);
    const index=u+v*cols/2*samples;
    if(shore[index>>3]!&(1<<(index%8)))return false;
  }
  return true;
}

// Never re-roll a visitor lot when a nearby home changes hands. The inner
// ring is the eight neighbouring blocks. Only search a second ring if
// older deeds, streets or water have already claimed all of them.
function visitorLot(region:string,site:{x:number,z:number},used:Set<number>){
  const x0=Math.floor(site.x/40)*2,z0=Math.floor(site.z/40)*2;
  for(const radius of [2,4]){
    let best=-1,score=Infinity;
    for(let x=Math.max(0,x0-radius);x<=Math.min(cols-1,x0+1+radius);x++)
      for(let z=Math.max(0,z0-radius);z<=Math.min(rows-1,z0+1+radius);z++){
        const lot=x+z*cols;
        if(used.has(lot))continue;
        const p=location(lot);
        const d=Math.hypot(p.x-site.x,p.z-site.z);
        if(d>=score)continue;
        const surveyed=streetFront(region,lot);
        if(!surveyed&&!dryCorner(region,lot))continue;
        const cost=d+(surveyed?0:20);
        if(cost<score){score=cost;best=lot;}
      }
    if(best>=0)return best;
  }
}

export const PUBLIC_WALK=76;
export function cityParking(lot:number){
  const p=location(lot);
  return {id:"public-"+lot,kind:"parking",name:"Public parking",address:streetAddress(lot),...p,
    area:areaAt(p.x,p.z),accessible:true,lit:true,mine:false};
}
const activeSites=prepareOnce("SELECT cell FROM district_sites WHERE region_id=? ORDER BY cell");
export function districtUtilities(db:Database,region:string,capacity:number){
  const dealers=dealerSites(db,region,capacity),piers=fishingSites(db,region,capacity);
  const services=[...fuelSites(db,region,capacity),...clinicSites(db,region,capacity)];
  function named<T extends {kind:string;address:string}>(place:T,branch:number){
    place.address=serviceAddress(region,place.kind,branch)||place.address;
    return place;
  }
  const utilities=[...dealers.map(carShop).map(named),...piers.map(fishingPier).map(named),...services];
  const occupied=new Set([...dealers,...piers,...services.map(p=>p.firstLot)].flatMap(dealerBlock));
  const saved=new Map<string,number>();
  const publicSites:ReturnType<typeof cityParking>[]=[];
  for(const row of savedLots(db).all(region)){
    saved.set(String(row.place_id),Number(row.lot));
    occupied.add(Number(row.lot));
    if(String(row.place_id).startsWith("public-"))publicSites.push(cityParking(Number(row.lot)));
  }
  const lots=businessLots(region,capacity);
  let used:Set<number>|undefined;
  function reserve(place:{x:number,z:number},id?:string){
    if(!used){
      used=new Set([...occupied,...businessLand(lots)]);
      occupiedHomes(db,region,used);
    }
    const lot=visitorLot(region,place,used);
    if(lot===undefined)return;
    const p=location(lot);
    if(!id&&Math.hypot(place.x-p.x,place.z-p.z)>PUBLIC_WALK)return;
    const key=id??"public-"+lot;
    db.prepare("INSERT INTO district_parking(region_id,place_id,lot) VALUES(?,?,?)").run(region,key,lot);
    used.add(lot);
    occupied.add(lot);
    saved.set(key,lot);
    if(!id)publicSites.push(cityParking(lot));
  }
  for(const place of utilities)if(!saved.has(place.id))reserve(place,place.id);
  // A permanent six-space lot serves a walking catchment. A neighbouring
  // restaurant shares it, and a closure never strands a parked driver.
  for(const row of activeSites(db).all(region)){
    const lot=lots[Number(row.cell)];
    if(lot===undefined)continue;
    const p=location(lot);
    if(publicSites.some(q=>Math.hypot(q.x-p.x,q.z-p.z)<=PUBLIC_WALK))continue;
    reserve(p);
  }
  const sites=utilities.map(p=>{
    const lot=saved.get(p.id);
    return {...p,parkingLot:lot===undefined?undefined:location(lot)};
  });
  return {occupied,sites,publicSites};
}

const bankHomes=prepareOnce(`SELECT s.lot,p.shape FROM residential_sites s
  LEFT JOIN residential_parcels p ON p.site_id=s.site_id WHERE s.region_id=?`);
// Shared by shoreline tests and vehicle stops. Keep the same occupied
// blocks, front roads and parking approaches as district_roads.gd.
export function streetFrontages(db:Database,region:string,capacity:number){
  const {occupied,sites,publicSites}=districtUtilities(db,region,capacity);
  const fronts=new Map<number,number>();
  function add(p:{x:number,z:number,facing:number},sides=0){
    const id=Math.floor(p.x/40)+Math.floor(p.z/40)*(width/40);
    fronts.set(id,(fronts.get(id)??0)|(p.facing<0?1:2)|sides);
  }
  for(const home of bankHomes(db).all(region)){
    const lot=Number(home.lot);
    if(isCityLot(lot))continue;
    add(location(lot));
    for(const part of parcelLots(lot,home.shape??"single"))occupied.add(part);
  }
  const lots=businessLots(region,capacity);
  for(const shop of activeSites(db).all(region)){
    const lot=lots[Number(shop.cell)]!,p=location(lot);
    add(p,32|(["block","wide"].includes(shopShape(lot,occupied))?24:p.x%40<20?8:16));
  }
  for(const site of sites){
    const lot=site.parkingLot;
    if(lot)add(lot,lot.x%40<20?8:16);
    add(site,site.kind==="fuel"||site.kind==="clinic"?24:site.kind==="fishing"?16:0);
  }
  for(const site of publicSites)add(site,site.x%40<20?8:16);
  return {fronts,sites};
}

// The creation map can quote all layouts wherever one real residential
// lot remains. Count by area instead of scanning every lot per bootstrap.
// Immutable four-day cycle, one byte per frontage. No midnight rebuilds
// or large allocated sets per listing request. Live deeds stay separate.
const stockByRegion=new Map<string,{mask:Uint8Array;totals:Record<string,number>[] }>();
function market(region:string,now:number){
  let stock=stockByRegion.get(region);
  if(!stock){
    const mask=new Uint8Array(count);
    const totals=Array.from({length:4},()=>({city:0,suburb:0,country:0}));
    for(let lot=0;lot<count;lot++){
      if(!streetFront(region,lot))continue;
      const b=buildingAt(region,lot);
      if(b&&!streetModel(b[1],b[2]))continue;
      const onSale=b?1<<listingPhase(region,lot):15;
      mask[lot]=onSale;
      for(let day=0;day<4;day++)if(onSale&(1<<day))totals[day]![districts[lot]!]++;
    }
    stock={mask,totals};
    stockByRegion.set(region,stock);
  }
  const day=Math.floor(now/86400000)%4,bit=1<<day;
  return {remaining:{...stock.totals[day]!},listed:(lot:number)=>!!(stock.mask[lot]!&bit)};
}
export function availableAreas(db:Database,region:string,capacity:number){
  const {remaining,listed}=market(region,Date.now());
  const {occupied:taken}=districtUtilities(db,region,capacity);
  for(const lot of businessLand(businessLots(region,capacity)))taken.add(lot);
  occupiedHomes(db,region,taken);
  for(const lot of taken)if(listed(lot))remaining[districts[lot]!]!--;
  return (["city","suburb","country"] as const).filter(area=>remaining[area]!>0);
}

function unavailable(db:Database,region:string,now=Date.now()){
  const city=db.prepare("SELECT capacity FROM regions WHERE id=?").get(region);
  if(!city)throw new ApiError(404,"Select a region on the map.");
  const capacity=Number(city.capacity);
  const {occupied:taken}=districtUtilities(db,region,capacity);
  for(const lot of businessLand(businessLots(region,capacity)))taken.add(lot);
  occupiedHomes(db,region,taken);
  const {listed}=market(region,now);
  return {has:(lot:number)=>taken.has(lot)||!listed(lot)};
}
const districts=Array.from({length:count},(_,lot)=>{
  const p=location(lot);
  return areaAt(p.x,p.z);
});
function free(lot:number,shape:string,taken:Pick<Set<number>,"has">,area:string){
  return parcelLots(lot,shape).every(cell=>districts[cell]===area&&!taken.has(cell));
}

// The signs partition vacant ground within a single 40 m block. A sign is
// a suggested grouping, never a reservation. The parcel picker can also buy
// an individual frontage, and settlement always checks every cell again.
export function streetOffers(region:string,cx:number,cz:number,taken:ReadonlySet<number>,
  buildings:ReadonlyMap<number,string>){
  const offers:[number,string,string][]=[];
  const startX=cx*chunkSize/20,startZ=cz*chunkSize/20;
  for(let z=startZ;z<Math.min(rows,startZ+chunkSize/20);z+=2){
    for(let x=startX;x<Math.min(cols,startX+chunkSize/20);x+=2){
      const block=x+z*cols;
      const vacant=new Set<number>();
      for(const lot of dealerBlock(block)){
        if(taken.has(lot)||!streetFront(region,lot))continue;
        const building=buildings.get(lot);
        if(building)offers.push([lot,"single",building]);
        else if(building===undefined)vacant.add(lot);
      }
      if(!vacant.size)continue;
      const pattern=seed(region+"/parcels/"+block)%6;
      // Keep alleyways and addresses fixed. Offer most uninterrupted blocks
      // as complete sites and combine spare frontages before making singles.
      const priority=pattern<4?["block","wide","deep"]:pattern===4?["corner","wide","deep"]:["deep","wide"];
      for(const shape of priority)for(const lot of vacant){
        const cells=parcelLots(lot,shape);
        if(!cells.every(n=>vacant.has(n)&&districts[n]===districts[lot]))continue;
        for(const n of cells)vacant.delete(n);
        offers.push([lot,shape,"plot"]);
      }
      for(const lot of vacant)offers.push([lot,"single","plot"]);
    }
  }
  return offers;
}

export function inspectParcel(db:Database,region:string,lot:number,shape:string){
  const parcel=parcelAt(lot,shape,undefined,region);
  if(isCityLot(lot)){
    const site=cityLot(region,lot);
    const occupied=new Set(db.prepare("SELECT unit_floor FROM residential_sites WHERE region_id=? AND lot=?")
      .all(region,lot).map(row=>Number(row.unit_floor)));
    const flats=isApartment(site.model,site.area);
    const floors=flats?unitFloors(region,lot,occupied):[];
    if(occupied.has(0)||(flats?!floors.length:occupied.size>0))
      throw new ApiError(409,"This property is no longer available. Check another sale sign.");
    return {...parcel,area:site.area,sharedModel:site.model,...(flats?{availableUnits:floors}:{})};
  }
  const area=districts[lot]!;
  const flats=shape==="single"&&area==="city";
  const existing=flats?apartmentVacancies(db,region,lot).get(lot):undefined;
  if(!streetFront(region,lot)||(!existing&&!free(lot,shape,unavailable(db,region),area)))
    throw new ApiError(409,"This lot is no longer for sale. Return to the street to see current listings.");
  return {...parcel,area,address:existing?.address??streetAddress(lot,region),
    ...(flats?{availableUnits:existing?.floors??unitFloors(region,lot,new Set())}:{}),
    ...(existing?{sharedModel:existing.model}:{})};
}

export function selectUnit(parcel:ReturnType<typeof inspectParcel>,model:unknown,floor:unknown){
  if((parcel.sharedModel&&(model!==parcel.sharedModel||parcel.availableUnits&&floor===undefined))||
      (floor!==undefined&&(!isApartment(model,parcel.area)||typeof floor!=="number"||!parcel.availableUnits?.includes(floor))))
    throw new ApiError(409,"This apartment is unavailable. Check the sign for open units.");
  return typeof floor==="number"?floor:0;
}

// Send overrides only for visible named frontages. Unnamed streets keep
// the numbered rows used by all old deeds and previous clients.
export function vacancyMap(db:Database,region:string,area:string,shape:string){
  const taken=unavailable(db,region),vacant:number[]=[];
  const names=streetNames(region),frontLabels:Streets={};
  for(let lot=0;lot<count;lot++){
    if(districts[lot]!==area||!streetFront(region,lot)||!free(lot,shape,taken,area))continue;
    vacant.push(lot);
    const edge=frontEdge(lot);
    if(names[edge])frontLabels[edge]=names[edge];
  }
  // Occupied foundations stay off the vacant-land list. Only an apartment
  // search should route to a spare flat in an existing building.
  const apartments=area==="city"&&shape==="single"?[...apartmentVacancies(db,region)].map(([lot,v])=>
    ({lot,address:v.address,model:v.model,available:v.floors.length})):undefined;
  return {cols,rows,vacant,frontLabels,...(apartments?.length?{apartments}:{}),rowAddresses:Array.from({length:rows},(_,row)=>streetAddress(row*cols))};
}

export function assignAddress(db:Database,id:string,region:string,area:string,parcel?:ReturnType<typeof parcelAt>,now=Date.now(),model?:string,floor=0){
  if(parcel&&isCityLot(parcel.lot)){
    const current=inspectParcel(db,region,parcel.lot,parcel.shape);
    if(current.area!==area||current.sharedModel!==model)throw new ApiError(409,"Choose the home on this sale sign.");
    const unit=selectUnit(current,model,floor||undefined);
    db.prepare("INSERT INTO residential_sites(character_id,region_id,lot,area,site_id,address,unit_floor) VALUES(?,?,?,?,?,?,?)")
      .run(id,region,current.lot,area,randomUUID(),current.address,unit);
    return;
  }
  const taken=unavailable(db,region,now);
  const shape=parcel?.shape??"single";
  const apartment=shape==="single"&&isApartment(model,area);
  const shared=parcel&&apartment&&floor?apartmentVacancies(db,region,parcel.lot).get(parcel.lot):undefined;
  const start=seed(region+"-"+id+"-"+area)%count;
  for(let i=0;i<(parcel?1:count);i++){
    // A stride coprime to the lot count visits every lot once.
    const lot=parcel?.lot??(start+1031*i)%count;
    const joining=shared&&shared.model===model&&shared.floors.includes(floor);
    if(!streetFront(region,lot)||(!joining&&!free(lot,shape,taken,area)))continue;
    const site=randomUUID();
    // Freeze the deed at purchase. A map update never renames a saved home.
    const unit=apartment?(floor||apartmentUnit(model,area,region,lot)!.apartmentFloor):0;
    db.prepare("INSERT INTO residential_sites(character_id,region_id,lot,area,site_id,address,unit_floor) VALUES(?,?,?,?,?,?,?)")
      .run(id,region,lot,area,site,shared?.address??streetAddress(lot,region),unit);
    if(shape!=="single")db.prepare("INSERT INTO residential_parcels(site_id,shape) VALUES(?,?)").run(site,shape);
    return;
  }
  if(parcel)throw new ApiError(409,"That lot is no longer available. Choose another address.");
  throw new ApiError(409,"No more homes in this area. Try another neighbourhood.");
}

export function ensureAddresses(db:Database){
  for(const row of db.prepare(`SELECT h.character_id,h.region_id FROM player_housing h
    LEFT JOIN residential_sites s ON s.character_id=h.character_id
    WHERE h.tenure IS NOT NULL AND s.character_id IS NULL ORDER BY h.character_id`).all())
    assignAddress(db,String(row.character_id),String(row.region_id),"suburb");
}
