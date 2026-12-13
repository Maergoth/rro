// Pit policy for a shared shift. Reads only player-visible information.
// Finish the current load, protect the floor, then clear the biggest source
// of kitchen pressure. Hold a partial batch briefly if a teammate needs help.
export function claim({view,task}){
  const w=view.cleanup;
  if(task.context.surface || task.context.cleanup!=="dishes" || task.challengeKind!=="scrub" || task.actionCount ||
      task.context.ability || w.dishes>24 || w.pans || view.tasks.some(t=>t.context.cleanup==="dishes" && t.challengeKind==="rack"))
    return {};
  // Use a fast tableware rack only if it will clear everything. Mixed loads
  // go to the sponge. No extra ticket or time spent on an empty station.
  return {dishMethod:"rack"};
}

export function choose({view,me}) {
  const tasks=view.tasks.filter(t=>!t.context.surface && (t.state==="open" || t.claimedByCharacterId===me));
  const inHand=tasks.find(t=>t.claimedByCharacterId===me);
  if(inHand)return inHand;
  const w=view.cleanup;
  if(!w || view.shift.prepUntil || view.shift.closedTraining)return null;
  const closing=view.shift.state==="closing" || view.shift.closesAt-view.serverTime<40_000;
  const age=t=>(view.serverTime-t.createdAt)/1000;
  const value=t=>{
    const q=t.context.cleanup;
    if(q==="spills")return 100;
    if(q==="maintenance")return 98;
    if(q==="dishes" || q==="trash"){
      const waiting=w[q];
      const full=waiting>=(q==="dishes"?18:16);
      const urgent=closing || w.penalty>0 || full || age(t)>=24 || (q==="dishes" && !w.pans && waiting>=8);
      return urgent ? 50+Math.min(waiting,20)+Math.min(age(t)/3,25)+(t.challengeKind==="rack"?2:0) : 0;
    }
    if(closing || w.penalty>0 || !t.partyId || age(t)<8)return 0;
    if(t.activityId==="host-busser-reset-sequence")return 30;
    if(t.activityId==="cook-knife-prep" && age(t)>=12)return 20;
    return 0;
  };
  return tasks.filter(t=>value(t)>0).sort((a,b)=>value(b)-value(a) || a.createdAt-b.createdAt)[0]??null;
}
