import {furnitureById,homeFloors,type HomeLayout} from "./home-layout.js";
import type {Database} from "./types.js";

export const hangersPerCabinet=6;
type Cabinet={id:string;floor:number;x:number;y:number;width:number;height:number};
type Entry={site:string;version:number;cabinets:Cabinet[]};
const cache=new WeakMap<Database,Map<string,Entry>>();

function placedCabinets(plan:HomeLayout){
  const cabinets:Cabinet[]=[];
  // Packed save files retain furniture on every floor. No need to expand
  // tens of thousands of floor tiles to count hangers or measure reach.
  for(const [floor,level] of homeFloors(plan).entries())for(const piece of level.objects){
    const def=furnitureById.get(piece.definitionId);
    if(def?.category!=="wardrobe")continue;
    const {id,x,y,rotation}=piece;
    const [width,height]=rotation%180?[def.height,def.width]:[def.width,def.height];
    cabinets.push({id,floor,x,y,width,height});
  }
  return cabinets;
}

export type LoadedHome={owner:string;layout:HomeLayout};
// A permanent roommate has private hangers at the selected bed address.
// Moving out returns them to their own address without changing ownership.
export function cabinetsAtHome(db:Database,id:string,loaded?:LoadedHome){
  const row=db.prepare(`SELECT h.character_id AS owner,h.version,s.site_id FROM player_housing h
    JOIN residential_sites s ON s.character_id=h.character_id
    WHERE h.character_id=coalesce((SELECT owner_id FROM home_sleep WHERE character_id=?),?)
      AND h.tenure IS NOT NULL`).get(id,id);
  if(!row)return [];
  const owner=String(row.owner),site=String(row.site_id),version=Number(row.version);
  const index=cache.get(db)??new Map<string,Entry>();
  const previous=index.get(owner);
  if(previous&&previous.site===site&&previous.version===version)return previous.cabinets;
  const cabinets=placedCabinets(loaded?.owner===owner?loaded.layout:
    JSON.parse(String(db.prepare("SELECT layout_json FROM player_housing WHERE character_id=?").get(owner)!.layout_json)));
  // Never cache a draft that could still roll back to a different layout.
  if(!db.isTransaction){
    if(index.size>=256)index.delete(index.keys().next().value!);
    index.set(owner,{site,version,cabinets});
    cache.set(db,index);
  }
  return cabinets;
}
