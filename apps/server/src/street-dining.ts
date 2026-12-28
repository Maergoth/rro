import {createHash} from "node:crypto";
import type {Database,Snapshot} from "./types.js";
import {expandStools} from "./dining-tables.js";
import type {CrewPaths} from "./crew-paths.js";
import {businessLots,location} from "./district-lots.js";
import {prepareOnce} from "./statements.js";
import {streetViewpoint} from "./shared-ride.js";
import {businessWalk} from "./city-world.js";
import {seatingNow} from "./shift-prep.js";
import {servedMeals,servedDrinks} from "./service-pass.js";

const frontage=prepareOnce(`SELECT d.cell,g.capacity,r.is_npc,r.light_level,
    EXISTS(SELECT 1 FROM employments WHERE character_id=? AND region_id=d.region_id AND status='active') AS employed,
    s.id,s.state,s.service_mode,s.manual_close,s.door_locked,s.opened_at,s.closes_at,s.last_seating_minutes,s.seating_limit
  FROM district_sites d JOIN regions g ON g.id=d.region_id JOIN restaurants r ON r.id=d.restaurant_id
  LEFT JOIN service_shifts s ON s.restaurant_id=r.id AND s.state IN ('open','crew-call','closing')
  WHERE d.restaurant_id=? AND d.region_id=? AND r.status='active'`);
const workers=prepareOnce(`SELECT d.id,d.role_id roleId,d.slot_index slotIndex,p.position_x x,p.position_y y,p.elevation
  FROM duty_slots d LEFT JOIN shift_presences p ON p.service_shift_id=d.service_shift_id
    AND p.duty_slot_id=d.id AND p.left_at IS NULL AND p.kind='employee'
  WHERE d.service_shift_id=? ORDER BY d.role_id,d.slot_index`);
const customers=prepareOnce(`SELECT p.id,p.state,p.service_phase,p.unbussed_covers,p.size,
    t.object_id AS tableObjectId,g.object_id,g.seats,g.table_label,g.second_stool
  FROM parties p LEFT JOIN party_tables t ON t.party_id=p.id LEFT JOIN party_group_tables g ON g.party_id=p.id
  WHERE p.service_shift_id=? AND p.departed_at IS NULL AND p.state<>'walked-out'
  ORDER BY p.created_at,p.id,g.ordinal`);

const publicParty=(id:string)=>"front-"+createHash("sha256").update(id).digest("hex").slice(0,14);

// Copy visible details from an existing shift update. Never retain the
// service frame, account, equipment stats, player names or order details.
export function publicCrew({dutySlots,parties,presences}:Pick<Snapshot,"dutySlots"|"parties"|"presences">){
  const display=new Map<string,{name:string;level:number;roleId:string;activityId?:string;tableObjectId?:string}>();
  const staff=new Map<string,string>();
  for(const {id,npc,staffing,roleId:role,slotIndex} of dutySlots as any[]){
    if(staffing==="player")staff.set(id,role+"-"+slotIndex);
    if(!npc || staffing!=="npc")continue;
    const {name,level,roleId,activityId,tableObjectId}=npc;
    display.set(id,{name,level,roleId,activityId,tableObjectId});
  }
  const seats=new Map<string,{seat:number;characterId:string}[]>(),dining=new Map<string,string>();
  for(const party of parties as any[]){
    if(party.kind!=="player" || !party.guestCharacterId)continue;
    const key=publicParty(party.id);
    const patrons=party.guestSeats??[{characterId:party.guestCharacterId,seat:1}];
    seats.set(key,patrons.map(({seat,characterId}:any)=>{
      const actor=key+"/"+seat;
      dining.set(characterId,actor);
      return {seat,characterId:actor};
    }));
  }
  const players=[];
  for(const person of presences){
    const {dutySlotId,kind,x,y,directionX,directionY,awayFromTable,primaryColor,secondaryColor,
      outfit,creator,accessories,skinTone,hairColor,hairStyle,equippedItemIds}=person;
    const characterId=kind==="guest"?dining.get(String(person.characterId)):staff.get(String(dutySlotId));
    if(characterId)players.push({characterId,name:"",kind,x,y,...(person.elevation?{elevation:person.elevation}:{}),directionX,directionY,awayFromTable,
      primaryColor,secondaryColor,outfit,creator,accessories,skinTone,hairColor,hairStyle,equippedItemIds});
  }
  return {display,seats,players};
}

