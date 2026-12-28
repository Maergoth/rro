import {readFileSync} from "node:fs";
import {neighborhood,radiusKm,widthKm,heightKm,type RegionTerms} from "./market-sites.js";
import type {RoadNetwork} from "./city-road-groups.js";

type Parcel={id:string;x:number;z:number;width:number;depth:number;model:string;
  stories?:number;setback?:number;lateral?:boolean;paved?:boolean;tower?:boolean;
  hasGarage?:boolean;homePlan?:string};
type Venue={venue:{cell:number};access:{entrance:readonly [number,number]}};

const world=JSON.parse(readFileSync("packages/game-data/core/world.json","utf8")) as {regions:RegionTerms[]}[];
const markets=new Map(world.flatMap(c=>c.regions).map(r=>[r.id,r]));
// The traffic catchments use 128 m squares too. These are density samples,
// not street boundaries. Interpolate across them on either side of a road.
const step=128,cols=Math.ceil(widthKm*1000/step)+1,rows=Math.ceil(heightKm*1000/step)+1;
const clip=(n:number)=>Math.max(0,Math.min(1,n));
const heights:Record<string,number>={
  "jp-kanto":20,"jp-kansai":17,"ca-great-lakes":18,"ca-british-columbia":18,
  "gb-london":16,"gb-northwest":12,"mx-central":18,"mx-yucatan":10,
  "us-mid-atlantic":14,"us-gulf-coast":12,"us-pacific-northwest":14,"fr-idf":12,"fr-provence":10
};

function variation(id:string){
  let h=2166136261;
  for(let i=0;i<id.length;i++)h=Math.imul(h^id.charCodeAt(i),16777619);
  h=Math.imul(h^(h>>>16),0x7feb352d);
  return ((h^(h>>>15))>>>0)/4294967296;
}

/** Define the permanent housing stock from surveyed pads. Keep existing
 * homes, vacant land, addresses and every public approach in place. */
export function shapeCityBlocks(region:string,network:RoadNetwork,parcels:Parcel[],venues:readonly Venue[],
  retained:(index:number)=>boolean=()=>false){
  const terms=markets.get(region);
  if(!terms||!venues.length)return;
  const households=new Uint16Array(cols*rows);
  const roads=new Float32Array(cols*rows);
  const heat=new Float32Array(cols*rows);
  function add(field:Uint16Array|Float32Array,x:number,z:number,weight:number){
    const col=Math.floor(x/step),row=Math.floor(z/step);
    if(col<0||row<0||col>=cols-1||row>=rows-1)return;
    const i=row*cols+col;
    field[i]=field[i]!+weight;
    field[i+1]=field[i+1]!+weight;
    field[i+cols]=field[i+cols]!+weight;
    field[i+cols+1]=field[i+cols+1]!+weight;
  }
  // Use the same stock weights as passing traffic. A lease, a player's
  // renovation or one of these new floors must never reshape the next block.
  for(const p of parcels)if(p.model!=="plot")add(households,p.x,p.z,p.model==="studio"?3:1);
  for(const [a,b,rank,bridge] of network.edges){
    if(bridge)continue;
    const [x,z]=network.nodes[a]!,[u,v]=network.nodes[b]!;
    const length=Math.hypot(u-x,v-z);
    const count=Math.ceil(length/step);
    for(let i=0;i<count;i++){
      const f=(i+.5)/count;
      add(roads,x+f*(u-x),z+f*(v-z),length/count*Math.min(3,rank));
    }
  }
  // Use the same permanent market demand and distance falloff as the
  // restaurant simulation, anchored to each cell's actual surveyed door.
  // Temporary promotions, opening hours and competitors do not change homes.
  const sites=venues.map(({venue,access})=>({
    x:access.entrance[0],z:access.entrance[1],demand:neighborhood(terms,venue.cell).demand
  }));
  const reach=(1000*radiusKm)**2;
  // A compact regional centre need not be as populous as Tokyo. Keep
  // an absolute minimum of 56 homes per catchment even in smaller towns.
  const core=Math.max(.7,Math.min(1,parcels.length/62000));
  for(let row=0;row<rows;row++)for(let col=0;col<cols;col++){
    const i=row*cols+col;
    if(!households[i])continue;
    let weighted=0,total=0,local=0;
    for(const site of sites){
      const d2=(site.x-col*step)**2+(site.z-row*step)**2;
      if(d2>reach*4)continue;
      const w=Math.exp(-2*d2/reach);
      weighted+=site.demand*w;
      total+=w;
      local=Math.max(local,site.demand*.01*Math.exp(-d2/(2*320**2)));
    }
    const market=total?clip((weighted/total-45)/50)*clip(total):0;
    // Regional demand gives a district its baseline. The stronger local
    // concentration falls off within a few blocks of a retail corridor.
    heat[i]=.28*market+.33*local+.30*clip(households[i]!/(120*core))+.09*clip(roads[i]!/1300);
  }
  const ceiling=heights[region]??12;
  const streetwall=region==="jp-kanto"||region==="jp-kansai";
  for(const [index,lot] of parcels.entries()){
    if(lot.model==="plot"||lot.width>20||lot.depth>22)continue;
    const u=(lot.x+lot.width/2)/step,v=(lot.z+lot.depth/2)/step;
    const x=Math.floor(u),z=Math.floor(v),i=z*cols+x;
    const tx=u-x,tz=v-z;
    const sample=(f:Float32Array|Uint16Array)=>
      (1-tz)*((1-tx)*f[i]!+tx*f[i+1]!)+tz*((1-tx)*f[i+cols]!+tx*f[i+cols+1]!);
    const strength=sample(heat),homes=sample(households);
    if(strength<.54||homes<80*core)continue;
    lot.paved=true;
    // A 4.5 m pivot places the stair's leading edge 0.77 m inside the
    // deed. Its 9 m deep building and entry fit on either street axis.
    if(lot.width<12||lot.depth<12)continue;
    if(lot.model==="house"){
      const fill=clip((strength-.58)/.26);
      // Consecutive narrow plots near the strongest retail streets form
      // a continuous street wall, tapering to mixed houses further out.
      const frontage=lot.lateral?lot.depth:lot.width;
      const attached=streetwall&&frontage<=14?clip((strength-.68)/.12):0;
      const chance=.74*fill*(1-attached)+attached;
      if(lot.hasGarage||homes<96*core||variation(lot.id+"/infill")>=chance||retained(index))continue;
      lot.model="studio";
      lot.stories=3+Math.round(4*clip(variation(lot.id+"/levels")+.3*fill-.2));
      lot.setback=4.5;
      lot.tower=true;
      delete lot.homePlan;
      delete lot.hasGarage;
      continue;
    }
    if(lot.model!=="studio"||lot.setback!==4.5)continue;
    const high=clip((strength-.54)/.32);
    if(variation(lot.id+"/rise")>=high)continue;
    lot.tower=true;
    lot.stories=Math.max(lot.stories??0,6+Math.round((ceiling-6)*clip(
      .45*high+variation(lot.id+"/floors")-.30)));
  }
}
