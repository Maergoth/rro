// A deliberately non-square lot makes swapped width/depth and the sign
// of either axis observable even before all regional surveys are rebuilt.
import {cityHouses} from "../../dist/server/city-world.js";
import {cityWakePoint} from "../../dist/server/city-home-frame.js";
import {homeSnapshot} from "../../dist/server/home-snapshot.js";
import {openParcel} from "../../dist/server/home-layout.js";

export function address(lateral,facing,setback=3){
  const width=lateral?18:22,depth=lateral?22:18;
  const x=facing*321.5,z=facing*-207.5;
  const edge=(lateral?x:z)+(facing>0?(lateral?width:depth):0);
  const centerX=lateral?edge-facing*setback:x+width/2;
  const centerZ=lateral?z+depth/2:edge-facing*setback;
  const across=lateral?-centerZ:centerX;
  const board=across-((across%40+40)%40<20?1:-1)*4.2;
  const front=edge-facing*1.3;
  return {id:"side-street",lot:1176001,region:"us-gulf-coast",model:"house",
    homePlan:"terrace",stories:2,hasGarage:false,area:"suburb",address:"41 Birch Avenue",
    x,z,width,depth,road:edge+facing*10,facing,lateral,setback,padCm:573,
    centerX,centerZ,sign:lateral?[front,-board]:[board,front]};
}

export function expanded(site){
  const width=Math.floor(2*(site.lateral?site.depth:site.width));
  const along=site.lateral?site.width:site.depth;
  const height=Math.floor(2*along);
  const front=Math.round(height/2+along-2*site.setback-3);
  const axis=site.lateral?-site.centerZ:site.centerX;
  const offset=((axis%40+40)%40<20?2:-2)*site.facing;
  const {layout,dx,dy}=openParcel(cityHouses.terrace.layout,{width,height},front,offset);
  const foundation={x:site.x+site.width/2,z:site.z+site.depth/2};
  return {dx,dy,layout,foundation,snapshot:{...homeSnapshot(layout,true),cityLot:true},
    mine:true,accessible:true,siteId:site.id,version:2,lot:site.lot,ownerId:"resident",
    furniture:cityHouses.terrace.furniture};
}

export function locations(site,unit){
  const {width,height}=unit.layout;
  const plan=JSON.stringify([width,height,!!unit.foundation,1]);
  const beds=[{x:3.5,y:4.5,floor:0,yaw:.3},{x:width-2.5,y:height-3.5,floor:1,yaw:-.8}];
  return beds.map(bed=>({bed,pose:cityWakePoint(site,bed,0,plan,"{}"),plan}));
}