// One nearby front room can ride the normal street presence reply. Read
// existing positions only. A passer-by never ticks, subscribes to, or joins
// a shift. Public keys describe a role or a short-lived wardrobe seed.
export function streetDiningActivity(db:Database,paths:CrewPaths,id:string,venue:unknown,now:number,
  crews:ReadonlyMap<string,ReturnType<typeof publicCrew>>,session="",city?:{regionId:string;x:number;z:number}){
  if(typeof venue!=="string"||!venue||venue.length>128)return;
  const here=city??streetViewpoint(db,id,session,now);
  if(!here)return;
  const room=frontage(db).get(id,venue,here.regionId);
  if(!room)return;
  if(city){
    const cell=Number(room.cell),lot=businessLots(city.regionId,Number(room.capacity))[cell];
    if(lot===undefined)return;
    const door=businessWalk(city.regionId,cell,lot).access.path.at(-1);
    if(!door||Math.hypot(door[0]-city.x,door[1]-city.z)>160)return;
  }else{
    const lot=businessLots(here.regionId,Number(room.capacity))[Number(room.cell)];
    if(lot===undefined)return;
    const point=location(lot);
    if(Math.hypot(point.x-here.x,point.z-here.z)>128)return;
  }
  const serving=room.state==="open"&&room.service_mode==="open"&&!seatingNow(room,now).lastSeatingReached;
  const accepting=serving||!!room.is_npc&&!room.id;
  const admission={id:venue,lightLevel:room.light_level,serving,shiftId:serving?room.id:"",accepting,canDine:!!room.employed&&accepting};
  if(!room.id)return {...admission,crew:[],parties:[]};
  const shift=String(room.id);
  const cast=crews.get(shift);
  const publicRoom=cast?.players.length?{...admission,presences:cast.players}:admission;
  const positions=new Map(paths.get(shift).map(row=>[row.id,row]));
  const crew=workers(db).all(room.id).flatMap(slot=>{
    const at=slot.x===null?positions.get(String(slot.id)):slot;
    if(!at)return [];
    const npc=slot.x===null?cast?.display.get(String(slot.id)):undefined;
    return [{id:slot.roleId+"-"+slot.slotIndex,roleId:slot.roleId,slotIndex:slot.slotIndex,x:at.x,y:at.y,...(at.elevation?{elevation:at.elevation}:{}),...(npc?{npc}:{})}];
  });
  const rows=customers(db).all(room.id);
  if(!rows.length)return {...publicRoom,crew,parties:[]};
  const meals=servedMeals(db,shift),drinks=servedDrinks(db,shift);
  // The order within a joined party determines appearance and place
  // settings. A move between tables must not create different people.
  const parties=[];
  for(let i=0;i<rows.length;){
    const party=rows[i]!,key=String(party.id),size=Number(party.size);
    const tables=[];
    do {
      const row=rows[i++]!;
      if(row.object_id)for(const {tableObjectId,seats} of expandStools(String(row.object_id),String(row.table_label),Number(row.seats),!!row.second_stool))
        tables.push({tableObjectId,seats});
    } while(rows[i]?.id===party.id);
    const dishes=meals.get(key),glasses=drinks.get(key);
    const id=publicParty(key),guestSeats=cast?.seats.get(id);
    parties.push({id,size,state:party.state,tableObjectId:tables[0]?.tableObjectId??party.tableObjectId??"",
      ...(guestSeats?{kind:"player",guestSeats}:{}),
      ...(tables.length>1?{tables}:{}),
      servicePhase:party.service_phase,platesOnTable:dishes?dishes.filter(Boolean).length:Math.max(0,Math.min(size,Number(party.unbussed_covers))),
      ...(dishes?{servedMeals:dishes}:{}),
      ...(glasses?{servedDrinks:glasses}:{})});
  }
  return {...publicRoom,crew,parties};
}
