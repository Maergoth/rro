import {SKILL_POINT_XP,transaction} from "./database.js";
import {prepareOnce} from "./statements.js";
import type {ContentRegistry} from "./content.js";
import {ApiError,type Database,type RoleDefinition} from "./types.js";
import {webTalents,skillRankLimit,MAX_SKILL_RANK} from "./web-talents.js";
export {MAX_SKILL_RANK};

// Each action has one primary. Use stable IDs, never the player's current seat.
const groups:Record<string,Record<string,string>>={
  bartender:{fundamentals:"pickup service",mixing:"pour mix garnish",frozen:"blend ice",stock:"restock clean glassware"},
  manager:{fundamentals:"lineup-deployment operations-board close-control",flow:"seating-throttle labor-breaks",people:"guest-recovery coaching-intervention",compliance:"comp-void-control sanitation-walk incident-command incident-reconstruction"},
  server:{fundamentals:"party-pre-read contextual-greeting course-conductor tray-route delivery-seat-match",timing:"beverage-discovery pour-setup",sales:"menu-interview seat-order dessert-check-read split-payment checkout-handoff",recovery:"allergy-confirmation two-bite-check attention-circuit recovery-conversation"},
  dishwasher:{fundamentals:"intake-triage scrape-waste pit-close",flow:"rack-geometry cycle-cadence pit-priority clean-distribution",chemistry:"soil-treatment clean-inspection specialty-ware",reliability:"machine-setup breakage-containment preventative-maintenance"},
  chef:{fundamentals:"line-check availability-control haccp-decision",cuisine:"plate-inspection taste-calibration refire-recovery",expo:"ticket-rail call-acknowledgment pickup-orchestration",leadership:"yield-order-guide waste-review kitchen-coaching"},
  cook:{fundamentals:"product-rotation clean-as-you-go equipment-anomaly",stations:"station-setup heat-control doneness-read allergy-lane",mise:"mise-plan knife-prep batch-scaling plating-assembly",tempo:"pickup-sync station-handoff"},
  "host-busser":{fundamentals:"arrival-dialogue escort-handoff room-scan",door:"reservation-graph wait-forecast seating-graph",room:"table-combine prebus-circuit stack-balance reset-sequence",support:"spill-containment restroom-entry-standard closing-room"}
};
export const actionNode=new Map<string,string>();
for(const [role,branches] of Object.entries(groups))for(const [branch,list] of Object.entries(branches)){
  for(const suffix of list.split(" ")){
    const id=role+"-"+suffix;
    if(actionNode.has(id))throw new Error("Ambiguous primary "+id);
    actionNode.set(id,role+"/"+branch);
  }
}
export const DRINKS="server/timing",BEVERAGE="server-beverage-discovery";
export const primaryLabel=(role:string,branch:string,title:string)=>role+"/"+branch===DRINKS?"Drinks":title;
export function roleTrees(role:RoleDefinition){
  return [{id:"fundamentals",label:"Fundamentals",statId:role.fundamentalStatId},...role.branches];
}
const drinks=[
  {id:"drink-forgiveness",label:"Drink Forgiveness",effect:"Skip the drink ticket. The table gets its drinks with the mains, with no delay penalty."},
  {id:"floater",label:"Floater",effect:"Finish the table’s drink round and their visit for $4 extra per guest."}
];
const skillRanks=prepareOnce("SELECT skill_id,ranks FROM skill_unlocks WHERE character_id=?");
const actionRanks=prepareOnce("SELECT perk,ranks FROM action_perks WHERE character_id=?");
export function ranks(db:Database,id:string){
  const result=new Map<string,number>();
  for(const r of skillRanks(db).all(id))
    result.set(String(r.skill_id),Number(r.ranks));
  for(const r of actionRanks(db).all(id))
    result.set(String(r.perk),(result.get(String(r.perk))??0)+Number(r.ranks));
  return result;
}
export function characterLevel(db:Database,id:string):number {
  return Number(db.prepare("SELECT level FROM characters WHERE id=?").get(id)!.level);
}
export function catalogSkills(reg:ContentRegistry){
  const unique=new Set<string>();
  for(const role of reg.content.roles){
    for(const skill of role.skills)unique.add(skill.id);
    for(const branch of roleTrees(role)){
      const key=role.id+"/"+branch.id;
      for(const p of abilities[key]??[])unique.add(p.id);
      for(const p of webTalents[key]??[])unique.add(p.id);
    }
  }
  return [...unique];
}
export function maxLevel(reg:ContentRegistry){return catalogSkills(reg).reduce((total,id)=>total+skillRankLimit(id),0);}

// Keep each action's source for old saves and task lookups. Pool XP before
// rounding, so partial progress from different jobs in a class carries over.
const classTotals=prepareOnce(`SELECT substr(node,1,instr(node,'/')-1) role,SUM(xp) xp,SUM(spent) spent
  FROM action_progress WHERE character_id=? GROUP BY role`);
