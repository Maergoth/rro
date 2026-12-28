import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import {rmSync} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";
import test from "node:test";
import {signup,addCharacter} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase,transaction} from "../dist/server/database.js";
import {LiveService} from "../dist/server/live-service.js";
import {scorecard,shiftAssessments} from "../dist/server/work-assessment.js";
import {jobReview} from "../dist/server/npc-jobs.js";
import {lastPay} from "../dist/server/payroll.js";
import {ensureResidence} from "../dist/server/housing.js";
import {payServerTip,serverTips,tipRecipient} from "../dist/server/server-tips.js";
import {earn,specialize} from "../dist/server/mastery.js";
import {tableContact,tableWork} from "../dist/server/table-contact.js";
import {recordGreeting,serviceCoverage} from "../dist/server/host-rotation.js";
import {earnShiftLoot,lootOffers,rewardProgress} from "../dist/server/shift-loot.js";

const registry=loadContent();
const none={tables:0,tipCents:0};

function setup(t,hours=1) {
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,4,10,15)});
  const db=createDatabase(":memory:",registry),live=new LiveService(db,registry,1,1,false,true);
  t.after(()=>{live.stop();db.close()});
  const house=db.prepare(`SELECT h.id,h.region_id,r.demand FROM restaurants h JOIN regions r ON r.id=h.region_id
    WHERE h.is_npc=1 AND h.build_width>0 ORDER BY h.id LIMIT 1`).get();
  const shift=live.openShift(house.id,null,1,hours).id;
  // Keep the initial, unrelated tickets off the NPC rail for this visit.
  db.prepare("UPDATE service_tasks SET created_at=? WHERE service_shift_id=?").run(Date.now()+hours*3_600_000,shift);
  function employee(name) {
    const {account}=signup(db,registry,{username:"tips_"+name,email:name+"@example.invalid",
      password:randomUUID()+"8A!",displayName:name});
    db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,'server',?)")
      .run(randomUUID(),account.characterId,house.id,house.region_id,Date.now());
    live.join(account,shift,{kind:"employee",roleId:"server"});
    return account;
  }
  const a=employee("Maya"),b=employee("John"),sibling=addCharacter(db,registry,a,"Bo");
  const cash=who=>db.prepare("SELECT cash_cents FROM characters WHERE id=?").get(who.characterId).cash_cents;
  const tips=who=>serverTips(db,shift,who.characterId);
  const base=1700+11*house.demand;
  function table(size=2,guest=null) {
    const id=live.createParty(shift,guest?"player":"npc",guest?.characterId??null,size);
    db.prepare(`UPDATE parties SET traits_json='["quiet"]',special_guest='regular' WHERE id=?`).run(id);
    db.prepare("UPDATE party_orders SET menu_id='house',quantity=1,order_cents=0 WHERE party_id=?").run(id);
    return id;
  }
  function ticket(id,history,context={},activity="server-seat-order") {
    const task=live.createTask(shift,activity,id,null,context);
    db.prepare(`UPDATE service_tasks SET state='completed',action_count=?,history_json=?,completed_at=? WHERE id=?`)
      .run(history.length,JSON.stringify(history),Date.now(),task);
  }
  function review(id,service,state="departed",paid=state==="departed") {
    if(paid)ticket(id,[],{},"server-split-payment");
    db.prepare("UPDATE parties SET state=?,departed_at=? WHERE id=?").run(state,Date.now(),id);
    db.prepare(`INSERT INTO restaurant_reviews(id,restaurant_id,party_id,rating,dimensions_json,summary,created_at)
      VALUES(?,?,?,3,?,'Service',?)`).run(randomUUID(),house.id,id,JSON.stringify({service}),Date.now());
  }
  return {db,live,house,shift,a,b,sibling,cash,tips,base,table,ticket,review};
}

const step=(who,score=80,at=Date.now())=>({characterId:who.characterId,dutyRoleId:"server",score,at});

// Put the test party at a real table in the requested section, regardless of
// where the host's default best-fit choice happens to be on this floor.
function seatIn(f,server){
  const floor=f.live.view(f.live.snapshot(f.shift),f.a.characterId).hostStand.floorTables;
  const place=floor.find(t=>!t.held && t.serverId===server);
  assert.ok(place);
  const id=f.table();
  f.db.prepare("UPDATE party_tables SET object_id=? WHERE party_id=?").run(place.tableObjectId,id);
  f.db.prepare("UPDATE parties SET table_label=? WHERE id=?").run(place.label,id);
  f.live.advanceParty(id,"host-busser-arrival-dialogue");
  return id;
}

