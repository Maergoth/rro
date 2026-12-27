import {areaAt,depth,openWater,streetFrontages,streetNetwork,width} from "./district-lots.js";
import {overlaps,type Body} from "./vehicle-geometry.js";
import {ApiError,type Database} from "./types.js";

const columns=width/40,rows=depth/40;
function block(x:number,z:number){
  return Math.floor(x/40)+Math.floor(z/40)*columns;
}
export function cityStreet(x:number,z:number){
  return areaAt(Math.floor(x/40)*40+20,Math.floor(z/40)*40+20)==="city";
}

// Test only the surveyed edges beside the car. A vehicle on either side
// of a seam uses that side's painted lane width. A missing road cannot tow.
export function laneContact(car:Body,network:Buffer,fronts:ReadonlyMap<number,number>){
  const {x,z}=car;
  const stride=columns+1;
  const lane=cityStreet(x,z)||((fronts.get(block(x,z))??0)&32)!==0?2.72:1.38;
  function strip(cx:number,cz:number,yaw:number,length=40){
    return overlaps(car,{x:cx,z:cz,yaw,width:lane*2,length});
  }
  const reach=Math.hypot(car.length,car.width)/2+lane;
  for(let j=Math.max(0,Math.floor((z-reach)/40));j<=Math.min(rows-1,Math.floor((z+reach)/40));j++){
    for(let i=Math.max(0,Math.floor((x-reach)/40));i<=Math.min(columns-1,Math.floor((x+reach)/40));i++){
      const n=i+stride*j,u=i*40,v=j*40,top=network[n]!,right=network[n+1]!,bottom=network[n+stride]!;
      if(top&1&&strip(u+20,v,Math.PI/2)||bottom&1&&strip(u+20,v+40,Math.PI/2)||
         top&2&&strip(u,v+20,0)||right&2&&strip(u+40,v+20,0)||
         top&4&&strip(u+20,v+20,Math.PI/4,40*Math.SQRT2)||
         right&8&&strip(u+20,v+20,-Math.PI/4,40*Math.SQRT2))return true;
    }
  }
  return false;
}
export function stoppedOnRoad(db:Database,region:string,car:Body){
  const {fronts,sites}=streetFrontages(db,region,Number(db.prepare("SELECT capacity FROM regions WHERE id=?").get(region)!.capacity));
  const edges=streetNetwork(region,fronts);
  const cos=Math.cos(car.yaw),sin=Math.sin(car.yaw);
  // A shoreline can pass between a bumper and the centre. Sample the
  // body as well as the corners. Protected blocks have a solid foundation.
  for(const a of [-.5,0,.5])for(const b of [-.5,-.25,0,.25,.5]){
    const x=car.x+car.width*a*cos+car.length*b*sin;
    const z=car.z-car.width*a*sin+car.length*b*cos;
    if(!fronts.has(block(x,z))&&openWater(region,x,z))throw new ApiError(409,"Park on dry ground.");
  }
  // Relay has two through aisles within its parcel. The islands, signs
  // and market remain solid even if a client claims an impossible pose.
  for(const site of sites){
    if(site.kind!=="fuel"||Math.abs(site.x-car.x)>20||Math.abs(site.z-car.z)>24)continue;
    const hit=(dx:number,dz:number,width:number,length:number)=>
      overlaps(car,{x:site.x+dx,z:site.z+dz,width,length,yaw:0});
    if([-7.4,0,7.4].some(dx=>hit(dx,0,1.51,6.19))||hit(0,15.05,12.82,10.36)||
        [-11.92,11.92].some(dx=>hit(dx,-.38,2.33,5.36)))throw new ApiError(409,"Leave space around the dispenser and the market.");
  }
  return laneContact(car,edges,fronts);
}
