import {businessLots,seed} from "./district-lots.js";
import {businessWalk,getCity} from "./city-world.js";
import {blocksFrontage,cityCarGround,occupiedCurbs,streetParking} from "./city-ground.js";
import {cityDrivers} from "./city-presence.js";
import {ensureCityPresence,nearbyCars} from "./city-presence-store.js";
import {prepareOnce} from "./statements.js";
import {publicBay} from "./street-parking.js";
import {overlaps,vehicleAt,type Body} from "./vehicle-geometry.js";
import {ApiError,type Database} from "./types.js";
import {commercialSite} from "./commercial-site-record.js";
import {lotSize,parking} from "./parking.js";
type Walk=ReturnType<typeof businessWalk>;
type Space={x:number,z:number,yaw:number};
type Car=Space&{vehicle:string;bayIndex?:number};
type Stop=Car&{id:string,paintSeed:number};
type Visit={cell:number,restaurant_id:string,id:string,size:number};
type Allocation={at:number,stops:Map<string,{venue:string,pose:Stop;curb?:boolean}>,privateStamp?:string};
const views=new WeakMap<Database,Map<string,Allocation>>();
const models=["puddlejumper-city-car","riviera-open-speedster","boardwalk-surf-wagon",
  "switchback-rally-hatch","highpass-trail-suv","comet-electric-fastback","stardust-finned-cruiser"];
const diners=prepareOnce(`SELECT d.cell,d.restaurant_id,p.id,p.size
  FROM district_sites d JOIN service_shifts s ON s.restaurant_id=d.restaurant_id
  JOIN parties p INDEXED BY active_visit_deadlines ON p.service_shift_id=s.id
  WHERE d.region_id=? AND s.state IN ('open','closing') AND p.departed_at IS NULL
    AND p.state<>'walked-out' AND p.party_kind='npc' AND p.guest_character_id IS NULL
  ORDER BY p.created_at,p.id`);

// Only private occupants need a fast validity check between diner refreshes.
// A fleet reservation changes availability without touching the building.
const bayState=prepareOnce(`SELECT c.revision,r.bay_index FROM district_sites d
  JOIN commercial_sites c ON c.restaurant_id=d.restaurant_id
  LEFT JOIN parking_reservations r ON r.restaurant_id=c.restaurant_id
  WHERE d.region_id=? ORDER BY d.cell,r.bay_index`);
function privateStamp(db:Database,region:string){
  return JSON.stringify(bayState(db).all(region));
}

// Match city_venue.gd's projection of the six surveyed parking spaces.
export function cityCourt(walk:Walk){
  const {parkingNormal:[nx,nz],path}=walk.access,[x,z]=path[0]!;
  const court={id:walk.venue.park,kind:"parking",x:10,z:30,facing:1};
  const front=publicBay(court,4);
  const gateX=x-nx*5.25,gateZ=z-nz*5.25;
  function project(a:number,b:number){
    return {x:gateX+(a-front.x)*nz+(b-front.z)*nx,z:gateZ-(a-front.x)*nx+(b-front.z)*nz};
  }
  return Array.from({length:6},(_,i)=>{
    const bay=publicBay(court,i),point=project(bay.x,bay.z),yaw=bay.yaw+Math.atan2(nx,nz);
    return {x:point.x,z:point.z,yaw:Math.atan2(Math.sin(yaw),Math.cos(yaw))};
  });
}

// The south edge of a freeform lot is centred two metres behind the
// surveyed pavement. This matches CityVenue.mount on both sides of a road.
export function privateSpaces(db:Database,walk:Walk,id:string){
  if(!commercialSite(db,id))return [];
  const {doorNormal:[nx,nz],path}=walk.access;
  const [x,z]=path.at(-1)!,lot=lotSize(db,id);
  const result:(Space&{bayIndex:number})[]=[];
  for(const b of parking(db,id)){
    if(!b.space || b.blocked || b.vehicle || b.y===undefined)continue;
    const turn=b.rotation??0,side=turn%180!==0;
    const across=(b.x+(side?8.5:4)-lot.width*.5)*.5;
    const into=(b.y+(side?4:8.5)-lot.height)*.5-2;
    // The studio turns clockwise in plan space (negative Godot Y rotation).
    const yaw=Math.atan2(nx,nz)-turn*Math.PI/180;
    result.push({x:x+across*nz+into*nx,z:z-across*nx+into*nz,
      yaw:Math.atan2(Math.sin(yaw),Math.cos(yaw)),bayIndex:b.index});
  }
  return result;
}

function* options(walk:Walk,key:number,own:ReturnType<typeof privateSpaces>,curbs:()=>Space[]):Generator<Car&{curb?:boolean}>{
  const trim="-0"+((key>>>12)%6);
  const vehicle=models[(key>>>5)%models.length]+trim;
  for(let i=0;i<own.length;i++)yield {...own[(key+i)%own.length]!,vehicle};
  // Don't search the street unless the restaurant and public lot are full.
  const bays=cityCourt(walk);
  for(let i=0;i<bays.length;i++)yield {...bays[(key+i)%bays.length]!,vehicle};
  for(const space of curbs())yield {...space,curb:true,vehicle:models[(key>>>7)%2]+trim};
}

