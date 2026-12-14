import type {Snapshot} from "./types.js";

// Only read the observer's filtered view. Never hint at unsensed calls or pans.
// A suggestion neither claims a task nor reserves it for the helper.
export function suggestCover(s:Snapshot,id:string){
  const me=s.presences.find(p=>p.characterId===id && p.kind==="employee");
  if(!me || s.shift.state!=="open" || s.shift.closedTraining || s.trainingTables.some(t=>t.characterId===id))return;
  const owned=s.tasks.some(t=>t.claimedByCharacterId===id ||
    (t.state==="open" && t.ownerRoleId===me.roleId && !(t.context as any).surface));
  if(owned)return;
  // The request never bypasses the caller's or recipient's perception.
  // Workers with their own tickets still get the normal queue, not a pop-up.
  if(s.managerCallId && me.roleId!=="manager" && s.tasks.some(t=>
      t.id===s.managerCallId && t.state==="open" && !t.claimedByCharacterId))
    return {id:s.managerCallId,reason:"Manager requested cover"};
  const free=(role:unknown)=>s.presences.some(p=>p.roleId===role && p.kind==="employee"
    && !s.tasks.some(t=>t.claimedByCharacterId===p.characterId));
  const options=[];
  for(const t of s.tasks){
    if(t.claimedByCharacterId || t.state!=="open" || typeof t.createdAt!=="number")continue;
    const age=s.serverTime-t.createdAt;
    if(age<4000)continue;
    const c=t.context as {cleanup?:string;surface?:string};
    const busy=!free(t.ownerRoleId);
    let rank=0,reason="";
    if(c.cleanup==="spills"){rank=9;reason="Clear the wet floor";}
    else if(c.cleanup==="maintenance"){rank=8;reason="Restore equipment";}
    else if(c.cleanup && s.cleanup.penalty>0){rank=7;reason="Relieve the kitchen backlog";}
    else if(c.surface){
      const mark=s.sanitation?.stations.find(r=>r.key===c.surface);
      const restroomHost=me.roleId==="host-busser" && c.surface.startsWith("restroom");
      if(!mark || (me.roleId!=="dishwasher" && !restroomHost && !busy && age<12000))continue;
      rank=mark.loss>=4?6:1;
      reason=c.surface.startsWith("chairs:")?"Guests may notice crumbs":mark.loss>=4?"Inspection risk":mark.mess;
    }else if(t.activityId==="server-delivery-seat-match" && (busy || age>=8000)){
      rank=5;reason="Food waiting on the pass";
    }else if((busy && age>=8000 || age>=14000) && [
      "server-beverage-discovery","server-contextual-greeting","server-seat-order","server-two-bite-check",
      "server-dessert-check-read","host-busser-arrival-dialogue","host-busser-reset-sequence","cook-knife-prep",
      "chef-plate-inspection"].includes(String(t.activityId))){
      rank=3;reason="A table is waiting";
    }
    if(rank)options.push({id:String(t.id),rank,age,reason});
  }
  const pick=options.sort((a,b)=>b.rank-a.rank || b.age-a.age)[0];
  if(pick)return {id:pick.id,reason:pick.reason};
}
