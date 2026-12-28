import {brotliDecompressSync} from "node:zlib";
import {businessLots} from "./district-lots.js";
import {weeklyListings} from "./market-sites.js";
import {shapeCityBlocks} from "./city-urban.js";
import {addressBooks,addressSurvey,marketAddresses,serviceAddresses} from "./city-addresses.generated.js";
import {cityCatalog,cityPlans,surveyRevision} from "./city-atlas.generated.js";
import {ApiError,type Database} from "./types.js";
import type {HomeLayout,furnishings} from "./home-layout.js";
import type {homeSnapshot} from "./home-snapshot.js";
import type {modelFacade} from "./exterior.js";



// These numbers are persistent region prefixes. Append new districts, never
// renumber existing ones. Legacy 20 m cells cannot alias a parcel here.
const regions=["ca-british-columbia","ca-great-lakes","fr-idf","fr-provence","gb-london","gb-northwest",
  "jp-kansai","jp-kanto","mx-central","mx-yucatan","us-gulf-coast","us-mid-atlantic","us-pacific-northwest"];
export const CITY_REVISION="district-1-"+surveyRevision;
export function isCityLot(lot:unknown):lot is number {
  return typeof lot==="number"&&Number.isSafeInteger(lot)&&lot>=100000;
}
type Point=[number,number];
type Site={id:string;x:number;z:number;width:number;depth:number;padCm:number;side?:string;variant?:number};
export type CityLot=Site & {
  lot:number;revision:string;region:string;address:string;centerX:number;centerZ:number;road:number;
  facing:1|-1;sign:Point;entrance:Point;shape:"single";area:"city"|"suburb"|"country";
  model:"studio"|"house"|"plot"|"manor";stories:number;use:string;
  streetName?:number;paved?:boolean;tower?:boolean;homePlan?:"cottage"|"terrace";hasGarage?:boolean;lateral?:boolean;setback?:number;
};
type Access={entrance:Point;driveway:Point;padCm:number;doorNormal:Point;parkingNormal:Point;path:Point[];front:string;walkM:number};
type Walk={address:string;venue:{cell:number;lot:number;park:string};access:Access};
type Itinerary=Walk&{route:Point[];unit:CityLot;estate:string;shore:string};
type City={region:string;revision:string;ordinary:CityLot[];lots:CityLot[];trip:Itinerary;walks:Walk[];
  network:{nodes:Point[];edges:[number,number,number,number,number][];names:string[];water:Point[][][]};
  venues:Walk[];pierAddresses:string[];facilities:{x:number;z:number;level:number;entrance:Point;address:string}[];
  pads:(Pick<Site,"x"|"z"|"width"|"depth"|"padCm">&{entrance:Point})[];publicSites:string[];
  terrain:{junctionCm:number[];datumCm:number;peakGradePercent:number};
  belt:{lots:CityLot[];waterBeyondM:number;outlets:{side:string;start:number;end:number}[]}};
type CatalogueHome={layout:HomeLayout;snapshot:ReturnType<typeof homeSnapshot>;stories:number;
  furniture:typeof furnishings;exterior:NonNullable<ReturnType<typeof modelFacade>>};
const unpack=(data:string)=>JSON.parse(brotliDecompressSync(Buffer.from(data,"base64")).toString());
export const cityHouses:{studio:CatalogueHome;cottage:CatalogueHome;terrace:CatalogueHome;manors:CatalogueHome[]}=unpack(cityCatalog);
export function cityHome(site:CityLot){
  if(site.model==="plot")return;
  return site.model==="manor"?cityHouses.manors[site.variant!]:cityHouses[site.homePlan??"studio"];
}

const loaded=new Map<string,City>();
const sites=new Map<number,CityLot>();
const households=new WeakMap<City,Uint16Array>();
// One atlas is shared by all connections to this world. Capture only the
// original occupied walk-ups, before the first launch with varied stock.
// They retain their public staircase, three unit numbers and old door frame
// even if a different household later buys one of the remaining units.
const originalWalkups=new Set<number>();
const priorHomes=new Set<number>();
export function retainApartmentSites(db:Database){
  // Freeze exclusions once. Buying or selling a flat later cannot change
  // neighbouring buildings or reclassify its own doors on a restart.
  db.prepare(`INSERT OR IGNORE INTO application_meta(key,value)
    SELECT 'pre_infill_homes_v1',json_group_array(DISTINCT lot)
    FROM residential_sites WHERE lot>=100000 AND unit_floor=0`).run();
  const houses=db.prepare("SELECT value FROM application_meta WHERE key='pre_infill_homes_v1'").get()!;
  for(const lot of JSON.parse(String(houses.value)) as number[]){
    if(priorHomes.has(lot))continue;
    priorHomes.add(lot);
    const region=regions[Math.floor(lot/100000)-1];
    if(region)loaded.delete(region);
  }
  db.prepare(`INSERT OR IGNORE INTO application_meta(key,value)
    SELECT 'surveyed_walkups_v1',json_group_array(DISTINCT lot)
    FROM residential_sites WHERE lot>=100000 AND unit_floor>0`).run();
  const row=db.prepare("SELECT value FROM application_meta WHERE key='surveyed_walkups_v1'").get()!;
  for(const lot of JSON.parse(String(row.value)) as number[]){
    if(originalWalkups.has(lot))continue;
    originalWalkups.add(lot);
    const region=regions[Math.floor(lot/100000)-1];
    if(region)loaded.delete(region);
  }
}

