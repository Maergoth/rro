import {createHash} from "node:crypto";
import {businessAddress} from "./city-world.js";
import {ApiError,type Database} from "./types.js";
import {barSeats,venueFormat,venueBar} from "./npc-venues.js";

export const ROLE_SLOT_COUNTS:Record<string,number>={
  manager:1, server:2, dishwasher:1, chef:1, cook:2, "host-busser":2
};

// Check new hires only. A saved job can predate the character's home region.
export function requireLocalJob(db:Database,character:string,region:string){
  const home=db.prepare("SELECT home_region_id FROM characters WHERE id=?").get(character)?.home_region_id;
  if(home && home!==region)throw new ApiError(403,"Find work in your home region.");
}

// One permanent posting and sometimes a second, never a management seat.
// A human hire takes the opening. A substitute on a shift does not.
export function openings(id:string,filled:string[],wells=Number(venueBar(venueFormat(id)?.cuisine??""))){
  const hash=createHash("sha256").update("jobs/v1/"+id).digest();
  const jobs=["server","host-busser","cook","dishwasher"];
  const first=jobs.splice(hash[0]!%jobs.length,1);
  // Preserve the original first posting. A bar always advertises the well
  // as its second role until a permanent bartender takes it.
  if(wells)first.push("bartender");
  else if(hash[1]!%2)first.push(jobs[hash[2]!%jobs.length]!);
  return first.filter(job=>!filled.includes(job));
}
export function checkOpening(db:Database,id:string,role:string,character:string,waiting=false){
  const rows=waiting?[]:db.prepare("SELECT role_id FROM employments WHERE restaurant_id=? AND status='active'").all(id);
  if(!openings(id,rows.map(r=>String(r.role_id)),barSeats(db,id)).includes(role))
    throw new ApiError(409,"That job isn’t open. Check the current vacancies.");
  const prior=db.prepare("SELECT id,role_id FROM employments WHERE restaurant_id=? AND character_id=?").get(id,character);
  if(prior && prior.role_id!==role && !promotion(db,String(prior.id)).unlocked)
    throw new ApiError(409,"Return to your original job here to earn a promotion, or try another restaurant.");
}

const requiredXp=200, requiredQuality=80;
export function promotion(db:Database,id:string){
  const row=db.prepare(`SELECT COALESCE(SUM(xp),0) xp,MAX(promoted) promoted,
    (SELECT AVG(quality) FROM (SELECT quality FROM npc_job_reviews WHERE employment_id=?
      ORDER BY finished_at DESC,rowid DESC LIMIT 10)) mean FROM npc_job_reviews WHERE employment_id=?`).get(id,id)!;
  const xp=Number(row.xp),quality=row.mean==null?null:Math.floor(Number(row.mean));
  return {xp,quality,requiredXp,requiredQuality,unlocked:!!row.promoted || (xp>=requiredXp && Number(quality)>=requiredQuality)};
}

export function employmentDetails(db:Database,character:string){
  const job=db.prepare(`SELECT e.id,e.restaurant_id AS restaurantId,e.region_id AS regionId,e.role_id AS roleId,
    e.status,e.hired_at AS hiredAt,r.name AS restaurantName,r.rating,r.sanitation,r.is_npc AS npc,d.cell
    FROM employments e JOIN restaurants r ON r.id=e.restaurant_id
    LEFT JOIN district_sites d ON d.restaurant_id=r.id
    WHERE e.character_id=? AND e.status='active' AND r.status='active'
    ORDER BY e.hired_at DESC,e.rowid DESC LIMIT 1`).get(character);
  if(!job)return null;
  const {npc,cell,...info}=job;
  const address=cell==null?"":businessAddress(String(job.regionId),Number(cell));
  return {...info,address,promotion:npc?promotion(db,String(job.id)):null};
}

// Called inside the same transaction as a closure or a saved-world upgrade.
// Keep the job ID and its reviews so an employment record survives the venue.
export function closeNpcJobs(db:Database){
  const failed="SELECT id FROM restaurants WHERE is_npc=1 AND status='failed'";
  const now=Date.now();
  db.prepare(`UPDATE employments AS e SET status='closed',quit_at=COALESCE(r.closed_at,?)
    FROM restaurants r WHERE r.id=e.restaurant_id AND e.status='active' AND r.is_npc=1 AND r.status='failed'`).run(now);
  db.prepare(`UPDATE employment_applications AS a SET status='closed',decided_at=COALESCE(r.closed_at,?)
    FROM restaurants r WHERE r.id=a.restaurant_id AND a.status='pending' AND r.is_npc=1 AND r.status='failed'`).run(now);
  db.exec(`UPDATE personal_vehicles SET parked_at=NULL WHERE parked_at IN (${failed});
    DELETE FROM parking_reservations WHERE restaurant_id IN (${failed});`);
}

// Check the most recent job before checking why it ended. An earlier closure
// must not reappear when a worker later quits a different job.
export function employerClosure(db:Database,character:string){
  const last=db.prepare(`SELECT e.status,r.name,r.status AS venue_status,r.is_npc,r.rating,r.sanitation,r.treasury_cents
    FROM employments e JOIN restaurants r ON r.id=e.restaurant_id
    WHERE e.character_id=? ORDER BY e.hired_at DESC,e.rowid DESC LIMIT 1`).get(character);
  if(!last || last.status!=="closed" || !last.is_npc || last.venue_status!=="failed")return null;
  const reason=Number(last.rating)<2.1?"Guest ratings fell below 2.1.":
    Number(last.sanitation)<18?"Sanitation fell below 18.":
    Number(last.treasury_cents)<-250000?"The restaurant ran more than $2,500 short.":"The restaurant went out of business.";
  return {restaurantName:String(last.name),reason};
}

// Record completed work in the hired job only. A successful evaluation is permanent
// at this employer. Neither practice nor another worker's shift counts.
export function jobReview(db:Database,shift:string,character:string,task:string,role:string,xp:number,score:number,now:number){
  const job=db.prepare(`SELECT e.id FROM employments e JOIN service_shifts s ON e.restaurant_id=s.restaurant_id
    JOIN restaurants r ON r.id=s.restaurant_id JOIN shift_presences p ON p.service_shift_id=s.id
    AND p.character_id=e.character_id AND p.kind='employee' AND p.left_at IS NULL
    WHERE e.status='active' AND s.id=? AND r.is_npc=1 AND e.character_id=? AND e.role_id=? AND p.role_id=?`)
    .get(shift,character,role,role);
  if(!job)return false;
  const id=String(job.id);
  if(promotion(db,id).unlocked)return false;
  const added=db.prepare("INSERT OR IGNORE INTO npc_job_reviews(employment_id,task_id,xp,quality,finished_at) VALUES(?,?,?,?,?)")
    .run(id,task,xp,score,now);
  if(!added.changes || !promotion(db,id).unlocked)return false;
  db.prepare("UPDATE npc_job_reviews SET promoted=1 WHERE task_id=?").run(task);
  return true;
}
