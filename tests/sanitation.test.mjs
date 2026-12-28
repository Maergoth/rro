import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import test from "node:test";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {foundRestaurant,getFurnitureEffects} from "../dist/server/layout-service.js";
import {LiveService} from "../dist/server/live-service.js";
import {setMenu} from "../dist/server/menu.js";
import {orderProteins} from "../dist/server/protein-stock.js";
import {freeTables} from "../dist/server/floor-visits.js";
import {suggestCover} from "../dist/server/support.js";
import {applyPaidCleaning,useBasin,useRestroom,useStation} from "../dist/server/sanitation.js";
import {schedule,setSchedule} from "../dist/server/operations.js";
import {midnight,worldDate} from "../dist/server/calendar.js";
import {PREP_MS} from "../dist/server/shift-prep.js";
import {train} from "../dist/server/training.js";
import {visualAnswer} from "./visual-inputs.mjs";

const reg=loadContent(),HOUR=3600000;
const cleanRoom={paper:24,towels:24,soap:24,capacity:24,cleanliness:100};
function houseShift(t,{hours=1,role="manager",stock=false}={}){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  const db=createDatabase(":memory:",reg);
  let live=new LiveService(db,reg,1,1,false,true);
  t.after(()=>{live.stop();db.close()});
  const {account}=signup(db,reg,{username:"FloorLead",displayName:"FloorLead",email:"lead@test.invalid",password:randomUUID()});
  const me=account.characterId;
  train(db,reg,me,{starter:true,points:1,skills:[reg.roleById.get("manager").skills[4].id],
    strengths:["intellect","charisma","stamina","dexterity","luck"]});
  const house=foundRestaurant(db,reg,account,{regionId:"us-mid-atlantic",name:"Busy Corner",finance:true}).id;
  if(stock){
    setMenu(db,house,me,{mains:["house"],drinks:["soda"],bulk:false,pricing:"standard"});
    orderProteins(db,house,me,{requestId:randomUUID(),firstOrder:true,items:[{protein:"patty",portions:25}]});
  }
  let shift=live.openShift(house,account,1,hours);
  const join=()=>live.join(account,shift.id,{kind:"employee",roleId:role}).snapshot;
  join();
  const read=()=>live.view(live.snapshot(shift.id),me);
  const tick=ms=>{t.mock.timers.tick(ms);live.heartbeat(account,shift.id);live.tick()};
  // Fix only the hidden appointment, leaving the visit, queue, report and bill
  // to the real timed service. Null represents a booked hour with no visit.
  const schedule=(afterPrep,hour=0)=>db.prepare("INSERT INTO sanitation_visits(shift_id,hour,due_at) VALUES(?,?,?)")
    .run(shift.id,hour,afterPrep===null?null:shift.openedAt+PREP_MS+afterPrep);
  const appointments=()=>db.prepare("SELECT * FROM sanitation_visits WHERE shift_id=? ORDER BY hour").all(shift.id);
  const restart=()=>{
    live.leave(account,shift.id);
    live.stop();
    live=new LiveService(db,reg,1,1,false,true);
    return join();
  };
  const send=(type,payload,id=randomUUID())=>live.handleCommand(account,{id,type,shiftId:shift.id,payload});
  const use=(station,n)=>useStation(db,house,station,live.offerWipe(shift.id),n);
  const soil=station=>db.prepare("SELECT uses FROM station_soil WHERE restaurant_id=? AND station=?").get(house,station)?.uses;
  const sanitation=()=>db.prepare("SELECT sanitation FROM restaurants WHERE id=?").get(house).sanitation;
  const close=()=>{
    live.leave(account,shift.id);
    t.mock.timers.tick(shift.closesAt-Date.now());
    live.tick();
    assert.equal(live.snapshot(shift.id).shift.state,"closed");
  };
  const next=()=>{
    shift=live.openShift(house,account,1,1);
    return join();
  };
  return {db,house,account,get live(){return live},get id(){return shift.id},read,tick,schedule,appointments,restart,send,use,soil,sanitation,close,next};
}