test("the host rotation persists through claim races and only the actual greeting consumes a turn",t=>{
  const f=setup(t),{db,live,shift,a,b}=f;
  const board=(worker=a,server=live)=>server.view(server.snapshot(shift),worker.characterId).hostStand;
  const arrival=worker=>seatIn(f,worker.characterId);
  assert.deepEqual(board().tables,[]);
  assert.equal(live.view(live.snapshot(shift),"outsider").hostStand,undefined);
  const opening=arrival(a);
  const first=arrival(b);
  const hint=(party,worker=a)=>live.view(live.snapshot(shift),worker.characterId).tasks
    .find(t=>t.partyId===party && t.activityId==="server-contextual-greeting");
  const job=hint(first);
  assert.equal(job.context.assignedServerId,null);
  assert.equal(job.context.suggestedServerId,b.characterId);
  assert.equal(job.context.suggestedName,"John");
  assert.equal(hint(first,b).context.suggestedServerId,b.characterId);
  const second=arrival(a);
  assert.equal(hint(second).context.suggestedServerId,a.characterId);
  const start=Date.now();
  const claim=ms=>({id:randomUUID(),shiftId:shift,type:"task.claim",payload:{taskId:job.id,visual:true},
    issuedAt:start+ms,ageMs:Date.now()-start-ms});
  t.mock.timers.tick(500);
  const [[suggested],[earlier]]=live.resolveFrame(shift,[
    {account:b,commands:[claim(165)]},{account:a,commands:[claim(14)]}
  ]);
  assert.equal(suggested.error.status,409);
  assert.equal(earlier.result.claimed,true);
  assert.equal(hint(first,b).context.suggestedServerId,undefined);
  assert.equal(hint(second,b).context.suggestedServerId,a.characterId);
  const owners=[a.characterId,b.characterId,a.characterId];
  assert.deepEqual(board().tables.map(r=>r.partyId),[opening,first,second]);
  assert.deepEqual(board().tables.map(r=>r.serverId),owners);
  assert.ok(board().tables.every(r=>r.greetedBy===null));
  const tone=live.snapshot(shift).tasks.find(t=>t.id===job.id).challenge;
  const greet={id:randomUUID(),shiftId:shift,type:"task.action",payload:{taskId:job.id,phase:0,inputs:tone.sequence}};
  const accepted=live.handleCommand(a,greet);
  assert.deepEqual(live.handleCommand(a,greet),accepted);
  assert.equal(tipRecipient(db,first).workerId,a.characterId,"ownership starts before drinks");
  const stand=board(b);
  assert.deepEqual(stand.tables.map(r=>r.serverId),owners);
  assert.deepEqual(stand.tables.map(r=>r.greetedBy),[null,"Maya",null]);
  assert.deepEqual(stand.rotation.map(r=>[r.name,r.turns]),[["John",0],["Maya",3]]);
  const resumed=new LiveService(db,registry,1,1,false,true);
  assert.deepEqual(board(a,resumed),stand);
  resumed.stop();
  const next=arrival(b);
  assert.equal(hint(next).context.suggestedServerId,b.characterId);
  live.leave(b,shift,false);
  assert.ok(board().tables.every(row=>row.serverId!==b.characterId));
});

test("NPC servers occupy real turns and greet under their own name",t=>{
  const f=setup(t),{live,shift,a,b}=f;
  live.leave(b,shift,false);
  const board=()=>live.view(live.snapshot(shift),a.characterId).hostStand;
  const npc=board().rotation.find(r=>r.npc);
  assert.ok(npc);
  seatIn(f,a.characterId);
  seatIn(f,npc.id);
  const assigned=board().tables.find(r=>r.serverId===npc.id);
  assert.ok(assigned);
  t.mock.timers.tick(16_000);
  live.simulateNpc(shift,Date.now());
  t.mock.timers.tick(35_000);
  live.simulateNpc(shift,Date.now());
  assert.equal(board().tables.find(t=>t.partyId===assigned.partyId).greetedBy,npc.name);
  assert.equal(board().tables.find(t=>t.serverId===a.characterId).greetedBy,null);
});

