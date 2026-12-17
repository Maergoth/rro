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
export function plateSettings(db:Database,shift:string,party:string,c:Context,count:number,at:number,fallen=false,returned:number[]=[],delivery?:string){
  const meals=trayContents(c).meals;
  const add=db.prepare("INSERT INTO shift_dishware(shift_id,party_id,plated_at,residue,location,setting_id) VALUES(?,?,?,?,?,?)");
  for(let i=0;i<count;i++){
    if(Array.isArray(c.servedPlaces) && !c.servedPlaces.includes(i+1))continue;
    const place=(c.replacing as number[]|undefined)?.[i]??i+1;
    const location=fallen || returned.includes(place)?"pit":"table";
    const setting=delivery?delivery+"/"+place:null;
    add.run(shift,party,at,residue(meals[i%meals.length]),location,setting);
    if(!fallen)add.run(shift,party,at,"light",location,setting);
  }
  if(fallen && c.includeDrink)queuePiece(db,shift,"light",at);
}

// A manager may send back one plate several minutes after delivery. Never
// bus an unrelated diner's meal or reset the age of either returned piece.
export function returnSetting(db:Database,shift:string,party:string,delivery:string,plate:number){
  const moved=db.prepare(`UPDATE shift_dishware SET location='pit'
    WHERE shift_id=? AND party_id=? AND location='table' AND setting_id=?`)
    .run(shift,party,delivery+"/"+plate);
  if(moved.changes)return true;
  // Older saves have no setting IDs. Oldest-first applies within the
  // delivery timestamp, and count-only saves still have a cover to clear.
  const legacy=db.prepare(`UPDATE shift_dishware SET location='pit' WHERE id IN
    (SELECT d.id FROM shift_dishware d JOIN service_tasks t ON t.id=? AND t.created_at=d.plated_at
    WHERE d.shift_id=? AND d.party_id=? AND d.location='table' AND d.setting_id IS NULL
    ORDER BY d.id LIMIT 2 OFFSET ?)`).run(delivery,shift,party,2*(plate-1));
  return !!legacy.changes || !db.prepare("SELECT 1 FROM shift_dishware WHERE shift_id=? AND party_id=? LIMIT 1").get(shift,party);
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
  if(pinned.length)return rack?pinned.filter(p=>p.residue!=="pan"):pinned;
  const {dirtyCapacity}=dishPitCapacity(db,shift);
  return db.prepare(`SELECT id,plated_at,residue FROM (
    SELECT id,plated_at,residue,ticket FROM shift_dishware WHERE shift_id=? AND location='pit' ORDER BY id LIMIT ?
    ) WHERE (ticket IS NULL OR NOT EXISTS (SELECT 1 FROM service_tasks t WHERE t.id=ticket AND t.state IN ('claimed','open')))
    AND (?=0 OR residue<>'pan') ORDER BY residue='pan' DESC,plated_at,id LIMIT ?`)
    .all(shift,dirtyCapacity,Number(rack),count) as Piece[];
}

// Older saves only counted pieces. Keep those playable, but never stand
// in for a real pan pinned to another ticket or waiting behind a full pit.
function untracked(db:Database,shift:string){
  const row=db.prepare(`SELECT w.pans-COUNT(d.id) FILTER (WHERE d.residue='pan') pans,
    w.dishes-w.pans-COUNT(d.id) FILTER (WHERE d.residue<>'pan') ordinary
    FROM shift_cleanup w LEFT JOIN shift_dishware d ON d.shift_id=w.shift_id AND d.location='pit'
    WHERE w.shift_id=? GROUP BY w.shift_id`).get(shift);
  return {pans:Math.max(0,Number(row?.pans??0)),ordinary:Math.max(0,Number(row?.ordinary??0))};
}

export function rackSpace(db:Database,shift:string){
  const pieces=load(db,shift,"",true,3);
  return pieces.length===3?3:Math.min(3,pieces.length+untracked(db,shift).ordinary);
}

export function washLoad(db:Database,shift:string,id:string,rack:boolean,context:Context,at:number,claim=false){
  const count=Number((rack?context.rackPieces:context.dishPieces)??3);
  const pieces=load(db,shift,id,rack,count);
  if(claim && pieces.length){
    const bind=db.prepare("UPDATE shift_dishware SET ticket=? WHERE id=?");
    for(const p of pieces)bind.run(id,p.id);
  }
  const pans=!rack && pieces.length<count?untracked(db,shift).pans:0;
  const washPieces:Shape[]=Array.from({length:count},(_,i)=>{
    const p=pieces[i];
    return {residue:p?.residue??(i-pieces.length<pans?"pan":"sauce"),ageMs:p?Math.max(0,at-p.plated_at):0};
  });
  return washPieces;
}

export function removeLoad(db:Database,shift:string,ticket:string,rack:boolean,count:number,panLimit:number){
  const pieces=load(db,shift,ticket,rack,count).slice(0,count);
  const legacy=pieces.length<count?untracked(db,shift):{pans:0,ordinary:0};
  const extraPans=rack?0:Math.min(legacy.pans,count-pieces.length);
  const extraDishes=Math.min(legacy.ordinary,count-pieces.length-extraPans);
  const remove=db.prepare("DELETE FROM shift_dishware WHERE id=? AND shift_id=?");
  for(const p of pieces)remove.run(p.id,shift);
  return {cleared:pieces.length+extraPans+extraDishes,
    pans:Math.min(panLimit,pieces.filter(p=>p.residue==="pan").length+extraPans)};
}

export function readyDishes(db:Database,shift:string){
  const row=db.prepare(`SELECT COALESCE(SUM(json_array_length(context_json,'$.cleanLoad')),0) n FROM service_tasks
    WHERE service_shift_id=? AND activity_id='dishwasher-clean-distribution' AND state IN ('open','claimed')`).get(shift)!;
  return Number(row.n);
}

export function pitState(db:Database,shift:string,dishes:number){
  const machine=selectedDishMachine(db,shift);
  const cap=machine?{machineId:machine.id,dirtyCapacity:machine.dirtyCapacity,cleanCapacity:machine.cleanCapacity}:dishPitCapacity(db,shift);
  const shelf=db.prepare(`SELECT COUNT(*) n,COUNT(*) FILTER (WHERE piece.value=3) pans
    FROM service_tasks t, json_each(t.context_json,'$.cleanLoad') piece
    WHERE t.service_shift_id=? AND t.activity_id='dishwasher-clean-distribution' AND t.state='completed'`).get(shift)!;
  return {...cap,dirty:Math.min(dishes,cap.dirtyCapacity),waiting:Math.max(0,dishes-cap.dirtyCapacity),
    clean:readyDishes(db,shift),stored:Number(shelf.n),storedPans:Number(shelf.pans)};
}
