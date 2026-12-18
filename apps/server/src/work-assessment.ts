import {prepareOnce} from "./statements.js";
import type {Database} from "./types.js";
import type {Challenge} from "./visual-tasks.js";
import {courseItem} from "./meal-sequence.js";
import {courseDish} from "./menu.js";
import {tipReceipts} from "./server-tips.js";

const labels:Record<Challenge["kind"],string>={
  seat:"Seating",reset:"Reset",order:"Order",tray:"Tray",pour:"Pour",scrub:"Scrub",rack:"Rack",
  trash:"Waste",spill:"Spill",maintenance:"Repair",inspect:"Inspection",prep:"Slicing",sear:"Sear",
  staff:"Staffing",dispatch:"Dispatch",restock:"Restock"
};

type Verdict={success:boolean,outcome:string,accuracy?:number,coverage?:number};
type Action={score:number,at:number,characterId?:string,assessment?:Assessment};
type Assessment={
  unit:string,subject:string,action:string,score:number,match:number|null,
  average:number,count:number,plates:number[]
};

// Read the validated input AFTER the action. Searing uses the server's
// measured heat, never a client-supplied duration or the next phase's target.
export function matchPercent(challenge:Challenge,inputs:unknown,result:Verdict) {
  if(!Array.isArray(inputs)||result.outcome==="Time expired")return 0;
  if(challenge.conversation){
    if(challenge.conversation.greeting)return result.accuracy??0;
    if(challenge.conversation.part==="tone")return inputs[0]===challenge.target?100:result.success?65:0;
    const rightItem=inputs[0]===challenge.target || inputs[0]===challenge.conversation.ids[challenge.target];
    return result.success?100:rightItem && challenge.conversation.modifiers.length>0?50:0;
  }
  if(challenge.recipe?.serving)return result.accuracy??0;
  if(challenge.balance)return result.success?result.accuracy??0:0;
  if(challenge.kind==="prep" && result.accuracy!==undefined && result.coverage!==undefined)
    return Math.round(result.accuracy*result.coverage/100);
  if(challenge.mix && inputs[0]!==challenge.sequence[0])return 0;
  if(challenge.kind==="sear"||challenge.kind==="pour"){
    if(challenge.kind==="sear" && result.accuracy!==undefined)return result.accuracy;
    const duration=Number(challenge.mix?inputs.at(-1):inputs[0]);
    const timing=Math.max(0,100*(1-Math.abs(duration-challenge.target)/Math.max(1,challenge.target)));
    if(challenge.brew){
      const heat=Math.max(0,100-5*Math.abs(inputs[1]-challenge.brew.temperatureC));
      const technique=Math.max(0,100*(1-Math.abs(inputs[2]/challenge.sequence[2]!-1)));
      return Math.round((heat+technique+timing)/3);
    }
    const goal=challenge.recipe?.action==="baste"?3:challenge.recipe?.action==="onion"?180:90;
    const loss=challenge.kind==="sear" && inputs.length===2 ? Math.abs(inputs[1]-goal)/goal*.25:0;
    return Math.round(timing*(1-loss));
  }
  if(result.accuracy!==undefined && result.coverage!==undefined)
    return Math.round((result.accuracy+result.coverage)/2);
  if(challenge.kind==="scrub"||challenge.kind==="spill")return 100;
  if(challenge.sequence.length)
    return Math.round(100*challenge.sequence.filter((n,i)=>inputs[i]===n).length/challenge.sequence.length);
  return result.success?100:0;
}

