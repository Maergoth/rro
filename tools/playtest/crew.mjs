// npm run build:server && node tools/playtest/crew.mjs [--rush] [--full] [--paced | --adaptive] [--cover]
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
import {choose as dish} from "./dish-plan.mjs";

const rush=process.argv.includes("--rush"),full=process.argv.includes("--full");
const paced=process.argv.includes("--paced");
const adaptive=process.argv.includes("--adaptive");
assert.ok(!(adaptive && paced),"Choose one owner policy.");
const cover=process.argv.includes("--cover");
const name=(rush?"rush":"lunch")+(full?"-full":"")+(paced?"-paced":adaptive?"-adaptive":"")+(cover?"-cover":"");
const regionId="us-mid-atlantic";
mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,rush?22:16)});
const reg=loadContent(),db=createDatabase(":memory:",reg);
const live=new LiveService(db,reg,1,1,false,true);
mkdirSync("run/playtest",{recursive:true});
const trace=[],workers=[],outcomes={},errors={};
const log=(second,role,...args)=>trace.push([second,role,...args]);
const rolePlan=role=>({view})=>view.tasks.filter(t=>t.ownerRoleId===role && t.state==="open")
  .sort((a,b)=>b.priority-a.priority || a.createdAt-b.createdAt)[0];
function player(role,choose){
  const username="Team"+role.replace("-","");
  const {account}=signup(db,reg,{username,email:username+"@example.invalid",displayName:username,password:randomUUID()+"9A"});
  const me=account.characterId;
  train(db,reg,me,{starter:true,points:1,skills:[reg.roleById.get(role).skills[4].id],
    strengths:["dexterity","charisma","stamina","intellect","luck"]});
  const stats=outcomes[role]={claims:0,steps:0,misses:0,finished:0,idle:0,activities:{}};
  const worker={account,role,choose,stats,me,waitUntil:0};
  workers.push(worker);
  return worker;
}
// A working owner leaves the first few seconds to the assigned player, then
// runs hot food, seats guests, checks back and clears a backed-up station.
// Never read pending claims, unsensed requests or a coworker's policy.
const budgets=rolePlan("owner");
const owner=player("owner",state=>{
  const budget=budgets(state);
  if(budget || !cover)return budget;
  const {view}=state;
  const help=["server-delivery-seat-match","server-beverage-discovery","server-contextual-greeting",
    "server-seat-order","server-two-bite-check","host-busser-arrival-dialogue","host-busser-reset-sequence",
    "server-dessert-check-read","chef-plate-inspection","cook-knife-prep","dishwasher-soil-treatment"];
  return view.tasks.filter(t=>t.state==="open" && help.includes(t.activityId)
    && view.serverTime-t.createdAt>=4000 && (!t.context.cleanup || view.cleanup.penalty>0))
    .sort((a,b)=>a.dueAt-b.dueAt || help.indexOf(a.activityId)-help.indexOf(b.activityId))[0];
});
player("host-busser",rolePlan("host-busser"));
player("server",service);
player("cook",kitchen);
player("dishwasher",dish);
const house=foundRestaurant(db,reg,owner.account,{name:"The Five Covers",regionId,finance:true});
for(const w of workers.slice(1))db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES (?,?,?,?,?,?)")
  .run(randomUUID(),w.me,house.id,regionId,w.role,Date.now());
