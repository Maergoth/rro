import {getCity} from "./city-world.js";
import {clinicSites,fuelSites,carShop,dealerSites} from "./district-lots.js";
import type {Database} from "./types.js";

type City=ReturnType<typeof getCity>;
type Point={x:number;z:number};

// The last segment is perpendicular to the open coast, not necessarily
// southbound. Use its bearing for the kiosk, pile caps and all interactions.
function shore(city:City){
  const route=city.trip.route,[bx,bz]=route.at(-1)!,[ux,uz]=route.at(-2)!;
  const dx=Math.sign(bx-ux),dz=Math.sign(bz-uz);
  const heights=city.terrain.junctionCm;
  return [0,-40,40].map((across,pier)=>{
    const x=bx+dz*across+dx*16,z=bz-dx*across+dz*16;
    const u=Math.max(0,Math.min(75,x/160)),v=Math.max(0,Math.min(56,z/160));
    const i=Math.min(74,Math.floor(u)),j=Math.min(55,Math.floor(v)),k=i+76*j;
    const blend=(a:number,b:number,t:number)=>a+(b-a)*t*t*(3-2*t);
    const line=(n:number)=>blend(heights[n]!,heights[n+1]!,u-i);
    const level=blend(line(k),line(k+76),v-j)*.01;
    return {id:"pier-"+pier,kind:"fishing",pier,x,z,dx,dz,level,address:city.pierAddresses[pier]!,
      name:["Tide & Timber · Tackle","Heron Quay","Lantern Basin"][pier]!};
  });
}

const piers=new WeakMap<City,ReturnType<typeof shore>>();
export function cityPiers(city:City){
  let places=piers.get(city);
  if(!places)piers.set(city,places=shore(city));
  return places;
}
type Pier=ReturnType<typeof shore>[number];
export function pierOffset(site:Pier,p:Point){
  return {across:(p.x-site.x)*site.dz-(p.z-site.z)*site.dx,
    along:(p.x-site.x)*site.dx+(p.z-site.z)*site.dz};
}

// Only walkers can stand over the eight metres of ocean beneath a jetty.
// Cars and the water survey continue to treat it as open water.
export function cityDeck(city:City,p:Point&{y:number}){
  return cityPiers(city).find(site=>{
    const {along,across}=pierOffset(site,p);
    return Math.abs(p.y-site.level)<.6&&Math.abs(across)<3&&along>=9&&along<32;
  });
}

export function cityFishing(city:City,p:Point&{y:number;yaw:number}){
  const face=(site:Pier)=>-Math.sin(p.yaw)*site.dx-Math.cos(p.yaw)*site.dz;
  const rail=cityDeck(city,p);
  const water=!!rail&&pierOffset(rail,p).along>=31&&face(rail)>.45;
  const store=cityPiers(city)[0]!,{across,along}=pierOffset(store,p);
  const shop=Math.abs(p.y-store.level)<.6&&Math.abs(across+4.6)<=2.1&&along>-.9&&along<1.54&&face(store)>.45;
  return {water,shop};
}

// Reservation order is shared with the offline survey. The offset to the
// counter and vehicle racks is measured from this flat site in metres.
export function cityServices(db:Database,region:string){
  const city=getCity(region);
  return [...clinicSites(db,region),...fuelSites(db,region)].map((site,i)=>({...site,...city.facilities[i]!}));
}

export function cityDealers(db:Database,region:string){
  const city=getCity(region);
  const capacity=Number(db.prepare("SELECT capacity FROM regions WHERE id=?").get(region)!.capacity);
  const shops=dealerSites(db,region,capacity).map(carShop);
  const offset=city.facilities.length-shops.length;
  return shops.map((site,i)=>({...site,...city.facilities[offset+i]!}));
}

export function atCounter(p:{x:number;y:number;z:number;yaw:number},site:{kind:string;x:number;z:number;level:number}){
  const clinic=site.kind==="clinic";
  const gap=site.z+(clinic ? .94 : 13.48)-p.z,forward=-Math.cos(p.yaw);
  if(Math.abs(site.level-p.y)>.6||gap<=0||forward<=0||gap>forward*2.6)return false;
  const half=clinic?2.8:2.7;
  return Math.abs(p.x-site.x)<=half&&Math.abs(p.x-site.x-Math.sin(p.yaw)*gap/forward)<=half;
}
