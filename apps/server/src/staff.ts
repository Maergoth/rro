import { createHash } from "node:crypto";
import {venueFormat} from "./npc-venues.js";
import type { Database } from "./types.js";

type Staff = { name: string; roleId: string; npc: boolean; level?:number; isOwner?:boolean };
type Venue = { id: string; is_npc: number; concept: string; build_width: number; build_height: number };
const first = "Amara Ana Arturo Bea Camille Dani Eli Emi Farah Fiona Gabriel Haru Hana Hugo Inés Jia Jiro Kai Karim Lea Luca Mateo Maya Mina Noor Paolo Priya Ren Sam Sofia Theo Zuri".split(" ");
const last = "Aoki Banerjee Brooks Chen Clarke Costa Davis Dubois Evans Flores García Hill Ito Jones Khan Kim Lane Lee Martin Miller Moore Nakamura Nguyen Ortiz Patel Reed Rossi Silva Singh Taylor Wang Young".split(" ");

export function staffName(code:number){
  return first[code%first.length]+" "+last[Math.floor(code/first.length)%last.length];
}

// The directory lists jobs, separate from whichever duties a crew covers on
// a particular shift. Do not publish character IDs or pending applications.
export function regionalEmployees(db: Database, region: string): Map<string, Staff[]> {
  const employees = new Map<string, Staff[]>();
  const rows = db.prepare(`
    SELECT r.id AS venue, c.name AS displayName, c.active_role_id AS roleId, 0 AS hired, 1 AS isOwner
      FROM restaurants r JOIN characters c ON c.id=r.owner_character_id
      WHERE r.status='active' AND r.region_id=?
    UNION ALL
    SELECT r.id, c.name, e.role_id, e.hired_at, 0
      FROM restaurants r JOIN employments e ON e.restaurant_id=r.id JOIN characters c ON c.id=e.character_id
      WHERE r.status='active' AND r.region_id=? AND e.status='active' AND e.character_id IS NOT r.owner_character_id
    ORDER BY venue,hired,displayName,roleId
  `).all(region, region);
  for (const row of rows) {
    const id = String(row.venue);
    const team = employees.get(id) ?? [];
    team.push({ name: String(row.displayName), roleId: String(row.roleId), npc: false, ...(row.isOwner?{isOwner:true}:{}) });
    employees.set(id, team);
  }
  return employees;
}

export function staffDirectory(venue: Venue, hires: Staff[] = [],wells?:number): Staff[] {
  if (!venue.is_npc) return hires;
  const seed = createHash("sha256").update("staff-v1/" + venue.id).digest();
  const area = venue.build_width * venue.build_height;
  const counter = /counter|caf[eé]|bakery|lunch bar|noodles?|shokudō|night market/i.test(venue.concept);
  const fineDining = /tasting|supper|seafood|small plates|kitchen|cocina/i.test(venue.concept);
  const positions = ["manager", "cook", "server"];
  if (area >= 240 || fineDining) positions.push("dishwasher");
  if (!counter) positions.push("host-busser", "chef");
  if (area >= 480 || (area >= 320 && fineDining)) positions.push("server");
  if (area >= 480 || (area >= 320 && seed[1]! % 2 === 0)) positions.push("cook");
  if (!counter && area >= 600) positions.push("host-busser");
  const format=venueFormat(venue.id,venue.build_width);
  if(format)for(const [role,count] of Object.entries(format.staff)){
    if(role==="bartender" && wells!==undefined)continue;
    for(let i=positions.filter(p=>p===role).length;i<count;i++)positions.push(role);
  }
  for(let i=0;i<(wells??0);i++)positions.push("bartender");

  // Generate all names before replacing positions so hiring a cook never
  // rerolls the other names. These are public roster entries, not accounts.
  const used = new Set<number>();
  const crew: Staff[] = positions.map((roleId, i) => {
    const bytes=i<15?seed:createHash("sha256").update(seed).update(String(Math.floor(i/15))).digest();
    let code = bytes.readUInt16LE(2+2*(i%15)) % (first.length * last.length);
    while (used.has(code)) code = (code + 1) % (first.length * last.length);
    used.add(code);
    const name=staffName(code);
    const level=staffLevel(venue.id,name);
    return {name,roleId,npc:true,level:format?.scale==="flagship"?Math.max(4,level):level};
  });
  for (const hire of hires) {
    const index = crew.findIndex(member => member.npc && member.roleId === hire.roleId);
    if (index < 0) crew.push(hire);
    else crew[index] = hire;
  }
  return crew;
}

function staffLevel(house:string,name:string){
  const bytes=createHash("sha256").update("level/"+house+"/"+name).digest();
  return 1+bytes[0]!%3+bytes[1]!%3;
}
export type Assistant={name:string;level:number};
export function substitutes(venue:Venue,slots:{roleId:string,slotIndex:number}[]){
  const directory=staffDirectory(venue);
  const used=new Set(directory.map(worker=>worker.name));
  const result=new Map<string,Assistant>();
  for(const {roleId,slotIndex} of slots){
    const key=roleId+"/"+slotIndex;
    const regular=directory.filter(worker=>worker.roleId===roleId)[slotIndex];
    if(regular){
      result.set(key,{name:regular.name,level:regular.level!});
      continue;
    }
    // Small venues post a short list of permanent staff. Relief workers
    // cover the rest of the available station slots when help is enabled.
    let code=createHash("sha256").update("relief/"+venue.id+"/"+key).digest().readUInt16LE();
    let name:string;
    do{
      name=staffName(code);
      code++;
    }while(used.has(name));
    used.add(name);
    result.set(key,{name,level:staffLevel(venue.id,name)});
  }
  return result;
}
