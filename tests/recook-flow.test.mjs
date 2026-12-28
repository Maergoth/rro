import test from "node:test";
import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {foundRestaurant,getFurnitureEffects} from "../dist/server/layout-service.js";
import {visualChallenge} from "../dist/server/visual-tasks.js";
import {panScale} from "../dist/server/pans.js";
import {mealDeadline,mealWait} from "../dist/server/meal-delivery.js";
import {orderTotals} from "../dist/server/guest-experience.js";
import {nextCourse,planVisit} from "../dist/server/meal-sequence.js";
import {judgeStep} from "../dist/server/visual-tasks.js";
import {setMenu} from "../dist/server/menu.js";
import {chooseCourse,visitMenu} from "../dist/server/visit-menu.js";
import {availableMains} from "../dist/server/protein-stock.js";
import {ServiceAfterPrep,secondGrill} from "./serving.mjs";
import {visualAnswer,pourTime} from "./visual-inputs.mjs";

const registry=loadContent();
const heat="cook-heat-control",inspect="chef-plate-inspection",serve="server-delivery-seat-match";

function kitchen(t,hour=16){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,hour)});
  const db=createDatabase(":memory:",registry);
  const live=new ServiceAfterPrep(db,registry,10,5,false,true);
  t.after(()=>{live.stop();db.close();});
  const player=username=>signup(db,registry,{username,displayName:username,
    email:username+"@example.invalid",password:"Meals4All!"}).account;
  const server=player("Runner"),cook=player("LineCook");
  const regionId="us-mid-atlantic";
  const {id}=foundRestaurant(db,registry,server,{name:"Two Burgers",regionId,finance:true});
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
    .run(randomUUID(),cook.characterId,id,regionId,"cook",Date.now());
  setMenu(db,id,server.characterId,{mains:["house"],drinks:["soda"],bulk:true});
  const roll=t.mock.method(Math,"random",()=>0);
  const shiftId=live.openShift(id,server).id;
  roll.mock.restore();
  secondGrill(db,shiftId);
  live.join(server,shiftId,{kind:"employee",roleId:"server"});
  live.join(cook,shiftId,{kind:"employee",roleId:"cook"});
  const snapshot=()=>live.snapshot(shiftId);
  const party=snapshot().parties[0].id;
  const admissionPlan=JSON.parse(db.prepare("SELECT guest_voice FROM party_orders WHERE party_id=?").get(party).guest_voice).plan;
  // Isolate the two-burger bill from optional courses and random paid toppings.
  // The maximum-standards diner in these cases sits in seat two and
  // receives plate two. The physical floor tests also cover reversed trays.
  db.prepare(`UPDATE party_orders SET guest_voice=json_set(json_remove(guest_voice,'$.plan','$.npcChoice','$.npcDrinks','$.varietyHappiness'),
    '$.positions.main',0,'$.positions.second',1,'$.positions.side',0) WHERE party_id=?`).run(party);
  assert.equal(snapshot().parties[0].order.quantity,2);
  db.prepare("UPDATE parties SET special_guest='regular',traits_json='[]' WHERE id=?").run(party);
  for(const seat of [1,2])db.prepare("INSERT OR REPLACE INTO guest_standards(party_id,seat,standards,attention_roll) VALUES(?,?,?,99)")
    .run(party,seat,seat===2?100:0);
  const stock=()=>db.prepare("SELECT SUM(portions) n FROM protein_lots WHERE restaurant_id=? AND protein='patty'").get(id).n;
  const reviews=()=>db.prepare("SELECT count(*) n FROM restaurant_reviews WHERE party_id=?").get(party).n;
  const pass=()=>live.view(snapshot(),server.characterId).pass.filter(o=>o.partyId===party);
  const tasks=()=>snapshot().tasks.filter(o=>o.partyId===party);
  const send=(who,type,payload,id=randomUUID())=>live.handleCommand(who,{id,type,payload,shiftId});
  const claim=(who,task)=>send(who,"task.claim",{taskId:task.id,visual:true});
  const context=id=>JSON.parse(db.prepare("SELECT context_json FROM service_tasks WHERE id=?").get(id).context_json);
  function play(activity){
    const pause=db.prepare("SELECT created_at FROM service_tasks WHERE party_id=? AND state='dining' AND activity_id=?").get(party,activity);
    if(pause){
      t.mock.timers.tick(Math.max(0,pause.created_at-Date.now()));
      for(const actor of [server,cook])live.heartbeat(actor,shiftId);
      live.tick();
    }
    const task=tasks().find(row=>row.activityId===activity);
    assert.ok(task,"Missing "+activity+" among "+tasks().map(x=>x.activityId));
    const who=task.ownerRoleId==="cook"?cook:server;
    claim(who,task);
    let result;
    for(let phase=0;phase<task.phaseCount;phase++){
      const {challenge}=tasks().find(row=>row.id===task.id);
      if(challenge.kind==="pour")t.mock.timers.tick(pourTime(challenge));
      const id=randomUUID(),payload={taskId:task.id,phase,inputs:visualAnswer(challenge)};
      result=send(who,"task.action",payload,id);
      assert.equal(result.success,true);
      if(activity===serve && result.completed)assert.deepEqual(send(who,"task.action",payload,id),result);
    }
    return result;
  }
  function fire(readyAt){
    const orders=tasks().filter(r=>r.activityId===heat);
    assert.ok(orders.length);
    // A player's claim has a private, redacted heat reading. Schedule the
    // mock clock from the known test cut and actual whole millisecond finish.
    if(readyAt){
      const pan=db.prepare("SELECT * FROM service_tasks WHERE id=?").get(orders[0].id);
      const testCut=visualChallenge(pan,{...context(pan.id),thicknessPct:0});
      const wait=readyAt-Date.now()-Math.ceil(testCut.target*panScale(testCut));
      assert.ok(wait>=0,"the order must leave enough time to cook");
      t.mock.timers.tick(wait);
    }
    // Independent cooks start at the same instant so only the diner differs.
    const pans=orders.map((job,i)=>{
      const who=i?server:cook;
      const {challenge}=claim(who,job);
      const payload={taskId:job.id,phase:0};
      const id=randomUUID(),pan=send(who,"kitchen.start",payload,id);
      assert.deepEqual(send(who,"kitchen.start",payload,id),pan);
      assert.throws(()=>send(who,"kitchen.turn",{...payload,rotation:90}),/Still cooking/);
      return {who,payload,ms:Math.ceil(challenge.target*pan.panScale)};
    });
    if(pans.length===2)assert.equal(pans[0].ms,pans[1].ms);
    t.mock.timers.tick(pans[0].ms);
    if(readyAt)assert.equal(Date.now(),readyAt);
    for(const {who,payload} of pans)assert.equal(send(who,"kitchen.turn",{...payload,rotation:90}).completed,true);
    return orders.map(o=>context(o.id));
  }
  const free=()=>availableMains(db,id,shiftId,true).get("house");
  return {db,live,id,shiftId,party,admissionPlan,stock,free,reviews,pass,tasks,play,fire,context,server,cook,send,claim};
}

