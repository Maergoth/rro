import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import test from "node:test";
import {signup,addCharacter} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase,transaction} from "../dist/server/database.js";
import {LiveService} from "../dist/server/live-service.js";
import {payServerTip,serverTips} from "../dist/server/server-tips.js";
import {lootOffers} from "../dist/server/shift-loot.js";

const registry=loadContent();
const none={tables:0,tipCents:0};

function setup(t) {
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,4,10,15)});
  const db=createDatabase(":memory:",registry),live=new LiveService(db,registry,1,1,false,true);
  t.after(()=>{live.stop();db.close()});
  const house=db.prepare(`SELECT h.id,h.region_id,r.demand FROM restaurants h JOIN regions r ON r.id=h.region_id
    WHERE h.is_npc=1 AND h.build_width>0 ORDER BY h.id LIMIT 1`).get();
  const shift=live.openShift(house.id,null).id;
  // Keep the initial, unrelated tickets off the NPC rail for this visit.
  db.prepare("UPDATE service_tasks SET created_at=? WHERE service_shift_id=?").run(Date.now()+90000,shift);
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
    db.prepare(`UPDATE parties SET traits_json='["quiet"]' WHERE id=?`).run(id);
    db.prepare("UPDATE party_orders SET menu_id='house',quantity=1,order_cents=0 WHERE party_id=?").run(id);
    return id;
  }
  function ticket(id,history,context={},activity="server-seat-order") {
    const task=live.createTask(shift,activity,id,null,context);
    db.prepare(`UPDATE service_tasks SET state='completed',action_count=?,history_json=?,completed_at=? WHERE id=?`)
      .run(history.length,JSON.stringify(history),Date.now(),task);
  }
  function review(id,service,state="departed") {
    db.prepare("UPDATE parties SET state=?,departed_at=? WHERE id=?").run(state,Date.now(),id);
    db.prepare(`INSERT INTO restaurant_reviews(id,restaurant_id,party_id,rating,dimensions_json,summary,created_at)
      VALUES(?,?,?,3,?,'Service',?)`).run(randomUUID(),house.id,id,JSON.stringify({service}),Date.now());
  }
  return {db,live,house,shift,a,b,sibling,cash,tips,base,table,ticket,review};
}

const step=(who,score=80,at=Date.now())=>({characterId:who.characterId,dutyRoleId:"server",score,at});

test("the first click wins the greeting, the server doing most steps keeps the tip after handoff and disconnect",t=>{
  const {db,live,shift,a,b,sibling,cash,tips,base,table}=setup(t);
  const id=table(3);
  db.prepare("UPDATE party_orders SET drink_id='berry' WHERE party_id=?").run(id);
  live.simulateNpc(shift);
  let job=live.snapshot(shift).tasks.find(task=>task.partyId===id && task.activityId==="server-contextual-greeting");
  assert.ok(job);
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
  assert.equal(job.phaseCount,1);
  const greeting=live.snapshot(shift).tasks.find(t=>t.id===job.id).challenge;
  const greeted=live.handleCommand(a,input("task.action",{phase:0,inputs:[greeting.target]}));
  assert.equal(greeted.completed,true);
  job=live.snapshot(shift).tasks.find(t=>t.partyId===id && t.activityId==="server-beverage-discovery");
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
    assert.equal(result.assessment.count,phase===2?1:phase+2);
    assert.equal(result.assessment.match,100);
    assert.equal(result.assessment.score,result.score);
    assert.match(result.assessment.subject,/T\d+ · Service/);
  }
  const report=who=>live.view(live.snapshot(shift),who.characterId).scorecard;
  assert.equal(report(a).count,3);
  assert.equal(report(b).count,1);
  assert.equal(report(sibling),undefined);
  assert.doesNotMatch(JSON.stringify(report(a)),/senseRoll|target|dueAt|panAt|calledAt|respondBy/);
  const completed=db.prepare("SELECT claimed_by_character_id,history_json FROM service_tasks WHERE id=?").get(job.id);
  assert.equal(completed.claimed_by_character_id,b.characterId);
  assert.deepEqual(JSON.parse(completed.history_json).map(s=>s.dutyRoleId),["server","server","server"]);
  live.leave(a,shift,false);
  live.leave(b,shift,false);
  const prior=cash(a),other=cash(b);
  assert.deepEqual(tips(a),none,"payment waits for departure");
  const review=()=>db.prepare("SELECT dimensions_json FROM restaurant_reviews WHERE party_id=?").get(id);
  for(let n=0;n<22 && !review();n++){
    const pause=db.prepare("SELECT created_at FROM service_tasks WHERE party_id=? AND state='dining'").get(id);
    if(pause){
      t.mock.timers.tick(pause.created_at-Date.now());
      live.tick();
    }else live.simulateNpc(shift);
  }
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
  live.finalizeReview(id);
  payServerTip(db,id);
  live.closeShift(shift);
  live.closeShift(shift);
  assert.equal(cash(a),prior+tipCents,"neither review retries nor shift closure pay twice");
  const [offer]=lootOffers(db,registry,a.characterId);
  assert.equal(offer.tipCents,tipCents);
  assert.equal(offer.basis,"tips");
  assert.equal(offer.score,Math.floor(tipCents/100));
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
      ticket(id,[{npc:true}],{orderCents:800,servedOrder:1,plate:plate+1},"cook-heat-control");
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
  assert.ok(tipCents>10000,"the wallet keeps earning above the opportunity score cap");
  assert.equal(cash(a),initial+tipCents);
  assert.equal(cash(b),guestBalance);
  assert.equal(treasury(),before);
  assert.deepEqual(serverTips(db,shift+"-different",a.characterId),none);
});

