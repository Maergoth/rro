import {randomUUID} from "node:crypto";
import {inflateSync} from "node:zlib";
import {addressPoint} from "./market-sites.js";
import {coastlines,frontages,roadEdges,roadNames,samples,waterways} from "./district-water.js";
import {ApiError,type Database} from "./types.js";

// One lot per 20 m square. Roads straddle alternate seams. The 12 x 9 km
// market map fits into a shorter drive without changing its axes or addresses.
export const width=3000,depth=2240,chunkSize=160;
const cols=width/20,rows=depth/20,count=cols*rows;
export function location(lot:number) {
  const x=10+20*(lot%cols),z=10+20*Math.floor(lot/cols);
  return {x,z,facing:z%40===10?-1:1};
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
export function streetAddress(lot:number,region?:string) {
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
export function parcelAt(lot:number,shape:unknown,address?:unknown){
  const size=parcelSize(shape);
  if(!Number.isInteger(lot)||lot<0||lot>=count)throw new ApiError(400,"Choose a valid street address.");
  return {...size,lot,address:typeof address==="string"?address:streetAddress(lot)};
}
export function requestedParcel(raw:unknown){
  if(raw===undefined)return undefined;
  if(!raw||typeof raw!=="object"||Array.isArray(raw))throw new ApiError(400,"Choose a vacant lot on the map.");
  const {lot,shape}=raw as Record<string,unknown>;
  if(typeof lot!=="number")throw new ApiError(400,"Choose a valid street address.");
  return parcelAt(lot,shape);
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
    LEFT JOIN residential_parcels p ON p.site_id=s.site_id WHERE s.region_id=?`).all(region)){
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
export function residentialFeatures(model:unknown,area:unknown,region:string,lot:number){
  const apartment=area==="city"&&(model==="studio"||model==="loft");
  return {hasGarage:!apartment&&model!=="plot"&&model!=="loft",
    ...(apartment?{apartmentStories:buildingAt(region,lot)?.[2]??3}:{})};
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
export function dealerSites(db:Database,region:string,capacity:number){
  const sites=db.prepare("SELECT first_lot FROM district_dealers WHERE region_id=? ORDER BY branch")
    .all(region).map(row=>Number(row.first_lot));
  if(sites.length===5)return sites;
  const taken=new Set([...businessLots(region,capacity),...sites.flatMap(dealerBlock)]);
  occupiedHomes(db,region,taken);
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

// Check only on recovery. The water atlas includes the river under a
// bridge, so exclude its road deck and shoulders just as the client does.
const bridges=new Map<string,Buffer>();
export function openWater(region:string,x:number,z:number){
  if(!coastlines[region]||!roadEdges[region]||!Number.isFinite(x)||!Number.isFinite(z)||
      x< -16||z< -16||x>width+16||z>depth+16)return false;
  // Keep the entire perimeter road and pavement dry. Beyond that a driver
  // can submerge a full vehicle before leaving the streamed band.
  const outside=Math.max(-x,-z,x-width,z-depth);
  if(outside>0)return outside>6.36;
  const scale=samples/40;
  const sample=(n:number,size:number)=>Math.max(0,Math.min(size*scale-1,Math.floor(n*scale)));
  const i=sample(x,width)+sample(z,depth)*width*scale;
  if(!(bankMask(region)[i>>3]!&(1<<(i%8))))return false;
  let edges=bridges.get(region);
  if(!edges){
    edges=inflateSync(Buffer.from(roadEdges[region]!,"base64"));
    bridges.set(region,edges);
  }
  const col=Math.max(0,Math.min(width/40-1,Math.floor(x/40)));
  const row=Math.max(0,Math.min(depth/40-1,Math.floor(z/40)));
  const stride=width/40+1,node=col+stride*row,u=x-col*40,v=z-row*40;
  const top=edges[node]!,right=edges[node+1]!,bottom=edges[node+stride]!;
  const r=6.35; // Allow for rounding of the first wet position at 6.36 m.
  return !((top&1&&v<=r)||(top&2&&u<=r)||(right&2&&40-u<=r)||(bottom&1&&40-v<=r)||
    (top&4&&Math.abs(u-v)<=r*Math.SQRT2)||(right&8&&Math.abs(u+v-40)<=r*Math.SQRT2));
}

export function nearShore(region:string,x:number,z:number){
  if(!coastlines[region]||x<0||z<0||x>=width||z>=depth)return false;
  const mask=bankMask(region);
  const scale=samples/40,w=width*scale;
  const u=Math.floor(x*scale),v=Math.floor(z*scale);
  for(let i=Math.max(0,u-1);i<=Math.min(w-1,u+1);i++){
    for(let j=Math.max(0,v-1);j<=Math.min(depth*scale-1,v+1);j++){
      const n=i+j*w;
      if(i===u&&j===v||!(mask[n>>3]!&(1<<(n%8))))continue;
      const dx=Math.max(0,Math.abs(x*scale-i-.5)-.5),dz=Math.max(0,Math.abs(z*scale-j-.5)-.5);
      if(dx*dx+dz*dz<=(1.95*scale)**2)return true;
    }
  }
  return false;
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
  occupiedHomes(db,region,taken);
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
    occupiedHomes(db,region,used);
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
      address:streetAddress(firstLot),x:p.x+10,z:p.z,facing:-1,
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
  const services=[...fuelSites(db,region,capacity),...clinicSites(db,region,capacity)];
  const taken=new Set([...businessLand(businessLots(region,capacity)),...dealerLots(db,region,capacity),...fishingSites(db,region,capacity).flatMap(dealerBlock),...services.flatMap(p=>dealerBlock(p.firstLot))]);
  occupiedHomes(db,region,taken);
  for(const lot of taken)if(listed(lot))remaining[districts[lot]!]!--;
  return (["city","suburb","country"] as const).filter(area=>remaining[area]!>0);
}

function unavailable(db:Database,region:string,now=Date.now()){
  const city=db.prepare("SELECT capacity FROM regions WHERE id=?").get(region);
  if(!city)throw new ApiError(404,"Select a region on the map.");
  const capacity=Number(city.capacity);
  const taken=new Set(businessLand(businessLots(region,capacity)));
  for(const lot of dealerLots(db,region,capacity))taken.add(lot);
  for(const lot of fishingSites(db,region,capacity))for(const n of dealerBlock(lot))taken.add(n);
  for(const site of [...fuelSites(db,region,capacity),...clinicSites(db,region,capacity)])for(const n of dealerBlock(site.firstLot))taken.add(n);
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
      const priority=pattern<2?["wide","deep"]:pattern===2?["deep","wide"]:
        pattern===3?["corner","wide","deep"]:pattern===4?["block","wide","deep"]:[];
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
  const parcel=parcelAt(lot,shape);
  const area=districts[lot]!;
  if(!streetFront(region,lot)||!free(lot,shape,unavailable(db,region),area))
    throw new ApiError(409,"This lot is no longer for sale. Return to the street to see current listings.");
  return {...parcel,area,address:streetAddress(lot,region)};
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
  return {cols,rows,vacant,frontLabels,rowAddresses:Array.from({length:rows},(_,row)=>streetAddress(row*cols))};
}

export function assignAddress(db:Database,id:string,region:string,area:string,parcel?:ReturnType<typeof parcelAt>,now=Date.now()){
  const taken=unavailable(db,region,now);
  const shape=parcel?.shape??"single";
  const start=seed(region+"-"+id+"-"+area)%count;
  for(let i=0;i<(parcel?1:count);i++){
    // A stride coprime to the lot count visits every lot once.
    const lot=parcel?.lot??(start+1031*i)%count;
    if(!streetFront(region,lot)||!free(lot,shape,taken,area))continue;
    const site=randomUUID();
    // Freeze the deed at purchase. A map update never renames a saved home.
    db.prepare("INSERT INTO residential_sites(character_id,region_id,lot,area,site_id,address) VALUES(?,?,?,?,?,?)")
      .run(id,region,lot,area,site,streetAddress(lot,region));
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