test("drink, appetizer, main, dinner refill, dessert and final drink use separate orders and one bill",t=>{
  const {db,party,pass,tasks,play,fire,reviews}=kitchen(t);
  const plan={starter:"garden",refill:"soda",dessert:"cake",after:"soda",pair:false,starters:["tomato","garden"],desserts:["cake","sundae"]};
  db.prepare("UPDATE party_orders SET guest_voice=json_set(guest_voice,'$.plan',json(?)) WHERE party_id=?").run(JSON.stringify(plan),party);
  play("host-busser-arrival-dialogue");
  assert.equal(tasks()[0].dueAt-tasks()[0].createdAt,120000);
  play("server-contextual-greeting");
  play("server-beverage-discovery");
  play(serve);
  play("server-seat-order");
  assert.equal(pass()[0].name,"Garden salad");
  assert.equal(tasks()[0].context.targetSeconds,480);
  play(inspect);
  play(serve);
  assert.equal(tasks()[0].context.part,"main");
  play("server-seat-order");
  assert.equal(tasks()[0].context.targetSeconds,900);
  assert.equal(tasks()[0].context.orderedAt,Date.now());
  play("cook-knife-prep");
  fire();
  play(inspect);
  play(serve);
  assert.equal(tasks()[0].context.part,"refill");
  play("server-seat-order");
  const pours=tasks().filter(task=>task.activityId==="server-beverage-discovery").length;
  assert.ok(pours>0);
  for(let i=0;i<pours;i++){play("server-beverage-discovery");play(serve);}
  play("server-two-bite-check");
  play("server-dessert-check-read");
  assert.equal(tasks()[0].context.part,"dessert");
  play("server-seat-order");
  assert.equal(pass()[0].name,"Chocolate cake");
  play(inspect);
  play(serve);
  assert.equal(tasks()[0].context.part,"refill");
  play("server-seat-order");
  play("server-beverage-discovery");
  play(serve);
  play("server-split-payment");
  play("host-busser-reset-sequence");
  assert.equal(reviews(),1);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM service_tasks WHERE party_id=? AND activity_id='server-beverage-discovery' AND state='completed'").get(party).n,2+pours);
  assert.deepEqual(pass(),[]);
});