// Interpolate the number of homes on neighbouring streets. A shopfront
// or a flat should never flip an entire district to a different land rate.
// Count the survey's permanent housing stock, independent of who is online.
export function localLandFactor(site:CityLot){
  const region=getCity(site.region);
  let stock=households.get(region);
  if(!stock){
    stock=new Uint16Array(75*56);
    for(const p of region.ordinary){
      const block=Math.floor(p.x/160)+75*Math.floor(p.z/160);
      stock[block]=stock[block]!+(p.model==="studio"?p.stories-1:p.model==="house"?1:0);
    }
    households.set(region,stock);
  }
  const x=(site.x+site.width/2)/160-.5,z=(site.z+site.depth/2)/160-.5;
  let count=0;
  // The triangular weights sum to 16, including unbuilt land at the edge.
  for(let j=Math.floor(z)-1;j<=Math.floor(z)+2;j++)
    for(let i=Math.floor(x)-1;i<=Math.floor(x)+2;i++)
      if(i>=0&&j>=0&&i<75&&j<56)count+=stock[i+j*75]!*(2-Math.abs(i-x))*(2-Math.abs(j-z));
  return .75+.65*Math.sqrt(Math.min(1,count/(16*60)));
}
// A market card may show sites from every region at once. Read the small
// precomputed index without decoding any street geometry for that request.
export function businessAddress(region:string,cell:number):string{
  return marketAddresses[region]?.[cell]??"";
}
export function serviceAddress(region:string,kind:string,branch:number):string{
  return serviceAddresses[region]?.[kind]?.[branch]??"";
}
type AddressBook={names:string[];labels:number[];numbers:number[];streets:number[];facilities:string[];piers:string[]};
export function getCity(region:string):City {
  const current=loaded.get(region);
  if(current)return current;
  const prefix=(regions.indexOf(region)+1)*100000;
  const source=cityPlans[region];
  if(!prefix||!source)throw new ApiError(404,"Choose a surveyed region.");
  const {ordinary:parcels,trip,...data}=unpack(source);
  const revision=CITY_REVISION;
  if(addressSurvey!==surveyRevision)throw new Error("Rebuild city street addresses for this survey.");
  const book:AddressBook=unpack(addressBooks[region]!);
  const address=(i:number)=>book.numbers[i]+" "+book.names[book.streets[i]!];
  const network:City["network"]=data.network;
  network.names=book.names;
  network.edges.forEach((edge,i)=>edge[4]=book.labels[i]!);
  for(const walk of [...data.venues,...data.walks,trip])walk.address=businessAddress(region,walk.venue.cell);
  data.facilities.forEach((facility:City["facilities"][number],i:number)=>facility.address=book.facilities[i]!);
  data.pierAddresses=book.piers;
  shapeCityBlocks(region,network,parcels,data.venues,i=>priorHomes.has(prefix+i)||originalWalkups.has(prefix+i));
  const ordinary:CityLot[]=parcels.map((p:Pick<CityLot,keyof Site|"facing"|"model"|"road"|"entrance"|"homePlan"|"stories"|"hasGarage"|"lateral"|"setback"|"tower"|"paved">&{streetName:number},i:number)=>{
    if(originalWalkups.has(prefix+i)){
      p.model="studio";
      p.stories=Math.max(p.stories??0,4);
      p.setback=4.5;
      delete p.homePlan;
      delete p.hasGarage;
    }
    const {x,width,z,depth,road,facing,model}=p;
    // Every plan faces local +Z or -Z. On a north/south street rotate
    // the entire frontage, including the sign and path, by a quarter turn.
    const edge=p.lateral?(facing<0?x:x+width):(facing<0?z:z+depth);
    const anchor=p.setback!=null?edge-facing*p.setback:road-facing*(model==="studio"?17:21);
    const centerX=p.lateral?anchor:x+width*.5;
    const centerZ=model==="plot"||p.lateral?z+depth*.5:anchor;
    const across=p.lateral?-centerZ:centerX;
    const inward=(across%40+40)%40<20?1:-1;
    const board=across-(model==="studio"?facing:inward)*4.2;
    const front=edge-facing*(p.tower ? .23 :1.3);
    const sign:Point=p.lateral?[front,-board]:[board,front];
    return {...p,revision,region,lot:prefix+i,centerX,centerZ,streetName:book.streets[i]!,address:address(i),
      stories:p.stories??(model==="studio"?4:model==="plot"?0:1),sign,
      shape:"single",area:p.paved||model==="studio"?"city":width>=55?"country":"suburb",
      use:model==="plot"?"vacant":"residential"};
  });
  function large(p:Site&{entrance:Point;use:string},i:number):CityLot {
    const [ex,ez]=p.entrance,cx=p.x+p.width*.5,cz=p.z+p.depth*.5;
    const lateral=p.side==="east"||p.side==="west";
    const facing=ez>cz?1:-1;
    const manor=p.use==="manor";
    const road=lateral?ex:ez;
    const sign:Point=lateral?[ex+Math.sign(cx-ex)*10.6,ez+6]:[ex+6,ez-facing*10.6];
    const index=parcels.length+(p.side?data.lots.length:0)+i;
    return {...p,lot:prefix+(p.side?90000:85000)+i,revision,region,streetName:book.streets[index]!,address:address(index),
      area:p.side?"country":"suburb",shape:"single",model:manor?"manor":"plot",stories:manor?2:0,
      centerX:cx,centerZ:cz+(manor?1.5*facing:0),facing,road,sign};
  }
  const lots:CityLot[]=data.lots.map(large);
  const belt:City["belt"]={...data.belt,lots:data.belt.lots.map(large)};
  const unit=ordinary.find(p=>p.id===trip.unit);
  if(!unit)throw new Error("Missing arrival address in "+region);
  const city:City={...data,revision,ordinary,lots,belt,trip:{...trip,unit}};
  for(const lot of [...ordinary,...lots,...belt.lots])sites.set(lot.lot,lot);
  loaded.set(region,city);
  return city;
}
export function cityLot(region:string,lot:number):CityLot {
  getCity(region);
  const p=sites.get(lot);
  if(!p||p.region!==region)throw new ApiError(404,"That address is not in this region.");
  return p;
}
// Restaurants keep the market cell even as owners and concepts change.
// Reserve each address before any land is sold, including vacant listings.
export function businessWalk(region:string,cell:number,lot:number):Walk{
  const walk=getCity(region).venues[cell];
  if(!walk||walk.venue.lot!==lot)throw new ApiError(404,"That business site is outside the survey.");
  return walk;
}
export function cityBusinesses(db:Database,region:string,now=Date.now()){
  const capacity=Number(db.prepare("SELECT capacity FROM regions WHERE id=?").get(region)?.capacity);
  const lots=businessLots(region,capacity);
  const rows=db.prepare(`SELECT d.cell,d.restaurant_id,r.name,r.build_width,r.build_height,c.revision AS planRevision FROM district_sites d JOIN restaurants r ON r.id=d.restaurant_id LEFT JOIN commercial_sites c ON c.restaurant_id=r.id
    WHERE d.region_id=? ORDER BY d.cell`).all(region);
  const occupied=new Set(rows.map(r=>Number(r.cell)));
  const walks=rows.map(r=>{
    const cell=Number(r.cell);
    return {...businessWalk(region,cell,lots[cell]!),restaurantId:String(r.restaurant_id),name:String(r.name),built:!!r.build_width&&!!r.build_height,...(r.planRevision?{planRevision:String(r.planRevision)}:{})};
  });
  const commercial=Array.from(weeklyListings(region,capacity,occupied,now).listed,cell=>{
    const lot=lots[cell]!,walk=businessWalk(region,cell,lot);
    const address=walk.address;
    const [x,z]=walk.access.path.at(-1)!;
    // Stand beside the path, outside the future front wall. Buying a
    // furnished venue must not place the customer inside its new shell.
    const sign:Point=[x+3,z];
    return {id:region+"/commercial/"+cell,lot,cell,sign,address,
      model:"restaurant",stories:0,title:"Restaurant site",revision:CITY_REVISION};
  });
  return {walks,commercial};
}
export function cityRestaurant(db:Database,region:string,restaurantId?:string){
  const {trip}=getCity(region);
  const walks=cityBusinesses(db,region).walks.filter(w=>w.built);
  const found=restaurantId?walks.find(w=>w.restaurantId===restaurantId):walks.find(w=>w.venue.cell===trip.venue.cell)??walks[0];
  if(!found)throw new ApiError(404,"That restaurant is no longer at this address.");
  return {...trip,...found};
}

export function cityRestaurants(db:Database,region:string){
  return cityBusinesses(db,region).walks;
}
