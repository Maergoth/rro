// Isolated career playthrough. Build the server, then run this file from the repo root.
// No fabricated tickets or backlog. Only hiring is set up ahead of time.
import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import {mock} from "node:test";
import {signup} from "../../dist/server/auth.js";
import {closet} from "../../dist/server/closet.js";
import {kitchenPenalty} from "../../dist/server/cleanup.js";
import {loadContent} from "../../dist/server/content.js";
import {createDatabase} from "../../dist/server/database.js";
import {LiveService} from "../../dist/server/live-service.js";
import {lootOffers} from "../../dist/server/shift-loot.js";
import {buyStartingCar} from "../../dist/server/starting-car.js";
import {train} from "../../dist/server/training.js";
import {claim,choose} from "./dish-plan.mjs";

const midday=process.argv.includes("--midday");
const trace=process.argv.includes("--trace");
const cover=process.argv.includes("--cover");
const reg=loadContent(),start=Date.UTC(2027,0,7,midday?17:22);
mock.timers.enable({apis:["Date"],now:start});
let seed=974;
const random=Math.random;
Math.random=()=>((seed=Math.imul(seed,1664525)+1013904223>>>0)/4294967296);
const db=createDatabase(":memory:",reg);
const live=new LiveService(db,reg,1,1,false,true);

// Visit clusters in a short path, releasing and repositioning on bare porcelain.
// Omit contacts that would not clear any new dirt, as the real client does.
function sweep(c) {
  const distance=(a,b)=>Math.hypot(a%512-b%512,Math.floor(a/512)-Math.floor(b/512));
  let at=220*512+230,dots=[...c.sequence],length=0;
  const points=[];
  while(dots.length){
    const closest=dots.reduce((a,b)=>distance(a,at)<distance(b,at)?a:b);
    length+=distance(at,closest);
    points.push(closest);
    at=closest;
    dots=dots.filter(p=>distance(at,p)>c.scrubRadius);
  }
  return {inputs:points,seconds:Math.ceil(1+length/260)};
}

function play(c) {
  if(c.kind==="spill" || c.kind==="scrub")return sweep(c);
  if(c.kind==="maintenance")return {inputs:[c.target],seconds:4};
  if(c.kind==="prep"){
    const inputs=[];
    for(let n=0;n<c.sequence.length;n+=2){
      const [a,b]=c.sequence.slice(n,n+2);
      inputs.push(a,(a+b)/2,b);
    }
    return {inputs,seconds:Math.ceil(inputs.length/2)};
  }
  assert.ok(["rack","trash","reset"].includes(c.kind));
  return {inputs:[...c.sequence],seconds:3};
}