function allocation(db:Database,region:string,now:number,refresh=false){
  let cache=views.get(db);
  if(!cache)views.set(db,cache=new Map());
  const prior=cache.get(region);
  if(!refresh&&prior&&now>=prior.at&&now-prior.at<1000&&
     (prior.privateStamp===undefined||prior.privateStamp===privateStamp(db,region)))return prior.stops;
  const visits=(diners(db).all(region) as Visit[]).filter(row=>seed(row.id)%100<(row.size>2?85:62));
  const stops:Allocation["stops"]=new Map();
  if(visits.length){
    ensureCityPresence(db);
    const city=getCity(region),byVenue=new Map<number,Space[]>();
    let fronts:ReturnType<typeof occupiedCurbs>|undefined;
    function curbSpaces(walk:Walk){
      const cell=walk.venue.cell;
      let spaces=byVenue.get(cell);
      if(!spaces){
        const [x,z]=walk.access.path.at(-1)!;
        spaces=streetParking(city,{x,z},side,65,true,fronts??=occupiedCurbs(db,city));
        byVenue.set(cell,spaces);
      }
      return spaces;
    }
    const side=/^(gb|jp)-/.test(region)?-1:1;
    const capacity=Number(db.prepare("SELECT capacity FROM regions WHERE id=?").get(region)!.capacity);
    const lots=businessLots(region,capacity);
    // Keep existing occupants in their spaces when a neighbouring table
    // pays. Reconstruct from live parties on a cold load without a new tick.
    const drivers=cityDrivers(db,region,now);
    const reserved=new Map<string,ReturnType<typeof privateSpaces>>();
    for(const v of visits){
      const lot=lots[v.cell];
      if(lot===undefined||reserved.has(v.restaurant_id))continue;
      reserved.set(v.restaurant_id,privateSpaces(db,businessWalk(region,v.cell,lot),v.restaurant_id));
    }
    const occupied=(nearbyCars(db).all(region,city.revision,-640,12640,-640,9600,"") as (Car&{id:string})[])
      .filter(car=>{
        const driver=drivers.get(car.id);
        return !driver||driver.trial||driver.vehicle!==car.vehicle;
      })
      .map(p=>vehicleAt(p,p.vehicle));
    for(const v of visits){
      const stop=prior?.stops.get(v.id);
      if(!stop||stop.venue!==v.restaurant_id)continue;
      if(stop.pose.bayIndex!==undefined&&!reserved.get(v.restaurant_id)?.some(b=>
        b.bayIndex===stop.pose.bayIndex&&b.x===stop.pose.x&&b.z===stop.pose.z&&b.yaw===stop.pose.yaw))continue;
      // A new tenancy invalidates only curb spaces on that frontage.
      if(stop.curb&&blocksFrontage(fronts??=occupiedCurbs(db,city),stop.pose.x,stop.pose.z,side*Math.cos(stop.pose.yaw),-side*Math.sin(stop.pose.yaw)))continue;
      const body=vehicleAt(stop.pose,stop.pose.vehicle);
      if(occupied.some(car=>overlaps(car,body)))continue;
      occupied.push(body);
      stops.set(v.id,stop);
    }
    // Never displace an existing diner when a driver edges into contact.
    // A new arrival must leave the driver's current position clear.
    for(const driver of drivers.values())occupied.push(vehicleAt(driver,driver.vehicle));
    for(const v of visits){
      const lot=lots[v.cell];
      if(stops.has(v.id)||lot===undefined)continue;
      const walk=businessWalk(region,v.cell,lot),key=seed(v.id);
      for(const {curb,...spot} of options(walk,key,reserved.get(v.restaurant_id)??[],()=>curbSpaces(walk))){
        const body=vehicleAt(spot,spot.vehicle);
        if(occupied.some(car=>overlaps(car,body)))continue;
        try{cityCarGround(city,body,true);}
        catch(error){if(error instanceof ApiError)continue;throw error;}
        occupied.push(body);
        stops.set(v.id,{venue:v.restaurant_id,...(curb?{curb}:{}),pose:{...spot,id:"diner/"+key+"/park",paintSeed:1+(key>>>8)%65535}});
        break;
      }
    }
  }
  const value:Allocation={at:now,stops};
  for(const {pose} of stops.values())if(pose.bayIndex!==undefined){
    value.privateStamp=privateStamp(db,region);
    break;
  }
  cache.set(region,value);
  return stops;
}

export function cityGuestParking(db:Database,region:string,_restaurantId:unknown,here:{x:number,z:number}|undefined,now=Date.now()){
  if(!here)return [];
  // A car stays physically present while the observer switches the
  // nearest dining room, including where two venues share a court.
  const rows:Stop[]=[];
  for(const {pose} of allocation(db,region,now).values()){
    if(Math.hypot(here.x-pose.x,here.z-pose.z)<=160)rows.push(pose);
  }
  return rows;
}

export function cityGuestBodies(db:Database,region:string,now:number):Body[]{
  return [...allocation(db,region,now,true).values()].map(({pose})=>vehicleAt(pose,pose.vehicle));
}
