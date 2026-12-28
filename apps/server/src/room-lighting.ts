import type {floorAccess} from "./floor-visits.js";

type Switch = {x:number,y:number,dx:number,dy:number};
const inward:Record<string,[number,number]>={
  north:[0,1],east:[-1,0],south:[0,-1],west:[1,0]
};

// Share the same flood fill as the stations. Prefer the first free stretch
// of dining room wall at the public entrance, never a window or door jamb.
export function wallSwitch(layout:Record<string,unknown>,floor:ReturnType<typeof floorAccess>){
  if(!floor)return;
  const door=layout.entrance as {x:number,y:number}|undefined;
  let best:Switch|undefined,score=Infinity;
  const walls=layout.walls as {x:number,y:number,edge:string,openingType:string,walkIn?:boolean}[];
  const openings=walls.filter(w=>w.openingType!=="solid");
  for(const wall of walls){
    if(wall.openingType!=="solid" || wall.walkIn || !inward[wall.edge])continue;
    const [dx,dy]=inward[wall.edge]!;
    const n=floor.index(wall.x,wall.y);
    if(!floor.reached[n] || floor.room[n]==="restroom" || floor.room[n]==="janitor")continue;
    const x=wall.x+.5-dx*.5,y=wall.y+.5-dy*.5;
    const distance=door?Math.hypot(x-door.x,y-door.y):0;
    // An isolated door borrows 30 cm of the adjacent half-metre wall panel.
    const jamb=openings.some(w=>w.edge===wall.edge && Math.abs(w.x-wall.x)+Math.abs(w.y-wall.y)===1);
    const approach=floor.index(wall.x+dx,wall.y+dy);
    const rank=distance+(floor.room[n]==="dining"?0:100)+(jamb?50:0)+(floor.reached[approach]?0:10);
    if(rank<score){
      score=rank;
      best={x,y,dx,dy};
    }
  }
  return best;
}

// Staff and passers-by see the same wall mount. A wall-free legacy plan
// uses the first reachable entrance cell for a freestanding kit.
export function wallFixtures(layout:Record<string,unknown>,floor:ReturnType<typeof floorAccess>){
  const lightSwitch=wallSwitch(layout,floor);
  const cell=floor?.reachable.find(n=>n<floor.width*floor.height);
  const firstAid=lightSwitch??(floor&&cell!==undefined?
    {x:cell%floor.width+.5,y:Math.floor(cell/floor.width)+.5,dx:0,dy:0}:null);
  return {lightSwitch,firstAid};
}

// Compare with the original bright room. Guests judge the atmosphere once
// at seating, so working the dimmer repeatedly can't farm satisfaction.
export function lightingComfort(level:number,localTime:string){
  if(level===2)return 0;
  const hour=Number(localTime.slice(0,2));
  if(hour>=19 || hour<5)return level===0?2:1;
  if(hour>=17)return level===1?2:1;
  return level===1?-1:-2;
}
