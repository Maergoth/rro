import {houseBarWells} from "./bar-access.js";
import type {ContentRegistry} from "./content.js";
import {newId,transaction} from "./database.js";
import {checkOpening,employmentDetails,openings,requireLocalJob,ROLE_SLOT_COUNTS} from "./npc-jobs.js";
import {barSeats} from "./npc-venues.js";
import {HIRING_WINDOW} from "./shift-loot.js";
import {ApiError,type Database} from "./types.js";

// Filled postings can take applications for the next vacancy. A real crew
// invitation is a separate agreement. Nobody displaces an existing employee.
export function waitingRoles(id:string,npc:boolean,employees:string[],wells:number){
  const roles=npc?openings(id,[],wells):[...Object.keys(ROLE_SLOT_COUNTS),...(wells?["bartender"]:[])];
  return roles.filter(role=>employees.filter(job=>job===role).length>=capacity(npc,role,wells));
}
function capacity(npc:boolean,role:string,wells:number){
  return npc?1:role==="bartender"?wells:ROLE_SLOT_COUNTS[role]??0;
}

function posting(db:Database,reg:ContentRegistry|undefined,house:string,role:string){
  const row=db.prepare("SELECT region_id,is_npc,owner_character_id FROM restaurants WHERE id=? AND status='active'").get(house);
  if(!row)return;
  const npc=!!row.is_npc;
  const wells=npc || !reg?barSeats(db,house):role==="bartender"?houseBarWells(db,reg,house).length:0;
  const limit=capacity(npc,role,wells);
  if(!limit || npc && !openings(house,[],wells).includes(role))return;
  const used=Number(db.prepare(`SELECT count(*) n FROM employments WHERE restaurant_id=? AND status='active'
    AND role_id=? AND character_id IS NOT ?`).get(house,role,row.owner_character_id!)!.n);
  return {house,role,npc,region:String(row.region_id),owner:row.owner_character_id,vacancies:limit-used};
}
type Job=NonNullable<ReturnType<typeof posting>>;

// Compare unrounded action-weighted means, never the average of shift
// averages. Unrated applicants can take any uncontested opening. Equal
// records, including two newcomers, go in original application order.
function ranked(db:Database,house:string,role:string,now:number){
  return db.prepare(`SELECT a.id,a.character_id AS worker,SUM(g.points)*1.0/SUM(g.samples) AS average
    FROM employment_applications a JOIN characters c ON c.id=a.character_id
    JOIN restaurants r ON r.id=a.restaurant_id
    LEFT JOIN hiring_scores g ON g.character_id=a.character_id AND g.role_id=a.role_id AND g.scored_at BETWEEN ? AND ?
    WHERE a.restaurant_id=? AND a.role_id=? AND a.status='pending'
      AND c.retired_period IS NULL AND (c.home_region_id IS NULL OR c.home_region_id=r.region_id)
      AND c.id IS NOT r.owner_character_id
      AND NOT EXISTS (SELECT 1 FROM employments e WHERE e.character_id=c.id AND e.status='active')
    GROUP BY a.rowid ORDER BY average DESC,a.submitted_at,a.rowid`).all(now-HIRING_WINDOW,now,house,role);
}

export function hiringStatus(db:Database,worker:string,now=Date.now()){
  const grades=db.prepare(`SELECT role_id,SUM(points)*1.0/SUM(samples) average,SUM(samples) samples
    FROM hiring_scores WHERE character_id=? AND scored_at BETWEEN ? AND ? GROUP BY role_id`).all(worker,now-HIRING_WINDOW,now);
  const jobScores=Object.fromEntries(grades.map(g=>[g.role_id,{average:Math.round(Number(g.average)*10)/10,samples:g.samples}]));
  const row=db.prepare(`SELECT a.id,a.restaurant_id AS restaurantId,a.role_id AS roleId,r.name AS restaurantName
    FROM employment_applications a JOIN restaurants r ON r.id=a.restaurant_id
    WHERE a.character_id=? AND a.status='pending' AND r.status='active' ORDER BY a.submitted_at DESC LIMIT 1`).get(worker);
  if(!row)return {jobScores,application:null};
  const queue=ranked(db,String(row.restaurantId),String(row.roleId),now);
  return {jobScores,application:{...row,position:queue.findIndex(a=>a.id===row.id)+1,total:queue.length}};
}

export function withdrawApplications(db:Database,worker:string,now:number,id?:string){
  return db.prepare(`UPDATE employment_applications SET status='withdrawn',decided_at=?
    WHERE character_id=? AND status='pending' AND (? IS NULL OR id=?)`).run(now,worker,id??null,id??null).changes;
}