test("a tone sticks on handoff, speech expires, the customer corrects mistakes and only a timely laugh helps",t=>{
  const {db,live,party,tasks,play,server,cook,send,claim,shiftId}=kitchen(t);
  play("host-busser-arrival-dialogue");
  const task=tasks()[0];
  const current=who=>live.view(live.snapshot(shiftId),who.characterId).tasks.find(s=>s.id===task.id);
  assert.equal(current(server).steps,undefined);
  const prompt=claim(server,task).challenge;
  assert.equal(prompt.conversation.part,"tone");
  assert.equal(prompt.target,-1);
  assert.deepEqual(prompt.sequence,[]);
  const favorite=tasks()[0].challenge.target;
  assert.throws(()=>send(server,"task.action",{taskId:task.id,phase:0,inputs:[favorite,favorite]}),/two different lines/);
  const greet=send(server,"task.action",{taskId:task.id,phase:0,inputs:visualAnswer(prompt)});
  assert.equal(greet.outcome,"They light up.");
  assert.ok(greet.rapport>=65);
  const speech=current(server).challenge.conversation;
  assert.ok(speech.line.length>0);
  assert.equal(current(cook).challenge,undefined);
  assert.ok(!JSON.stringify(current(server)).includes("guestVoice"));
  const raw=tasks()[0].challenge;
  const cue={...raw,conversation:{...speech,laughAtMs:2000,laughWindowMs:900}};
  const right=cue.sequence;
  const baseline=judgeStep(cue,right,3500,0);
  assert.equal(judgeStep(cue,[right[0],-1,2400],3500,0).modifier,baseline.modifier+5);
  assert.equal(judgeStep(cue,[right[0],-1,3100],3500,0).modifier,baseline.modifier);
  t.mock.timers.tick(speech.readMs+2010);
  assert.equal(current(server).challenge.conversation.line,"");
  send(server,"task.release",{taskId:task.id});
  const second=claim(cook,task);
  assert.equal(second.phaseIndex,1);
  assert.equal(second.challenge.conversation.seen,true);
  assert.equal(second.challenge.conversation.line,"");
  assert.equal(second.challenge.conversation.tone,speech.tone);
  assert.equal(second.challenge.conversation.rapport,greet.rapport);
  assert.equal(JSON.parse(db.prepare("SELECT guest_voice FROM party_orders WHERE party_id=?").get(party).guest_voice).tone,favorite);
  assert.equal(send(cook,"task.action",{taskId:task.id,phase:1,inputs:right}).completed,true);
});

test("additional drinks use a real course, a distinct seat and the remaining meal budget",()=>{
  const menu={starters:["garden"],desserts:["cake"],drinks:["soda","lime"],
    drinkChoices:[{id:"soda",cents:120},{id:"lime",cents:300},{id:"tea",cents:1}]};
  const table={size:4,occasion:"birthday",trait:"regular",courseOrders:true};
  const sample=(id,cents)=>planVisit(String(id),menu,"house","soda",cents,table);
  const seen=new Set();
  for(let i=0;i<350;i++){
    const plan=sample(i,5000),rounds=plan.rounds??[];
    assert.deepEqual(rounds,sample(i,5000).rounds??[]);
    assert.equal(new Set(rounds.map(r=>r.seat)).size,rounds.length);
    for(const r of rounds){
      seen.add(r.course);
      assert.ok(r.course==="main" || plan[r.course]);
      assert.equal(r.slot,"lime");
      assert.ok(r.seat>=0 && r.seat<4 && !plan.refillSeats.includes(r.seat));
    }
    assert.equal(sample(i,299).rounds,undefined);
  }
  assert.deepEqual([...seen].sort(),["dessert","main","starter"]);
});