test("a paced NPC leaves even its own section to the greeter until the visit is neglected",t=>{
  const f=setup(t),{db,live,shift,a,b}=f;
  live.leave(b,shift,false);
  const npc=live.view(live.snapshot(shift),a.characterId).hostStand.rotation.find(r=>r.npc);
  const id=seatIn(f,npc.id);
  const job=live.snapshot(shift).tasks.find(task=>task.partyId===id && task.activityId==="server-contextual-greeting");
  const act=(type,fields={})=>live.handleCommand(a,{id:randomUUID(),type,shiftId:shift,payload:{taskId:job.id,...fields}});
  act("task.claim",{visual:true});
  const greeting=live.snapshot(shift).tasks.find(task=>task.id===job.id).challenge;
  act("task.action",{phase:0,inputs:greeting.sequence});
  act("task.release");
  const state=()=>db.prepare("SELECT state FROM service_tasks WHERE id=?").get(job.id).state;
  const pass=ms=>{
    t.mock.timers.tick(ms);
    live.simulateNpc(shift,Date.now()-1000);
  };
  pass(120_000);
  pass(179_999);
  assert.equal(state(),"open");
  pass(1);
  pass(35_000);
  assert.equal(state(),"completed");
  assert.equal(tipRecipient(db,id).workerId,a.characterId);
});

test("the greeter keeps the tip through a beverage handoff and disconnect",t=>{
  const {db,live,shift,a,b,sibling,cash,tips,base,table}=setup(t);
  const id=table(3);
  // Isolate this handoff from unrelated arrivals during the long meal.
  db.prepare("UPDATE service_shifts SET seating_limit=0 WHERE id=?").run(shift);
  // Keep the fixed house meal and berry drink. Random per-seat entrees
  // and toppings can otherwise change the check during NPC handoff.
  db.prepare(`UPDATE party_orders SET drink_id='berry',
    guest_voice=json_remove(guest_voice,'$.plan','$.trays','$.npcChoice','$.npcDrinks') WHERE party_id=?`).run(id);
  live.simulateNpc(shift);
  let job=live.snapshot(shift).tasks.find(task=>task.partyId===id && task.activityId==="server-contextual-greeting");
  assert.ok(job);
  const credit=who=>live.view(live.snapshot(shift),who.characterId).tasks.find(task=>task.id===job.id).context;
  assert.equal(credit(a).assignedServerId,null);
  const start=Date.now();
  const input=(type,payload={},issuedAt=Date.now())=>({shiftId:shift,id:randomUUID(),type,
    payload:{taskId:job.id,...payload},issuedAt,ageMs:Date.now()-issuedAt});
  t.mock.timers.tick(500);
  const [[late],[first]]=live.resolveFrame(shift,[
    {account:b,commands:[input("task.claim",{visual:true},start+45)]},
    {account:a,commands:[input("task.claim",{visual:true},start+10)]},
  ]);
  assert.equal(late.error.status,409);
  assert.equal(first.result.claimed,true);
  assert.equal(job.phaseCount,2);
  const greeting=live.snapshot(shift).tasks.find(t=>t.id===job.id).challenge;
  assert.equal(greeting.conversation.part,"tone");
  const welcomed=live.handleCommand(a,input("task.action",{phase:0,inputs:greeting.sequence}));
  assert.equal(welcomed.completed,false);
  const drink=live.snapshot(shift).tasks.find(t=>t.id===job.id).challenge;
  assert.equal(drink.conversation.part,"drink");
  const greeted=live.handleCommand(a,input("task.action",{phase:1,inputs:drink.sequence}));
  assert.equal(greeted.completed,true);
  job=live.snapshot(shift).tasks.find(t=>t.partyId===id && t.activityId==="server-beverage-discovery");
  assert.equal(credit(b).assignedServerId,a.characterId);
  assert.equal(credit(b).serverName,"Maya");
  assert.equal(job.phaseCount,3);
  live.handleCommand(a,input("task.claim",{visual:true}));
  for(let phase=0;phase<job.phaseCount;phase++){
    if(phase===2){
      live.handleCommand(a,input("task.release"));
      live.handleCommand(b,input("task.claim",{visual:true}));
    }
    const {challenge}=live.snapshot(shift).tasks.find(task=>task.id===job.id);
    t.mock.timers.tick(challenge.target);
    const result=live.handleCommand(phase===2?b:a,input("task.action",{phase,inputs:challenge.sequence}));
    assert.equal(result.success,true);
    assert.equal(result.assessment.count,phase===2?1:phase+3);
    assert.equal(result.assessment.match,100);
    assert.equal(result.assessment.score,result.score);
    assert.match(result.assessment.subject,/T\d+ · Service/);
  }
  const report=who=>live.view(live.snapshot(shift),who.characterId).scorecard;
  const assessments=shiftAssessments(db,shift);
  for(const who of [a,b])assert.deepEqual(scorecard(db,shift,who.characterId,assessments),report(who));
  assert.equal(assessments.has(sibling.characterId),false);
  assert.equal(report(a).count,4);
  assert.equal(report(b).count,1);
  assert.equal(report(sibling),undefined);
  assert.doesNotMatch(JSON.stringify(report(a)),/senseRoll|target|dueAt|panAt|calledAt|respondBy/);
  const completed=db.prepare("SELECT claimed_by_character_id,history_json FROM service_tasks WHERE id=?").get(job.id);
  assert.equal(completed.claimed_by_character_id,b.characterId);
  assert.deepEqual(JSON.parse(completed.history_json).map(s=>s.dutyRoleId),["server","server","server"]);
  live.leave(a,shift,false);
  live.leave(b,shift,false);
  const prior=cash(a),other=cash(b);
  const atExit=lastPay(db,shift,a.characterId);
  assert.equal(atExit.balanceCents,prior);
  assert.equal(atExit.tipCents,0);
  assert.deepEqual(tips(a),none,"payment waits for departure");
  const review=()=>db.prepare("SELECT dimensions_json FROM restaurant_reviews WHERE party_id=?").get(id);
  const waits=[];
  for(let n=0;n<22 && !review();n++){
    const pause=db.prepare("SELECT activity_id,created_at FROM service_tasks WHERE party_id=? AND state='dining'").get(id);
    if(pause){
      waits.push([pause.activity_id,pause.created_at-Date.now()]);
      t.mock.timers.tick(pause.created_at-Date.now());
      live.tick();
    }else live.simulateNpc(shift);
  }
  assert.deepEqual(waits,[["server-seat-order",120_000],["server-two-bite-check",120_000],["server-dessert-check-read",960_000]]);
  assert.ok(review(),"the NPC crew should finish the visit");
  const {service,food}=JSON.parse(review().dimensions_json);
  const rate=Math.round((.75*service+.25*food-1)*5);
  const tipCents=Math.round((base*3+600)*rate/100);
  assert.ok(tipCents>0);
  assert.deepEqual(tips(a),{tables:1,tipCents});
  assert.deepEqual(tips(b),none);
  assert.deepEqual(tips(sibling),none,"account sharing must not copy score credit");
  assert.equal(cash(a),prior+tipCents);
  assert.equal(cash(sibling),cash(a));
  assert.equal(cash(b),other);
  assert.deepEqual(lastPay(db,shift,a.characterId),atExit,"late tips do not rewrite an earlier receipt");
  // On reconnect only the winner sees the amount. Another worker can see
  // who led a table they helped without receiving that player's finances.
  live.join(a,shift,{kind:"employee",roleId:"server"});
  live.join(b,shift,{kind:"employee",roleId:"server"});
  const receipt=who=>report(who).recent.find(row=>row.unit==="server/"+id).receipt;
  assert.deepEqual(receipt(a),{checkCents:base*3+600,percent:rate,tipCents});
  assert.deepEqual(receipt(b),{name:"Maya"});
  assert.equal(report(sibling),undefined);
  live.finalizeReview(id);
  payServerTip(db,id);
  live.closeShift(shift);
  live.closeShift(shift);
  assert.equal(cash(a),prior+tipCents,"neither review retries nor shift closure pay twice");
  assert.equal(lastPay(db,shift,a.characterId).tipCents,0,"rejoining did not pay the same tip again");
  assert.equal(lastPay(db,shift,a.characterId).balanceCents,prior+tipCents);
  const [offer]=lootOffers(db,registry,a.characterId);
  assert.equal(offer.tipCents,tipCents);
  assert.equal(offer.basis,"tips");
  assert.equal(offer.score,Math.floor(tipCents/100));
});

