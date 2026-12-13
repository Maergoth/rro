import {randomBytes} from "node:crypto";
import {newId,transaction} from "./database.js";
import {ApiError,type Database} from "./types.js";
import {training} from "./training.js";
import {npcStaffSettings} from "./npc-staff.js";
import type {ContentRegistry} from "./content.js";

export const ROLE_SLOT_COUNTS:Record<string,number>={
  manager:1, owner:1, server:2, dishwasher:1, chef:1, cook:2, "host-busser":2
};
const TTL=10*60*1000;
// Until Ready, an automatic choice is a suggestion, never a reservation.
const AUTO="auto";
const floor=["server","cook","host-busser","chef","dishwasher","manager"];

function occupiedRoles(db:Database,shift:unknown){
  const counts=new Map<string,number>();
  if(shift)for(const row of db.prepare(`SELECT role_id,COUNT(*) n FROM duty_slots
    WHERE service_shift_id=? AND occupant_character_id IS NOT NULL GROUP BY role_id`).all(String(shift)))
    counts.set(String(row.role_id),Number(row.n));
  return counts;
}

function recommend(roles:ReturnType<typeof training>["roles"],counts:Map<string,number>){
  // Prefer the player's trained job among uncovered stations. Double up on
  // busy stations only after every job has a coworker. The desk is optional.
  const points=new Map(roles.map(role=>[role.id,role.spent]));
  const choices=floor.filter(role=>(counts.get(role)??0)<ROLE_SLOT_COUNTS[role]!)
    .sort((a,b)=>(counts.get(a)??0)-(counts.get(b)??0) || (points.get(b)??0)-(points.get(a)??0));
  return choices[0]??"owner";
}

function soloDuty(db:Database,reg:ContentRegistry,id:string){
  const house=business(db,id);
  if(!house)return {};
  const current=house.shiftId && db.prepare(`SELECT role_id FROM shift_presences
    WHERE service_shift_id=? AND character_id=? AND kind='employee' AND left_at IS NULL`).get(house.shiftId,id);
  const role=current?String(current.role_id):recommend(training(db,reg,id).roles,occupiedRoles(db,house.shiftId));
  return {ownerDuty:{house:house.id,role},ownerStaff:npcStaffSettings(db,String(house.id))};
}
function member(db:Database,id:string){
  return db.prepare("SELECT * FROM crew_members WHERE character_id=?").get(id);
}
function business(db:Database,leader:string){
  return db.prepare(`SELECT r.id,r.name,r.region_id AS regionId,r.build_width AS width,s.id AS shiftId
    FROM restaurants r LEFT JOIN service_shifts s ON s.restaurant_id=r.id AND s.state='open' AND s.closes_at>?
    WHERE r.owner_character_id=? AND r.status='active'`).get(Date.now(),leader);
}
export function onTeam(db:Database,leader:string,id:string){
  return !!leader&&member(db,id)?.leader_id===leader;
}
export function reserved(db:Database,leader:string,id:string,role:string,shift:string){
  if(!leader)return 0;
  return Number(db.prepare(`SELECT COUNT(*) n FROM crew_members m WHERE m.leader_id=? AND m.duty=?
    AND m.ready_until>? AND m.character_id<>? AND NOT EXISTS (SELECT 1 FROM shift_presences p
    WHERE p.character_id=m.character_id AND p.service_shift_id=? AND p.left_at IS NULL)`)
    .get(leader,role,Date.now(),id,shift)!.n);
}
export function getCrew(db:Database,reg:ContentRegistry,id:string){
  const mine=member(db,id);
  if(!mine)return {joined:false,...soloDuty(db,reg,id)};
  const leader=String(mine.leader_id),captain=leader===id;
  const house=business(db,leader);
  const list=db.prepare(`SELECT m.*,c.name FROM crew_members m JOIN characters c ON c.id=m.character_id
    WHERE m.leader_id=? ORDER BY m.character_id=m.leader_id DESC,c.name,c.id`).all(leader);
  const counts=occupiedRoles(db,house?.shiftId);
  const profiles=list.map(m=>{
    const profile=training(db,reg,String(m.character_id));
    const working=house?.shiftId?db.prepare("SELECT role_id FROM shift_presences WHERE service_shift_id=? AND character_id=? AND left_at IS NULL")
      .get(house.shiftId,m.character_id!):null;
    const role=String(working?.role_id??m.duty);
    if(!working && role!==AUTO)counts.set(role,(counts.get(role)??0)+1);
    return {roles:profile.roles,name:m.name,me:id===m.character_id,leader:m.character_id===leader,role,
      ready:Number(m.ready_until)>Date.now()||!!working,working:!!working,classLabel:profile.classLabel};
  });
  const people=profiles.map(({roles,...person})=>{
    if(person.role===AUTO){
      person.role=recommend(roles,counts);
      counts.set(person.role,(counts.get(person.role)??0)+1);
    }
    return person;
  });
  const seat=people.find(person=>person.me)!.role;
  const staffing=house?npcStaffSettings(db,String(house.id)):null;
  return {joined:true,leader:captain,house:house?{...house,staffing}:null,people,
    invite:captain?db.prepare("SELECT invite FROM crews WHERE leader_id=?").get(leader)!.invite:"",
    ...(captain && house?{ownerDuty:{house:house.id,role:seat},ownerStaff:staffing}:soloDuty(db,reg,id)),
    seat,ready:Number(mine.ready_until)>Date.now()};
}

