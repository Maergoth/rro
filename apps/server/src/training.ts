import {transaction} from "./database.js";
import {offerStartingCar} from "./starting-car.js";
import {ApiError,type Database,type RoleDefinition} from "./types.js";
import type {ContentRegistry} from "./content.js";

import {EFFECTS as effectText,ranks,primaryLabel} from "./mastery.js";
export const dutyName=(role:RoleDefinition)=>role.id==="owner"?"Business":role.label;


export function training(db:Database,reg:ContentRegistry,id:string){
  const character=db.prepare("SELECT xp,skill_points FROM characters WHERE id=?").get(id)!;
  const unlocks=ranks(db,id);
  const additional=db.prepare("SELECT node,spent FROM action_progress WHERE character_id=?").all(id);
  const base=new Set(db.prepare("SELECT skill_id FROM skill_unlocks WHERE character_id=?").all(id).map(r=>String(r.skill_id)));
  const progress=new Map(db.prepare("SELECT role_id,level FROM role_progress WHERE character_id=?").all(id).map(r=>[String(r.role_id),Number(r.level)]));
  const roles=reg.content.roles.filter(r=>r.kind==="base").map(role=>{
    const learned=role.skills.filter(s=>unlocks.has(s.id));
    const cost=(branch?:string)=>role.skills.reduce((sum,s)=>sum+((!branch||s.branch===branch)&&base.has(s.id)?s.cost:0),0)
      +additional.reduce((sum,row)=>sum+((branch?row.node===role.id+"/"+branch:String(row.node).startsWith(role.id+"/"))?Number(row.spent):0),0);
    const spent=cost();
    const focus=role.branches.map(b=>({label:primaryLabel(role.id,b.id,b.label),points:cost(b.id)})).sort((a,b)=>b.points-a.points);
    const branch=focus[0] && focus[0].points>(focus[1]?.points??0) ? focus[0].label : "";
    const effects:Record<string,number>={};
    for(const s of learned)effects[s.effect.type]=(effects[s.effect.type]??0)+(unlocks.get(s.id)??0);
    const count=(kind:string)=>effects[kind]??0;
    const level=progress.get(role.id)??1;
    const practice=Math.min(6,level-1);
    const mastery=Math.min(16,practice+Math.min(6,spent)+Math.floor(spent/6));
    return {id:role.id,label:dutyName(role),spent,branch,level,mastery,
      score:mastery-8+count("capstone"),controlled:count("speed"),risk:2*count("capacity"),
      late:count("perception")+2*count("stress"),miss:2*(count("safety")+count("recovery")),
      cover:Math.max(0,18-mastery-count("handoff")-3*count("cross-training"))};
  });
  const sorted=roles.slice().sort((a,b)=>b.spent-a.spent);
  const best=sorted[0]!;
  const classLabel=!best.spent?"Rookie":best.spent===sorted[1]?.spent?"All-rounder":
    best.label+(best.branch?" · "+best.branch:"");
  const starter=!db.prepare("SELECT 1 FROM starting_builds WHERE character_id=?").get(id)
    && character.xp===0 && character.skill_points===5 && !unlocks.size;
  return {starter,classLabel,roles,effectText};
}

// The client can mix all seven trees. Check the complete ordered purchase before
// writing any skills, so the character cannot lose a point on partial failure.
export function train(db:Database,reg:ContentRegistry,id:string,body:Record<string,unknown>,carSeed?:string){
  return transaction(db,()=>{
    const profile=training(db,reg,id);
    if(!profile.starter)throw new ApiError(409,"Spend action points from your skill tree.");
    const points=Number(db.prepare("SELECT skill_points FROM characters WHERE id=?").get(id)!.skill_points);
    if(body.starter!==profile.starter || body.points!==points)throw new ApiError(409,"Your training changed. Reopen Skills.");
    const choices=body.skills;
    if(!Array.isArray(choices)||choices.length>points||choices.length<1)throw new ApiError(400,"Choose skills within your budget.");
    const owned=new Set(db.prepare("SELECT skill_id FROM skill_unlocks WHERE character_id=?").all(id).map(r=>String(r.skill_id)));
    let spent=0;
    const purchases=choices.map(key=>{
      const role=reg.content.roles.find(r=>r.skills.some(s=>s.id===key));
      const skill=role?.skills.find(s=>s.id===key);
      if(!role||!skill||owned.has(key)||(skill.requires&&!owned.has(skill.requires)))
        throw new ApiError(409,"Choose each skill once, in branch order.");
      owned.add(key);
      spent+=skill.cost;
      return {role:role.id,key,cost:skill.cost};
    });
    if(spent>points || (profile.starter && spent!==5))throw new ApiError(409,"Spend exactly five points to start. Later choices may use fewer.");
    if(profile.starter){
      const strengths=body.strengths;
      if(!Array.isArray(strengths)||strengths.length!==2||new Set(strengths).size!==2||
        strengths.some(k=>!reg.content.attributes.some(a=>a.id===k)))throw new ApiError(400,"Select two different strengths.");
      db.prepare("UPDATE character_attributes SET value=CASE WHEN attribute_id IN (?,?) THEN 75 ELSE 50 END WHERE character_id=?")
        .run(strengths[0],strengths[1],id);
      db.prepare("INSERT INTO starting_builds VALUES(?,?)").run(id,Date.now());
      offerStartingCar(db,id,carSeed);
      // Stable sort preserves the first chosen tree when two roles tie on cost.
      const investment=new Map<string,number>();
      for(const p of purchases)investment.set(p.role,(investment.get(p.role)??0)+p.cost);
      const role=[...investment].sort((a,b)=>b[1]-a[1])[0]![0];
      db.prepare("INSERT INTO style_profiles(character_id,role_id) VALUES(?,?)").run(id,role);
      db.prepare("UPDATE characters SET active_role_id=? WHERE id=?").run(role,id);
    }
    for(const p of purchases)db.prepare("INSERT INTO skill_unlocks VALUES(?,?,?,?)").run(id,p.role,p.key,Date.now());
    db.prepare("UPDATE characters SET skill_points=skill_points-? WHERE id=?").run(spent,id);
    return training(db,reg,id);
  });
}