test("the greeter can pass the order to another server without losing the tip",t=>{
  const {db,live,shift,a,b,sibling,tips,table,ticket,review}=setup(t);
  const id=table(2);
  const key=live.createTask(shift,"server-seat-order",id,null,
    {reorderStage:"call",menuId:"house",quantity:1,answeredAt:Date.now(),respondBy:Date.now()+75000,assignedServerId:b.characterId});
  const read=(frame,actor)=>live.view(frame,actor.characterId).tasks.find(t=>t.id===key);
  const check=(leader,name)=>{
    const frame=live.snapshot(shift);
    for(const actor of [a,b]){
      const job=read(frame,actor);
      assert.equal(job.state,"open");
      assert.equal(job.context.assignedServerId,leader?.characterId??null);
      assert.equal(job.context.serverName,name);
      assert.equal(job.claimedByCharacterId,null);
      assert.ok(!("tipCents" in job.context));
    }
    assert.ok(!("assignedServerId" in frame.tasks.find(t=>t.id===key).context));
    assert.ok(!("assignedServerId" in read(frame,sibling).context));
    assert.deepEqual(tips(a),none);
    assert.deepEqual(tips(b),none);
  };
  live.advanceParty(id,"host-busser-arrival-dialogue");
  check(null,null);
  recordGreeting(db,id,b.characterId);
  check(b,"John");
  recordGreeting(db,id,a.characterId);
  ticket(id,[step(b,100),step(a,78)],{},"server-contextual-greeting");
  check(b,"John");
  ticket(id,[step(b,81)]);
  check(b,"John");
  ticket(id,[step(b,88)]);
  check(b,"John");
  ticket(id,[{...step(a,100),dutyRoleId:"dishwasher"}]);
  check(b,"John");
  review(id,5);
  payServerTip(db,id);
  assert.equal(tips(b).tables,1);
  assert.deepEqual(tips(a),none);
});