test("optional dishes honor the menu and spending room, with more dinner refills than dessert refills",()=>{
  const menu={starters:["garden"],desserts:["cake"],drinks:["soda"]};
  const samples=Array.from({length:1000},(_,i)=>planVisit(""+i,menu,"house","soda",1800));
  assert.ok(samples.every(p=>!p.starter || p.starter==="garden"));
  const acceptance=samples.filter(p=>p.refill).length;
  assert.ok(acceptance>800 && acceptance<900);
  assert.ok(samples.filter(p=>p.after).length>20 && samples.every(p=>!p.after || p.dessert));
  assert.ok(samples.some(p=>!p.starter && !p.dessert && !p.refill));
  for(let i=0;i<40;i++){
    const lean=planVisit(""+i,menu,"house","soda",0);
    assert.ok(!lean.starter && !lean.dessert);
  }
});

test("a quick meal, a time-sensitive guest and a birthday have different appetites within the same budget",()=>{
  const menu={starters:["garden"],desserts:["cake"],drinks:["lime"]};
  const order=(id,occasion,trait="quiet",size=1,main="house",budget=1800)=>
    planVisit(String(id),menu,main,"lime",budget,{occasion,trait,size});
  const quick=[],social=[];
  for(let i=0;i<300;i++){
    const lunch=order(i,"quick meal"),party=order(i,"birthday");
    quick.push(lunch);
    social.push(party);
    assert.deepEqual(lunch,order(i,"business dinner","time-sensitive"));
    assert.ok(lunch.pace.mainMs<party.pace.mainMs);
    assert.ok(order(i,"quick meal","quiet",6,"special").pace.mainMs>lunch.pace.mainMs);
    const lean=order(i,"birthday","patient",4,"house",0);
    assert.ok(!lean.dessert && !lean.refill && !lean.starter);
  }
  for(const course of ["starter","refill","dessert"])
    assert.ok(quick.filter(p=>p[course]).length<social.filter(p=>p[course]).length);
  const late={...social[0],dessert:"cake",after:"soda"};
  const serveDessert=elapsed=>nextCourse(late,serve,{part:"dessert"},elapsed);
  assert.equal(serveDessert(0).data.pauseMs,late.pace.dessertMs);
  assert.equal(serveDessert(0).data.part,"refill");
  assert.deepEqual(serveDessert(57*60_000),{next:"server-split-payment",data:{pauseMs:60_000}});
  assert.equal(serveDessert(59*60_000).data.pauseMs,0);
});

for(const [occasion,late] of [["quick meal",false],["birthday",false],["birthday",true]])
  test("same burger and kitchen target, different NPC departure · "+occasion+(late?" served late":""),t=>{
    const {db,party,admissionPlan,play,fire,tasks,reviews}=kitchen(t);
    assert.ok(admissionPlan.pace.mainMs>=8*60_000 && admissionPlan.pace.mainMs<=22*60_000);
    const plan=planVisit("same diners",{starters:[],desserts:[],drinks:["soda"]},"house","soda",0,
      {occasion,trait:"quiet",size:2});
    plan.refill=""; // isolate the main from free soda refills
    db.prepare("UPDATE party_orders SET guest_voice=json_set(guest_voice,'$.plan',json(?)) WHERE party_id=?").run(JSON.stringify(plan),party);
    for(const activity of ["host-busser-arrival-dialogue","server-contextual-greeting","server-beverage-discovery",
      serve,"server-seat-order","cook-knife-prep"])play(activity);
    assert.equal(tasks()[0].context.targetSeconds,900);
    fire();
    play(inspect);
    const served=Date.now();
    if(late)db.prepare("UPDATE parties SET created_at=? WHERE id=?").run(served-52*60_000,party);
    play(serve);
    play("server-two-bite-check");
    const clears=db.prepare("SELECT created_at FROM service_tasks WHERE party_id=? AND state='dining'").get(party);
    assert.equal(clears.created_at-served,late?5*60_000:plan.pace.mainMs);
    assert.equal(reviews(),0);
    play("server-dessert-check-read");
    play("server-split-payment");
    play("host-busser-reset-sequence");
    const visit=db.prepare("SELECT departed_at-created_at elapsed FROM parties WHERE id=?").get(party);
    t.diagnostic("Admitted through reset in "+Math.round(visit.elapsed/1000)+" seconds");
    assert.ok(visit.elapsed<3_600_000);
    assert.equal(reviews(),1);
  });