test("restroom supplies and cleanliness survive a restart, the cleaning bill and next shift's prep",t=>{
  const s=houseShift(t,{role:"host-busser"});
  // Existing saves only track shared uses. Preserve them on the first separate basin use.
  s.db.prepare("INSERT INTO station_soil(restaurant_id,station,label,uses) VALUES (?,'restroom-supplies','',3)").run(s.house);
  assert.deepEqual(s.read().sanitation.restroom,{...cleanRoom,paper:21,towels:21,soap:21});
  const offer=s.live.offerWipe(s.id);
  useBasin(s.db,s.house,offer);
  useRestroom(s.db,s.house,offer,16);
  const left={...cleanRoom,paper:5,towels:4,soap:4,cleanliness:66};
  assert.deepEqual(s.restart().sanitation.restroom,left);
  applyPaidCleaning(s.db,s.house,100);
  assert.deepEqual(s.read().sanitation.restroom,left);
  s.close();
  assert.deepEqual(s.next().sanitation.restroom,left);
  s.tick(PREP_MS);
  const work=s.read().tasks.filter(t=>String(t.context.surface).startsWith("restroom"));
  assert.deepEqual(work.map(t=>t.context.surface).sort(),["restroom","restroom-supplies"]);
  assert.ok(work.every(t=>t.ownerRoleId==="host-busser"));
  assert.deepEqual(s.read().sanitation.restroom,left);
});

test("only the server sees the inspection draw, which survives reconnect and restarts including an empty hour",t=>{
  const s=houseShift(t,{hours:2});
  assert.deepEqual(s.read().sanitation,{stations:[],visit:null,restroom:cleanRoom});
  s.tick(PREP_MS);
  const first=s.appointments();
  assert.equal(first.length,1);
  assert.equal(first[0].hour,0);
  const due=first[0].due_at;
  assert.ok(due===null || (due>=Date.now() && due<s.read().shift.openedAt+HOUR));
  assert.doesNotMatch(JSON.stringify(s.restart()),/due_at|visited_at|sanitation_visits|result_json/);
  s.tick(1000);
  assert.equal(s.appointments()[0].due_at,due);
  s.schedule(null,1);
  s.tick(HOUR-PREP_MS-1000);
  s.restart();
  s.tick(1000);
  assert.equal(s.appointments().length,2);
  assert.equal(s.appointments()[1].due_at,null);
  assert.equal(s.appointments()[1].visited_at,null);
});

test("closed training leaves dirty stations, real inspections and customer tickets alone",t=>{
  const s=houseShift(t);
  useStation(s.db,s.house,"prep",()=>{},28);
  s.live.declareTraining(s.account,{shiftId:s.id});
  s.tick(PREP_MS);
  const request={shiftId:s.id,kind:"prep",roleId:"cook",requestId:randomUUID()};
  const drill=s.live.practice(s.account,request);
  s.live.practice(s.account,{...request,example:drill.example,inputs:visualAnswer(drill.challenge)});
  s.tick(60000);
  const state=s.read();
  assert.equal(state.shift.closedTraining,true);
  assert.equal(state.sanitation,undefined);
  assert.equal(state.tasks.length+state.parties.length+s.appointments().length,0);
  assert.equal(s.db.prepare("SELECT uses FROM station_soil WHERE restaurant_id=? AND station='prep'").get(s.house).uses,28);
});

for(const [age,trash] of [[29999,24],[30000,23],[30000,24]])test(`30-second inspection grace, ${age} ms with ${trash} waste units`,t=>{
  // Staff the pit so NPCs cannot clear the work during the inspection.
  const s=houseShift(t,{role:"dishwasher"});
  s.schedule(age);
  s.tick(PREP_MS);
  s.db.prepare("UPDATE shift_cleanup SET spills=1,maintenance=1,dishes=30,trash=? WHERE shift_id=?")
    .run(trash,s.id);
  s.live.refillCleanup(s.id);
  s.tick(age);
  const report=s.read().sanitation.visit;
  assert.equal(report.at,Date.now());
  const expected=age<30000?[]:["Unresolved repair","Unresolved spill"];
  if(age>=30000 && trash>=24)expected.unshift("Overflowing waste");
  assert.deepEqual(report.findings.sort(),expected);
  assert.equal(report.change,age===30000?50:0);
  s.tick(1000);
  assert.deepEqual(s.read().sanitation.visit.findings.sort(),report.findings);
});

