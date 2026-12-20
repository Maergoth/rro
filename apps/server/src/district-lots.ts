import {randomUUID} from "node:crypto";
import {addressPoint} from "./market-sites.js";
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
export function streetAddress(lot:number) {
  const {x,z,facing}=location(lot);
  const street=(z+facing*10)/40;
  return `${101+2*Math.floor(x/20)+Number(facing>0)} ${streets[street%streets.length]} ${["Street","Avenue","Road"][Math.floor(street/streets.length)]}`;
}
export function areaAt(x:number,z:number) {
  const distance=Math.hypot(x/width-.5,z/depth-.5);
  return distance<.21?"city":distance<.42?"suburb":"country";
}
export function seed(key:string) {
  let value=2166136261;
  for(let i=0;i<key.length;i++)value=Math.imul(value^key.charCodeAt(i),16777619);
  return (value^(value>>>16))>>>0;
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
    lots.push(best);used.add(best);
  }
  reserved.set(region,lots);
  return lots;
}

// A single open-air dealership occupies a whole block. Allocate once, including
// in existing saves, without shifting any business slot or residential address.
export function dealerLots(db:Database,region:string,capacity:number){
  const block=(n:number)=>[n,n+1,n+cols,n+cols+1];
  const saved=db.prepare("SELECT first_lot FROM district_dealers WHERE region_id=?").get(region);
  if(saved)return block(Number(saved.first_lot));
  const taken=new Set(businessLots(region,capacity));
  for(const row of db.prepare("SELECT lot FROM residential_sites WHERE region_id=?").all(region))taken.add(Number(row.lot));
  const angle=seed("dealer/"+region)/0x100000000*2*Math.PI;
  const targetX=cols*(.5+.13*Math.cos(angle)),targetZ=rows*(.5+.13*Math.sin(angle));
  let best=-1,score=Infinity;
  for(let z=2;z<rows-2;z+=2)for(let x=2;x<cols-2;x+=2){
    const distance=(x+1-targetX)**2+(z+1-targetZ)**2;
    if(distance>=score||block(x+z*cols).some(n=>taken.has(n)))continue;
    best=x+z*cols;
    score=distance;
  }
  if(best<0)return [];
  db.prepare("INSERT INTO district_dealers(region_id,first_lot) VALUES(?,?)").run(region,best);
  return block(best);
}

export function carShop(first:number){
  const p=location(first);
  return {id:"car-shop",kind:"dealer",name:"Car shop",x:p.x+10,z:p.z,facing:-1,
    area:areaAt(p.x+10,p.z),accessible:true,lit:true,mine:false,style:0,stories:1};
}

// The creation map can quote all six layouts wherever one real residential
// lot remains. Count by area instead of scanning every lot per bootstrap.
const lotsByArea={city:0,suburb:0,country:0};
for(let lot=0;lot<count;lot++){
  const p=location(lot);
  lotsByArea[areaAt(p.x,p.z)]++;
}
export function availableAreas(db:Database,region:string,capacity:number){
  const remaining={...lotsByArea};
  for(const lot of [...businessLots(region,capacity),...dealerLots(db,region,capacity)]){
    const p=location(lot);
    remaining[areaAt(p.x,p.z)]--;
  }
  for(const row of db.prepare("SELECT area,count(*) AS occupied FROM residential_sites WHERE region_id=? GROUP BY area").all(region))
    remaining[row.area as keyof typeof remaining]-=Number(row.occupied);
  return (Object.keys(remaining) as (keyof typeof remaining)[]).filter(area=>remaining[area]>0);
}

export function assignAddress(db:Database,id:string,region:string,area:string){
  const capacity=Number(db.prepare("SELECT capacity FROM regions WHERE id=?").get(region)!.capacity);
  const taken=new Set(businessLots(region,capacity));
  for(const lot of dealerLots(db,region,capacity))taken.add(lot);
  for(const row of db.prepare("SELECT lot FROM residential_sites WHERE region_id=?").all(region))taken.add(Number(row.lot));
  const start=seed(region+"-"+id+"-"+area)%count;
  for(let i=0;i<count;i++){
    // A stride coprime to the lot count visits every lot once.
    const lot=(start+1031*i)%count,{x,z}=location(lot);
    if(taken.has(lot)||areaAt(x,z)!==area)continue;
    db.prepare("INSERT INTO residential_sites(character_id,region_id,lot,area,site_id) VALUES(?,?,?,?,?)")
      .run(id,region,lot,area,randomUUID());
    return;
  }
  throw new ApiError(409,"No more homes in this area. Try another neighbourhood.");
}

export function ensureAddresses(db:Database){
  for(const row of db.prepare(`SELECT h.character_id,h.region_id FROM player_housing h
    LEFT JOIN residential_sites s ON s.character_id=h.character_id
    WHERE h.tenure IS NOT NULL AND s.character_id IS NULL ORDER BY h.character_id`).all())
    assignAddress(db,String(row.character_id),String(row.region_id),"suburb");
}
