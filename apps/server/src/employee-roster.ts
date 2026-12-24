import {createHash} from "node:crypto";
import {houseBarWells} from "./bar-access.js";
import {worldDate} from "./calendar.js";
import type {ContentRegistry} from "./content.js";
import {ROLE_SLOT_COUNTS} from "./crew.js";
import {newId,transaction} from "./database.js";
import {staffName} from "./staff.js";
import {ApiError,type Database} from "./types.js";

const fees={common:10_000,uncommon:30_000,rare:75_000,epic:180_000,legendary:420_000};
const pool=["common","common","common","common","uncommon","uncommon","uncommon","rare","rare","epic","epic","legendary"] as const;
const symbols=["sun","wave","star"] as const;
const legends=["marathon","quick","grace","adapt"] as const;
export type EmployeeProfile={
  id:string; name:string; level:number; rarity:keyof typeof fees;
  stamina:number; dexterity:number; charisma:number; intelligence:number;
  symbol?:typeof symbols[number]; legend?:typeof legends[number];
};
const slotKey=(role:string,index:number)=>role+"/"+index;

// One published board per restaurant per civil day. Viewing, reconnecting
// or changing the selected job never rolls another set of applicants.
function candidates(house:string,now:number){
  const day=worldDate(now).ordinal;
  const seed=createHash("sha256").update("applicants/v1/"+house+"/"+day).digest();
  const used=new Set<string>();
  return pool.map((rarity,i)=>{
    const bytes=createHash("sha256").update(seed).update(String(i)).digest();
    let name:string,code=bytes.readUInt16LE();
    do{name=staffName(code++);}while(used.has(name));
    used.add(name);
    const level=Object.keys(fees).indexOf(rarity)+1;
    // Higher tiers have a higher floor. Individual strengths still vary
    // within each tier and can beat a weaker stat in the next tier.
    const stat=(n:number)=>Math.min(10,2*level-1+bytes[n]!%4);
    const profile:EmployeeProfile={
      id:bytes.toString("hex",8,20),name,level,rarity,
      stamina:stat(2),dexterity:stat(3),charisma:stat(4),intelligence:stat(5),
    };
    if(rarity==="epic")profile.symbol=symbols[seed[0]!%symbols.length]!;
    if(rarity==="legendary")profile.legend=legends[bytes[6]!%legends.length]!;
    return {...profile,feeCents:fees[rarity]};
  });
}

// Slot IDs are replaced on each new shift. Store role and ordinal instead.
// During a shift the first edit holds the original contract for that shift,
// even across process restarts and repeated replacement or dismissal.
export function loadEmployeeRoster(db:Database,house:string,shift?:string){
  const roster=new Map<string,EmployeeProfile>();
  const rows=db.prepare(`SELECT role_id,slot_index,
    CASE WHEN held_shift=? THEN held_profile ELSE profile END AS employee
    FROM restaurant_employees WHERE restaurant_id=?`).all(shift??null,house);
  for(const row of rows)if(row.employee){
    roster.set(slotKey(String(row.role_id),Number(row.slot_index)),JSON.parse(String(row.employee)));
  }
  return roster;
}

function activeShift(db:Database,id:string){
  const shift=db.prepare(`SELECT id FROM service_shifts WHERE restaurant_id=?
    AND state IN ('crew-call','open','closing') LIMIT 1`).get(id);
  return shift?String(shift.id):null;
}

