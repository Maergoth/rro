import {recipeItem,softSlots,type Board} from "./menu-board.js";
import type {Database} from "./types.js";

export const softDrinkCapacity=(rank:number)=>rank>=5?10:4;
export const dispenser=(id:string)=>id==="service-station" || id==="bar-well";
export const softDrinkIds=[...softSlots.values()].map(item=>item.id);

// One house assortment, mirrored on every unit up to its own line count.
// Never add capacities together. The starter layout is materialized lazily.
export function installedSoftDrinks(db:Database,house:string,workingBar:boolean,npc:boolean){
  const unit=db.prepare(`SELECT count(*) AS units,
    max(CASE WHEN definition_id='service-station' THEN equipment_rank END) AS fountain,
    max(CASE WHEN definition_id='bar-well' THEN equipment_rank END) AS gun
    FROM object_instances WHERE restaurant_id=? AND state IN ('operational','placed','worn') AND wear<100`).get(house)!;
  const starter=!unit.units && !db.prepare("SELECT 1 FROM object_instances WHERE restaurant_id=? LIMIT 1").get(house)
    && (npc || !db.prepare("SELECT 1 FROM restaurant_plots WHERE restaurant_id=?").get(house));
  const fountainCapacity=unit.fountain?softDrinkCapacity(Number(unit.fountain)):starter?4:0;
  const gunCapacity=workingBar && unit.gun?softDrinkCapacity(Number(unit.gun)):0;
  return {fountainCapacity,gunCapacity,softDrinkCapacity:Math.max(fountainCapacity,gunCapacity)};
}

// The slot is the stable ticket/pricing key. The recipe id identifies the
// physical button, including when an old menu changed "soda" into "cola".
export function softDrinkOptions(slots:readonly string[],board?:Board & {starterSoftDrinks?:boolean,softDrinkCapacity?:number}){
  const result:{slot:string,id:string,label:string,color:string,ml:number,msPerMl:number}[]=[];
  const seen=new Set<string>();
  const add=(slot:string)=>{
    const item=recipeItem(slot,board);
    if(!item || !softSlots.has("tap-"+item.id) || seen.has(item.id))return;
    const part=item.mix![0]!;
    seen.add(item.id);
    result.push({slot,id:item.id,label:item.label,color:part.color,ml:part.ml,msPerMl:part.msPerMl});
  };
  for(const slot of slots)add(slot);
  // Starter stock gives an untouched café four real free pours without
  // changing its posted prices, guest demand or daily prep targets.
  if(board?.starterSoftDrinks){
    for(const id of ["cola","lemonade","iced-tea","sparkling"]){
      if(result.length>=Math.min(4,board.softDrinkCapacity??4))break;
      add("tap-"+id);
    }
  }
  return result;
}
