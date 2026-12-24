import test from "node:test";
import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {LiveService} from "../dist/server/live-service.js";
import {Coworkers,coworkerQuality,needsRelief} from "../dist/server/coworkers.js";
import {changeEmployee,hiringBoard} from "../dist/server/employee-roster.js";
import {applyBonuses,covering,failurePenalty,ShiftBreaks,taskTime} from "../dist/server/employee-performance.js";

const reg=loadContent(),house="rr-bellwether";
function shift(t,contracts=true){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  const db=createDatabase(":memory:",reg),live=LiveService.career(db,reg);
  t.after(()=>{live.stop();db.close()});
  const {account}=signup(db,reg,{username:"shift-lead",displayName:"Dani",email:"lead@test.invalid",password:randomUUID()});
  db.prepare("UPDATE restaurants SET is_npc=0,npc_staff=1,owner_character_id=?,treasury_cents=2000000 WHERE id=?")
    .run(account.characterId,house);
  const offers=hiringBoard(db,house,0,true,Date.now()).candidates;
  const hires=[...offers.filter(o=>o.rarity==="epic"),offers.find(o=>o.rarity==="legendary")];
  if(contracts==="adapt"){
    const profile={...hires[2],legend:"adapt"};
    db.prepare("INSERT INTO restaurant_employees(restaurant_id,role_id,slot_index,employee_id,profile,revision) VALUES (?,'server',0,?,?,'fixed')")
      .run(house,profile.id,JSON.stringify(profile));
  }else if(contracts)for(const [i,roleId] of ["server","cook","dishwasher"].entries()){
    const offer=hires[i];
    changeEmployee(db,reg,house,{action:"hireEmployee",roleId,slotIndex:0,candidateId:offer.id,feeCents:offer.feeCents,revision:""},Date.now());
  }
  const {id}=live.openShift(house,account);
  live.join(account,id,{kind:"employee",roleId:contracts==="adapt"?"host-busser":"manager"});
  const view=()=>live.view(live.snapshot(id),account.characterId);
  const slots=live.crewSlots(id);
  return {id,db,live,view,hires,slots,crew:live.coworkers};
}

test("hired employees work their real slots, active pairs gain one bonus and public badges stay compact",t=>{
  const {id,view,hires,slots,crew,db}=shift(t);
  const snapshot=view();
  const pair=hires.slice(0,2);
  const field={sun:"stamina",wave:"dexterity",star:"charisma"}[pair[0].symbol];
  for(const hire of pair){
    const worker=snapshot.managerFloor.staff.find(p=>p.name===hire.name);
    assert.equal(worker[field],hire[field]+2);
    assert.equal(worker.bonusActive,true);
    const badge=snapshot.dutySlots.find(s=>s.id===worker.slot).npc;
    assert.equal(badge.rarity,"epic");
    assert.equal(badge.symbol,hire.symbol);
    assert.equal(badge.bonusActive,true);
    assert.ok(!("stamina" in badge) && !("id" in badge));
  }
  const star=hires[2];
  const stat={marathon:"stamina",quick:"dexterity",grace:"charisma",adapt:"intelligence"}[star.legend];
  assert.equal(snapshot.managerFloor.staff.find(p=>p.name===star.name)[stat],star[stat]+4);
  const seats=slots.map(s=>s.roleId==="cook" && s.slotIndex===0?{...s,staffing:"player"}:s);
  const unpaired=crew.roster(id,house,seats).find(p=>p.name===pair[0].name);
  assert.equal(unpaired[field],pair[0][field]);
  assert.ok(!unpaired.bonusActive);
  let reads=0;
  const other=new Coworkers({prepare(sql){if(sql.includes("restaurant_employees"))reads++;return db.prepare(sql)}});
  for(let n=0;n<50;n++){
    const staff=other.roster(id,house,slots);
    assert.equal(staff.find(p=>p.name===pair[0].name)[field],pair[0][field]+2);
    assert.ok(new Set(staff.map(p=>p.stamina)).size>1);
  }
  assert.equal(reads,1);
  other.close(id);
  other.roster(id,house,slots);
  assert.equal(reads,2);
});