export function hiringBoard(db:Database,house:string,wells:number,canEdit:boolean,now:number){
  const shift=activeShift(db,house);
  const saved=db.prepare("SELECT * FROM restaurant_employees WHERE restaurant_id=?").all(house);
  const names=new Set<string>();
  function slot(roleId:string,slotIndex:number,available=true){
    const row=saved.find(r=>r.role_id===roleId && r.slot_index===slotIndex);
    const employee:EmployeeProfile|null=row?.profile?JSON.parse(String(row.profile)):null;
    if(employee)names.add(employee.name);
    const held=!!shift && row?.held_shift===shift && row.held_profile!==row.profile;
    return {roleId,slotIndex,available,employee,revision:row?.revision??"",
      ...(held?{thisShift:row.held_profile?JSON.parse(String(row.held_profile)).name:null}:{})};
  }
  const slots=Object.entries({...ROLE_SLOT_COUNTS,bartender:wells})
    .filter(([role])=>role!=="manager")
    .flatMap(([role,count])=>Array.from({length:count},(_,i)=>slot(role,i)));
  // Keep a contract reachable when a bar is removed, broken or blocked.
  for(const row of saved)if(row.role_id==="bartender" && row.profile && Number(row.slot_index)>=wells)
    slots.push(slot("bartender",Number(row.slot_index),false));
  return {canEdit,slots,inShift:!!shift,candidates:candidates(house,now).filter(p=>!names.has(p.name))};
}

// Called only by the authenticated company computer. No client-provided
// name, stat block, price, spending authority or slot capacity is trusted.
export function changeEmployee(db:Database,reg:ContentRegistry,house:string,input:Record<string,unknown>,now:number){
  return transaction(db,()=>{
    const role=input.roleId,index=input.slotIndex,dismiss=input.action==="dismissEmployee";
    if(typeof role!=="string" || role==="manager" || (role!=="bartender" && !Object.hasOwn(ROLE_SLOT_COUNTS,role)) ||
       typeof index!=="number" || !Number.isSafeInteger(index) || index<0)
      throw new ApiError(400,"Choose a job on the hiring board.");
    const count=role==="bartender"?houseBarWells(db,reg,house).length:ROLE_SLOT_COUNTS[role]!;
    const current=db.prepare(`SELECT * FROM restaurant_employees
      WHERE restaurant_id=? AND role_id=? AND slot_index=?`).get(house,role,index);
    if(index>=count && !(dismiss && current?.profile))throw new ApiError(409,"That job is no longer available.");
    if(input.revision!==(current?.revision??""))throw new ApiError(409,"That contract changed. Review the latest roster.");
    const shift=activeShift(db,house),revision=newId("contract");
    const held=shift?(current?.held_shift===shift?current.held_profile:current?.profile):null;
    let employee:EmployeeProfile|null=null;
    if(dismiss){
      if(!current?.profile)throw new ApiError(409,"That job has no contract to end.");
    }else{
      const offer=candidates(house,now).find(p=>p.id===input.candidateId);
      if(!offer || offer.feeCents!==input.feeCents)
        throw new ApiError(409,"That offer has changed. Check today's applicants.");
      for(const worker of loadEmployeeRoster(db,house).values())if(worker.name===offer.name)
        throw new ApiError(409,"That applicant already has a contract.");
      const {feeCents,...profile}=offer;
      employee=profile;
      if(!db.prepare(`UPDATE restaurants SET treasury_cents=treasury_cents-?
        WHERE id=? AND status='active' AND is_npc=0 AND treasury_cents>=?`).run(feeCents,house,feeCents).changes)
        throw new ApiError(409,"The restaurant treasury cannot cover this signing fee.");
      db.prepare(`INSERT INTO ledger_entries(id,restaurant_id,category,amount_cents,reference_type,reference_id,created_at)
        VALUES(?,?,'npc-hiring',?,'employee-contract',?,?)`).run(newId("ledger"),house,-feeCents,revision,now);
    }
    db.prepare(`INSERT INTO restaurant_employees
      (restaurant_id,role_id,slot_index,employee_id,profile,revision,held_shift,held_profile)
      VALUES(?,?,?,?,?,?,?,?)
      ON CONFLICT(restaurant_id,role_id,slot_index) DO UPDATE SET
        employee_id=excluded.employee_id,profile=excluded.profile,revision=excluded.revision,
        held_shift=excluded.held_shift,held_profile=excluded.held_profile`)
      .run(house,role,index,employee?.id??null,employee?JSON.stringify(employee):null,revision,shift,held??null);
  });
}