test("NPC assistance waits for a missed visit AND unattended work, unless the greeter leaves",t=>{
  const f=setup(t),{db,shift,a,b,live}=f;
  const id=seatIn(f,b.characterId),began=Date.now();
  const allowed=(worker,waiting=began)=>serviceCoverage(db,shift,Date.now(),new Set())(worker,id,waiting);
  recordGreeting(db,id,a.characterId);
  assert.ok(allowed(a.characterId));
  t.mock.timers.tick(299_999);
  assert.ok(!allowed("npc/helper"));
  t.mock.timers.tick(1);
  assert.ok(!allowed("npc/helper",Date.now()-89_999));
  assert.ok(allowed("npc/helper",Date.now()-90_000));
  tableContact(db,shift,id,a.characterId,Date.now());
  t.mock.timers.tick(280_000);
  assert.equal(tableContact(db,shift,id,a.characterId,Date.now()),false);
  t.mock.timers.tick(30_000);
  assert.ok(!allowed("npc/helper"));
  live.leave(a,shift,false);
  assert.ok(allowed("npc/helper"));
  assert.equal(tipRecipient(db,id).workerId,a.characterId);
});

test("one visit penalty per employee per party, independent of task, station, crew type or seat",t=>{
  const {db,live,shift,a,b,table}=setup(t);
  const id=table(),other=table();
  const score=()=>db.prepare("SELECT satisfaction FROM parties WHERE id=?").get(id).satisfaction;
  assert.equal(tableContact(db,shift,id,a.characterId,Date.now()),false,"not seated");
  for(const party of [id,other])live.advanceParty(party,"host-busser-arrival-dialogue");
  const initial=score();
  const work=(worker,activity_id,final=true,ctx={})=>tableWork(db,{party_id:id,activity_id,service_shift_id:shift},
    ctx,worker,Date.now(),final);
  work(a.characterId,"server-contextual-greeting",false);
  work(a.characterId,"server-seat-order");
  work(b.characterId,"server-delivery-seat-match",false);
  work(b.characterId,"server-beverage-discovery");
  work("npc/chef","chef-plate-inspection");
  assert.equal(score(),initial-1);
  work(b.characterId,"server-delivery-seat-match");
  work(b.characterId,"server-two-bite-check");
  work("npc/runner","server-delivery-seat-match");
  work("npc/runner","server-delivery-seat-match");
  assert.equal(score(),initial-3);
  assert.equal(tableContact(db,shift,other,a.characterId,Date.now()),true);
  assert.equal(tableContact(db,shift,other,a.characterId,Date.now()),false);
  assert.equal(score(),initial-3);
});

test("a higher check and additional tables increase one worker's total without charging guests or the house",t=>{
  const {db,live,house,shift,base,a,b,sibling,cash,tips,table,ticket,review}=setup(t);
  const initial=cash(a),guestBalance=cash(b);
  const treasury=()=>db.prepare("SELECT treasury_cents FROM restaurants WHERE id=?").get(house.id).treasury_cents;
  const before=treasury();
  let tipCents=0;
  for(const [index,size] of [1,4,2,6,5,2].entries()) {
    const id=table(size,b);
    ticket(id,[step(a)]);
    for(let plate=0;plate<size;plate++)
      ticket(id,[{npc:true}],{reorderStage:"heat",orderCents:800,servedOrder:1,plate:plate+1},"cook-heat-control");
    ticket(id,[step(a)],{orderCents:2500,servedOrder:0});
    ticket(id,[step(a)],{costCents:6000,guestChallenge:"tasting-menu"});
    review(id,5);
    payServerTip(db,id);
    payServerTip(db,id);
    tipCents+=Math.round((base+800)*size*.2);
    assert.deepEqual(tips(a),{tables:index+1,tipCents});
    const room=live.snapshot(shift);
    const progress=live.view(room,a.characterId).rewardProgress;
    assert.equal(progress.tables,index+1);
    assert.equal(progress.tipCents,tipCents);
    assert.equal(progress.basis,"tips");
    assert.equal(progress.score,Math.min(100,Math.floor(tipCents/100)));
    assert.equal(live.view(room,b.characterId).rewardProgress.tipCents,0);
    assert.equal(live.view(room,sibling.characterId).rewardProgress,undefined);
    assert.equal(room.rewardProgress,undefined,"private totals never mutate the shared snapshot");
  }
  assert.ok(tipCents>10000,"tips continue to accrue after the loot score reaches 100");
  assert.equal(cash(a),initial,"earned tips are held until the end of the worker's shift");
  live.leave(a,shift);
  assert.equal(cash(a),initial+tipCents);
  const settled=lastPay(db,shift,a.characterId);
  assert.equal(settled.tipCents,tipCents);
  assert.equal(settled.balanceCents,initial+tipCents);
  assert.equal(cash(b),guestBalance);
  assert.equal(treasury(),before);
  assert.deepEqual(serverTips(db,shift+"-different",a.characterId),none);
});

