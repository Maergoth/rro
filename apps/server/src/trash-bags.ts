import {near} from "./floor-work.js";

type Layout={width?:unknown;height?:unknown;walls?:unknown;site?:unknown;cells?:unknown};
type Wall={x:number;y:number;edge:string;openingType:string};
type Point={x:number;y:number};
type Exit=Point & {edge:string;label:string;reach:number};

// An admissions lock doesn't prevent staff taking waste out at close.
// Use the center of the last indoor tile, just like layout.entrance.
export function exteriorDoors(layout:Layout):Exit[]{
  const width=Number(layout.width),height=Number(layout.height);
  if(!Array.isArray(layout.walls) || !Number.isInteger(width) || !Number.isInteger(height))return [];
  const service:Exit[]=[],front:Exit[]=[];
  const paved=layout.site && Array.isArray(layout.cells)
    ? new Set(layout.cells.filter(c=>c.roomTag!=="outdoor").map(c=>c.y*width+c.x)):undefined;
  for(const {x,y,edge,openingType} of layout.walls as Wall[]){
    if(!["door","service-door","arch"].includes(openingType))continue;
    if(!(x>=0 && x<width && y>=0 && y<height))continue;
    const outside=edge==="north" && y===0 || edge==="west" && x===0 ||
         edge==="south" && y===height-1 || edge==="east" && x===width-1;
    if(!outside){
      const tile=y*width+x;
      const neighbor=tile+(edge==="north"?-width:edge==="south"?width:edge==="west"?-1:1);
      if(!paved?.has(tile) || paved.has(neighbor))continue;
    }
    const back=openingType==="service-door";
    (back?service:front).push({x:x+.5,y:y+.5,edge,label:back?"the service exit":"the exit",reach:2});
  }
  return service.concat(front);
}

export function nearExteriorDoor(worker:{position_x:unknown;position_y:unknown},layout:Layout,target?:Point){
  if(!Number.isFinite(worker.position_x) || !Number.isFinite(worker.position_y))return false;
  return exteriorDoors(layout).some(door=>
    (target===undefined || door.x===target?.x && door.y===target?.y) && near(worker,door,layout));
}