test("poor service can erase a table's tip without reversing earlier earnings",t=>{
  const {db,a,base,cash,tips,table,ticket,review}=setup(t);
  const prior=cash(a);
  for(const service of [5,1]) {
    const id=table(1);
    ticket(id,[step(a)]);
    review(id,service);
    payServerTip(db,id);
  }
  assert.deepEqual(tips(a),{tables:2,tipCents:Math.round(base*.2)});
  assert.equal(cash(a),prior+Math.round(base*.2));
});

test("recorded duty, then quality and earlier service decide ties independently of the current seat",t=>{
  const {db,live,shift,base,a,b,tips,table,ticket,review}=setup(t);
  const first=table(),second=table();
  const legacy={characterId:a.characterId,score:92,at:7};
  ticket(first,[step(b,85,1),legacy,{...step(b,100),dutyRoleId:"cook"},{...legacy,characterId:b.characterId,offRole:true}]);
  ticket(first,[step(b,100),step(b,100)],{},"chef-plate-inspection");
  ticket(second,[step(b,90,6),step(a,90,2),{npc:true}]);
  live.join(a,shift,{kind:"employee",roleId:"chef"});
  for(const id of [first,second]){
    review(id,3);
    payServerTip(db,id);
  }
  assert.deepEqual(tips(a),{tables:2,tipCents:2*Math.round(base*2*.1)});
  assert.deepEqual(tips(b),none);
});

test("no tips on walkouts, self-visits, unattended tables or incomplete tickets",t=>{
  const {db,a,b,sibling,tips,table,ticket,review}=setup(t);
  const walked=table(),self=table(1,sibling),npc=table(),incomplete=table();
  ticket(walked,[step(a)]);
  review(walked,5,"walked-out");
  ticket(self,[step(a)]);
  review(self,5);
  ticket(npc,[{npc:true},{...step(b),dutyRoleId:"manager"}]);
  review(npc,5);
  ticket(incomplete,[step(a)]);
  db.prepare("UPDATE service_tasks SET state='claimed' WHERE party_id=?").run(incomplete);
  review(incomplete,5);
  for(const id of [walked,self,npc,incomplete])payServerTip(db,id);
  assert.deepEqual(tips(a),none);
  assert.deepEqual(tips(b),none);
});

test("a rolled back checkout leaves neither a tip receipt nor a wallet credit",t=>{
  const {db,a,base,cash,tips,table,ticket,review}=setup(t);
  const id=table(1),balance=cash(a);
  ticket(id,[step(a)]);
  review(id,4);
  assert.throws(()=>transaction(db,()=>{
    payServerTip(db,id);
    assert.ok(cash(a)>balance);
    throw Error("retry the checkout");
  }),/retry the checkout/);
  assert.equal(cash(a),balance);
  assert.deepEqual(tips(a),none);
  payServerTip(db,id);
  assert.equal(cash(a),balance+Math.round(base*.15));
});