try {
  const {account}=signup(db,reg,{username:"DishRow",displayName:"Row",email:"row@example.invalid",password:randomUUID()});
  const me=account.characterId;
  train(db,reg,me,{starter:true,points:1,skills:["dishwasher-chemistry-1"],
    strengths:["stamina","stamina","stamina","dexterity","dexterity"]});
  buyStartingCar(db,reg,me,{bike:true});
  const restaurant="rr-bellwether";
  db.prepare(`INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at)
    SELECT ?,?,id,region_id,'dishwasher',? FROM restaurants WHERE id=?`).run(randomUUID(),me,start,restaurant);
  const shiftId=live.openShift(restaurant,null).id;
  live.join(account,shiftId,{kind:"employee",roleId:"dishwasher"});
  const visit=(action,itemId)=>closet(db,reg,me,{shiftId,action,itemId}).stock.find(s=>s.id===itemId);
  const nozzle=visit("borrow","dish-high-pressure-nozzle");
  assert.ok(nozzle.mine);
  const send=(type,payload)=>live.handleCommand(account,{id:randomUUID(),shiftId,type,payload});
  const read=()=>live.view(live.snapshot(shiftId),me);
  const status=()=>db.prepare("SELECT dishes,trash,spills,maintenance,covers FROM shift_cleanup WHERE shift_id=?").get(shiftId);
  const info=(label,data)=>console.log(label,JSON.stringify(data));
  info("Open",{location:restaurant,service:read().shift.service,nozzle:nozzle.mine});
  let active=null,second=0,waiting=0,last=null,missed=false,wrong=false,lateShift=null;
  let lastDone=0,longestIdle=0,pressured=0,capped=0,partial=0,full=0,worked=0,quickRacks=0,pansCleared=0;
  const totals={},peak={dishes:0,trash:0,spills:0,maintenance:0,penalty:0},seen=new Set();
  for(;second<=4500;second++){
    if(second){
      mock.timers.tick(1000);
      if(second%20===0)live.heartbeat(account,shiftId);
      live.tick();
    }
    const w=status();
    const penalty=kitchenPenalty(db,shiftId,"cook");
    for(const key in peak)peak[key]=Math.max(peak[key],key==="penalty"?penalty:w[key]);
    if(second<3600 && penalty>0)pressured++;
    if(second<3600 && penalty===18)capped++;
    if(second%600===0)info("At "+second,{...w,penalty,totals});
    if(second===3600)lateShift=read().cleanup;
    if(second>=3600 && !w.dishes && !w.trash && !w.spills && !w.maintenance)break;
    if(active){
      if(second<3600)worked++;
      if(second<waiting)continue;
      const {taskId,phase,inputs}=active;
      if(!missed && active.kind==="scrub"){
        // Try to finish with a dirty rim before sweeping back.
        assert.throws(()=>send("task.action",{taskId,phase,inputs:inputs.slice(0,-1)}),{status:400});
        missed=true;
        info("Incomplete wipe rejected",{second,phase});
        waiting++;
        continue;
      }
      if(!wrong && active.kind==="trash"){
        inputs[0]=(inputs[0]+1)%3;
        wrong=true;
      }
      last=send("task.action",{taskId,phase,inputs});
      if(trace || !seen.has(active.kind) || !last.success)info("Played",{second,phase,kind:active.kind,inputs:inputs.length,
        outcome:last.outcome,score:last.score,bonus:last.attributeBonus,support:last.gearStats,
        remaining:status()[active.queue],cleared:last.cleared,restored:last.kitchenBefore===undefined?undefined:last.kitchenBefore-last.kitchenAfter,growth:last.growth});
      if(last.completed){
        pansCleared+=last.pansCleared??0;
        totals[active.kind]=(totals[active.kind]??0)+1;
        seen.add(active.kind);
        active=null;
        lastDone=second;
      }else{
        const c=read().tasks.find(t=>t.id===taskId).challenge;
        const next=play(c);
        active={...active,phase:last.nextPhaseIndex,inputs:next.inputs};
        waiting=second+next.seconds;
      }
      continue;
    }
    const view=read();
    // Exercise the non-emergency cover decision once while the pit can spare a pair of hands.
    const help=cover && !penalty && !w.spills && !w.maintenance &&
      view.tasks.find(t=>t.state==="open" && t.partyId && ["prep","reset"].includes(t.challengeKind) && !seen.has(t.challengeKind));
    const pick=help || choose({view,me,second,last});
    if(!pick)continue;
    longestIdle=Math.max(longestIdle,second-lastDone);
    const options=claim({view,task:pick});
    const {challenge:c,phaseIndex:phase}=send("task.claim",{taskId:pick.id,visual:true,...options});
    if(options.dishMethod)quickRacks++;
    const queue=pick.context.cleanup;
    if(queue==="dishes" || queue==="trash")w[queue]<(queue==="dishes"?18:16)?partial++:full++;
    if(trace || !seen.has(c.kind))info("Claim",{second,event:pick.context.event,kind:c.kind,task:pick.label,
      age:(view.serverTime-pick.createdAt)/1000,queue:w[queue],reporter:pick.context.reporter,incident:pick.incidentId,spots:c.sequence.length,radius:c.scrubRadius});
    const next=play(c);
    active={taskId:pick.id,kind:c.kind,phase,inputs:next.inputs,queue};
    waiting=second+next.seconds;
  }
  const end=read();
  info("Totals",{worked,longestIdle,totals,quickRacks,pansCleared,pressured,capped,peak,full,partial,lateShift,
    afterCloseSeconds:second-3600,remaining:end.cleanup,progress:end.rewardProgress});
  live.leave(account,shiftId);
  for(let i=0;i<=182;i++){
    if(db.prepare("SELECT state FROM service_shifts WHERE id=?").get(shiftId).state==="closed")break;
    mock.timers.tick(1000);
    live.tick();
  }
  info("Exit",{ledger:db.prepare("SELECT category,amount_cents cents FROM ledger_entries WHERE reference_id=? AND category LIKE 'closing-%'").all(shiftId),
    player:db.prepare("SELECT xp,cash_cents FROM characters WHERE id=?").get(me),
    offers:lootOffers(db,reg,me).map(o=>[o.item.name,o.priceCents]),
    unresolved:db.prepare("SELECT COUNT(*) n FROM incidents WHERE service_shift_id=? AND state<>'resolved'").get(shiftId).n,
    served:db.prepare("SELECT COUNT(*) parties,SUM(size) covers FROM parties WHERE service_shift_id=? AND departed_at IS NOT NULL").get(shiftId)});
} finally {
  live.stop();
  db.close();
  Math.random=random;
  mock.timers.reset();
}
