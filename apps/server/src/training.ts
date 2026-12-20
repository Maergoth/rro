import {prepareOnce} from "./statements.js";
import {STARTER_SKILL_POINTS,STARTER_STAT_POINTS,transaction} from "./database.js";
import {BASE_ATTRIBUTE,characterAttributes} from "./attributes.js";
import {offerStartingCar,paySetupFee} from "./starting-car.js";
import {ApiError,type Database,type RoleDefinition} from "./types.js";
import type {ContentRegistry} from "./content.js";

import {abilities,ranks,primaryLabel,roleTrees} from "./mastery.js";

const characterPoints=prepareOnce("SELECT xp,skill_points FROM characters WHERE id=?");
const actionSpending=prepareOnce("SELECT node,spent FROM action_progress WHERE character_id=?");
const learnedRanks=prepareOnce("SELECT skill_id,ranks FROM skill_unlocks WHERE character_id=?");
const starterBuild=prepareOnce("SELECT 1 FROM starting_builds WHERE character_id=?");

function roleEffects(role:RoleDefinition,unlocks:Map<string,number>,luck:number){
  const effects:Record<string,number>={};
  const bar:Record<string,number>={};
  for(const s of role.skills){
    if(!unlocks.has(s.id))continue;
    const rank=unlocks.get(s.id)??0,type=s.effect.type;
    effects[type]=(effects[type]??0)+rank;
    if(role.id==="bartender")bar[type]=(bar[type]??0)+rank*s.effect.value;
  }
  const count=(kind:string)=>effects[kind]??0;
  return {...(role.id==="bartender"?{bar}:{}),
    score:count("capstone"),controlled:count("speed"),risk:2*count("capacity"),
    opener:2*count("opener"),finish:2*count("finish"),correct:count("correct"),
    pourMs:40*count("pour"),scrubRank:count("scrub"),
    late:2*count("stress"),miss:2*(count("safety")+count("recovery")),
    resist:Math.min(100,10*(luck+count("safety"))),cover:Math.max(0,18-count("handoff")-3*count("cross-training"))};
}

// Challenge previews need only the learned effects for the roles on
// visible tasks. Do not rebuild the character's full training screen.
export function previewEffects(reg:ContentRegistry,attributes:ReturnType<typeof characterAttributes>,unlocks:Map<string,number>){
  const luck=attributes.find(a=>a.attributeId==="luck");
  const invested=luck?Math.max(0,Math.round(luck.value-(luck.homeBonus??0))-BASE_ATTRIBUTE):0;
  const effects=new Map<string,ReturnType<typeof roleEffects>>();
  return (id:string)=>{
    const role=reg.roleById.get(id);
    if(!role || role.kind!=="base")return;
    if(!effects.has(id))effects.set(id,roleEffects(role,unlocks,invested));
    return effects.get(id);
  };
}

export function training(db:Database,reg:ContentRegistry,id:string,
  attributeValues:ReturnType<typeof characterAttributes> = characterAttributes(db,id)){
  // Only permanent investments power a learned tree. Gear contributes to the
  // separate role-wide attribute calculation, never to this bonus or Luck.
  const invested=new Map(attributeValues.map(a=>[a.attributeId,Math.max(0,Math.round(a.value-(a.homeBonus??0))-BASE_ATTRIBUTE)]));
  const luck=invested.get("luck")??0;
  const character=characterPoints(db).get(id)!;
  const unlocks=ranks(db,id);
  const spending=new Map(actionSpending(db).all(id)
    .map(r=>[String(r.node),Number(r.spent)]));
  const base=new Map(learnedRanks(db).all(id).map(r=>[String(r.skill_id),Number(r.ranks)]));
  const roles=reg.content.roles.filter(r=>r.kind==="base").map(role=>{
    const learned=role.skills.filter(s=>unlocks.has(s.id));
    // Starter ranks are separate from earned points. The latter include
    // active abilities and are already counted once in action_progress.
    for(const skill of learned){
      const key=role.id+"/"+(skill.branch??"fundamentals");
      spending.set(key,(spending.get(key)??0)+skill.cost*(base.get(skill.id)??0));
    }
    const treeBonus:Record<string,number>={};
    let spent=0;
    const focus=roleTrees(role).map(b=>{
      const key=role.id+"/"+b.id;
      // Flexible milestone points buy the same benefits as earned ranks.
      const bought=learned.reduce((n,s)=>n+((s.branch??"fundamentals")===b.id?(unlocks.get(s.id)??0):0),0)
        +(abilities[key]??[]).reduce((n,p)=>n+(unlocks.get(p.id)??0),0);
      const points=Math.max(bought,spending.get(key)??0);
      spent+=points;
      treeBonus[key]=points>0 ? invested.get(b.statId)??0 : 0;
      return {id:b.id,label:primaryLabel(role.id,b.id,b.label),points};
    }).filter(b=>b.id!=="fundamentals").sort((a,b)=>b.points-a.points);
    const branch=focus[0] && focus[0].points>(focus[1]?.points??0) ? focus[0].label : "";
    return {id:role.id,label:role.label,spent,branch,treeBonus,...roleEffects(role,unlocks,luck)};
  });
  const sorted=roles.slice().sort((a,b)=>b.spent-a.spent);
  const best=sorted[0]!;
  const classLabel=!best.spent?"Rookie":best.spent===sorted[1]?.spent?"All-rounder":
    best.label+(best.branch?" · "+best.branch:"");
  const starter=!starterBuild(db).get(id)
    && character.xp===0 && character.skill_points===STARTER_SKILL_POINTS && !unlocks.size;
  return {starter,classLabel,roles};
}

// Each repeated stat ID adds one point. Only the initial rank of a single
// passive is free. Later ranks use points earned in that skill's tree.
export function train(db:Database,reg:ContentRegistry,id:string,body:Record<string,unknown>,carSeed?:string){
  return transaction(db,()=>{
    if(!db.prepare("SELECT 1 FROM characters WHERE id=? AND length(trim(name))>=2").get(id))throw new ApiError(409,"Choose your character name in the creator first.");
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
    // A worker who already owns transport skips the commute step.
    if(!offerStartingCar(db,id,carSeed))paySetupFee(db,id);
    db.prepare("INSERT INTO style_profiles(character_id,role_id) VALUES(?,?)").run(id,role.id);
    db.prepare("INSERT INTO skill_unlocks(character_id,role_id,skill_id,unlocked_at) VALUES(?,?,?,?)").run(id,role.id,skill.id,Date.now());
    db.prepare("UPDATE characters SET active_role_id=?,skill_points=0 WHERE id=?").run(role.id,id);
    return training(db,reg,id);
  });
}