test("Server loot uses $1 per point, then tips per actual hour worked, never time away",t=>{
  const {db,live,shift,a,table}=setup(t,3);
  const worker=a.characterId,party=table();
  earnShiftLoot(db,shift,worker,"server","server",95);
  // Place the cumulative total exactly one cent either side of each gate.
  // The other tests exercise check settlement and the actual wallet credit.
  const total=cents=>db.prepare(`INSERT INTO server_tips
    (party_id,shift_id,character_id,check_cents,percent,tip_cents,created_at)
    VALUES(?,?,?,?,20,?,?) ON CONFLICT(party_id) DO UPDATE SET
    check_cents=excluded.check_cents,tip_cents=excluded.tip_cents`)
    .run(party,shift,worker,cents*5,cents,Date.now());
  const progress=()=>rewardProgress(db,shift,worker);
  const advance=minutes=>t.mock.timers.tick(minutes*60000);
  advance(10);
  for(const [cents,score,purple,orange] of [
    [99,0,0,0],[100,1,0,0],[8599,85,0,0],[8600,86,1,0],[9599,95,10,0],[9600,96,11,1],[10000,100,15,5]
  ]){
    total(cents);
    const p=progress();
    assert.equal(p.tipCents,cents);
    assert.equal(p.scoredTipCents,cents);
    assert.deepEqual([p.score,p.purpleChance,p.orangeChance],[score,purple,orange]);
  }
  total(9600);
  advance(50);
  assert.equal(progress().score,96);
  live.leave(a,shift);
  const first=lootOffers(db,registry,worker).find(o=>o.hour===1);
  assert.equal(first.score,96);
  advance(15);
  live.join(a,shift,{kind:"employee",roleId:"server"});
  advance(30);
  assert.equal(progress().score,64);
  assert.equal(progress().scoredTipCents,6400);
  assert.equal(progress().tipCents,9600);
  total(17200);
  advance(29);
  assert.equal(progress().score,86);
  advance(1);
  assert.equal(progress().hours,2);
  assert.equal(progress().score,86);
  assert.equal(progress().scoredTipCents,8600);
  total(19199);
  assert.equal(progress().orangeChance,0);
  total(19200);
  assert.equal(progress().score,96);
  assert.equal(progress().scoredTipCents,9600);
  live.leave(a,shift);
  const offers=lootOffers(db,registry,worker);
  assert.deepEqual(offers.find(o=>o.hour===1),first,"later work cannot reroll the first purchase");
  const second=offers.find(o=>o.hour===2);
  assert.equal(second.score,96);
  assert.equal(second.tipCents,19200);
  assert.equal(second.scoredTipCents,9600);
});

test("Lovable increases the server receipt once without changing the guest's tip percentage",t=>{
  const {db,a,base,cash,tips,table,ticket,review,live,shift}=setup(t);
  const before=cash(a),id=a.characterId;
  for(const perk of ["server-timing-1","web-server-timing-tiny","web-server-timing-small","web-server-timing-large"]){
    for(let i=0;i<5;i++)earn(db,id,"bartender-pour",true);
    specialize(db,registry,id,{node:"server/timing",perk,level:0});
  }
  const party=table(1);
  ticket(party,[step(a)]);
  review(party,5);
  const expected=Math.round(Math.round(base*.2)*1.05);
  payServerTip(db,party);
  payServerTip(db,party);
  assert.deepEqual(tips(a),{tables:1,tipCents:expected});
  assert.equal(db.prepare("SELECT percent FROM server_tips WHERE party_id=?").get(party).percent,20);
  live.leave(a,shift);
  payServerTip(db,party);
  assert.equal(cash(a),before+expected);
});