test("a later clean visit replaces the earlier surcharge and stays hidden until it happens",t=>{
  const s=houseShift(t,{hours:2,stock:true});
  s.schedule(1000);
  const second=Date.now()+HOUR+1279;
  s.schedule(HOUR-PREP_MS+1279,1);
  s.tick(PREP_MS);
  s.use("drinks",48);
  s.tick(1000);
  assert.equal(s.read().sanitation.visit.change,50);
  const wipe=s.read().tasks.find(r=>r.context.surface==="drinks");
  s.send("task.claim",{taskId:wipe.id,visual:true});
  const task=s.read().tasks.find(r=>r.id===wipe.id);
  s.send("task.action",{taskId:task.id,phase:0,inputs:visualAnswer(task.challenge)});
  const snapshot=s.restart();
  assert.equal(snapshot.sanitation.visit.change,50);
  assert.ok(!JSON.stringify(snapshot).includes(String(second)));
  s.tick(second-1000-Date.now());
  assert.equal(s.read().sanitation.visit.change,50);
  s.tick(1000);
  const latest=s.read().sanitation.visit;
  assert.equal(latest.at,second);
  assert.equal(latest.change,-25);
  const base=Math.round(Math.min(500,getFurnitureEffects(s.db,reg,s.house).cleaningWorkload)*30);
  s.close();
  const entry=s.db.prepare("SELECT amount_cents FROM ledger_entries WHERE reference_id=? AND category='furniture-cleaning'").get(s.id);
  assert.equal(entry.amount_cents,-Math.round(base*.75));
});

for(const dirty of [false,true])test(`${dirty?"failed":"clean"} inspection updates the owner's projection and actual cleaning invoice exactly once`,t=>{
  const s=houseShift(t,{stock:true});
  s.schedule(1000);
  s.tick(PREP_MS);
  const before=s.read();
  assert.ok(before.parties.length>0);
  assert.deepEqual(before.sanitation,{stations:[],visit:null,restroom:cleanRoom});
  const base=Math.round(Math.min(500,getFurnitureEffects(s.db,reg,s.house).cleaningWorkload)*30);
  assert.ok(base>0);
  // A newly dirty counter is a cleanup opportunity. Neglecting another
  // complete batch of uses makes the same ticket an inspection finding.
  s.use("prep",dirty?56:28);
  s.tick(1000);
  const report=s.read().sanitation.visit;
  assert.equal(report.change,dirty?50:-25);
  assert.deepEqual(report.findings,dirty?["Prep counter"]:[]);
  const billed=Math.round(base*(dirty?1.5:.75));
  t.mock.timers.tick(5000); // Allow the lead's five-second estimate to refresh.
  const projected=s.read().balance;
  // Payroll accrues over these six seconds independently of the inspection.
  assert.equal(before.balance.cleaningCents,base);
  assert.equal(projected.baseCleaningCents,base);
  assert.equal(projected.cleaningCents,billed);
  assert.deepEqual(s.restart().sanitation.visit,report);
  assert.equal(s.soil("prep"),dirty?56:28,"projecting and reconnecting cannot clean the restaurant");
  const id=s.id;
  s.close();
  s.live.tick();
  s.live.closeShift(id);
  assert.equal(s.soil("prep"),dirty?11.2:5.6,"discounts and surcharges change price, not cleaning coverage");
  const entries=s.db.prepare("SELECT amount_cents FROM ledger_entries WHERE reference_id=? AND category='furniture-cleaning'").all(id);
  assert.deepEqual(entries.map(r=>r.amount_cents),[-billed]);
  // The manager left at the projection. NPC wages continue until closing.
  const paid=s.db.prepare("SELECT -SUM(amount_cents) cents FROM ledger_entries WHERE reference_id=? AND category IN ('staff-wages','npc-wages')").get(id).cents;
  const finalCash=projected.cashAfterCents+projected.wagesCents+projected.npcWagesCents-paid;
  assert.equal(s.db.prepare("SELECT treasury_cents FROM restaurants WHERE id=?").get(s.house).treasury_cents,finalCash);
});

