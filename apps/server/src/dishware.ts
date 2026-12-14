import type {Database} from "./types.js";
import {dishPitCapacity,selectedDishMachine} from "./dish-machine.js";
import {trayContents} from "./service-pass.js";

type Context=Record<string,unknown>;
type Piece={id:number;residue:string;plated_at:number};
type Shape={ageMs:number;residue:string};

function residue(meal:ReturnType<typeof trayContents>["meals"][number]|undefined){
  if(!meal)return "sauce";
  const dish=[meal.id,meal.side,...meal.modifiers,...meal.sideModifiers].join(" ");
  if(/cheese|nacho|macaroni|mozzarella|gratin|lasagna|quesadilla/.test(dish))return "cheese";
  if(/fried|steak|burger|butter|ribeye|bacon|wings|ribs|fries|house|special|tasting/.test(dish))return "grease";
  if(/salad|fruit|sorbet|vegetable|bread|melon/.test(dish))return "light";
  return "sauce";
}

export function queuePiece(db:Database,shift:string,kind:string,at:number){
  db.prepare("INSERT INTO shift_dishware(shift_id,plated_at,residue,location) VALUES(?,?,?,'pit')").run(shift,at,kind);
}

// Each cover currently produces the plate itself and one smaller piece.
// The delivery ticket opens when plating finishes, before pickup or travel.
export function plateSettings(db:Database,shift:string,party:string,c:Context,count:number,at:number,fallen=false,returned:number[]=[]){
  const meals=trayContents(c).meals;
  const add=db.prepare("INSERT INTO shift_dishware(shift_id,party_id,plated_at,residue,location) VALUES(?,?,?,?,?)");
  for(let i=0;i<count;i++){
    const place=(c.replacing as number[]|undefined)?.[i]??i+1;
    const location=fallen || returned.includes(place)?"pit":"table";
    add.run(shift,party,at,residue(meals[i%meals.length]),location);
    if(!fallen)add.run(shift,party,at,"light",location);
  }
  if(fallen && c.includeDrink)queuePiece(db,shift,"light",at);
}

export function clearSettings(db:Database,shift:string,party:string,covers:number,worker?:string|null){
  db.prepare(`UPDATE shift_dishware SET location=?,worker=? WHERE id IN
    (SELECT id FROM shift_dishware WHERE shift_id=? AND party_id=? AND location='table'
     ORDER BY plated_at,id LIMIT ?)`).run(worker?"tub":"pit",worker??null,shift,party,2*covers);
}

export function unloadSettings(db:Database,shift:string,worker:string){
  db.prepare("UPDATE shift_dishware SET location='pit',worker=NULL WHERE shift_id=? AND location='tub' AND worker=?")
    .run(shift,worker);
}

// An active load belongs to a ticket rather than its current operator.
// Only the first N items actually fit on the dirty side. Blocked bus tubs
// feed in FIFO order as the previous loads make room.
function load(db:Database,shift:string,id:string,rack:boolean,count:number){
  const pinned=db.prepare("SELECT id,plated_at,residue FROM shift_dishware WHERE shift_id=? AND ticket=? ORDER BY residue='pan' DESC,plated_at,id")
    .all(shift,id) as Piece[];
  if(pinned.length)return pinned;
  const {dirtyCapacity}=dishPitCapacity(db,shift);
  return db.prepare(`SELECT id,plated_at,residue FROM (
    SELECT id,plated_at,residue,ticket FROM shift_dishware WHERE shift_id=? AND location='pit' ORDER BY id LIMIT ?
    ) WHERE (ticket IS NULL OR NOT EXISTS (SELECT 1 FROM service_tasks t WHERE t.id=ticket AND t.state IN ('claimed','open')))
    AND (?=0 OR residue<>'pan') ORDER BY residue='pan' DESC,plated_at,id LIMIT ?`)
    .all(shift,dirtyCapacity,Number(rack),count) as Piece[];
}

export function washLoad(db:Database,shift:string,id:string,rack:boolean,context:Context,at:number,claim=false){
  const count=Number((rack?context.rackPieces:context.dishPieces)??3);
  const pieces=load(db,shift,id,rack,count);
  if(claim && pieces.length){
    const bind=db.prepare("UPDATE shift_dishware SET ticket=? WHERE id=?");
    for(const p of pieces)bind.run(id,p.id);
  }
  // Older saves have counts but no per-dish history. Don't invent age.
  const washPieces:Shape[]=Array.from({length:count},(_,i)=>{
    const p=pieces[i];
    return {residue:p?.residue??"sauce",ageMs:p?Math.max(0,at-p.plated_at):0};
  });
  return washPieces;
}

export function removeLoad(db:Database,shift:string,ticket:string,rack:boolean,count:number,panLimit:number){
  const pieces=load(db,shift,ticket,rack,count).slice(0,count);
  const remove=db.prepare("DELETE FROM shift_dishware WHERE id=? AND shift_id=?");
  for(const p of pieces)remove.run(p.id,shift);
  return Math.min(panLimit,pieces.filter(p=>p.residue==="pan").length + count-pieces.length);
}

export function readyDishes(db:Database,shift:string){
  const row=db.prepare(`SELECT COALESCE(SUM(json_array_length(context_json,'$.cleanLoad')),0) n FROM service_tasks
    WHERE service_shift_id=? AND activity_id='dishwasher-clean-distribution' AND state IN ('open','claimed')`).get(shift)!;
  return Number(row.n);
}

export function pitState(db:Database,shift:string,dishes:number){
  const machine=selectedDishMachine(db,shift);
  const cap=machine?{machineId:machine.id,dirtyCapacity:machine.dirtyCapacity,cleanCapacity:machine.cleanCapacity}:dishPitCapacity(db,shift);
  const stored=Number(db.prepare(`SELECT SUM(json_array_length(context_json,'$.cleanLoad')) n FROM service_tasks
    WHERE service_shift_id=? AND activity_id='dishwasher-clean-distribution' AND state='completed'`).get(shift)!.n);
  return {...cap,dirty:Math.min(dishes,cap.dirtyCapacity),waiting:Math.max(0,dishes-cap.dirtyCapacity),
    clean:readyDishes(db,shift),stored};
}