type Ticket={id:string,party_id:string|null,owner_role_id:string,activity_id:string};
export function assessAction(db:Database,task:Ticket,worker:string,context:Record<string,unknown>,
  history:Action[],kind:Challenge["kind"],match:number|null):Assessment {
  const role=task.owner_role_id;
  const table=task.party_id?String(db.prepare("SELECT table_label FROM parties WHERE id=?").get(task.party_id)?.table_label??""):"";
  const service=!!table && (role==="server"||role==="host-busser");
  const plate=!!table && (role==="cook"||role==="chef");
  const meal=courseDish(context.menuId,context.course,context.tomato);
  const dish=courseItem(context.extra)?.label??meal?.label??"Plate";
  const number=(context.plate?" #"+context.plate:"")+(Number(context.courses)>1?" · Course "+context.course:"");
  const job=service?(role==="server"?"Service":"Hosting"):plate?dish+number:labels[kind];
  const unit=service?role+"/"+task.party_id:task.id;
  const subject=[table,context.reorderStage&&plate?"Extra "+job:job].filter(Boolean).join(" · ");
  const own=history.filter(entry=>entry.characterId===worker);
  let sum=own.reduce((n,entry)=>n+entry.score,0),count=own.length;
  if(service){
    // Other tickets at this table, excluding the current one and all work
    // done by another employee or the house. A new visit gets a fresh key.
    const prior=db.prepare(`SELECT COUNT(*) n, SUM(json_extract(step.value,'$.score')) total
      FROM service_tasks t JOIN json_each(t.history_json) step
      WHERE t.party_id=? AND t.owner_role_id=? AND t.id<>?
        AND json_extract(step.value,'$.characterId')=?`).get(task.party_id,role,task.id,worker)!;
    sum+=Number(prior.total??0);count+=Number(prior.n);
  }
  const plates:number[]=[];
  if(task.activity_id==="chef-plate-inspection" && task.party_id && !context.guestChallenge){
    const inspection=history.reduce((sum,s)=>sum+s.score,0)/history.length;
    // Only completed pans in this course can be part of a visible inspection.
    const cooked=db.prepare(`SELECT score_total,action_count FROM service_tasks
      WHERE party_id=? AND activity_id='cook-heat-control' AND state='completed' AND action_count>0
      AND json_extract(context_json,'$.plate') IS NOT NULL
      AND json_extract(context_json,'$.calledAt') IS ?
      AND json_extract(context_json,'$.dinnerTray') IS ?
      AND COALESCE(json_extract(context_json,'$.course'),1)=?
      AND COALESCE(json_extract(context_json,'$.recook'),0)=?
      ORDER BY json_extract(context_json,'$.plate')`).all(task.party_id,Number(context.calledAt)||null,Number(context.dinnerTray)||null,Number(context.course)||1,Number(!!context.recook));
    for(const p of cooked)plates.push(Math.round((inspection+Number(p.score_total)/Number(p.action_count))/2));
  }
  const step=kind==="sear"?meal?.heat[history.length-1]:null;
  const action=step==="baste"?"Butter baste":step==="onion"?"Finish onions":labels[kind];
  return {unit,subject,action,match,score:history.at(-1)!.score,average:Math.round(sum/count),count,plates};
}

const scoredWork=prepareOnce(`SELECT history_json FROM service_tasks WHERE service_shift_id=?
    AND action_count>0 AND instr(history_json,?)>0 ORDER BY updated_at DESC,rowid DESC`);

const shiftWork=prepareOnce(`SELECT history_json FROM service_tasks WHERE service_shift_id=?
  AND action_count>0 AND instr(history_json,'"assessment"')>0 ORDER BY updated_at DESC,rowid DESC`);

// A worker can help with a task that somebody else completes. Read each
// history once per publication and group by the actual actor on each step.
export function shiftAssessments(db:Database,shift:string){
  const byWorker=new Map<string,Action[]>();
  for(const row of shiftWork(db).all(shift)){
    for(const action of (JSON.parse(String(row.history_json)) as Action[]).reverse()){
      if(!action.characterId || !action.assessment)continue;
      const steps=byWorker.get(action.characterId)??[];
      steps.push(action);
      byWorker.set(action.characterId,steps);
    }
  }
  return byWorker;
}

// Rebuild a private summary on reconnect. No task context, active orders,
// timing, inspection keys, guest traits or future phases leave the server.
export function scorecard(db:Database,shift:string,worker:string,published?:ReturnType<typeof shiftAssessments>){
  const actions=published?published.get(worker)??[]:scoredWork(db).all(shift,worker)
    .flatMap(row=>(JSON.parse(String(row.history_json)) as Action[]).reverse());
  let sum=0,count=0;
  const latest=new Map<string,{at:number,entry:Assessment}>();
  for(const action of actions){
    if(action.characterId!==worker||!action.assessment)continue;
    const entry=action.assessment;
    count++;sum+=action.score;
    if((latest.get(entry.unit)?.at??-1)<action.at)latest.set(entry.unit,{at:action.at,entry});
  }
  const entries=Array.from(latest.values()).sort((a,b)=>b.at-a.at).slice(0,24).map(row=>row.entry);
  const receipts=tipReceipts(db,shift,worker,entries.filter(e=>e.unit.startsWith("server/")).map(e=>e.unit.slice(7)));
  const recent=entries.map(e=>receipts.has(e.unit)?{...e,receipt:receipts.get(e.unit)}:e);
  return {average:count?Math.round(sum/count):null,count,recent};
}

// Quality drives the matching dimension. Other dimensions, room comfort,
// waits, misses and service recovery can still change the final review.
export function assessVisit(db:Database,partyId:string,dimensions:Record<string,number>,byRole:Record<string,string>) {
  const rows=db.prepare(`SELECT owner_role_id,SUM(score_total) points,SUM(action_count) steps
    FROM service_tasks WHERE party_id=? AND state='completed' AND action_count>0
      AND activity_id<>'host-busser-reset-sequence' GROUP BY owner_role_id`).all(partyId);
  const results=new Map<string,{points:number,steps:number}>();
  for(const row of rows){
    const name=byRole[String(row.owner_role_id)]??"service";
    const result=results.get(name)??{points:0,steps:0};
    result.points+=Number(row.points);result.steps+=Number(row.steps);
    results.set(name,result);
  }
  for(const [name,{points,steps}] of results){
    const stars=Math.max(1,Math.min(5,points/steps/20));
    dimensions[name]=Math.round(100*(.7*stars+.3*(dimensions[name]??3.6)))/100;
  }
}