function openTable(play){
  for(const activity of ["host-busser-arrival-dialogue","server-contextual-greeting","server-beverage-discovery",
    "server-seat-order","cook-knife-prep"])play(activity);
}

function settle(play){
  play("server-two-bite-check");
  play("server-dessert-check-read");
  play("server-split-payment");
  play("host-busser-reset-sequence");
}

test("a week-old patty affects the guest's meal even with perfect service and no lamp delay",t=>{
  const {db,party,play,fire}=kitchen(t);
  db.prepare("UPDATE protein_lots SET expires_at=? WHERE protein='patty'").run(Date.now()+2*86400000);
  openTable(play);
  fire();
  const pans=db.prepare("SELECT context_json FROM service_tasks WHERE party_id=? AND activity_id=?").all(party,heat);
  assert.deepEqual(pans.map(p=>JSON.parse(p.context_json).freshness),[85,85]);
  play(inspect);
  const served=play(serve);
  assert.equal(served.lampLoss,0);
  assert.ok(served.freshnessLoss>=10 && served.freshnessLoss<=15);
  assert.ok(db.prepare("SELECT 1 FROM review_evidence WHERE party_id=? AND dimension='food' AND fact LIKE '%ingredients tasted stale%' AND delta<0").get(party));
});

test("ordinary and demanding guests keep good burgers after 17s, with a lamp deduction and no stock churn",t=>{
  const {db,live,party,stock,reviews,pass,tasks,play,fire}=kitchen(t);
  db.prepare("UPDATE guest_standards SET standards=CASE seat WHEN 1 THEN 50 ELSE 92 END WHERE party_id=?").run(party);
  const before=stock();
  openTable(play);
  fire();
  const assessment=play(inspect).assessment;
  assert.ok(assessment.plates.every(p=>p>=75));
  t.mock.timers.tick(17000);
  const served=play(serve);
  assert.ok(served.lampLoss>0);
  assert.equal(served.returnedPlates,0);
  assert.equal(served.unavailablePlates,0);
  assert.equal(stock(),before-2);
  assert.deepEqual(pass(),[]);
  assert.ok(!tasks().some(t=>t.context.recook));
  settle(play);
  assert.equal(reviews(),1);
});

test("only a critical, attentive diner calls out a thin cut, never a thicker one",t=>{
  const {db,party,play,fire}=kitchen(t);
  db.prepare("UPDATE guest_standards SET standards=100,attention_roll=0 WHERE party_id=?").run(party);
  openTable(play);
  fire();
  db.prepare(`UPDATE service_tasks SET context_json=json_set(context_json,'$.thicknessPct',
    CASE json_extract(context_json,'$.plate') WHEN 1 THEN 12 ELSE -12 END)
    WHERE party_id=? AND activity_id=?`).run(party,heat);
  play(inspect);
  const result=play(serve);
  assert.equal(result.thinCuts.length,1);
  assert.equal(result.returnedPlates,0);
  assert.equal(db.prepare("SELECT delta FROM review_evidence WHERE party_id=? AND fact LIKE '%too thin%'").get(party).delta,-4);
});