test("poor service can erase a table's tip without reversing earlier earnings",t=>{
  const {db,a,base,cash,tips,table,ticket,review,live,shift}=setup(t);
  const prior=cash(a);
  for(const service of [5,1]) {
    const id=table(1);
    ticket(id,[step(a)]);
    review(id,service);
    payServerTip(db,id);
  }
  assert.deepEqual(tips(a),{tables:2,tipCents:Math.round(base*.2)});
  live.leave(a,shift);
  assert.equal(cash(a),prior+Math.round(base*.2));
});

test("family contribution is charged once on earned wages, pending tips and late payments",t=>{
  const {db,a,base,cash,table,ticket,review,shift,live}=setup(t);
  const before=cash(a);
  transaction(db,()=>ensureResidence(db,a.characterId,Date.now()));
  const first=table(1),late=table(1);
  for(const id of [first,late])ticket(id,[step(a)]);
  review(first,5);
  payServerTip(db,first);
  t.mock.timers.tick(900_000);
  assert.equal(cash(a),before);
  live.leave(a,shift);
  const receipt=lastPay(db,shift,a.characterId);
  assert.ok(receipt.wagesCents>0);
  assert.equal(receipt.tipCents,Math.round(base*.2));
  const gross=receipt.wagesCents+receipt.tipCents;
  assert.equal(receipt.familyContributionCents,Math.round(gross*.02));
  assert.equal(cash(a),before+gross-receipt.familyContributionCents);
  review(late,5);
  payServerTip(db,late);
  payServerTip(db,late);
  assert.equal(cash(a),receipt.balanceCents+receipt.tipCents-Math.round(receipt.tipCents*.02));
  assert.deepEqual(lastPay(db,shift,a.characterId),receipt);
});

test("only NPC friends leave 30%, and a second settlement cannot duplicate their tip",t=>{
  const {db,a,b,base,cash,table,ticket,review,shift,live}=setup(t);
  const before=cash(a);
  let total=0;
  for(const [guest,special,percent] of [[null,"friend",30],[null,"critic",20],[b,"friend",20]]){
    const id=table(2,guest);
    db.prepare("UPDATE parties SET special_guest=? WHERE id=?").run(special,id);
    ticket(id,[step(a)]);
    review(id,5);
    payServerTip(db,id);
    payServerTip(db,id);
    const row=db.prepare("SELECT percent,tip_cents FROM server_tips WHERE party_id=? AND shift_id=?").get(id,shift);
    assert.equal(row.percent,percent);
    assert.equal(row.tip_cents,Math.round(base*2*percent/100));
    total+=row.tip_cents;
  }
  assert.equal(cash(a),before);
  live.leave(a,shift);
  assert.equal(cash(a)-before,total);
});

test("an old 20% receipt table upgrades once, preserving tips, the worker index and account balances",t=>{
  const {db,shift,a,sibling,base,table,ticket,review,cash,live}=setup(t);
  const path=join(tmpdir(),"rro-server-tips-"+randomUUID()+".sqlite");
  t.after(()=>{for(const suffix of ["","-wal","-shm"])rmSync(path+suffix,{force:true})});
  const prior=table(),friend=table();
  for(const id of [prior,friend]){
    ticket(id,[step(a)]);
    review(id,5);
  }
  payServerTip(db,prior);
  live.leave(a,shift);
  const paid=cash(a);
  const receipt=(conn,id)=>conn.prepare("SELECT * FROM server_tips WHERE party_id=?").get(id);
  const original=receipt(db,prior);
  assert.equal(original.percent,20);
  // Recreate the former constraint, then open a disposable copy twice.
  const schema=db.prepare("SELECT sql FROM sqlite_schema WHERE name='server_tips'").get().sql;
  db.exec(`ALTER TABLE server_tips RENAME TO new_tips;
    ${schema.replace("BETWEEN 0 AND 30","BETWEEN 0 AND 20")};
    INSERT INTO server_tips SELECT * FROM new_tips;
    DROP TABLE new_tips;
    CREATE INDEX server_tips_by_worker ON server_tips(shift_id,character_id);`);
  assert.throws(()=>db.prepare("UPDATE server_tips SET percent=30").run(),/CHECK/);
  db.prepare("VACUUM INTO ?").run(path);
  const bonus=Math.round(base*2*.30);
  for(const reopen of [false,true]){
    const current=createDatabase(path,registry);
    try{
      const wallet=account=>current.prepare("SELECT cash_cents FROM characters WHERE id=?").get(account.characterId).cash_cents;
      assert.deepEqual(receipt(current,prior),original);
      assert.equal(wallet(a),paid+(reopen?bonus:0));
      assert.ok(current.prepare("SELECT 1 FROM pragma_index_list('server_tips') WHERE name='server_tips_by_worker'").get());
      current.prepare("UPDATE parties SET special_guest='friend' WHERE id=?").run(friend);
      payServerTip(current,prior);
      payServerTip(current,friend);
      assert.equal(receipt(current,friend).percent,30);
      assert.equal(wallet(a),paid+bonus);
      assert.equal(wallet(sibling),wallet(a));
      assert.equal(serverTips(current,shift,a.characterId).tables,2);
      assert.throws(()=>current.prepare("UPDATE server_tips SET percent=31").run(),/CHECK/);
      assert.deepEqual(current.prepare("PRAGMA foreign_key_check").all(),[]);
    }finally{current.close()}
  }
});