const shift=live.openShift(house.id,owner.account,workers.length);
const shiftId=shift.id;
// Short run clips only the service window, preserving opening and overtime.
const close=full?3600:540;
if(!full)db.prepare("UPDATE service_shifts SET closes_at=opened_at+? WHERE id=?").run(close*1000,shiftId);
for(const w of workers)live.join(w.account,shiftId,{kind:"employee",roleId:w.role});
const time=()=>Date.now()-shift.openedAt;
function packet(w,view,second){
  const send=(type,payload,when=time()+310)=>({id:randomUUID(),shiftId,type,payload,issuedAt:shift.openedAt+when});
  if(w===owner && (paced || adaptive) && second===close-120)return [send("shift.seating",{limit:0})];
  if(w===owner && adaptive && view.shift.seatingLimit===8 && view.stockAlert?.minutesLeft){
    log(second,w.role,"forecast",view.stockAlert.free,view.stockAlert.minutesLeft);
    return [send("shift.seating",{limit:3})];
  }
  if(w.waitUntil>time()+999)return [];
  const mine=view.tasks.find(t=>t.claimedByCharacterId===w.me);
  if(!mine){
    w.pan=null;
    const t=w.choose({view,me:w.me,second,last:w.last});
    if(!t){w.stats.idle++;return [];}
    assert.ok(view.tasks.some(v=>v.id===t.id),"Policy must choose an available ticket");
    return [send("task.claim",{taskId:t.id,visual:true})];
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
  const delay=c.kind==="pour"?c.target+300:["scrub","spill","prep"].includes(c.kind)?3900:1950;
  const at=Math.max(time()+50,w.since+delay);
  if(at>=time()+1000)return [];
  return [send("task.action",{...payload,inputs:visualAnswer(c)},at)];
}
function receipt(w,cmd,response,activity,second){
  const {result:r,error}=response;
  if(error){
    errors[error.message]=(errors[error.message]??0)+1;
    log(second,w.role,cmd.type,activity,error.message);
    w.release=cmd.type==="kitchen.start" || cmd.type==="task.action";
    w.pan=null;
    return;
  }
  w.release=false;
  w.last=r;
  w.since=cmd.issuedAt-shift.openedAt;
  w.waitUntil=0;
  if(cmd.type==="shift.seating"){
    log(second,w.role,"seating",r.seatingLimit);
  }else if(cmd.type==="task.claim"){
    w.stats.claims++;
    log(second,w.role,"claim",activity,r.challenge?.kind);
  }else if(cmd.type==="kitchen.start"){
    w.pan=w.heat;
    w.waitUntil=w.since+Math.ceil(r.panScale*w.pan.target);
    log(second,w.role,"heat",activity,w.waitUntil-w.since);
  }else if(cmd.type!=="task.release"){
    w.pan=null;
    w.stats.steps++;
    if(!r.success)w.stats.misses++;
    if(r.completed){
      w.stats.finished++;
      w.stats.activities[activity]=(w.stats.activities[activity]??0)+1;
    }
    log(second,w.role,activity,r.score,r.outcome,r.completed?r.handoff??"done":"next");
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
  log(0,"owner","first order",cart);
  if(paced)live.handleCommand(owner.account,{id:randomUUID(),type:"shift.seating",shiftId,payload:{limit:3}});
  for(let i=0;i<300;i++){
    if(i%45===0)for(const w of workers)live.heartbeat(w.account,shiftId);
    advance();
  }
  let peak=0,peakPenalty=0,ending=0;
  for(let second=300;second<close+500;second++){
    const state=live.snapshot(shiftId);
    if(state.shift.state==="closed"){ending=second;break;}
    peak=Math.max(peak,state.cleanup.dishes);
    peakPenalty=Math.max(peakPenalty,state.cleanup.penalty);
    const closing=state.shift.state==="closing";
    const packets=[],acting=[];
    for(const w of workers){
      if(w.out)continue;
      if(closing && (w.role!=="dishwasher" || !state.tasks.some(t=>t.context.cleanup))){
        live.leave(w.account,shiftId);
        log(second,w.role,"clock out");
        w.out=true;
        continue;
      }
      if(second%30===0)live.heartbeat(w.account,shiftId);
      if(w.waitUntil>time()+999)continue;
      const view=live.view(state,w.me);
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
  const summary={name,close,ending,parties,reviews,peak,peakPenalty,outcomes,errors,
    expired:db.prepare("SELECT activity_id id,count(*) n FROM service_tasks WHERE service_shift_id=? AND state='expired' GROUP BY activity_id").all(shiftId),
    ledger:db.prepare("SELECT category,sum(amount_cents) cents FROM ledger_entries WHERE restaurant_id=? GROUP BY category").all(house.id)};
  writeFileSync("run/playtest/"+name+"-summary.json",JSON.stringify(summary,null,2));
  console.log(JSON.stringify(summary,null,2));
  assert.ok(!Object.keys(errors).some(k=>/out of stock/i.test(k)),"Every accepted order must have stock");
  assert.ok(ending,"A shift must be able to settle");
  assert.ok(reviews.n>0,"At least one real table must finish");
}finally{
  writeFileSync("run/playtest/"+name+".json",JSON.stringify(trace,null,1));
  live.stop();
  db.close();
  mock.timers.reset();
}