function fill(db:Database,job:Job,now:number){
  if(job.vacancies<=0)return;
  const {house,role,region,npc}=job;
  let remaining=job.vacancies;
  for(const candidate of ranked(db,house,role,now)){
    const worker=String(candidate.worker);
    if(npc)try{checkOpening(db,house,role,worker);}
    catch(error){
      if(!(error instanceof ApiError) || error.status!==409)throw error;
      db.prepare("UPDATE employment_applications SET status='declined',decided_at=? WHERE id=?").run(now,candidate.id!);
      continue;
    }
    db.prepare(`INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)
      ON CONFLICT(character_id,restaurant_id) DO UPDATE SET region_id=excluded.region_id,role_id=excluded.role_id,
        status='active',hired_at=excluded.hired_at,quit_at=NULL`).run(newId("employment"),worker,house,region,role,now);
    db.prepare("UPDATE employment_applications SET status='accepted',decided_at=? WHERE id=?").run(now,candidate.id!);
    withdrawApplications(db,worker,now);
    if(!--remaining)break;
  }
}

// Called in the transaction releasing a position, including retiring a
// character and changing a crew assignment. No timer or polling required.
export function fillVacancy(db:Database,reg:ContentRegistry|undefined,house:string,role:string,now:number){
  if(!db.prepare("SELECT 1 FROM employment_applications WHERE restaurant_id=? AND role_id=? AND status='pending'").get(house,role))return;
  const job=posting(db,reg,house,role);
  if(job)fill(db,job,now);
}

export function quitJob(db:Database,reg:ContentRegistry|undefined,worker:string,now:number){
  const released=db.prepare("UPDATE employments SET status='quit',quit_at=? WHERE character_id=? AND status='active' RETURNING restaurant_id,role_id")
    .all(now,worker);
  withdrawApplications(db,worker,now);
  for(const row of released)fillVacancy(db,reg,String(row.restaurant_id),String(row.role_id),now);
  return released.length;
}

export function applyForJob(db:Database,reg:ContentRegistry,worker:string,house:string,role:string,note:string,mode:"pending"|"apply"|"wait"){
  const result=transaction(db,()=>{
    if(reg.roleById.get(role)?.employmentMode!=="job")throw new ApiError(400,"Choose an employable role.");
    const venue=db.prepare("SELECT region_id FROM restaurants WHERE id=? AND status='active'").get(house);
    if(!venue)throw new ApiError(404,"Restaurant not found.");
    requireLocalJob(db,worker,String(venue.region_id));
    if(employmentDetails(db,worker))throw new ApiError(409,"Quit your current job first.");
    const job=posting(db,reg,house,role);
    if(!job || job.vacancies<=0 && mode==="apply")
      throw new ApiError(409,!job && role==="bartender"?"This restaurant needs a working bar with clear access on both sides.":"That job isn’t open. Check the current vacancies.");
    if(job.owner===worker)throw new ApiError(409,"Owners can choose their duty when clocking in.");
    if(job.npc)checkOpening(db,house,role,worker,true);
    const now=Date.now();
    if(mode==="wait" && db.prepare(`SELECT 1 FROM employment_applications WHERE character_id=? AND status='pending'
      AND (restaurant_id<>? OR role_id<>?)`).get(worker,house,role))
      throw new ApiError(409,"Withdraw your other application in Jobs first.");
    const row=db.prepare(`INSERT INTO employment_applications(id,restaurant_id,character_id,role_id,note,status,submitted_at)
      VALUES(?,?,?,?,?,'pending',?)
      ON CONFLICT(restaurant_id,character_id,role_id) DO UPDATE SET id=excluded.id,note=excluded.note,
        status='pending',submitted_at=excluded.submitted_at,decided_at=NULL WHERE status<>'pending'`);
    row.run(newId("application"),house,worker,role,note,now);
    const entry=db.prepare("SELECT id,submitted_at FROM employment_applications WHERE restaurant_id=? AND character_id=? AND role_id=?")
      .get(house,worker,role)!;
    if(mode==="pending")return {id:entry.id,restaurantId:house,roleId:role,status:"pending",submittedAt:entry.submitted_at};
    fill(db,job,now);
    const employment=employmentDetails(db,worker);
    if(!employment && mode==="apply"){
      withdrawApplications(db,worker,now,String(entry.id));
      return null;
    }
    return {employment,...hiringStatus(db,worker,now)};
  });
  if(!result)throw new ApiError(409,"Another applicant ranked higher for this job. Apply for the next opening.");
  return result;
}