const oneClass=prepareOnce("SELECT SUM(xp) xp,SUM(spent) spent FROM action_progress WHERE character_id=? AND node GLOB ?");
const recordAction=prepareOnce(`INSERT INTO action_progress(character_id,node,xp) VALUES(?,?,?)
  ON CONFLICT(character_id,node) DO UPDATE SET xp=xp+excluded.xp`);
function balance(xp:number,spent:number){
  const rank=Math.floor(xp/SKILL_POINT_XP);
  return {xp,rank,points:Math.max(0,rank-spent)};
}
// Several recipe steps contribute to a single completed glass. Only the
// committed handoff pays XP, even when a player retries the same pour.
const barTasks:Record<string,string>={
  fundamentals:"Collect a tray at the pickup rail",
  mixing:"Finish a drink without the blender",
  frozen:"Finish a frozen drink or milkshake",
  stock:"Restock the bar from its reserve"
};
// One independently purchased node per effect. The three steps use the
// original counter so starter choices, saved games and live abilities keep
// their existing IDs. Only this catalogue maps client IDs to stored rows.
type NodeSpec={
  source:string;step:number;
  item:{id:string;label:string;effect:string;tier:string;requires:string;active:boolean};
};
const trees=new WeakMap<ContentRegistry,ReturnType<typeof buildTrees>>();
function buildTrees(reg:ContentRegistry){
  return reg.content.roles.flatMap(role=>roleTrees(role).map(branch=>{
    const key=role.id+"/"+branch.id,label=primaryLabel(role.id,branch.id,branch.label);
    const ids=role.activityIds.filter(a=>actionNode.get(a)===key);
    const actions=role.id==="bartender"?[barTasks[branch.id]!]:ids.map(a=>reg.activityById.get(a)!.label);
    const perks:NodeSpec[]=[];
    function add(source:string,step:number,label:string,effect:string,tier:string,requires:string){
      const id=step===1?source:source+"~"+step;
      perks.push({source,step,item:{id,label,effect,tier,requires,active:tier==="active"}});
      return id;
    }
    const skills=role.skills.filter(s=>s.branch===branch.id);
    const root=skills[0]!.id;
    for(const s of skills){
      // The middle step opens the next technique and an optional mastery.
      const hint=s.id==="cook-stations-4"?" Also improves pan sensing up to its limit.":"";
      const effect=(i:number)=>(s.rankDescriptions?.[i]??((i?"Additional bonus. ":"")+s.description))+hint;
      add(s.id,1,s.label,effect(0),"passive",s.requires?s.requires+"~2":"");
      const practice=add(s.id,2,s.label+" · Practice",effect(1),"practice",s.id);
      add(s.id,3,s.label+" · Mastery",effect(2),"mastery",practice);
    }
    for(const p of abilities[key]??[]){
      add(p.id,1,p.label,p.effect+" One use per shift.","active",root);
      const extra=add(p.id,2,p.label+" · Extra use","Use "+p.label+" twice per shift.","use",p.id);
      add(p.id,3,p.label+" · Reserve use","Use "+p.label+" three times per shift.","use",extra);
    }
    let previous=root;
    for(const p of webTalents[key]??[])previous=add(p.id,1,p.label,p.effect,p.tier,previous);
    return {key,role:role.id,label,statId:branch.statId,actions,ids,perks};
  }));
}
function paths(reg:ContentRegistry){
  if(!trees.has(reg))trees.set(reg,buildTrees(reg));
  return trees.get(reg)!;
}
function balances(db:Database,id:string){
  return new Map(classTotals(db).all(id).map(r=>[String(r.role),balance(Number(r.xp),Number(r.spent))]));
}
function branchState(branch:NodeSpec[],learned:Map<string,number>){
  // A grandfathered purchase keeps its effects. It cannot open a shortcut
  // to a new node while a required step toward the center is still missing.
  const connected=new Set([""]);
  return branch.map(({source,step,item})=>{
    const level=(learned.get(source)??0)>=step?1:0;
    const reachable=connected.has(item.requires);
    if(level&&reachable)connected.add(item.id);
    return {...item,level,maxRank:1,available:!level&&reachable};
  });
}
export function skillWeb(db:Database,reg:ContentRegistry,id:string){
  const learned=ranks(db,id),log=balances(db,id);
  return paths(reg).map(({perks,...branch})=>({
    ...branch,...(log.get(branch.role)??balance(0,0)),perks:branchState(perks,learned)
  }));
}