test("a poorly made plate is less likely to survive the same delay than a good one at the same table",t=>{
  const {db,party,play,fire,tasks,context}=kitchen(t);
  db.prepare("UPDATE guest_standards SET standards=92 WHERE party_id=?").run(party);
  openTable(play);
  fire();
  // Hold guest, cook duration and plating constant. Only pan two failed.
  db.prepare(`UPDATE service_tasks SET score_total=action_count*CASE json_extract(context_json,'$.plate') WHEN 1 THEN 100 ELSE 5 END
    WHERE party_id=? AND activity_id=?`).run(party,heat);
  play(inspect);
  db.prepare("UPDATE service_tasks SET score_total=action_count*85 WHERE party_id=? AND activity_id=?").run(party,inspect);
  t.mock.timers.tick(21000);
  const served=play(serve);
  assert.equal(served.returnedPlates,1);
  assert.deepEqual(context(tasks()[0].id).replacing,[2]);
});

for(const coolAgain of [false,true])test("a maximum-standards seat sends back only its burger and the replacement "+(coolAgain?"cannot loop":"is accepted fresh"),t=>{
  const {db,id,shiftId,party,stock,free,reviews,pass,tasks,play,fire,context}=kitchen(t);
  // Reproduce the former random 25-cent difference through a real drink
  // choice. One pour gets the topping. The return must never rebill it.
  if(coolAgain){
    const drink=chooseCourse(visitMenu(db,id,registry),{course:"drink",id:"soda",modifiers:["cherry"]});
    assert.equal(drink.modifierCents,25);
    db.prepare("UPDATE party_orders SET guest_voice=json_set(guest_voice,'$.npcChoice',json(?)) WHERE party_id=?")
      .run(JSON.stringify(drink),party);
  }
  const start=stock();
  openTable(play);
  const original=fire();
  assert.equal(original.length,2);
  assert.deepEqual(original.map(pan=>pan.cookFinish),["on-target","on-target"]);
  assert.equal(original[0].originalCookMs,original[1].originalCookMs);
  assert.equal(stock(),start-2);
  play(inspect);
  assert.deepEqual(context(tasks().find(row=>row.activityId===serve).id).cookFinishes,["on-target","on-target"]);
  const available=free();
  t.mock.timers.tick(17000);
  const first=play(serve);
  assert.equal(first.returnedPlates,1);
  assert.deepEqual(first.returnedSeats,[2]);
  assert.match(first.outcome,/Sent back/);
  assert.equal(first.unavailablePlates,0);
  assert.ok(first.lampLoss>0);
  assert.equal(first.mealLateSeconds,0);
  assert.deepEqual(pass(),[]);
  assert.equal(reviews(),0);
  assert.equal(stock(),start-2);
  assert.equal(free(),available-1);
  const [retry]=tasks();
  const repeat=context(retry.id);
  assert.equal(repeat.recook,true);
  assert.deepEqual(repeat.replacing,[2]);
  assert.equal(repeat.quantity,1);
  assert.equal(repeat.orderedAt,original[0].orderedAt);
  if(retry.activityId==="cook-knife-prep")play(retry.activityId);
  assert.equal(fire().length,1);
  assert.equal(stock(),start-3);
  assert.equal(free(),available-1);
  assert.equal(pass()[0].oldestReadyAt,Date.now());
  assert.equal(pass()[0].quantity,1);
  assert.equal(pass()[0].recook,true);
  play(inspect);
  if(coolAgain)t.mock.timers.tick(17000);
  const last=play(serve);
  assert.equal(last.returnedPlates,0);
  assert.equal(last.unavailablePlates,Number(coolAgain));
  if(coolAgain){
    assert.deepEqual(last.returnedSeats,[2]);
    assert.match(last.handoff,/without a replacement/);
    assert.equal(last.guestResult.served,false);
  }
  assert.equal(last.lampLoss>0,coolAgain);
  assert.equal(last.mealLateSeconds,Math.max(0,Math.floor((Date.now()-repeat.orderedAt-repeat.targetSeconds*1000)/1000)));
  assert.deepEqual(pass(),[]);
  assert.equal(reviews(),0);
  settle(play);
  assert.equal(reviews(),1);
  assert.equal(stock(),start-3);
  assert.deepEqual(tasks(),[]);
  assert.equal(orderTotals(db,shiftId).sales,coolAgain?825:800);
  const charges=db.prepare("SELECT activity_id,context_json FROM service_tasks WHERE party_id=? AND state='completed' ORDER BY rowid").all(party);
  const cents=activity=>charges.filter(t=>t.activity_id===activity).map(t=>JSON.parse(t.context_json).orderCents);
  assert.deepEqual(cents("server-beverage-discovery"),[coolAgain?25:0]);
  assert.deepEqual(cents(heat),[0,800,0]);
  assert.equal(db.prepare("SELECT count(*) n FROM service_tasks WHERE party_id=? AND activity_id=?").get(party,heat).n,3);
});

