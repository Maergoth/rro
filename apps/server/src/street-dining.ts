import type {Database} from "./types.js";
import type {CrewPaths} from "./crew-paths.js";
import {businessLots,location} from "./district-lots.js";
import {prepareOnce} from "./statements.js";
import {streetPlayer} from "./street-presence.js";
import {seatingNow} from "./shift-prep.js";
import {servedMeals,servedDrinks} from "./service-pass.js";

const frontage=prepareOnce(`SELECT d.cell,g.capacity,r.is_npc,r.light_level,
    EXISTS(SELECT 1 FROM employments WHERE character_id=? AND region_id=d.region_id AND status='active') AS employed,
    s.id,s.state,s.service_mode,s.manual_close,s.door_locked,s.opened_at,s.closes_at,s.last_seating_minutes,s.seating_limit
  FROM district_sites d JOIN regions g ON g.id=d.region_id JOIN restaurants r ON r.id=d.restaurant_id
  LEFT JOIN service_shifts s ON s.restaurant_id=r.id AND s.state IN ('open','crew-call','closing')
  WHERE d.restaurant_id=? AND d.region_id=? AND r.status='active'`);
const workers=prepareOnce(`SELECT d.id,d.role_id roleId,d.slot_index slotIndex,p.position_x x,p.position_y y
  FROM duty_slots d LEFT JOIN shift_presences p ON p.service_shift_id=d.service_shift_id
    AND p.duty_slot_id=d.id AND p.left_at IS NULL AND p.kind='employee'
  WHERE d.service_shift_id=? ORDER BY d.role_id,d.slot_index`);
const customers=prepareOnce(`SELECT p.id,p.state,p.service_phase,p.unbussed_covers,coalesce(g.seats,p.size) size,
    coalesce(g.object_id,t.object_id)||CASE WHEN g.second_stool=1 THEN '/2' ELSE '' END AS tableObjectId
  FROM parties p LEFT JOIN party_tables t ON t.party_id=p.id LEFT JOIN party_group_tables g ON g.party_id=p.id
  WHERE p.service_shift_id=? AND p.departed_at IS NULL AND p.state<>'walked-out'
  ORDER BY p.created_at,p.id,g.ordinal`);

// Copy just the appearance and gesture of each NPC from the last normal
// crew update. Never cache an order, character, or private service frame.
export function publicCrew(slots:any[]){
  const display=new Map<string,{name:string;level:number;roleId:string;activityId?:string;tableObjectId?:string}>();
  for(const {id,npc,staffing} of slots){
    if(!npc || staffing!=="npc")continue;
    const {name,level,roleId,activityId,tableObjectId}=npc;
    display.set(id,{name,level,roleId,activityId,tableObjectId});
  }
  return display;
}

// One nearby front room can ride the normal walking presence reply. Read
// existing positions only. A passer-by never ticks, subscribes to, or joins
// a shift. Public actor keys describe a role or seat, never an account.
export function streetDiningActivity(db:Database,paths:CrewPaths,id:string,venue:unknown,now:number,
  crews:ReadonlyMap<string,ReturnType<typeof publicCrew>>){
  if(typeof venue!=="string"||!venue||venue.length>128)return;
  const here=streetPlayer(db,id,now);
  if(!here||here.mode!=="foot")return;
  const room=frontage(db).get(id,venue,here.regionId);
  if(!room)return;
  const lot=businessLots(here.regionId,Number(room.capacity))[Number(room.cell)];
  if(lot===undefined)return;
  const point=location(lot);
  if(Math.hypot(point.x-here.x,point.z-here.z)>32)return;
  const serving=room.state==="open"&&room.service_mode==="open"&&!seatingNow(room,now).lastSeatingReached;
  const accepting=serving||!!room.is_npc&&!room.id;
  const admission={id:venue,lightLevel:room.light_level,serving,shiftId:serving?room.id:"",accepting,canDine:!!room.employed&&accepting};
  if(!room.id)return {...admission,crew:[],parties:[]};
  const shift=String(room.id);
  const display=crews.get(shift);
  const positions=new Map(paths.get(shift).map(row=>[row.id,row]));
  const crew=workers(db).all(room.id).flatMap(slot=>{
    const at=slot.x===null?positions.get(String(slot.id)):slot;
    if(!at)return [];
    const npc=slot.x===null?display?.get(String(slot.id)):undefined;
    return [{id:slot.roleId+"-"+slot.slotIndex,roleId:slot.roleId,slotIndex:slot.slotIndex,x:at.x,y:at.y,...(npc?{npc}:{})}];
  });
  const rows=customers(db).all(room.id);
  if(!rows.length)return {...admission,crew,parties:[]};
  const meals=servedMeals(db,shift),drinks=servedDrinks(db,shift);
  const offsets=new Map<string,number>();
  const parties=rows.map((party,i)=>{
    const key=String(party.id),start=offsets.get(key)??0,size=Number(party.size);
    offsets.set(key,start+size);
    const dishes=meals.get(key),glasses=drinks.get(key);
    return {id:"front-"+(party.tableObjectId??"line-"+i),size,state:party.state,tableObjectId:party.tableObjectId??"",
      servicePhase:party.service_phase,platesOnTable:Math.max(0,Math.min(size,Number(party.unbussed_covers)-start)),
      ...(dishes?{servedMeals:dishes.slice(start,start+size)}:{}),
      ...(glasses?{servedDrinks:glasses.slice(start,start+size)}:{})};
  });
  return {...admission,crew,parties};
}