// Called only inside the one transaction that closes a human ticket.
export function earn(db:Database,id:string,activity:string,guest:boolean){
  const node=actionNode.get(activity);
  if(!node)throw new Error("Unmapped action "+activity);
  const amount=guest?20:10;
  const role=node.split("/")[0]!;
  recordAction(db).run(id,node,amount);
  const row=oneClass(db).get(id,role+"/*")!;
  const xp=Number(row.xp);
  return {node,role,amount,...balance(xp,Number(row.spent)),rankUp:xp%SKILL_POINT_XP<amount};
}
export function specialize(db:Database,reg:ContentRegistry,id:string,body:Record<string,unknown>){
  return transaction(db,()=>{
    const tree=paths(reg),node=tree.find(n=>n.key===body.node);
    const index=node?.perks.findIndex(p=>p.item.id===body.perk)??-1;
    if(!node||index<0)throw new ApiError(400,"Choose a specialization linked to that action.");
    const perk=node.perks[index]!,learned=ranks(db,id);
    if(body.level!==0||(learned.get(perk.source)??0)>=perk.step)
      throw new ApiError(409,"That skill changed. Check your tree before learning it.");
    if(!branchState(node.perks,learned)[index]!.available)
      throw new ApiError(409,"Learn the connected skills leading here first.");
    // Each group mirrors its class balance. Debit a single class just once,
    // preferring the skill's own class before drawing from another one.
    const log=balances(db,id);
    const funded=(n:typeof node)=>(log.get(n.role)?.points??0)>0;
    const source=funded(node)?node:tree.find(funded);
    const paid=body.useGeneral===true
      ? db.prepare(`UPDATE characters SET skill_points=skill_points-1
          WHERE id=? AND skill_points>0 AND EXISTS(SELECT 1 FROM starting_builds WHERE character_id=?)`).run(id,id).changes
      : source && db.prepare(`UPDATE action_progress SET spent=spent+1 WHERE character_id=? AND node=(
        SELECT node FROM action_progress WHERE character_id=? AND node GLOB ?
        ORDER BY xp-spent*? DESC,node LIMIT 1)`).run(id,id,source.role+"/*",SKILL_POINT_XP).changes;
    if(!paid)throw new ApiError(409,"No skill points left.");
    db.prepare(`INSERT INTO action_perks VALUES(?,?,1) ON CONFLICT(character_id,perk) DO UPDATE SET ranks=ranks+1`).run(id,perk.source);
    return {web:skillWeb(db,reg,id),level:characterLevel(db,id),skillPoints:Number(db.prepare("SELECT skill_points FROM characters WHERE id=?").get(id)!.skill_points)};
  });
}
// One entry selects the primary, trigger, unit and magnitude. Each rank adds
// one use per character per shift. Resolve only against authoritative tickets.
type Ability={id:string;label:string;effect:string};
export const abilities:Record<string,Ability[]>={
  [DRINKS]:drinks,
  "host-busser/fundamentals":[
    {id:"warm-welcome",label:"Warm Welcome",effect:"Finish this party's arrival for +6 satisfaction."},
    {id:"honest-wait",label:"Honest Wait",effect:"Finish this party's arrival for 25 extra patience, up to 125."}],
  "cook/stations":[
    {id:"steady-heat",label:"Steady Heat",effect:"Soften each timing miss by 22 on this station ticket."},
    {id:"hot-pass",label:"Hot Pass",effect:"Finish station work to add 20 seconds to the next plate inspection for this party."}],
  "chef/cuisine":[
    {id:"final-touch",label:"Final Touch",effect:"Finish this party's inspection for +5 satisfaction."},
    {id:"signature",label:"Signature Plate",effect:"Serve this plate for $3 extra per guest on departure."}],
  "dishwasher/flow":[
    {id:"deep-rinse",label:"Deep Rinse",effect:"Finish a rack or cycle to restore 5 sanitation, up to 100."},
    {id:"water-saver",label:"Water Saver",effect:"Finish the rack for $20 off shift costs."}],
  "manager/flow":[
    {id:"rally",label:"Rally",effect:"Finish a flow task for 15 extra seconds on every open, unclaimed house task."},
    {id:"room-read",label:"Read the Room",effect:"Finish a flow task for +3 satisfaction at every active table."}],
};
export function uses(db:Database,id:string,shift:string){
  const learned=ranks(db,id),result:Record<string,number>={};
  const counts=new Map(db.prepare("SELECT perk,COUNT(*) n FROM perk_uses WHERE shift_id=? AND character_id=? GROUP BY perk")
    .all(shift,id).map(r=>[String(r.perk),Number(r.n)]));
  for(const p of Object.values(abilities).flat())if(learned.has(p.id))result[p.id]=learned.get(p.id)!-(counts.get(p.id)??0);
  return result;
}
export function activate(db:Database,id:string,shift:string,payload:Record<string,unknown>,advance:(party:string)=>void){
  return transaction(db,()=>{
    const perk=String(payload.perk??"");
    const ticket=db.prepare(`SELECT * FROM service_tasks WHERE id=? AND service_shift_id=? AND phase_index=0 AND action_count=0
      AND state IN ('open','claimed') AND (claimed_by_character_id IS NULL OR claimed_by_character_id=?)`)
      .get(String(payload.taskId??""),shift,id);
    const node=actionNode.get(String(ticket?.activity_id))??"";
    const ability=abilities[node]?.find(p=>p.id===perk);
    const ctx=JSON.parse(String(ticket?.context_json??"{}"));
    if ((ctx.visual || payload.visual === true) && (!ctx.visual || ticket?.claimed_by_character_id !== id))
      throw new ApiError(409,"Claim the visual activity first.");
    if(!ticket||!ability||ctx.guestChallenge||ctx.rivalry||ctx.ability)
      throw new ApiError(409,"Choose an untouched matching ticket without a challenge.");
    if(!(uses(db,id,shift)[perk]!>0))throw new ApiError(409,"No uses left on this shift.");
    const party=db.prepare("SELECT id FROM parties WHERE id=? AND departed_at IS NULL AND service_phase=?").get(ticket.party_id!,ticket.activity_id!);
    if(["warm-welcome","honest-wait","hot-pass","final-touch","signature","drink-forgiveness","floater"].includes(perk)&&!party)
      throw new ApiError(409,"This ability requires a main table order.");
    let message=ability.label+" active. Complete the ticket.";
    const defer=perk==="drink-forgiveness";
    if(node===DRINKS){
      if(ctx.barRound)throw new ApiError(409,"Finish this round at the bar.");
      if(ticket.activity_id!==BEVERAGE||ctx.chainIndex!==2)throw new ApiError(409,"Choose the table's drink order.");
      db.prepare("INSERT INTO drink_orders VALUES(?,?,?,?,0)").run(ticket.party_id!,shift,id,perk);
      message=defer?"Drinks will arrive with the mains.":"Floater active. Serve the upgraded drinks.";
    }
    db.prepare("INSERT INTO perk_uses VALUES(?,?,?,?,0)").run(ticket.id!,shift,id,perk);
    db.prepare("UPDATE service_tasks SET state=?,claimed_by_character_id=?,context_json=?,updated_at=? WHERE id=?")
      .run(defer?"deferred":"claimed",defer?null:id,JSON.stringify({...ctx,ability:perk}),Date.now(),ticket.id!);
    if(defer)advance(String(ticket.party_id));
    return {uses:uses(db,id,shift),message};
  });
}
export function resolvePerk(db:Database,task:any,id:string){
  const use=db.prepare("UPDATE perk_uses SET settled=1 WHERE task_id=? AND character_id=? AND settled=0 RETURNING perk").get(task.id,id);
  const shift=task.service_shift_id,party=task.party_id;
  switch(use?.perk){
    case "warm-welcome":case "final-touch":
      db.prepare("UPDATE parties SET satisfaction=MIN(100,satisfaction+?) WHERE id=?").run(use.perk==="warm-welcome"?6:5,party);break;
    case "honest-wait":db.prepare("UPDATE parties SET patience=MIN(125,patience+25) WHERE id=?").run(party);break;
    case "hot-pass":db.prepare("UPDATE service_tasks SET due_at=due_at+20000 WHERE party_id=? AND activity_id='chef-plate-inspection' AND state='open'").run(party);break;
    case "deep-rinse":db.prepare("UPDATE restaurants SET sanitation=MIN(100,sanitation+5) WHERE id=(SELECT restaurant_id FROM service_shifts WHERE id=?)").run(shift);break;
    case "rally":db.prepare("UPDATE service_tasks SET due_at=due_at+15000 WHERE service_shift_id=? AND party_id IS NULL AND state='open'").run(shift);break;
    case "room-read":db.prepare("UPDATE parties SET satisfaction=MIN(100,satisfaction+3) WHERE service_shift_id=? AND departed_at IS NULL").run(shift);break;
    case "floater":db.prepare("UPDATE drink_orders SET served=1 WHERE party_id=?").run(party);break;
  }
}
export function salesBonuses(db:Database,shift:string){
  const row=db.prepare(`SELECT COALESCE(SUM(CASE WHEN p.departed_at IS NULL THEN 0 WHEN u.perk='floater' THEN 400*p.size
    WHEN u.perk='signature' THEN 300*p.size ELSE 0 END),0) sales,
    COALESCE(SUM(CASE WHEN u.perk='water-saver' THEN 2000 WHEN u.perk='bulk-order' THEN 4500 ELSE 0 END),0) savings
    FROM perk_uses u JOIN service_tasks t ON t.id=u.task_id LEFT JOIN parties p ON p.id=t.party_id
    WHERE u.shift_id=? AND u.settled=1`).get(shift)!;
  return {sales:Number(row.sales),savings:Number(row.savings)};
}