test("paid cleaning removes 80% of real prep soil, then an in-shift wipe fully clears the remainder",t=>{
  const s=houseShift(t);
  s.schedule(null);
  s.tick(PREP_MS);
  const jobs=()=>s.read().tasks.filter(r=>r.context.surface==="prep");
  const score=()=>s.db.prepare("SELECT sanitation FROM restaurants WHERE id=?").get(s.house).sanitation;
  const start=score();
  s.use("prep",27);
  assert.equal(jobs().length,0);
  const taskId=s.live.createTask(s.id,"cook-knife-prep",null,null,{menuId:"house"});
  s.send("task.claim",{taskId,visual:true});
  const ticket=()=>s.read().tasks.find(r=>r.id===taskId);
  const count=ticket().phaseCount;
  for(let phase=0;phase<count;phase++){
    const step=s.send("task.action",{taskId,phase,inputs:visualAnswer(ticket().challenge)});
    assert.equal(step.completed,phase===count-1);
  }
  assert.equal(jobs().length,1);
  assert.equal(score(),start-2);
  const first=jobs()[0].id;
  s.use("prep",84);
  assert.equal(score(),start-6);
  assert.deepEqual(jobs().map(r=>r.id),[first]);
  // Leave with outstanding prep work. Relief handles the closing dishes.
  s.live.leave(s.account,s.id);
  t.mock.timers.tick(s.read().shift.closesAt-Date.now()+180000);
  s.live.tick();
  assert.equal(s.read().shift.state,"closed");
  assert.equal(s.soil("prep"),22.4);
  assert.equal(score(),start);
  assert.equal(s.next().tasks.length,0);
  s.schedule(null);
  s.tick(PREP_MS);
  assert.equal(jobs().length,0);
  s.use("prep",5);
  assert.equal(jobs().length,0);
  s.use("prep",1);
  assert.equal(jobs().length,1);
  assert.equal(score(),start-2);
  s.use("prep",56);
  assert.equal(jobs().length,1);
  const wipe=jobs()[0];
  assert.notEqual(wipe.id,first);
  assert.equal(wipe.phaseCount,1);
  assert.equal(score(),start-6);
  assert.throws(()=>s.send("task.claim",{taskId:wipe.id}),/visual mode/);
  s.send("task.claim",{taskId:wipe.id,visual:true});
  const challenge=jobs()[0].challenge;
  assert.equal(challenge.surface,"prep");
  assert.equal(challenge.timeLimitMs,0);
  const payload={taskId:wipe.id,phase:0,inputs:visualAnswer(challenge)};
  assert.throws(()=>s.send("task.action",{...payload,inputs:payload.inputs.slice(0,1)}),/remaining spots/);
  assert.equal(score(),start-6);
  assert.equal(jobs()[0].state,"claimed");
  const id=randomUUID();
  const result=s.send("task.action",payload,id);
  assert.equal(result.completed,true);
  assert.equal(result.restored,6);
  assert.deepEqual(s.send("task.action",payload,id),result);
  assert.equal(s.soil("prep"),undefined);
  assert.equal(score(),start);
  assert.equal(jobs().length,0);
  assert.equal(s.read().sanitation.stations.length,0);
  s.use("prep",27);
  assert.equal(jobs().length,0);
  s.use("prep",1);
  assert.equal(jobs().length,1);
});

test("heavy grime can survive closing and only cleared thresholds restore sanitation",t=>{
  const s=houseShift(t,{role:"dishwasher"});
  s.db.prepare("UPDATE restaurants SET sanitation=77 WHERE id=?").run(s.house);
  s.schedule(null);
  s.tick(PREP_MS);
  s.use("prep",287);
  s.use("host",42);
  s.use("grill",1);
  s.use("sink",350);
  assert.equal(s.sanitation(),63);
  s.close();
  assert.equal(s.soil("prep"),57.4);
  assert.equal(s.soil("host"),8.4);
  assert.equal(s.soil("grill"),.2);
  assert.equal(s.soil("sink"),70);
  assert.equal(s.sanitation(),67);
  s.next();
  s.schedule(null);
  s.tick(PREP_MS);
  assert.deepEqual(s.read().tasks.filter(r=>r.context.surface).map(r=>r.context.surface).sort(),["prep","sink"]);
  assert.deepEqual(s.read().sanitation.stations.map(r=>[r.key,r.loss]),[["sink",6],["prep",4]]);
});

