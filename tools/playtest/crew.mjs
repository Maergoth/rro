// npm run build:server && node tools/playtest/crew.mjs [--rush] [--full] [--paced | --adaptive] [--cover] [--two-servers] [--all-roles] [--coordinated] [--visit] [--neglect]
// Run in its own process. No sockets, save directory or live clock changes.
// Each policy receives its own filtered player view before anyone acts.
// All players submit, then the real shared frame resolver and simulation run.
import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import {mkdirSync,writeFileSync} from "node:fs";
import {mock} from "node:test";
import {loadContent} from "../../dist/server/content.js";
import {createDatabase} from "../../dist/server/database.js";
import {signup} from "../../dist/server/auth.js";
import {foundRestaurant} from "../../dist/server/layout-service.js";
import {LiveService} from "../../dist/server/live-service.js";
import {starterBasket,orderProteins} from "../../dist/server/protein-stock.js";
import {train} from "../../dist/server/training.js";
import {visualAnswer} from "../../tests/visual-inputs.mjs";
import {choose as kitchen} from "./kitchen-plan.mjs";
import {choose as service} from "./service-plan.mjs";
import * as pit from "./dish-plan.mjs";

import {challengeKind} from "../../dist/server/visual-tasks.js";

const coordinated=process.argv.includes("--coordinated");
const allRoles=process.argv.includes("--all-roles");
const rush=process.argv.includes("--rush"),full=process.argv.includes("--full");
const paced=process.argv.includes("--paced");
const adaptive=process.argv.includes("--adaptive");
assert.ok(!(adaptive && paced),"Choose one owner policy.");
const cover=process.argv.includes("--cover");
const visit=process.argv.includes("--visit"),neglect=process.argv.includes("--neglect");
const two=process.argv.includes("--two-servers");
const name=(coordinated?"coordinated-":"")+(allRoles?"seven-":"")+(rush?"rush":"lunch")+(full?"-full":"")+(paced?"-paced":adaptive?"-adaptive":"")+(cover?"-cover":"")+(two?"-two-servers":"")+(visit?"-visit":"")+(neglect?"-neglect":"");
const regionId="us-mid-atlantic";
mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,rush?22:16)});
const reg=loadContent(),db=createDatabase(":memory:",reg);
const live=new LiveService(db,reg,1,1,false,true);
// Use the same pricing and competing venues as Career, without its real clock.
if(allRoles)live.estimateRivals=true;
mkdirSync("run/playtest",{recursive:true});
const trace=[],workers=[],outcomes={},errors={};
const log=(second,role,...args)=>trace.push([second,role,...args]);
const rolePlan=role=>({view})=>view.tasks.filter(t=>t.ownerRoleId===role && t.state==="open")
  .sort((a,b)=>b.priority-a.priority || a.createdAt-b.createdAt)[0];
function player(role,choose,key=role){
  const username="Team"+key.replace("-","");
  const {account}=signup(db,reg,{username,email:username+"@example.invalid",displayName:username,password:randomUUID()+"9A"});
  const me=account.characterId;
  train(db,reg,me,{starter:true,points:1,skills:[reg.roleById.get(role).skills[4].id],
    strengths:["dexterity","charisma","stamina","intellect","luck"]});
  const stats=outcomes[key]={onTicket:0,ownTicket:0,longestGap:0,lostClaims:0,claims:0,steps:0,misses:0,finished:0,idle:0,activities:{}};
  const worker={account,role,key,index:workers.length,choose,stats,me,waitUntil:0};
  workers.push(worker);
  return worker;
}
// The host owns the deed. The manager can offer service recovery but
// has no title. The seven-player run adds a second cook to six jobs.
const owner=player("host-busser",rolePlan("host-busser"));
player("manager",rolePlan("manager"));
player("server",service);
const cookPlan=args=>{
  // In coordinated runs give a staffed Chef first look at plating. This is
  // the test Cook's voluntary policy, never a reservation on a real ticket.
  const {view}=args;
  if(!coordinated || !view.presences.some(p=>p.roleId==="chef" && p.kind==="employee"))return kitchen(args);
  const tasks=view.tasks.filter(t=>t.ownerRoleId!=="chef" || view.serverTime-t.createdAt>=4000);
  return kitchen({...args,view:{...view,tasks}});
};
player("cook",cookPlan);
player("dishwasher",pit.choose);
if(allRoles){
  player("chef",rolePlan("chef"));
  player("cook",cookPlan,"cook2");
}
if(two)player("server",service,"server2");
const house=foundRestaurant(db,reg,owner.account,{name:"The Five Covers",regionId,finance:true});
for(const w of workers.slice(1))db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES (?,?,?,?,?,?)")
  .run(randomUUID(),w.me,house.id,regionId,w.role,Date.now());
