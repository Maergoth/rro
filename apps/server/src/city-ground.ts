import type {getCity} from "./city-world.js";
import {overlaps,type Body} from "./vehicle-geometry.js";
import {ApiError} from "./types.js";

type City=ReturnType<typeof getCity>;
type Point={x:number,z:number};
type Pair=[number,number];
type Bank={polygon:number;a:Pair;b:Pair};
type Segment={a:Pair;b:Pair;rank:number;bridge:number;junctionA:boolean;junctionB:boolean};
type Approach={start:Pair;end:Pair;clearance:number};
const bin=(n:number)=>Math.floor(n/64);
const indices=new WeakMap<City,{roads:Map<number,Segment[]>;banks:Map<number,Bank[]>;approaches:Approach[]}>();
function push<T>(map:Map<number,T[]>,key:number,item:T){
  const bucket=map.get(key);
  if(bucket)bucket.push(item);
  else map.set(key,[item]);
}

// Spatial bins accelerate exact geometry tests. Neither streets nor banks
// are snapped to them. In particular, island holes stay dry on both peers.
function survey(city:City){
  const cached=indices.get(city);
  if(cached)return cached;
  const {nodes,edges,water}=city.network;
  const roads=new Map<number,Segment[]>(),banks=new Map<number,Bank[]>();
  const degree=Array<number>(nodes.length).fill(0);
  for(const [i,j] of edges){degree[i]!++;degree[j]!++;}
  for(const [i,j,rank,bridge] of edges){
    const a=nodes[i]!,b=nodes[j]!,edge={a,b,rank,bridge,junctionA:degree[i]!>=3,junctionB:degree[j]!>=3};
    for(let z=bin(Math.min(a[1],b[1]));z<=bin(Math.max(a[1],b[1]));z++)
      for(let x=bin(Math.min(a[0],b[0]));x<=bin(Math.max(a[0],b[0]));x++)push(roads,x+z*256,edge);
  }
  water.forEach((rings,polygon)=>{
    for(const ring of rings){
      let a=ring.at(-1)!;
      for(const b of ring){
        const bank={a,b,polygon};
        for(let j=bin(Math.min(a[1],b[1]));j<=bin(Math.max(a[1],b[1]));j++)push(banks,j,bank);
        a=b;
      }
    }
  });
  const approaches:Approach[]=[];
  for(const {access} of city.venues){
    const [x,z]=access.path[0]!,[nx,nz]=access.doorNormal;
    // Same 5.6 m driveway as city_survey.gd, plus room for half a car.
    approaches.push({start:[x-2*nx,z-2*nz],end:access.driveway,clearance:5.7});
  }
  // Automatic parking must leave the service-side curb open for the
  // entire 54 m frontage. The clinic aisles flank both parking rows,
  // and an entrance opposite a T junction moves beyond the crossing.
  // Follow the surveyed tangent, leaving the opposite curb available.
  for(const {entrance:[x,z]} of city.facilities){
    let dx=1,dz=0;
    for(const {a,b,bridge} of roads.get(bin(x)+256*bin(z))??[]){
      if(bridge)continue;
      const u=b[0]-a[0],v=b[1]-a[1],length=Math.hypot(u,v);
      if(!length||Math.abs(v)>.28*Math.abs(u))continue;
      const t=((x-a[0])*u+(z-a[1])*v)/(length*length);
      if(t<0||t>1||Math.hypot(x-a[0]-u*t,z-a[1]-v*t)>.02)continue;
      dx=Math.abs(u)/length;dz=Math.sign(u)*v/length;
      break;
    }
    const curb=(d:number):Pair=>[x+dx*d-dz*5.8,z+dz*d+dx*5.8];
    approaches.push({start:curb(-26),end:curb(26),clearance:4.5});
  }
  const index={roads,banks,approaches};
  indices.set(city,index);
  return index;
}

function acrossDriveway(x:number,z:number,{start:[u,v],end:[s,t],clearance}:Approach){
  const dx=s-u,dz=t-v;
  const along=Math.max(0,Math.min(1,((x-u)*dx+(z-v)*dz)/(dx*dx+dz*dz||1)));
  return Math.hypot(x-u-dx*along,z-v-dz*along)<clearance;
}

function* near(city:City,p:Point,reach:number){
  const {roads}=survey(city);
  for(let j=bin(p.z-reach);j<=bin(p.z+reach);j++)
    for(let i=bin(p.x-reach);i<=bin(p.x+reach);i++){
      const bucket=roads.get(i+j*256);
      if(bucket)yield* bucket;
    }
}

