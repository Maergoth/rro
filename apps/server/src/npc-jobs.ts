import {createHash} from "node:crypto";
import {ApiError,type Database} from "./types.js";

// One permanent posting and sometimes a second, never a management seat.
// A human hire takes the opening. A substitute on a shift does not.
export function openings(id:string,filled:string[]){
  const hash=createHash("sha256").update("jobs/v1/"+id).digest();
  const jobs=["server","host-busser","cook","dishwasher"];
  const first=jobs.splice(hash[0]!%jobs.length,1);
  if(hash[1]!%2)first.push(jobs[hash[2]!%jobs.length]!);
  return first.filter(job=>!filled.includes(job));
}
export function checkOpening(db:Database,id:string,role:string,character:string){
  const rows=db.prepare("SELECT role_id FROM employments WHERE restaurant_id=? AND status='active'").all(id);
  if(!openings(id,rows.map(r=>String(r.role_id))).includes(role))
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
    e.status,e.hired_at AS hiredAt,r.name AS restaurantName,r.rating,r.sanitation,r.is_npc AS npc
    FROM employments e JOIN restaurants r ON r.id=e.restaurant_id WHERE e.character_id=? AND e.status='active'`).get(character);
  if(!job)return null;
  const {npc,...info}=job;
  return {...info,promotion:npc?promotion(db,String(job.id)):null};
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
