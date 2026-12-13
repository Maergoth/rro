import {randomUUID} from "node:crypto";
import {training} from "./training.js";
import {ranks} from "./mastery.js";
import {kitchenRank} from "./perception.js";
import {challengeKind, judgeStep, visualChallenge} from "./visual-tasks.js";
import type {ContentRegistry} from "./content.js";
import {ApiError, type Database} from "./types.js";

// Practice uses the same puzzle generator, role assistance and judge as live
// work. These ephemeral examples never create a ticket, move money or grant XP.
type Ticket = Parameters<typeof challengeKind>[0];

export function practice(db:Database,reg:ContentRegistry,id:string,body:Record<string,unknown>) {
  const profile=training(db,reg,id);
  if (profile.starter) throw new ApiError(409,"Choose starting skills before practicing.");
  const role=profile.roles.find(r=>r.id===body.roleId);
  if(!role)throw new ApiError(400,"Select a role.");
  const choices=new Map<string,Ticket>();
  for(const activity of reg.content.activities){
    if(activity.roleId!==role.id)continue;
    const ticket:Ticket={id:"",activity_id:activity.id,owner_role_id:role.id as Ticket["owner_role_id"],phase_index:0};
    choices.set(challengeKind(ticket),ticket);
  }
  if(body.kind===undefined)return {kinds:[...choices.keys()]};
  const task=choices.get(String(body.kind));
  if(!task) throw new ApiError(400,"Select a station for this role.");
  const checking=body.inputs!==undefined;
  const now=Date.now();
  const stamp=checking?Number(body.started):now;
  if(!Number.isSafeInteger(stamp)||stamp>now||typeof body.example!=="string"&&checking)
    throw new ApiError(400,"Start a new practice example.");
  task.id=checking?String(body.example):randomUUID();
  const resist=profile.roles.filter(r=>r.spent>0).length;
  const challenge=visualChallenge(task,{visualMastery:role.mastery,visualResist:resist,visualSenseRank:kitchenRank(ranks(db,id),role.id)});
  if(checking)return judgeStep(challenge,body.inputs,now-stamp,resist);
  return {example:task.id,started:stamp,challenge};
}