test("the table has at least one minute of grace and severe delays rise sharply after double time",()=>{
  for(const [target,grace] of [[30,60],[480,60],[600,60],[900,90],[1200,120]]){
    const deadline=(target+grace)*1000;
    assert.equal(mealDeadline({orderedAt:9000,targetSeconds:target}),9000+deadline);
    assert.equal(mealWait(target*1000,target*1000).mealInGrace,0);
    assert.deepEqual(mealWait(deadline,target*1000),{mealInGrace:1,mealLateSeconds:grace,mealWaitPenalty:0});
    assert.equal(mealWait(deadline+1,target*1000).mealWaitPenalty,1);
  }
  const value=(seconds,cents=0,prior=0)=>mealWait(seconds*1000,900000,cents,prior).mealWaitPenalty;
  assert.deepEqual([900,990,991,1125,1350,1575,1800,1845,1890,1980,3600].map(t=>value(t)),[0,0,1,1,3,7,12,19,26,40,40]);
  assert.equal(value(1800,1800),24);
  assert.equal(value(1890,0,value(1800)),14);
  assert.equal(value(1890,0,value(1890)),0);
});

for(const npc of [false,true])test("even a time-sensitive rush table allows the whole crew the full course window · "+(npc?"NPC":"player"),t=>{
  const {db,live,id,party,play,tasks,fire,context}=kitchen(t,22);
  db.prepare(`UPDATE parties SET traits_json='["time-sensitive"]' WHERE id=?`).run(party);
  for(const activity of ["host-busser-arrival-dialogue","server-contextual-greeting","server-beverage-discovery","server-seat-order"])play(activity);
  const prep=tasks().find(row=>row.activityId==="cook-knife-prep");
  const accepted=context(prep.id).orderedAt;
  assert.equal(context(prep.id).rush,true);
  assert.equal(prep.dueAt,accepted+990000);
  t.mock.timers.tick(350000);
  if(npc){
    const row=db.prepare("SELECT * FROM service_tasks WHERE id=?").get(prep.id);
    live.finishNpcWork(row,id,getFurnitureEffects(db,registry,id),5);
  }else play(prep.activityId);
  const evidence=db.prepare("SELECT delta,fact FROM review_evidence WHERE source_task_id=?").get(prep.id);
  assert.doesNotMatch(evidence.fact,/late|past target/);
  assert.ok(evidence.delta>=0,evidence.fact);
  for(const pan of tasks())assert.equal(pan.dueAt,accepted+990000);
  fire(accepted+990000);
  assert.equal(tasks()[0].dueAt,accepted+990000);
  play(inspect);
  const receipt=play(serve);
  assert.equal(receipt.mealInGrace,1);
  assert.equal(receipt.mealWaitPenalty,0);
  assert.equal(receipt.mealLateSeconds,90);
  assert.equal(receipt.lampLoss,0);
});

test("a late order served fresh affects the guest without losing lamp quality",t=>{
  const {db,play,fire,tasks}=kitchen(t);
  openTable(play);
  const [first]=fire(Date.now()+1_790_000);
  play(inspect);
  const delivery=tasks().find(t=>t.activityId===serve);
  const result=play(serve);
  assert.equal(result.lampLoss,0);
  assert.equal(result.returnedPlates,0);
  assert.equal(result.mealLateSeconds,Math.floor((Date.now()-first.orderedAt-first.targetSeconds*1000)/1000));
  assert.ok(result.mealLateSeconds>0);
  const evidence=db.prepare("SELECT delta,fact FROM review_evidence WHERE source_task_id=?").all(delivery.id);
  assert.equal(evidence.length,1);
  assert.equal(result.mealWaitPenalty,12);
  assert.equal(evidence[0].delta,-12);
  assert.ok(evidence[0].fact.includes(result.mealLateSeconds+"s past target"));
});