test("order ownership survives role changes, later high scores and legacy order history",t=>{
  const {db,live,shift,base,a,b,tips,table,ticket,review}=setup(t);
  const first=table(),second=table();
  const legacy={characterId:a.characterId,score:92,at:7};
  ticket(first,[step(b,85,1),legacy],{},"server-contextual-greeting");
  ticket(first,[step(b,100),step(b,100)],{},"chef-plate-inspection");
  ticket(second,[step(a,90,2)]);
  ticket(second,[step(b,100,6),step(b,100,7)]);
  assert.equal(jobReview(db,shift,a.characterId,randomUUID(),"server",200,90,Date.now()),true);
  live.join(a,shift,{kind:"employee",roleId:"chef"});
  for(const id of [first,second]){
    review(id,3);
    payServerTip(db,id);
  }
  assert.deepEqual(tips(a),{tables:2,tipCents:2*Math.round(base*2*.1)});
  assert.deepEqual(tips(b),none);
});

test("an expired or supplemental payment is not a paid receipt, and a late settlement pays only once",t=>{
  const {db,a,base,tips,table,ticket,review}=setup(t);
  const id=table();
  ticket(id,[step(a)]);
  ticket(id,[],{},"server-split-payment");
  db.prepare("UPDATE service_tasks SET state='expired' WHERE party_id=? AND activity_id='server-split-payment'").run(id);
  ticket(id,[],{guestChallenge:true},"server-split-payment");
  review(id,5,"departed",false);
  payServerTip(db,id);
  assert.deepEqual(tips(a),none);
  ticket(id,[],{},"server-split-payment");
  payServerTip(db,id);
  payServerTip(db,id);
  assert.deepEqual(tips(a),{tables:1,tipCents:Math.round(base*2*.2)});
});

test("no tips on walkouts, self-visits, unattended tables or incomplete tickets",t=>{
  const {db,a,b,sibling,tips,table,ticket,review}=setup(t);
  const walked=table(),self=table(1,sibling),npc=table(),incomplete=table();
  ticket(walked,[step(a)]);
  review(walked,5,"walked-out");
  ticket(self,[step(a)]);
  review(self,5);
  ticket(npc,[step(b),{npc:true,npcId:"npc/2",npcName:"Jo"}],{},"server-contextual-greeting");
  ticket(npc,[step(b,100)]);
  assert.deepEqual(tipRecipient(db,npc),{workerId:"npc/2",name:"Jo"});
  review(npc,5);
  ticket(incomplete,[step(a)]);
  db.prepare("UPDATE service_tasks SET state='claimed' WHERE party_id=?").run(incomplete);
  review(incomplete,5);
  for(const id of [walked,self,npc,incomplete])payServerTip(db,id);
  assert.deepEqual(tips(a),none);
  assert.deepEqual(tips(b),none);
});

test("a rolled back checkout leaves neither a tip receipt nor a wallet credit",t=>{
  const {db,a,base,cash,tips,table,ticket,review,live,shift}=setup(t);
  const id=table(1),balance=cash(a);
  ticket(id,[step(a)]);
  review(id,4);
  assert.throws(()=>transaction(db,()=>{
    payServerTip(db,id);
    assert.ok(tips(a).tipCents>0);
    assert.equal(cash(a),balance);
    throw Error("retry the checkout");
  }),/retry the checkout/);
  assert.equal(cash(a),balance);
  assert.deepEqual(tips(a),none);
  payServerTip(db,id);
  live.leave(a,shift);
  assert.equal(cash(a),balance+Math.round(base*.15));
});