const sample={slot:"a",roleId:"cook",homeRoleId:"cook",level:4,rarity:"epic",name:"Alex",stamina:10,dexterity:10,charisma:10,intelligence:10};
test("all symbols match across job types and each legendary specialty is effective alone beyond ten",()=>{
  for(const [symbol,stat] of [["sun","stamina"],["wave","dexterity"],["star","charisma"]]){
    const pair=[{...sample,symbol},{...sample,symbol,slot:"b",name:"Sam",roleId:"server"}];
    const outsider={...sample,symbol:symbol==="sun"?"wave":"sun",slot:"c"};
    applyBonuses([...pair,outsider]);
    assert.ok(pair.every(p=>p[stat]===12));
    assert.equal(outsider[stat],10);
  }
  for(const [legend,stat] of [["marathon","stamina"],["quick","dexterity"],["grace","charisma"],["adapt","intelligence"]]){
    const p={...sample,rarity:"legendary",legend};
    applyBonuses([p]);
    assert.equal(p[stat],14);
    if(legend==="quick")assert.ok(taskTime(10000,p)<taskTime(10000,sample));
    if(legend==="grace")assert.ok(coworkerQuality(4,0,0,0,true,.5,p.charisma)>coworkerQuality(4,0,0,0,true,.5,sample.charisma));
    if(legend==="adapt")assert.ok(taskTime(10000,covering(p))<taskTime(10000,covering(sample)));
  }
});

test("dexterity changes actual completion time, charisma limits misses, and intelligence eases reassignment",t=>{
  const {id,crew,slots,view}=shift(t);
  const staff=crew.roster(id,house,slots);
  const worker=staff.find(p=>p.roleId==="server");
  const beginning=Date.now();
  const ticket={id:"order",activity_id:"server-seat-order",created_at:beginning,updated_at:beginning,
    due_at:beginning+120000,priority:75,party_id:null,context_json:"{}"};
  const finish=dexterity=>{
    const person={...worker,dexterity};
    const run=ms=>crew.plan(id,person,[ticket],beginning+ms,()=>10000);
    const duration=taskTime(10000,person);
    assert.equal(run(0),undefined);
    assert.equal(run(duration-1),undefined);
    assert.equal(run(duration),ticket);
    return duration;
  };
  assert.ok(finish(10)<finish(2));
  assert.equal(coworkerQuality(3,0,0,0,false,.3,1),coworkerQuality(3,0,0,0,false,.3,10));
  assert.ok(coworkerQuality(3,0,0,0,true,.3,1)<coworkerQuality(3,0,0,0,true,.3,10));
  assert.equal(needsRelief(ticket,beginning+26000,false,1),false);
  assert.equal(needsRelief(ticket,beginning+26000,false,10),true);
  assert.equal(needsRelief(ticket,beginning+44000,true,14),false);
  assert.equal(needsRelief(ticket,beginning+45000,true,1),true);
  assert.equal(covering({...worker,intelligence:1}).level,worker.level-1);
  assert.equal(covering({...worker,intelligence:10}).level,worker.level);
  const selected=()=>view().managerFloor.staff.find(p=>p.slot===worker.slot);
  const preview=selected().coverLevel;
  crew.assign(id,house,worker.slot,"cook");
  assert.equal(selected().level,preview);
  assert.equal(selected().homeLevel,worker.level);
  crew.assign(id,house,worker.slot,"server");
  assert.equal(selected().level,worker.level);
});

test("stamina controls breaks between assignments, never mid-job, and human takeover clears the slot",t=>{
  const {id,crew,slots,view}=shift(t,false);
  const [first,second]=crew.roster(id,house,slots).filter(p=>p.roleId==="server");
  first.stamina=1;
  second.stamina=14;
  const start=Date.now();
  const ticket={id:"long",activity_id:"server-seat-order",created_at:start,updated_at:start,due_at:start+750000,
    priority:70,party_id:null,context_json:"{}"};
  crew.plan(id,first,[ticket],start,()=>400000);
  for(let n=0;n<201;n++){
    assert.equal(crew.pause(id,first,Date.now(),false),false);
    assert.equal(crew.pause(id,second,Date.now(),true),false);
    t.mock.timers.tick(1000);
  }
  assert.equal(crew.working(id,first.slot),ticket.id);
  crew.takeOver(id,ticket.id);
  assert.equal(crew.pause(id,first,Date.now(),false),true);
  assert.equal(crew.pause(id,second,Date.now(),false),false);
  const state=view(),resting=state.managerFloor.staff.find(p=>p.slot===first.slot);
  assert.equal(resting.busy,true);
  assert.equal(resting.onBreak,true);
  assert.equal(state.dutySlots.find(s=>s.id===first.slot).npc.activityId,"staff.break");
  assert.throws(()=>crew.assign(id,house,first.slot,"cook"),/break/);
  crew.plan(id,resting,[ticket],Date.now(),()=>4000);
  assert.equal(crew.working(id,first.slot),undefined);
  t.mock.timers.tick(14999);
  assert.ok(crew.pause(id,first,Date.now(),false));
  t.mock.timers.tick(1);
  assert.ok(!crew.pause(id,first,Date.now(),false));
  for(let n=0;n<380;n++){
    t.mock.timers.tick(1000);
    crew.pause(id,second,Date.now(),true);
  }
  assert.ok(crew.pause(id,second,Date.now(),false));
  crew.roster(id,house,slots.map(s=>s.id===second.slot?{...s,staffing:"player"}:s));
  assert.ok(!crew.roster(id,house,slots).find(p=>p.slot===second.slot).onBreak);
});