const shift=live.openShift(house.id,owner.account,workers.length);
const shiftId=shift.id;
// Short run clips only the service window, preserving opening and overtime.
// The abbreviated run still needs time for cooking, dining and checkout.
const close=full?3600:2400;
if(!full)db.prepare("UPDATE service_shifts SET closes_at=opened_at+? WHERE id=?").run(close*1000,shiftId);
for(const w of workers)live.join(w.account,shiftId,{kind:"employee",roleId:w.role});
const time=()=>Date.now()-shift.openedAt;
function packet(w,view,second){
  const send=(type,payload,when=time()+310)=>({id:randomUUID(),shiftId,type,payload,issuedAt:shift.openedAt+when});
  if(w===owner && adaptive && view.shift.seatingLimit===8 && view.stockAlert?.minutesLeft){
    log(second,w.key,"forecast",view.stockAlert.free,view.stockAlert.minutesLeft);
    return [send("shift.seating",{limit:3})];
  }
  if(w.waitUntil>time()+999)return [];
  const mine=view.tasks.find(t=>t.claimedByCharacterId===w.me);
  if(!mine){
    w.pan=null;
    if(coordinated && w.role==="manager"){
      const care=view.parties.find(p=>p.recovery?.eligible);
      if(care && care.id===w.considering && second>=w.respondAt){
        const offer=care.recovery.options.find(o=>o.id==="apology");
        w.considering=null;
        return [send("manager.recover",{partyId:care.id,choice:offer.id,
          preview:{dimension:care.recovery.dimension,offset:offer.offset,costCents:offer.costCents}})];
      }
      if(care && care.id!==w.considering){
        w.considering=care.id;
        w.respondAt=second+2;
      }
    }
    const suggestion=view.tasks.find(t=>t.id===view.support?.id);
    const t=w.choose({view,me:w.me,second,last:w.last}) ??
      (w===owner && cover && (!neglect || !suggestion?.context.surface) ||
        w.role==="dishwasher" && !neglect && suggestion?.context.surface ? suggestion : undefined);
    if(!t){w.stats.idle++;return [];}
    assert.ok(view.tasks.some(v=>v.id===t.id),"Policy must choose an available ticket");
    // Give each worker a different reaction time per second. Packet order
    // must not make the first role listed win every simultaneous contest.
    const offset=180+((second*137+(w.index*241))%601);
    const option=w.role==="dishwasher"?pit.claim?.({view,task:t,me:w.me,second}):undefined;
    return [send("task.claim",{taskId:t.id,visual:true,...option},time()+offset)];
  }
  const payload={taskId:mine.id,phase:mine.phaseIndex};
  if(w.release)return [send("task.release",payload)];
  if(w.pan)return [send("kitchen.turn",{...payload,rotation:w.pan.rotation},Math.max(time()+10,w.waitUntil))];
  const c=mine.challenge??mine.steps?.[mine.phaseIndex]?.challenge;
  if(!c)throw Error("No current challenge for "+mine.activityId);
  if(c.kind==="sear"){
    w.heat={target:c.target,rotation:visualAnswer(c)[1]};
    return [send("kitchen.start",payload)];
  }
  // Complete a real stroke/placement sequence at a human-scale cadence.
  // This models a practiced player. It doesn't measure mouse difficulty.
  const delay=c.conversation?c.conversation.readMs+1400:c.turnover?(c.turnover.spotless?1700:1100+c.turnover.guests*620+(c.turnover.covers?1150:0)):c.kind==="pour"?c.target+300:["scrub","spill","prep"].includes(c.kind)?3900:1950;
  const at=Math.max(time()+50,w.since+delay);
  if(at>=time()+1000)return [];
  return [send("task.action",{...payload,inputs:visualAnswer(c)},at)];
}
function receipt(w,cmd,response,activity,second){
  const {result:r,error}=response;
  if(error){
    if(cmd.type==="task.claim")w.stats.lostClaims++;
    errors[error.message]=(errors[error.message]??0)+1;
    log(second,w.key,cmd.type,activity,error.message);
    w.release=cmd.type==="kitchen.start" || cmd.type==="task.action";
    w.pan=null;
    return;
  }
  w.release=false;
  w.last=r;
  w.since=cmd.issuedAt-shift.openedAt;
  w.waitUntil=0;
  if(cmd.type==="manager.recover"){
    w.stats.apologies=(w.stats.apologies??0)+1;
    log(second,w.key,"apology",r.dimension);
  }else if(cmd.type==="shift.seating"){
    log(second,w.key,"seating",r.seatingLimit);
  }else if(cmd.type==="task.claim"){
    w.stats.claims++;
    log(second,w.key,"claim",activity,r.challenge?.kind);
  }else if(cmd.type==="kitchen.start"){
    w.pan=w.heat;
    w.waitUntil=w.since+Math.ceil(r.panScale*w.pan.target);
    log(second,w.key,"heat",activity,w.waitUntil-w.since);
  }else if(cmd.type!=="task.release"){
    w.pan=null;
    w.stats.steps++;
    if(!r.success)w.stats.misses++;
    if(r.completed){
      w.stats.finished++;
      w.stats.activities[activity]=(w.stats.activities[activity]??0)+1;
    }
    log(second,w.key,activity,r.score,r.outcome,r.completed?r.handoff??"done":"next");
  }
}
function advance(){
  mock.timers.tick(1000);
  live.tick();
}
try{
  assert.ok(shift.prepUntil);
  const view=live.view(live.snapshot(shiftId),owner.me);
  assert.equal(view.stockAlert?.free,0);
  const cart=starterBasket(db,reg,house.id);
  const delivery=orderProteins(db,house.id,owner.me,{items:cart.items,requestId:randomUUID(),firstOrder:true});
  assert.equal(delivery.receipt.totalCents,cart.totalCents);
  assert.equal(delivery.receipt.instant,true);
  const deed=db.prepare("SELECT c.name AS holder,c.active_role_id AS job FROM restaurants r JOIN characters c ON r.id=? AND c.id=r.owner_character_id").get(house.id);
  assert.equal(deed.job,owner.role);
  log(0,owner.key,"first order",cart);
  if(paced || adaptive)live.handleCommand(owner.account,{id:randomUUID(),type:"shift.seating",shiftId,
    payload:{limit:paced?3:8,lastSeatingMinutes:2}});
  if(visit)db.prepare("INSERT INTO sanitation_visits(shift_id,hour,due_at) VALUES(?,0,?)")
    .run(shiftId,shift.openedAt+(full?1800:460)*1000);
  for(let i=0;i<300;i++){
    if(i%45===0)for(const w of workers)live.heartbeat(w.account,shiftId);
    advance();
  }
  let peak=0,peakPenalty=0,ending=0,pressureSeconds=0,runout=0;
  for(let second=300;second<close+500;second++){
    const state=live.snapshot(shiftId);
    if(state.shift.state==="closed"){ending=second;break;}
    peak=Math.max(peak,state.cleanup.dishes);
    peakPenalty=Math.max(peakPenalty,state.cleanup.penalty);
    if(state.cleanup.penalty>0)pressureSeconds++;
    const closing=state.shift.state==="closing";
    const packets=[],acting=[];
    for(const w of workers){
      if(w.out)continue;
      if(closing && (w.role!=="dishwasher" || !state.tasks.some(t=>t.context.cleanup))){
        live.leave(w.account,shiftId);
        log(second,w.key,"clock out");
        w.out=true;
        continue;
      }
      if(second%30===0)live.heartbeat(w.account,shiftId);
      // Count one occupied second for a claimed ticket, including passive heat.
      // Time spent managing the room without a ticket is deliberately separate.
      if(!closing){
        const held=state.tasks.find(t=>t.claimedByCharacterId===w.me);
        if(held){
          w.stats.onTicket++;
          if(held.ownerRoleId===w.role)w.stats.ownTicket++;
          w.gap=0;
        }else{
          w.gap=(w.gap??0)+1;
          w.stats.longestGap=Math.max(w.stats.longestGap,w.gap);
        }
      }
      if(w.waitUntil>time()+999)continue;
      const view=live.view(state,w.me);
      if(w===owner && !closing && view.stockAlert?.free===0)runout++;
      const commands=packet(w,view,second);
      if(commands.length){
        packets.push({account:w.account,commands});
        acting.push(w);
      }
    }
    mock.timers.tick(1000);
    if(packets.length){
      const replies=live.resolveFrame(shiftId,packets,false);
      replies.forEach(([response],i)=>{
        const cmd=packets[i].commands[0];
        const activity=state.tasks.find(t=>t.id===cmd.payload.taskId)?.activityId;
        receipt(acting[i],cmd,response,activity,second);
      });
    }
    live.tick();
  }
  const parties=db.prepare("SELECT state, COUNT(*) n, sum(size) covers FROM parties WHERE service_shift_id=? GROUP BY state").all(shiftId);
  const reviews=db.prepare("SELECT COUNT(*) n, round(avg(rating),2) average FROM restaurant_reviews WHERE restaurant_id=?").get(house.id);
  const tips=workers.filter(w=>w.role==="server").map(w=>({server:w.key,...db.prepare(
    "SELECT COUNT(*) tables,COALESCE(SUM(tip_cents),0) cents FROM server_tips WHERE character_id=? AND shift_id=?"
  ).get(w.me,shiftId)}));
  const surfaces=db.prepare(`SELECT state,count(*) n FROM service_tasks WHERE service_shift_id=?
    AND json_extract(context_json,'$.surface') IS NOT NULL GROUP BY state`).all(shiftId);
  const inspection=JSON.parse(db.prepare("SELECT result_json FROM sanitation_visits WHERE shift_id=?").get(shiftId)?.result_json??"null");
  const sanitation=db.prepare("SELECT sanitation FROM restaurants WHERE id=?").get(house.id).sanitation;
  const guests=db.prepare(`SELECT count(*) diners,COUNT(DISTINCT CASE WHEN g.chair_noticed THEN g.party_id END) complaints
    FROM guest_standards g JOIN parties p ON p.id=g.party_id WHERE p.service_shift_id=?`).get(shiftId);
  const special=db.prepare(`SELECT p.special_guest AS kind,COUNT(*) AS parties,SUM(p.size) AS covers,
    ROUND(AVG(v.rating),2) AS stars,ROUND(AVG(t.percent),1) AS avgTip,MIN(t.percent) AS minTip,MAX(t.percent) AS maxTip
    FROM parties p JOIN restaurant_reviews v ON v.party_id=p.id LEFT JOIN server_tips t ON t.party_id=p.id
    WHERE p.service_shift_id=? GROUP BY p.special_guest`).all(shiftId);
  const ratings=db.prepare(`SELECT v.rating AS rating,SUM(p.size) AS diners
    FROM parties p JOIN restaurant_reviews v ON v.party_id=p.id
    WHERE p.service_shift_id=? AND p.special_guest!='friend' GROUP BY v.rating ORDER BY v.rating DESC`).all(shiftId);
  const venue=db.prepare(`SELECT 100+friend_bonus_bp AS chanceBp,inspection_warning_until AS warningUntil,
    rating FROM restaurants WHERE id=?`).get(house.id);
  // Include NPC work and expired tickets, even when a human worker never saw them.
  const issued=db.prepare(`SELECT owner_role_id role,activity_id id,count(*) n,
    sum(state='completed') completed,sum(state='expired') expired
    FROM service_tasks WHERE service_shift_id=? GROUP BY owner_role_id,activity_id ORDER BY owner_role_id,activity_id`).all(shiftId)
    .map(r=>({...r,game:challengeKind({owner_role_id:r.role,activity_id:r.id})}));
  const meals=db.prepare(`SELECT count(*) deliveries,
    count(*) FILTER(WHERE json_extract(context_json,'$.recook')=1) remakes,
    count(*) FILTER(WHERE json_extract(context_json,'$.mealLateSeconds')>0) late,
    count(*) FILTER(WHERE json_extract(context_json,'$.tomato')=1) starters,
    count(*) FILTER(WHERE json_extract(context_json,'$.mealInGrace')=1) insideGrace,
    count(*) FILTER(WHERE json_extract(context_json,'$.mealWaitPenalty')>0) waitLoss,
    MAX(ROUND((completed_at-json_extract(context_json,'$.orderedAt'))/1000.0,1)) longestSeconds,
    count(*) FILTER(WHERE json_extract(context_json,'$.lampLoss')>0) faded,
    SUM(COALESCE(json_extract(context_json,'$.returnedPlates'),0)) returned,
    SUM(COALESCE(json_extract(context_json,'$.unavailablePlates'),0)) unavailable
    FROM service_tasks WHERE service_shift_id=? AND activity_id='server-delivery-seat-match'
    AND state='completed' AND json_extract(context_json,'$.orderedAt') IS NOT NULL`).get(shiftId);
  const summary={name,deed,duties:Object.fromEntries(workers.map(w=>[w.key,w.role])),issued,meals,special,ratings,venue,surfaces,inspection,sanitation,guests,close,ending,parties,reviews,peak,peakPenalty,pressureSeconds,runout,tips,outcomes,errors,
    expired:db.prepare("SELECT activity_id id,count(*) n FROM service_tasks WHERE service_shift_id=? AND state='expired' GROUP BY activity_id").all(shiftId),
    ledger:db.prepare("SELECT category,sum(amount_cents) cents FROM ledger_entries WHERE restaurant_id=? GROUP BY category").all(house.id)};
  writeFileSync("run/playtest/"+name+"-summary.json",JSON.stringify(summary,null,2));
  console.log(JSON.stringify(summary,null,2));
  assert.ok(tips.reduce((s,r)=>s+r.tables,0)<=reviews.n,"A table may only tip once");
  assert.ok(!Object.keys(errors).some(k=>/out of stock/i.test(k)),"Every accepted order must have stock");
  for(const row of special)if(row.kind==="friend"){
    assert.ok(row.stars>=4.5);
    if(row.avgTip!==null)assert.equal(row.minTip,30);
  }
  assert.ok(ending,"A shift must be able to settle");
  assert.ok(reviews.n>0,"At least one real table must finish");
}finally{
  writeFileSync("run/playtest/"+name+".json",JSON.stringify(trace,null,1));
  live.stop();
  db.close();
  mock.timers.reset();
}
