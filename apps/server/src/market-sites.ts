import {midnight,worldDate} from "./calendar.js";
import {MARKET_STREETS} from "./market-streets.js";

// These are the same real-world anchors as WorldGlobe.HUBS. Map coordinates
// increase right and down. Distance and customer influence use kilometres.
const hubs:Record<string,[number,number]>={
  "us-mid-atlantic":[-76.61,39.29],"us-pacific-northwest":[-122.68,45.52],
  "us-gulf-coast":[-90.07,29.95],"ca-great-lakes":[-79.38,43.65],
  "ca-british-columbia":[-123.12,49.28],"mx-central":[-99.13,19.43],
  "mx-yucatan":[-86.85,21.16],"gb-london":[-0.13,51.51],
  "gb-northwest":[-2.24,53.48],"fr-idf":[2.35,48.86],
  "fr-provence":[5.37,43.30],"jp-kanto":[139.69,35.69],"jp-kansai":[135.5,34.69],
};
export const widthKm=12,heightKm=9,radiusKm=2.5;
export function marketHub(region:string) {
  const [lon,lat]=hubs[region]??[0,0];
  return {lon,lat};
}

// Stable per address, even when capacity changes. Additional addresses beyond
// the authored street list cluster near a known street instead of moving it.
function hash(key:string) {
  let value=2166136261;
  for(let i=0;i<key.length;i++)value=Math.imul(value^key.charCodeAt(i),16777619);
  value=Math.imul(value^(value>>>16),0x7feb352d);
  return ((value^(value>>>15))>>>0)/4294967296;
}
export function addressPoint(region:string,cell:number) {
  const streets=MARKET_STREETS[region];
  const street=streets?.[cell];
  if(street) {
    const [x,y,lon,lat]=street;
    return {cell,x,y,lon,lat};
  }
  const key=region+"/"+cell;
  const nearby=streets?.length?streets[cell%streets.length]:undefined;
  const x=Math.max(.01,Math.min(.99,(nearby?.[0]??(.05+.1*(cell%10)))+(hash(key+"x")-.5)*.018));
  const y=Math.max(.01,Math.min(.99,(nearby?.[1]??(.08+.14*(Math.floor(cell/10)%7)))+(hash(key+"y")-.5)*.024));
  const center=marketHub(region);
  return {cell,x,y,lon:center.lon+(x-.5)*widthKm/(111.32*Math.cos(center.lat*Math.PI/180)),
    lat:center.lat+(.5-y)*heightKm/111.32};
}

type Point={x:number,y:number};
export function distanceSquared(a:Point,b:Point) {
  return ((a.x-b.x)*widthKm)**2+((a.y-b.y)*heightKm)**2;
}

export function weeklyListings(region:string,capacity:number,occupied:Set<number>,now=Date.now()) {
  const day=worldDate(now).ordinal;
  const monday=day-((day+3)%7);
  const available=[];
  for(let cell=0;cell<capacity;cell++)if(!occupied.has(cell))
    available.push({cell,order:hash(region+"/"+monday+"/"+cell)});
  available.sort((a,b)=>a.order-b.order||a.cell-b.cell);
  const listed=new Set(available.slice(0,Math.ceil(capacity/5)).map(entry=>entry.cell));
  return {listed,refreshAt:midnight(monday+7)};
}

export type RegionTerms={id:string,demand:number,costIndex:number,resources:Record<string,number>};

// Sample continuous local gradients at each site. One bustling mixed-use
// center and a quieter commercial corridor overlap. Each resource has its
// own area of supply. Geography never changes when a listing rotates.
export function neighborhood(region:RegionTerms,cell:number) {
  const point=addressPoint(region.id,cell);
  const score=(value:number)=>Math.min(100,Math.max(0,Math.round(value)));
  const field=(key:string,scale:number)=>{
    const center={x:.18+.64*hash(region.id+key+"x"),y:.18+.64*hash(region.id+key+"y")};
    return Math.exp(-distanceSquared(point,center)/(2*scale**2));
  };
  const traffic=.65*field("main",2.5)+.35*field("retail",2.2);
  const demand=score(region.demand+32*(traffic-.4));
  const costIndex=score(region.costIndex+20*(traffic-.4)+10*(field("cost",3)-.45));
  const resources:Record<string,number>={};
  for(const [key,base] of Object.entries(region.resources))
    resources[key]=score(base+25*(field("supply/"+key,2.9)-.42));
  return {...point,demand,costIndex,resources};
}

// Rate the street itself, independent of temporary events, nearby openings
// and who is shopping. The featured parcel is an existing signed quote.
export function lotProfile(region:RegionTerms,cell:number){
  const area=neighborhood(region,cell);
  const key=region.id+"/"+cell+"/";
  const access=Object.values(area.resources);
  const supplies=access.length?access.reduce((sum,v)=>sum+v,0)/access.length:50;
  const lotScore=Math.max(1,Math.min(100,Math.round(.55*area.demand+.25*supplies+
    .20*(100-area.costIndex)+26*(hash(key+"frontage")-.5))));
  // City, suburban and rural plots each have vacant, shell and furnished
  // quotes. Higher traffic makes urban offers more common, never mandatory.
  const urban=area.demand+70*(hash(key+"town")-.5);
  const district=urban>93?0:urban>67?1:2;
  return {lotScore,featuredPlot:district*3+Math.floor(3*hash(key+"structure"))};
}

export type Influence=Point & {cell:number,rating:number};
export function pressure(place:Point&{cell:number},rivals:Influence[]) {
  let overlap=0;
  for(const rival of rivals) {
    if(place.cell===rival.cell)continue;
    const d2=distanceSquared(place,rival);
    overlap+=Math.max(.25,rival.rating/4)*Math.exp(-2*d2/(radiusKm**2));
  }
  return Math.round(1000*overlap/(2+overlap))/10;
}

// This changes relative capture, never the number of people in the pool.
export function localDraw(location:{demand:number,competition:number}) {
  return Math.max(.01,location.demand/100)*(1-location.competition/100);
}