test("the normal NPC service charge cleans once per open date and closed dates do nothing",t=>{
  const s=houseShift(t,{role:"dishwasher"});
  s.schedule(null);
  s.tick(PREP_MS);
  const start=s.sanitation(),today=worldDate().ordinal;
  s.use("prep",200);
  s.close();
  assert.equal(s.soil("prep"),40);
  assert.equal(s.sanitation(),start-2);
  setSchedule(s.db,s.account,s.house,{week:127,today,exceptions:{[today+1]:false}});
  const advance=day=>{
    t.mock.timers.setTime(midnight(day)+1000);
    s.live.updateCalendar();
    return schedule(s.db,s.house).recent[0];
  };
  assert.equal(advance(today+1).source,"crew");
  assert.equal(s.soil("prep"),40);
  assert.equal(advance(today+2).source,"closed");
  assert.equal(s.soil("prep"),40);
  const day=advance(today+3);
  assert.equal(day.source,"npc");
  assert.ok(day.expenses>0);
  assert.equal(s.soil("prep"),8);
  assert.equal(s.sanitation(),start);
  new LiveService(s.db,reg,1,1,false,true).updateCalendar();
  assert.equal(s.soil("prep"),8);
  assert.equal(s.db.prepare("SELECT COUNT(*) n FROM ledger_entries WHERE restaurant_id=? AND category='npc-service'").get(s.house).n,1);
});

test("a zero quote does nothing and repeated paid cleans eventually clear fractional residue",t=>{
  const s=houseShift(t);
  s.use("grill",1);
  applyPaidCleaning(s.db,s.house,0);
  assert.equal(s.soil("grill"),1);
  applyPaidCleaning(s.db,s.house,1);
  assert.equal(s.soil("grill"),.2);
  for(let i=0;i<10;i++)applyPaidCleaning(s.db,s.house,1);
  assert.equal(s.soil("grill"),undefined);
});

for(const prefix of ["chairs:","table:"])test(prefix+" preview leaves seats open, wiping holds them and occupied tables cannot be cleaned",t=>{
  const s=houseShift(t,{stock:true});
  s.schedule(null);
  s.tick(PREP_MS);
  const room=s.read();
  const available=()=>freeTables(s.db,s.id,room.layout,reg.furnitureById).map(r=>r.tableObjectId);
  const empty=available()[0],booked=room.parties[0].tableObjectId;
  assert.ok(empty && booked && empty!==booked);
  const surface=prefix+empty;
  const uses=prefix==="table:"?1:14;
  s.use(surface,uses);
  const find=()=>s.read().tasks.find(t=>t.context.surface===surface);
  const wipe=find();
  assert.ok(available().includes(empty));
  s.send("task.claim",{taskId:wipe.id,visual:true});
  assert.ok(!available().includes(empty));
  s.send("task.action",{taskId:wipe.id,phase:0,inputs:visualAnswer(find().challenge)});
  assert.ok(available().includes(empty));
  assert.equal(find(),undefined);
  s.use(prefix+booked,uses);
  const blocked=s.db.prepare("SELECT id FROM service_tasks WHERE service_shift_id=? AND json_extract(context_json,'$.surface')=?")
    .get(s.id,prefix+booked).id;
  assert.ok(!s.read().tasks.some(t=>t.id===blocked));
  assert.throws(()=>s.send("task.claim",{taskId:blocked,visual:true}),/seats are in use/);
});

test("show one optional offer only when there is time and no claimed or hidden work",()=>{
  const me={kind:"employee",roleId:"manager",characterId:"lead"};
  const task={id:"w",state:"open",createdAt:0,context:{surface:"grill"},ownerRoleId:"dishwasher"};
  const s={presences:[me],shift:{state:"open"},trainingTables:[],tasks:[task],serverTime:3999,
    cleanup:{penalty:0},sanitation:{stations:[{key:"grill",loss:4,mess:"Grease"}]}};
  assert.equal(suggestCover(s,"lead"),undefined);
  s.serverTime=20000;
  assert.deepEqual(suggestCover(s,"lead"),{id:"w",reason:"Inspection risk"});
  s.tasks.push({...task,id:"s",context:{cleanup:"spills"}});
  assert.equal(suggestCover(s,"lead").id,"s");
  s.tasks[1].claimedByCharacterId="lead";
  assert.equal(suggestCover(s,"lead"),undefined);
  s.tasks=[{...task,createdAt:undefined,activityId:"server-seat-order",context:{}}];
  assert.equal(suggestCover(s,"lead"),undefined);
  s.tasks=[task];
  s.shift.state="closing";
  assert.equal(suggestCover(s,"lead"),undefined);
});
