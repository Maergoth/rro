// Line cook. Finish a claimed step before starting fresh work. When a
// double is working, keep the second plate close to the first. The chef
// can work the pass during a rush. Cover it while the grill is quiet.
export function choose({view,me}) {
  const work=view.tasks.filter(t=>["cook","chef"].includes(t.ownerRoleId));
  const hand=work.find(t=>t.claimedByCharacterId===me);
  if(hand)return hand;
  const rank=t=>{
    if(t.activityId==="cook-heat-control") {
      if(view.kitchen?.available===0)return Infinity;
      return t.context?.quantity>1 ? 0 : 1;
    }
    if(t.activityId==="cook-knife-prep")return 2;
    if(t.activityId==="chef-plate-inspection")return 3;
    return t.ownerRoleId==="cook"?4:5;
  };
  return work.filter(t=>t.state==="open" && Number.isFinite(rank(t)))
    .sort((a,b)=>rank(a)-rank(b) || a.createdAt-b.createdAt || b.priority-a.priority)[0] ?? null;
}
