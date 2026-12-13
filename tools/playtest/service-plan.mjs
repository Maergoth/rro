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
  const rank = t=>{
    if(t.dueAt-now<5000)return t.dueAt-now-5000;
    if(t.context?.reorderStage==="call")return 0.5;
    const i=order.indexOf(t.activityId);
    return (i<0?order.length:i)+1;
  };
  const byNeed = (a,b)=>rank(a)-rank(b) || a.createdAt-b.createdAt;
  return open.filter(t=>t.ownerRoleId==="server").sort(byNeed)[0]
    ?? open.filter(t=>t.ownerRoleId==="host-busser" && now-t.createdAt>=5000).sort(byNeed)[0]
    ?? null;
}