// Parallel parking lines follow each segment's bearing. Stay away from
// short bends and junctions. The caller tests the entire vehicle as well.
export function streetParking(city:City,p:Point,side:number,range=65){
  const spots:(Point&{yaw:number})[]=[];
  const {approaches}=survey(city);
  for(const {a,b,rank,bridge,junctionA,junctionB} of new Set(near(city,p,range))){
    if(bridge||rank>=5)continue;
    const length=Math.hypot(b[0]-a[0],b[1]-a[1]);
    const dx=(b[0]-a[0])/length,dz=(b[1]-a[1])/length;
    const flank=(p.z-a[1])*dx-(p.x-a[0])*dz<0?-1:1;
    // Reserve painted crossings and any replacement at a public entrance.
    // This only guides automatic placement. Player parking uses cityCarGround.
    const crossings:number[]=[];
    if(length>=31){
      if(junctionA)crossings.push(13);
      if(junctionB)crossings.push(length-13);
      if(!junctionA&&!junctionB&&length>48)crossings.push(length*.5);
    }
    if(length>=26)for(const {entrance:[x,z]} of city.pads){
      const d=(x-a[0])*dx+(z-a[1])*dz;
      if(d>=-1&&d<=length+1&&Math.abs((x-a[0])*dz-(z-a[1])*dx)<=1)
        crossings.push(Math.max(13,Math.min(d,length-13)));
    }
    for(let d=11;d<=length-11;d+=6.4){
      if(crossings.some(mark=>Math.abs(d-mark)<4.8))continue;
      const x=a[0]+d*dx-5.8*flank*dz,z=a[1]+d*dz+5.8*flank*dx;
      if(Math.hypot(x-p.x,z-p.z)<=range&&!approaches.some(cut=>acrossDriveway(x,z,cut)))
        spots.push({x,z,yaw:Math.atan2(-side*flank*dx,-side*flank*dz)});
    }
  }
  const distance=(q:Point)=>Math.hypot(p.x-q.x,p.z-q.z);
  return spots.sort((a,b)=>distance(a)-distance(b));
}

// Full road shoulders stay dry, even on a bridge. For parking only the
// central eight metres must remain free. Include rounded ends at junctions.
function roadContact(city:City,p:Point,radius:number,car?:Body){
  const reach=radius+(car?Math.hypot(car.width,car.length)/2:0);
  function end(x:number,z:number){
    if(!car)return Math.hypot(x-p.x,z-p.z)<=radius;
    const c=Math.cos(car.yaw),s=Math.sin(car.yaw),dx=x-car.x,dz=z-car.z;
    return Math.hypot(Math.max(0,Math.abs(dx*c-dz*s)-car.width/2),
      Math.max(0,Math.abs(dx*s+dz*c)-car.length/2))<radius;
  }
  function segment(x:number,z:number,u:number,v:number){
    const dx=u-x,dz=v-z;
    if(car)return end(x,z)||end(u,v)||overlaps(car,{x:(x+u)/2,z:(z+v)/2,
      yaw:Math.atan2(dx,dz),width:radius*2,length:Math.hypot(dx,dz)});
    const t=Math.max(0,Math.min(1,((p.x-x)*dx+(p.z-z)*dz)/(dx*dx+dz*dz||1)));
    return end(x+t*dx,z+t*dz);
  }
  for(const {a,b} of near(city,p,reach))if(segment(a[0],a[1],b[0],b[1]))return true;
  return false;
}

export function cityWater(city:City,p:Point){
  const {x,z}=p,belt=city.belt.waterBeyondM;
  if(!Number.isFinite(x)||!Number.isFinite(z)||Math.max(-x,-z,x-12000,z-8960)>belt)return true;
  if(x<0||z<0||x>12000||z>8960){
    const side=x<0?"west":x>12000?"east":z<0?"north":"south";
    const at=side==="west"||side==="east"?z:x;
    return city.belt.outlets.some(o=>o.side===side&&at>=o.start&&at<o.end)&&!roadContact(city,p,10);
  }
  const banks=survey(city).banks.get(bin(z));
  if(!banks)return false;
  let wet=false,last=-1;
  for(const {a,b,polygon} of banks){
    if(last!==polygon){
      if(wet)break;
      last=polygon;
    }
    if((a[1]>z)!==(b[1]>z)&&x<a[0]+(b[0]-a[0])*(z-a[1])/(b[1]-a[1]))wet=!wet;
  }
  return wet&&!roadContact(city,p,10);
}

export function cityCarGround(city:City,car:Body,parking:boolean){
  const c=Math.cos(car.yaw),s=Math.sin(car.yaw);
  for(const across of [-.5,0,.5])for(const along of [-.5,-.25,0,.25,.5]){
    const x=car.x+across*car.width*c+along*car.length*s;
    const z=car.z-across*car.width*s+along*car.length*c;
    if(cityWater(city,{x,z}))throw new ApiError(409,"Keep the entire car on dry ground.");
  }
  if(parking&&roadContact(city,car,4,car))throw new ApiError(409,"Move completely clear of the driving lanes to park.");
}