test("a late replacement delivered before the 30-minute refusal pays only the increase in the table's wait",t=>{
  const {db,party,play,fire,tasks,context}=kitchen(t);
  openTable(play);
  const accepted=Date.now();
  // Leave 640 s between the handoffs. A well-done burger can take
  // almost 596 s on this grill, even with the standard thickness.
  fire(accepted+1_133_000);
  play(inspect);
  t.mock.timers.tick(17000);
  const initial=play(serve);
  assert.equal(initial.mealWaitPenalty,1);
  assert.equal(initial.returnedPlates,1);
  const retry=tasks()[0];
  const c=context(retry.id);
  assert.equal(c.priorWaitPenalty,1);
  assert.equal(c.orderedAt,accepted);
  assert.equal(retry.context.priorWaitPenalty,undefined);
  if(retry.activityId==="cook-knife-prep")play(retry.activityId);
  fire(accepted+1_790_000);
  play(inspect);
  const last=play(serve);
  assert.equal(last.mealWaitPenalty,11);
  assert.equal(last.lampLoss,0);
  const facts=db.prepare(`SELECT e.delta FROM review_evidence e JOIN service_tasks t ON t.id=e.source_task_id
    WHERE e.party_id=? AND t.activity_id=? ORDER BY e.rowid`).all(party,serve);
  assert.deepEqual(facts.map(row=>row.delta),[-1,-11]);
});

test("a return never diverts a patty promised to the next table",t=>{
  const {db,live,id,stock,free,reviews,play,fire}=kitchen(t);
  openTable(play);
  fire();
  play(inspect);
  const promised=stock()-free();
  assert.ok(promised>0);
  db.prepare("UPDATE protein_lots SET portions=? WHERE restaurant_id=? AND protein='patty'").run(promised,id);
  assert.equal(free(),0);
  t.mock.timers.tick(17000);
  const result=play(serve);
  assert.equal(result.returnedPlates,0);
  assert.equal(result.unavailablePlates,1);
  assert.equal(stock(),promised);
  settle(play);
  assert.equal(reviews(),1);
});

test("an extra burger has its own clock, keeps it through a return and closes on the original bill",t=>{
  const {db,live,party,shiftId,stock,reviews,pass,tasks,play,fire,context}=kitchen(t);
  const start=stock();
  db.prepare(`UPDATE parties SET traits_json='["high-touch"]' WHERE id=?`).run(party);
  db.prepare("UPDATE guest_standards SET standards=100 WHERE party_id=?").run(party);
  openTable(play);
  const [initial]=fire();
  play(inspect);
  assert.equal(play(serve).returnedPlates,0);
  const call=tasks().find(o=>o.context.reorderStage==="call");
  assert.ok(call);
  db.prepare(`UPDATE service_tasks SET context_json=json_set(json_remove(context_json,'$.senseSalt'),'$.senseRoll',0)
    WHERE id=?`).run(call.id);
  t.mock.timers.tick(4000);
  play("server-seat-order");
  if(tasks().some(o=>o.activityId==="cook-knife-prep"))play("cook-knife-prep");
  const [extra]=fire();
  assert.ok(extra.orderedAt>initial.orderedAt);
  assert.ok(extra.orderedAt>extra.calledAt);
  play(inspect);
  t.mock.timers.tick(17000);
  assert.equal(play(serve).returnedPlates,1);
  assert.deepEqual(pass(),[]);
  const pending=tasks().find(o=>o.context.recook);
  assert.ok(pending);
  assert.equal(context(pending.id).calledAt,extra.calledAt);
  if(pending.activityId==="cook-knife-prep")play(pending.activityId);
  const [remade]=fire();
  assert.equal(remade.orderedAt,extra.orderedAt);
  assert.equal(pass()[0].recook,true);
  play(inspect);
  assert.equal(play(serve).returnedPlates,0);
  assert.equal(stock(),start-4);
  assert.deepEqual(pass(),[]);
  settle(play);
  assert.equal(reviews(),1);
  assert.equal(orderTotals(db,shiftId).sales,1600);
});
