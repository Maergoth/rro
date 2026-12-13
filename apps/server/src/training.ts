import {STARTER_SKILL_POINTS,STARTER_STAT_POINTS,transaction} from "./database.js";
import {BASE_ATTRIBUTE} from "./attributes.js";
import {offerStartingCar} from "./starting-car.js";
import {ApiError,type Database,type RoleDefinition} from "./types.js";
import type {ContentRegistry} from "./content.js";

import {ranks,primaryLabel} from "./mastery.js";
export const dutyName=(role:RoleDefinition)=>role.id==="owner"?"Business":role.label;


export function training(db:Database,reg:ContentRegistry,id:string){
  const character=db.prepare("SELECT xp,skill_points FROM characters WHERE id=?").get(id)!;
  const unlocks=ranks(db,id);
  const additional=db.prepare("SELECT node,spent FROM action_progress WHERE character_id=?").all(id);
  const base=new Map(db.prepare("SELECT skill_id,ranks FROM skill_unlocks WHERE character_id=?").all(id).map(r=>[String(r.skill_id),Number(r.ranks)]));
  const roles=reg.content.roles.filter(r=>r.kind==="base").map(role=>{
    const learned=role.skills.filter(s=>unlocks.has(s.id));
    const cost=(branch?:string)=>role.skills.reduce((sum,s)=>sum+((!branch||s.branch===branch)?s.cost*(base.get(s.id)??0):0),0)
      +additional.reduce((sum,row)=>sum+((branch?row.node===role.id+"/"+branch:String(row.node).startsWith(role.id+"/"))?Number(row.spent):0),0);
    const spent=cost();
    const focus=role.branches.map(b=>({label:primaryLabel(role.id,b.id,b.label),points:cost(b.id)})).sort((a,b)=>b.points-a.points);
    const branch=focus[0] && focus[0].points>(focus[1]?.points??0) ? focus[0].label : "";
    const effects:Record<string,number>={};
    for(const s of learned)effects[s.effect.type]=(effects[s.effect.type]??0)+(unlocks.get(s.id)??0);
    const count=(kind:string)=>effects[kind]??0;
    // Spending determines the class label only. Bonuses come from the
    // individual perks the player chose, never from a level or total spend.
    return {id:role.id,label:dutyName(role),spent,branch,
      score:count("capstone"),controlled:count("speed"),risk:2*count("capacity"),
      opener:2*count("opener"),finish:2*count("finish"),correct:count("correct"),
      pourMs:40*count("pour"),scrubMs:400*count("scrub"),
      late:2*count("stress"),miss:2*(count("safety")+count("recovery")),
      resist:count("safety"),cover:Math.max(0,18-count("handoff")-3*count("cross-training"))};
  });
  const sorted=roles.slice().sort((a,b)=>b.spent-a.spent);
  const best=sorted[0]!;
  const classLabel=!best.spent?"Rookie":best.spent===sorted[1]?.spent?"All-rounder":
    best.label+(best.branch?" · "+best.branch:"");
  const starter=!db.prepare("SELECT 1 FROM starting_builds WHERE character_id=?").get(id)
    && character.xp===0 && character.skill_points===STARTER_SKILL_POINTS && !unlocks.size;
  return {starter,classLabel,roles};
}

// Each repeated stat ID adds one point. Only the initial rank of a single
// passive is free. Later ranks use points earned in that skill's tree.
export function train(db:Database,reg:ContentRegistry,id:string,body:Record<string,unknown>,carSeed?:string){
  return transaction(db,()=>{
    const profile=training(db,reg,id);
    if(!profile.starter)throw new ApiError(409,"Spend earned skill points in their own tree.");
    if(body.starter!==profile.starter || body.points!==STARTER_SKILL_POINTS)throw new ApiError(409,"Your training changed. Reopen Skills.");
    const choices=body.skills;
    if(!Array.isArray(choices)||choices.length!==STARTER_SKILL_POINTS)throw new ApiError(400,"Choose one starting skill.");
    const role=reg.content.roles.find(r=>r.kind==="base"&&r.skills.some(s=>s.id===choices[0]));
    const skill=role?.skills.find(s=>s.id===choices[0]);
    if(!role||!skill||skill.requires||skill.cost!==1||role.skills.find(s=>s.branch===skill.branch)!==skill)
      throw new ApiError(400,"Choose the first passive skill in a path.");
    const strengths=body.strengths;
    if(!Array.isArray(strengths)||strengths.length!==STARTER_STAT_POINTS)
      throw new ApiError(400,"Spend all five stat points.");
    const values=new Map<string,number>(reg.content.attributes.map(a=>[String(a.id),BASE_ATTRIBUTE]));
    for(const key of strengths){
      if(!values.has(key))throw new ApiError(400,"Choose a valid stat for each point.");
      values.set(key,values.get(key)!+1);
    }
    const setStat=db.prepare("UPDATE character_attributes SET value=? WHERE character_id=? AND attribute_id=?");
    for(const [key,value] of values)setStat.run(value,id,key);
    db.prepare("INSERT INTO starting_builds VALUES(?,?)").run(id,Date.now());
    offerStartingCar(db,id,carSeed);
    db.prepare("INSERT INTO style_profiles(character_id,role_id) VALUES(?,?)").run(id,role.id);
    db.prepare("INSERT INTO skill_unlocks(character_id,role_id,skill_id,unlocked_at) VALUES(?,?,?,?)").run(id,role.id,skill.id,Date.now());
    db.prepare("UPDATE characters SET active_role_id=?,skill_points=0 WHERE id=?").run(role.id,id);
    return training(db,reg,id);
  });
}
