// A server protects hot plates, then the first round. Deadlines override
// preference so an old check never waits behind a row of fresh arrivals.
const order = [
  "server-delivery-seat-match", "server-beverage-discovery",
  "server-contextual-greeting", "server-seat-order", "server-two-bite-check",
  "server-split-payment", "server-dessert-check-read",
];

export function choose({view,me}) {
  const mine = view.tasks.find(t=>t.state==="claimed" && t.claimedByCharacterId===me);
  if(mine)return mine;
  const now = view.serverTime;
  const open = view.tasks.filter(t=>t.state==="open" && !t.claimedByCharacterId);
  const staffed=new Set(view.presences.filter(p=>p.kind==="employee" && p.roleId==="server").map(p=>p.characterId));
  const busy=new Set(view.tasks.map(t=>t.claimedByCharacterId).filter(Boolean));
  const hostFree=view.presences.some(p=>p.kind==="employee" && p.roleId==="host-busser" && !busy.has(p.characterId));
  const rank = t=>{
    if(t.dueAt-now<5000)return t.dueAt-now-5000;
    if(t.context?.reorderStage==="call")return 0.5;
    const lead=t.context?.assignedServerId,pick=t.context?.suggestedServerId;
    // A choice in this replay only. The live game never reserves a table.
    // Give another active Server first look at a fresh ticket, then help.
    if(pick && pick!==me && now-t.createdAt<1000)return Infinity;
    if(lead && lead!==me && staffed.has(lead)){
      const wait=t.activityId==="server-delivery-seat-match"?(busy.has(lead)?0:2000):(busy.has(lead)?4000:7000);
      if(now-t.createdAt<wait)return Infinity;
    }
    const i=order.indexOf(t.activityId);
    return (i<0?order.length:i)+1+(lead===me || pick===me?-.25:0);
  };
  const byNeed = (a,b)=>rank(a)-rank(b) || a.createdAt-b.createdAt;
  return open.filter(t=>t.ownerRoleId==="server" && Number.isFinite(rank(t))).sort(byNeed)[0]
    ?? open.filter(t=>t.ownerRoleId==="host-busser" && (now-t.createdAt>=(hostFree?12000:5000) || t.dueAt-now<5000)).sort(byNeed)[0]
    ?? null;
}
