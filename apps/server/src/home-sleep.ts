import {characterAttributes} from "./attributes.js";
import {furnitureById,homeFloors,readHomePlan,reachableForWake,type HomeLayout} from "./home-layout.js";
import {houseShares} from "./home-occupancy.js";
import {ApiError,type Database} from "./types.js";

function layout(db:Database,owner:string){
  const row=db.prepare("SELECT layout_json,tenure FROM player_housing WHERE character_id=?").get(owner)!;
  return readHomePlan(String(row.layout_json),row.tenure);
}

function locate(plan:HomeLayout,serial:unknown){
  for(const [floor,room] of homeFloors(plan).entries()){
    const piece=room.objects.find(o=>o.id===serial);
    if(!piece)continue;
    const def=furnitureById.get(piece.definitionId);
    if(!def||def.category!=="bed")return;
    const {x,y,rotation}=piece;
    const w=rotation%180?def.height:def.width,h=rotation%180?def.width:def.height;
    return {id:piece.id,x,y,w,h,floor,room};
  }
}

type Bed=NonNullable<ReturnType<typeof locate>>;
function distance(bed:Bed,x:number,y:number){
  return Math.hypot(Math.max(0,bed.x-x,x-bed.x-bed.w),Math.max(0,bed.y-y,y-bed.y-bed.h));
}
function blocked(bed:Bed,x:number,y:number){
  // Aim just inside the nearest edge. A wall flush with a headboard must
  // stop use from the opposite room, even when both cells are walkable.
  const dx=Math.max(bed.x+.05,Math.min(x,bed.x+bed.w-.05))-x;
  const dy=Math.max(bed.y+.05,Math.min(y,bed.y+bed.h-.05))-y;
  return bed.room.walls.some(w=>{
    if(w.openingType==="door")return false;
    const vertical=w.edge==="west"||w.edge==="east";
    const change=vertical?dx:dy;
    if(!change)return false;
    const t=(vertical?w.x+Number(w.edge==="east")-x:w.y+Number(w.edge==="south")-y)/change;
    if(t<=0||t>=1)return false;
    const along=vertical?y+t*dy-w.y:x+t*dx-w.x;
    return along>=0&&along<=1;
  });
}

// A permanent key is the owner's permission to live here. No grant, money,
// furniture serial or deed changes hands when two residents use the same bed.
export function sleepHere(db:Database,id:string,owner:string,serial:unknown,access:string){
  if(access==="invite")throw new ApiError(403,"Ask for a house key to set a spawn point here.");
  const pose=db.prepare("SELECT x,y,floor FROM home_visitors WHERE character_id=? AND owner_id=?").get(id,owner);
  if(!pose)throw new ApiError(403,"Enter the home before sleeping.");
  if(typeof serial!=="string"||!serial||serial.length>96)throw new ApiError(400,"Choose a bed.");
  const bed=locate(layout(db,owner),serial);
  if(!bed||bed.floor!==pose.floor)throw new ApiError(409,"Use a bed on your current floor.");
  const x=Number(pose.x),y=Number(pose.y);
  if(distance(bed,x,y)>5.4||blocked(bed,x,y))throw new ApiError(409,"Move closer to the bed.");
  db.prepare(`INSERT INTO home_sleep(character_id,owner_id,bed_id) VALUES(?,?,?)
      ON CONFLICT(character_id) DO UPDATE SET owner_id=excluded.owner_id,bed_id=excluded.bed_id
      WHERE home_sleep.owner_id<>excluded.owner_id OR home_sleep.bed_id<>excluded.bed_id`).run(id,owner,bed.id);
  const {residents,bonuses}=houseShares(db,owner);
  return {ownerId:owner,bedId:bed.id,floor:bed.floor,residents,bonuses,attributes:characterAttributes(db,id)};
}

// A serial moves with the furniture, even to another storey. Storage and
// resale release every associated spawn in the same transaction as the edit.
export function reconcileBeds(db:Database,owner:string,plan:HomeLayout){
  const records=db.prepare("SELECT DISTINCT bed_id FROM home_sleep WHERE owner_id=?").all(owner);
  for(const {bed_id} of records)if(!locate(plan,bed_id))
    db.prepare("DELETE FROM home_sleep WHERE owner_id=? AND bed_id=?").run(owner,bed_id!);
}

export function wakePosition(db:Database,id:string,owner:string){
  const saved=db.prepare("SELECT bed_id FROM home_sleep WHERE character_id=? AND owner_id=?").get(id,owner);
  if(!saved)return;
  const plan=layout(db,owner);
  const bed=locate(plan,saved.bed_id);
  if(!bed)return;
  const reachable=reachableForWake(plan,bed.floor);
  const others=db.prepare("SELECT x,y FROM home_visitors WHERE owner_id=? AND floor=? AND character_id<>?").all(owner,bed.floor,id);
  let best=Infinity;
  let chosen:{x:number;y:number;yaw:number;floor:number}|undefined;
  for(let j=0;j<plan.height;j++)for(let i=0;i<plan.width;i++){
    if(!reachable(i,j))continue;
    const x=i+.5,y=j+.5;
    const dx=x-bed.x-bed.w*.5,dy=y-bed.y-bed.h*.5;
    const score=distance(bed,x,y)+.01*Math.hypot(dx,dy);
    if(score>=best||others.some(p=>Math.hypot(Number(p.x)-x,Number(p.y)-y)<1.35))continue;
    if(blocked(bed,x,y))continue;
    chosen={x,y,yaw:Math.atan2(dx,dy),floor:bed.floor};
    best=score;
  }
  return chosen;
}