test("legendary talents work in addition to stats and never accelerate bar restock or ice handling",t=>{
  const {crew,id,slots}=shift(t,false);
  const [worker]=crew.roster(id,house,slots);
  const quick={...worker,rarity:"legendary",legend:"quick",dexterity:14};
  assert.ok(Math.abs(taskTime(15000,quick)/taskTime(15000,{...quick,legend:undefined})-.94)<.001);
  const marathon={...worker,rarity:"legendary",legend:"marathon",stamina:14};
  const breaks=new ShiftBreaks();
  for(let t=0;t<=570000;t+=2000)assert.equal(breaks.pause(marathon,t,true),false);
  assert.equal(breaks.pause(marathon,571000,false),true);
  assert.equal(breaks.pause(marathon,578999,false),true);
  assert.equal(breaks.pause(marathon,579000,false),false);
  assert.equal(coworkerQuality(4,0,0,0,true,.4,14,true),coworkerQuality(4,0,0,0,true,.4,14)+1);
  assert.equal(coworkerQuality(4,0,0,0,false,.4,14,true),coworkerQuality(4,0,0,0,false,.4,14));
  assert.equal(failurePenalty(1,14,true),0);
  for(const [taskId,ms] of [["stock",20000],["ice",20000],["hot",25000]]){
    const start=Date.now(),job={id:taskId,activity_id:"bartender-restock",created_at:start,updated_at:start,
      due_at:start+60000,priority:100,party_id:null,context_json:"{}"};
    const work=elapsed=>crew.plan(id,quick,[job],start+elapsed,()=>ms,()=>true,()=>"counter");
    assert.equal(work(0),undefined);
    assert.equal(work(1000),undefined);
    assert.equal(work(ms+999),undefined);
    assert.equal(work(ms+1000),job);
    t.mock.timers.tick(ms+2000);
  }
});

test("Adapt covers a live vacant station after the pickup window and finishes after staffing returns",t=>{
  const {crew,id,live,db,view,slots}=shift(t,"adapt");
  t.mock.timers.tick(300000);
  live.advancePrep(Date.now());
  const staff=crew.roster(id,house,slots);
  const helper=staff.find(p=>p.legend==="adapt"),chef=staff.find(p=>p.roleId==="chef");
  assert.equal(covering({...helper,intelligence:1}).level,helper.level);
  crew.assign(id,house,chef.slot,"cook");
  db.prepare("UPDATE service_tasks SET state='expired' WHERE service_shift_id=?").run(id);
  const job=live.createTask(id,"chef-plate-inspection",null,null,{},999);
  const tick=ms=>{
    t.mock.timers.tick(ms);
    live.simulateNpc(id,Date.now()-1000);
    return view().dutySlots.find(s=>s.id===helper.slot).npc;
  };
  tick(14999);
  assert.equal(crew.working(id,helper.slot),undefined);
  assert.equal(tick(1).activityId,"chef-plate-inspection");
  assert.equal(crew.working(id,helper.slot),job);
  crew.assign(id,house,chef.slot,"chef");
  const state=db.prepare("SELECT state,history_json FROM service_tasks WHERE id=?");
  for(let n=0;n<60 && state.get(job).state!=="completed";n++)tick(1000);
  const result=state.get(job);
  assert.equal(result.state,"completed");
  assert.ok(JSON.parse(result.history_json).every(entry=>entry.npcLevel===helper.level));
  assert.equal(crew.floor(id,house).find(p=>p.slot===helper.slot).roleId,"server");
});