export function manageCrew(db:Database,reg:ContentRegistry,id:string,body:Record<string,unknown>){
  return transaction(db,()=>{
    const mine=member(db,id);
    const command=body.action;
    if(command==="solo"){
      if(mine)throw new ApiError(409,"Leave your current crew first.");
      db.prepare("INSERT OR IGNORE INTO career_paths VALUES(?,?)").run(id,command);
    }else if(command==="create"||command==="join"){
      if(mine)throw new ApiError(409,"Leave your crew first.");
      let leader=id;
      if(command==="create"){
        db.prepare("INSERT INTO crews VALUES(?,?)").run(id,randomBytes(5).toString("hex").toUpperCase());
      }else{
        const key=String(body.invite??"").trim().toUpperCase();
        const crew=db.prepare("SELECT leader_id FROM crews WHERE invite=?").get(key);
        if(!crew)throw new ApiError(404,"That code is unavailable in this world.");
        leader=String(crew.leader_id);
        if(Number(db.prepare("SELECT COUNT(*) n FROM crew_members WHERE leader_id=?").get(leader)!.n)>=10)
          throw new ApiError(409,"This crew already has ten members.");
      }
      db.prepare("INSERT INTO crew_members VALUES(?,?,?,0)").run(id,leader,AUTO);
      db.prepare("INSERT OR IGNORE INTO career_paths VALUES(?,?)").run(id,command);
    }else{
      if(!mine)throw new ApiError(409,"Join a crew first.");
      const leader=String(mine.leader_id);
      if(command==="leave"){
        if(id===leader){
          if(body.confirm!==true)throw new ApiError(409,"Confirm ending the crew.");
          db.prepare("DELETE FROM crews WHERE leader_id=?").run(id);
        }else db.prepare("DELETE FROM crew_members WHERE character_id=?").run(id);
      }else if(command==="unready"){
        db.prepare("UPDATE crew_members SET ready_until=0 WHERE character_id=?").run(id);
      }else if(command==="ready"){
        const role=String(body.roleId),house=business(db,leader);
        if(!house||house.id!==body.house)throw new ApiError(409,"Review the restaurant before taking a seat.");
        if(!Object.hasOwn(ROLE_SLOT_COUNTS,role))throw new ApiError(400,"Choose a shift duty.");
        const active=String(house.shiftId??"");
        const taken=Number(db.prepare("SELECT COUNT(*) n FROM duty_slots WHERE service_shift_id=? AND role_id=? AND occupant_character_id<>?").get(active,role,id)!.n);
        if(taken+reserved(db,leader,id,role,active)>=ROLE_SLOT_COUNTS[role]!)throw new ApiError(409,"That seat is taken. Pick a different duty.");
        if(id!==leader){
          const job=db.prepare("SELECT restaurant_id FROM employments WHERE character_id=? AND status='active'").get(id);
          if(job && job.restaurant_id!==house.id)throw new ApiError(409,"Quit your current job before joining this restaurant.");
          db.prepare(`INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)
            ON CONFLICT(character_id,restaurant_id) DO UPDATE SET role_id=excluded.role_id,status='active',quit_at=NULL`)
            .run(newId("employment"),id,house.id!,house.regionId!,role,Date.now());
        }
        db.prepare("UPDATE crew_members SET duty=?,ready_until=? WHERE character_id=?").run(role,Date.now()+TTL,id);
      }else throw new ApiError(400,"Unknown crew action.");
    }
    return getCrew(db,reg,id);
  });
}
