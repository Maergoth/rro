import { addCovers } from "../dist/server/cleanup.js";
import { visualAnswer, pourTime } from "./visual-inputs.mjs";
import assert from "node:assert/strict";
import test from "node:test";
import { randomUUID } from "node:crypto";
import { once } from "node:events";
import { signup } from "../dist/server/auth.js";
import { loadContent } from "../dist/server/content.js";
import { createDatabase } from "../dist/server/database.js";
import { createHttpServer } from "../dist/server/http-server.js";
import {ServiceAfterPrep,secondGrill} from "./serving.mjs";
import { foundRestaurant } from "../dist/server/layout-service.js";
import { schedule } from "../dist/server/operations.js";
import { careerStatus } from "../dist/server/career.js";

const registry=loadContent(), regionId="us-mid-atlantic";
const hour=3600000;
function kitchen(t,now=Date.UTC(2027,0,7,18)) {
  t.mock.timers.enable({apis:["Date"],now});
  const db=createDatabase(":memory:",registry);
  const live=new ServiceAfterPrep(db,registry,10,5,false,true);
  t.after(()=>{live.stop();db.close()});
  const create=username=>signup(db,registry,{username,email:username+"@test.invalid",displayName:username,password:randomUUID()});
  const {account:owner,sessionToken}=create("Blair");
  const house=foundRestaurant(db,registry,owner,{name:"East House",regionId,finance:true}).id;
  const id=live.openShift(house,owner).id;
  // Model a five-cover rush already served, independent of active bookings.
  const serve=n=>{addCovers(db,id,n);live.refillCleanup(id)};
  assert.equal(live.snapshot(id).cleanup.dishes,0);
  serve(5);
  const join=(account,roleId)=>live.join(account,id,{kind:"employee",roleId});
  const hire=(username,role)=>{
    const {account}=create(username);
    db.prepare("INSERT INTO employments (id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES (?,?,?,?,?,?)")
      .run(randomUUID(),account.characterId,house,regionId,role,Date.now());
    join(account,role);
    return account;
  };
  const read=()=>live.snapshot(id);
  const send=(who,type,payload)=>live.handleCommand(who,{id:randomUUID(),type,shiftId:id,payload});
  const claim=(who,taskId)=>send(who,"task.claim",{taskId,visual:true});
  const act=(who,taskId,wrong=false)=>{
    const task=read().tasks.find(x=>x.id===taskId);
    const c=task.challenge;
    if(c.kind==="sear"){
      const payload={taskId,phase:task.phaseIndex};
      const {panScale}=send(who,"kitchen.start",payload);
      if(!wrong)t.mock.timers.tick(Math.ceil(c.target*panScale));
      return send(who,"kitchen.turn",{...payload,rotation:visualAnswer(c)[1]});
    }
    if(c.kind==="pour")t.mock.timers.tick(pourTime(c));
    const inputs=visualAnswer(c);
    const options=["dispatch","reset"].includes(c.kind)?5:3;
    return send(who,"task.action",{taskId,phase:task.phaseIndex,inputs:wrong && !c.stains?inputs.map(x=>(x+1)%options):inputs});
  };
  const play=(who,taskId,wrong=false)=>{
    claim(who,taskId);
    const length=read().tasks.find(x=>x.id===taskId).phaseCount;
    const steps=Array.from({length},()=>act(who,taskId,wrong));
    assert.equal(steps.at(-1).completed,true);
    return steps;
  };
  const post=()=>db.prepare("SELECT category,amount_cents cents FROM ledger_entries WHERE reference_id=? AND category LIKE 'closing-%' ORDER BY category").all(id).map(x=>({...x}));
  const money=()=>db.prepare("SELECT treasury_cents FROM restaurants WHERE id=?").get(house).treasury_cents;
  const tick=ms=>{t.mock.timers.tick(ms);live.tick()};
  return {serve,db,live,id,house,owner,sessionToken,join,hire,claim,act,play,read,send,post,tick,money};
}

test("a deferred POS order leaves hands free for the mop without releasing the table",t=>{
  const {db,live,id,owner,join,send}=kitchen(t);
  join(owner,"server");
  const pending=live.createTask(id,"server-contextual-greeting",null,null,{});
  const worker=owner.characterId;
  db.prepare("UPDATE shift_presences SET position_x=16.5,position_y=5.5 WHERE service_shift_id=? AND character_id=?").run(id,worker);
  db.prepare("UPDATE service_tasks SET claimed_by_character_id=?,state='claimed',phase_index=1 WHERE id=?").run(worker,pending);
  const mop=operation=>send(owner,"floor.tool",{operation,tool:"mop"});
  assert.throws(()=>mop("take"),/release your task/);
  db.prepare("UPDATE service_tasks SET context_json=json_set(context_json,'$.deferredOrder',1) WHERE id=?").run(pending);
  mop("take");
  assert.equal(db.prepare("SELECT tool FROM floor_tools WHERE worker=?").get(worker).tool,"mop");
  mop("return");
  assert.equal(db.prepare("SELECT claimed_by_character_id FROM service_tasks WHERE id=? AND state='claimed'").get(pending).claimed_by_character_id,worker);
});

test("covers and cooking generate dirty items without inventing spills or repairs. A dish is only cleared once",t=>{
  const {serve,live,id,owner,join,read,play,hire}=kitchen(t);
  join(owner,"cook");
  const server=hire("River","server");
  const opening=read().cleanup;
  assert.equal(opening.dishes,10);
  assert.equal(opening.trash,5);
  assert.equal(opening.penalty,0);
  const prep=()=>live.createTask(id,"cook-knife-prep",null,null,{});
  const first=play(owner,prep());
  assert.equal(first[0].pressure,0);
  assert.equal(read().cleanup.dishes,11);
  assert.equal(read().cleanup.trash,6);
  for(let i=0;i<14;i++)serve(5);
  const hot=read().cleanup;
  assert.equal(hot.dishes,151);
  assert.equal(hot.trash,76);
  assert.equal(hot.spills,0);
  assert.equal(hot.maintenance,0);
  assert.equal(hot.penalty,18);
  const busy=play(owner,prep());
  assert.ok(busy[0].score<first[0].score);
  assert.equal(busy[0].pressure,18);
  const dishes=()=>read().tasks.filter(x=>x.context.cleanup==="dishes");
  assert.deepEqual(new Set(dishes().map(x=>x.challengeKind)),new Set(["scrub","rack"]));
  const before=read().cleanup.dishes;
  play(server,dishes().find(task=>task.challengeKind==="rack").id,true);
  assert.equal(dishes().filter(task=>task.challengeKind==="rack").length,1);
  const middle=read().cleanup.dishes;
  play(server,dishes().find(task=>task.challengeKind==="scrub").id);
  assert.equal(before-middle,3);
  assert.equal(middle-read().cleanup.dishes,3);
  assert.equal(read().cleanup.spills,0);
});

test("every live plate or spill reduces the actual backlog and earns normal action XP",t=>{
  const {serve,id,live,owner,join,read,play,db,send,claim}=kitchen(t);
  join(owner,"dishwasher");
  for(let i=0;i<4;i++)serve(5);
  assert.equal(read().cleanup.spills,0);
  const actor=owner.characterId;
  const move=(x,y)=>db.prepare("UPDATE shift_presences SET position_x=?,position_y=? WHERE service_shift_id=? AND character_id=?").run(x,y,id,actor);
  const drop=live.createTask(id,"server-beverage-discovery",null,null,{});
  move(4.5,5.5);
  claim(owner,drop);
  live.maybeCreateIncident(id,null,drop,"Overflowing drink",40);
  send(owner,"task.release",{taskId:drop});
  assert.equal(read().cleanup.spills,1);
  for (const [kind,queue,path] of [["scrub","dishes","chemistry"],["spill","spills","reliability"]]) {
    const before=read().cleanup[queue];
    const task=read().tasks.find(x=>x.challengeKind===kind);
    assert.equal(task.context.cleanup,queue);
    if(kind==="spill"){
      assert.throws(()=>claim(owner,task.id),/mop bucket/);
      const tool=operation=>send(owner,"floor.tool",{operation,tool:"mop"});
      assert.throws(()=>tool("take"),/cleaning station/);
      move(16.5,5.5);
      tool("take");
      assert.throws(()=>claim(owner,task.id),/spill/);
      move(4.5,5.5);
    }
    const steps=play(owner,task.id);
    assert.equal(before-read().cleanup[queue],kind==="scrub"?3:1);
    assert.equal(steps.at(-1).cleared,before-read().cleanup[queue]);
    assert.equal(steps.at(-1).kitchenAfter,read().cleanup.penalty);
    if(kind==="spill"){
      const back=()=>send(owner,"floor.tool",{operation:"return",tool:"mop"});
      assert.throws(back,/cleaning station/);
      assert.throws(()=>claim(owner,drop),/Return the mop/);
      move(16.5,5.5);
      back();
      assert.deepEqual(read().layout.tools,[]);
    }
    assert.equal(steps.at(-1).growth.node,"dishwasher/"+path);
    assert.equal(steps.at(-1).growth.amount,10);
  }
});

test("a mixed load can go through a quick rack, leaving pans for hand washing even across a handoff",t=>{
  const {db,id,owner,live,join,hire,read,send,claim,act,play}=kitchen(t);
  join(owner,"dishwasher");
  const cover=hire("Parker","server");
  db.prepare("UPDATE shift_cleanup SET dishes=dishes+3,pans=3 WHERE shift_id=?").run(id);
  const available=()=>live.view(read(),owner.characterId).tasks.filter(t=>t.context.cleanup==="dishes");
  const rack=taskId=>send(owner,"task.claim",{taskId,visual:true,dishMethod:"rack"});
  const [first]=available();
  assert.equal(first.rackSteps.length,4);
  const response=rack(first.id);
  assert.deepEqual(response.challenge.sequence,first.rackSteps[0].challenge.sequence);
  assert.equal(available().length,1);
  assert.equal(available()[0].phaseCount,4);
  act(owner,first.id);
  send(owner,"task.release",{taskId:first.id});
  assert.equal(available()[0].phaseIndex,1);
  assert.equal(available()[0].rackSteps,undefined);
  const resume=claim(cover,first.id);
  assert.equal(resume.phaseIndex,1);
  assert.deepEqual(resume.challenge.washLoad,response.challenge.washLoad);
  assert.throws(()=>send(cover,"task.action",{taskId:first.id,phase:1,inputs:response.challenge.washLoad}),/remaining spots/);
  act(cover,first.id);
  act(cover,first.id);
  assert.deepEqual(available()[0].challenge.sequence,response.challenge.washLoad);
  const result=act(cover,first.id);
  assert.equal(result.cleared,3);
  assert.equal(result.pansCleared,0);
  assert.equal(read().cleanup.pans,3);
  for(const n of [3,3,1]){
    const [job]=available();
    rack(job.id);
    for(let i=0;i<n;i++)act(owner,job.id);
    assert.equal(act(owner,job.id).cleared,n);
  }
  assert.equal(read().cleanup.dishes,3);
  const [last]=available();
  assert.equal(last.rackSteps,undefined);
  assert.throws(()=>rack(last.id),{status:409});
  assert.equal(play(owner,last.id).at(-1).pansCleared,3);
  assert.equal(read().cleanup.dishes,0);
  assert.equal(available().length,0);
});

test("a stale rack request can't reset a started scrub or duplicate an existing rack",t=>{
  const {serve,owner,join,read,send,claim,act}=kitchen(t);
  join(owner,"dishwasher");
  const job=read().tasks.find(x=>x.context.cleanup==="dishes");
  const rack=()=>send(owner,"task.claim",{taskId:job.id,visual:true,dishMethod:"rack"});
  claim(owner,job.id);
  act(owner,job.id);
  send(owner,"task.release",{taskId:job.id});
  assert.throws(rack,{status:409});
  serve(8);
  assert.throws(rack,{status:409});
  const jobs=read().tasks.filter(task=>task.context.cleanup==="dishes");
  assert.equal(jobs.filter(x=>x.challengeKind==="rack").length,1);
  assert.equal(jobs.find(x=>x.id===job.id).phaseIndex,1);
});

test("closing buses the remaining place settings once before pricing relief",t=>{
  const {db,owner,join,read,tick}=kitchen(t);
  join(owner,"dishwasher");
  db.prepare("UPDATE parties SET special_guest='regular',unbussed_covers=12 WHERE id=?").run(read().parties[0].id);
  assert.equal(read().cleanup.incoming,24);
  assert.equal(read().cleanup.dishes,10);
  tick(hour);
  for(let i=0;i<2;i++){
    assert.equal(read().cleanup.dishes,34);
    assert.equal(read().cleanup.trash,17);
    assert.equal(read().cleanup.incoming,undefined);
    assert.equal(read().cleanup.relief.batches,3);
    tick(1000);
  }
});

test("a mixed relief invoice fills the hand wash first and racks only leftover tableware",t=>{
  const {db,id,owner,join,read,tick}=kitchen(t);
  join(owner,"dishwasher");
  db.prepare("UPDATE shift_cleanup SET dishes=29,pans=2,trash=0 WHERE shift_id=?").run(id);
  tick(hour);
  assert.equal(read().cleanup.relief.batches,2);
  db.prepare("UPDATE shift_cleanup SET dishes=24 WHERE shift_id=?").run(id);
  assert.equal(read().cleanup.relief.batches,1);
});

test("a rack clears only its visible pieces and the last load never needs a phantom scrub",t=>{
  const {serve,owner,join,read,play}=kitchen(t);
  join(owner,"dishwasher");
  serve(8);
  const jobs=read().tasks.filter(task=>task.context.cleanup==="dishes");
  assert.equal(jobs.length,2);
  assert.equal(play(owner,jobs.find(t=>t.challengeKind==="rack").id).at(-1).cleared,3);
  assert.equal(read().cleanup.dishes,23);
  for(let i=0;i<8;i++)play(owner,read().tasks.find(t=>t.context.cleanup==="dishes").id);
  assert.equal(read().cleanup.dishes,0);
  assert.ok(!read().tasks.some(t=>t.context.cleanup==="dishes"));
});

test("two teammates finish a small load without claiming credit for the same dish",t=>{
  const {serve,owner,join,hire,read,claim,act}=kitchen(t);
  join(owner,"dishwasher");
  const cover=hire("Parker","server");
  serve(8);
  const jobs=read().tasks.filter(task=>task.context.cleanup==="dishes");
  assert.equal(jobs.length,2);
  const rack=jobs.find(x=>x.challengeKind==="rack").id;
  const scrub=jobs.find(x=>x.challengeKind==="scrub").id;
  claim(owner,rack);
  claim(cover,scrub);
  act(owner,rack);
  act(owner,rack);
  act(owner,rack);
  assert.equal(act(owner,rack).cleared,3);
  act(cover,scrub);
  act(cover,scrub);
  assert.equal(act(cover,scrub).cleared,3);
  assert.equal(read().cleanup.dishes,20);
});

test("proactive jobs cannot create pretend plates or spills outside of rehearsal",t=>{
  const {db,id,live,read}=kitchen(t);
  const rehearsal=new ServiceAfterPrep(db,registry,10,5,true);
  t.after(()=>rehearsal.stop());
  const rotation=service=>{
    const kinds=new Set();
    for(let i=0;i<registry.roleById.get("dishwasher").activityIds.length;i++){
      db.prepare("UPDATE service_tasks SET state='expired' WHERE service_shift_id=? AND owner_role_id='dishwasher'").run(id);
      service.fillRoleQueues(id);
      for(const task of read().tasks.filter(x=>x.ownerRoleId==="dishwasher" && x.context.proactive))
        kinds.add(task.challengeKind);
      t.mock.timers.tick(10000);
    }
    return kinds;
  };
  assert.deepEqual(rotation(live),new Set());
  assert.deepEqual(rotation(rehearsal),new Set(["rack","trash","maintenance","scrub","spill"]));
});

test("only cleanup survives last call. Off-role assistance and parallel handoffs preserve phase and exact per-worker overtime",t=>{
  const {serve,db,id,owner,live,join,hire,read,claim,act,play,tick,money,post}=kitchen(t);
  join(owner,"dishwasher");
  const server=hire("Joseph","server");
  serve(59);
  const task=read().tasks.find(x=>x.context.cleanup==="dishes");
  claim(server,task.id);
  act(server,task.id);
  const before=money();
  tick(hour);
  const closing=read();
  assert.equal(closing.shift.state,"closing");
  assert.equal(closing.parties.length,0);
  assert.deepEqual(new Set(closing.tasks.map(x=>x.challengeKind)),new Set(["rack","scrub","trash"]));
  assert.ok(closing.tasks.every(x=>x.context.cleanup));
  assert.equal(closing.cleanup.workers,2);
  assert.deepEqual(closing.cleanup.relief,{batches:8,crewCents:1200,extraCents:1800});
  assert.equal(closing.cleanup.perMinuteCents,282);
  assert.throws(()=>live.join(owner,id,{kind:"guest"}),/Last call/);
  assert.equal(live.allocateCustomers(regionId,2),null);
  live.fillRoleQueues(id);
  live.simulateNpc(id);
  assert.deepEqual(read().tasks.map(x=>x.id),closing.tasks.map(x=>x.id));
  tick(60000);
  assert.equal(read().cleanup.overtimeCents,282);
  live.leave(server,id);
  assert.equal(read().cleanup.perMinuteCents,257);
  assert.equal(claim(owner,task.id).phaseIndex,1);
  act(owner,task.id);
  act(owner,task.id);
  for(let i=0;i<60 && read().tasks.length;i++){
    // Compress the rush into zero time to isolate the overtime invoice.
    // Keep the worker rested between loads. Breaks have separate clock tests.
    db.prepare("UPDATE shift_vitals SET body=100,focus=100 WHERE shift_id=? AND worker=?").run(id,owner.characterId);
    play(owner,read().tasks[0].id);
  }
  assert.equal(read().tasks.length,0);
  tick(30000);
  assert.deepEqual(read().cleanup,{dishes:0,trash:0,spills:0,maintenance:0,penalty:0,workers:1,overtimeCents:410,perMinuteCents:257});
  assert.equal(read().shift.state,"closing");
  assert.deepEqual(post(),[]);
  live.leave(owner,id);
  assert.equal(read().shift.state,"closed");
  assert.equal(read().cleanup.overtimeCents,410);
  const charges=[{category:"closing-facility",cents:-300},{category:"closing-labor",cents:-110}];
  assert.deepEqual(post(),charges);
  live.closeShift(id);
  tick(60000);
  assert.deepEqual(post(),charges);
  assert.equal(money()-before,db.prepare("SELECT SUM(amount_cents) n FROM ledger_entries WHERE reference_id=?").get(id).n);
});

test("logout releases an unfinished ticket. A late tick bills bounded relief only and a repeated close cannot charge twice",async t=>{
  const {serve,db,id,owner,live,join,read,claim,tick,post,sessionToken}=kitchen(t);
  join(owner,"server");
  for(let i=0;i<10;i++)serve(6);
  tick(hour+30000);
  const ticket=read().tasks[0];
  claim(owner,ticket.id);
  const server=createHttpServer(db,registry,live);
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  t.after(()=>server.close());
  const response=await fetch("http://127.0.0.1:"+server.address().port+"/v1/auth/logout",{
    method:"POST",headers:{authorization:"Bearer "+sessionToken}
  });
  assert.equal(response.status,200);
  const released=read();
  assert.equal(released.tasks.find(x=>x.id===ticket.id).state,"open");
  assert.equal(released.cleanup.workers,0);
  assert.equal(released.cleanup.perMinuteCents,200);
  tick(179999);
  assert.equal(read().shift.state,"closing");
  tick(hour);
  assert.equal(read().shift.state,"closed");
  assert.equal(read().cleanup.overtimeCents,1913);
  assert.equal(read().tasks.length,0);
  const charges=[{category:"closing-facility",cents:-700},{category:"closing-labor",cents:-13},{category:"closing-relief",cents:-1200}];
  assert.deepEqual(post(),charges);
  live.closeShift(id);
  assert.deepEqual(post(),charges);
});

test("restart stops ghost labor at the last heartbeat and settles unfinished work exactly once",t=>{
  const {db,id,owner,join,read,claim,tick,post}=kitchen(t);
  join(owner,"server");
  tick(hour+60000);
  claim(owner,read().tasks[0].id);
  db.prepare("UPDATE shift_presences SET last_seen_at=? WHERE service_shift_id=?").run(Date.now(),id);
  t.mock.timers.tick(6*hour);
  const resumed=new ServiceAfterPrep(db,registry,10,5,false,true);
  resumed.start(false);
  try {
    resumed.tick();
    resumed.tick();
    assert.equal(read().shift.state,"closed");
    assert.deepEqual(post(),[{category:"closing-facility",cents:-440},{category:"closing-labor",cents:-25},{category:"closing-relief",cents:-300}]);
  } finally { resumed.stop(); }
});

test("an orphaned join expires while a connected employee can stay to help",t=>{
  const {id,live,owner,join,hire,read,tick,post}=kitchen(t);
  join(owner,"dishwasher");
  hire("Taylor","server");
  tick(hour);
  tick(60000);
  live.heartbeat(owner,id);
  tick(30000);
  assert.equal(read().cleanup.workers,1);
  assert.equal(read().cleanup.overtimeCents,423);
  tick(60000);
  assert.equal(read().cleanup.workers,0);
  assert.equal(read().cleanup.overtimeCents,680);
  tick(hour);
  assert.equal(read().shift.state,"closed");
  assert.deepEqual(post(),[{category:"closing-facility",cents:-740},{category:"closing-labor",cents:-180},{category:"closing-relief",cents:-300}]);
});

test("handoff previews and final acknowledgments follow the actual table chain only",t=>{
  const {db,id,live,owner,join,hire,read,play,claim,send}=kitchen(t,Date.UTC(2027,0,7,23));
  secondGrill(db,id);
  // Two tables share the dinner hour. A helper fires the second steak
  // while the owner follows every station and the outstanding request.
  live.simulateNpc=()=>{};
  join(owner,"server");
  const helper=hire("Rae","cook");
  const advance=ms=>{
    t.mock.timers.tick(ms);
    for(const who of [owner,helper])live.heartbeat(who,id);
    live.tick();
  };
  const [guest,regular]=read().parties;
  db.prepare("UPDATE party_orders SET guest_voice=json_remove(guest_voice,'$.plan') WHERE party_id IN (?,?)").run(guest.id,regular.id);
  db.prepare("UPDATE party_orders SET menu_id='house',quantity=1,order_cents=0 WHERE party_id=?").run(regular.id);
  // This case isolates the regular chain and one explicit paid challenge.
  // High-touch diners add a separate call after delivery (reorders.test.mjs).
  db.prepare(`UPDATE parties SET traits_json='["quiet"]',special_guest='regular' WHERE id IN (?,?)`).run(guest.id,regular.id);
  db.prepare("UPDATE guest_standards SET standards=50 WHERE party_id IN (?,?)").run(guest.id,regular.id);
  assert.ok(read().tasks.filter(x=>!x.partyId).every(x=>x.handoff===undefined));
  db.prepare("UPDATE party_orders SET quantity=2, menu_id='special', order_cents=800 WHERE party_id=?").run(guest.id);
  const extra=live.createTask(id,"server-seat-order",guest.id,null,{guestChallenge:true});
  assert.equal(read().tasks.find(x=>x.id===extra).handoff,undefined);
  const reviews=party=>db.prepare("SELECT COUNT(*) n FROM restaurant_reviews WHERE party_id=?").get(party.id).n;
  function grillPair(){
    const line=read().tasks.filter(t=>t.partyId===guest.id && t.activityId==="cook-heat-control")
      .map((ticket,i)=>({taskId:ticket.id,who:i?helper:owner,phase:0}));
    assert.equal(line.length,2);
    const fire=station=>{
      const {who,taskId,phase}=station;
      const {challenge}=read().tasks.find(t=>t.id===taskId);
      const {panScale}=send(who,"kitchen.start",{taskId,phase});
      station.at=Date.now()+Math.ceil(challenge.target*panScale);
      station.rotation=visualAnswer(challenge)[1];
    };
    for(const station of line){claim(station.who,station.taskId);fire(station);}
    for(const label of ["Other plate pending","Chef next"]){
      let reply;
      do{
        const station=line.sort((a,b)=>a.at-b.at).shift();
        const {who,taskId,phase,rotation}=station;
        t.mock.timers.tick(station.at-Date.now());
        const ticket=read().tasks.find(t=>t.id===taskId);
        reply=send(who,"kitchen.turn",{taskId,phase,rotation});
        assert.equal(ticket.handoff,label);
        assert.ok(reply.success);
        if(!reply.completed){
          assert.equal(reply.handoff,undefined);
          station.phase++;
          fire(station);
          line.push(station);
        }
      }while(!reply.completed);
      assert.equal(reply.handoff,label);
      assert.equal(read().tasks.some(t=>t.partyId===guest.id && t.ownerRoleId==="chef"),label==="Chef next");
    }
  }
  function serveSteps(party,labels){
    for(const label of labels){
      if(label==="Grill pair"){grillPair();continue;}
      const ticket=read().tasks.find(x=>x.partyId===party.id && x.id!==extra);
      assert.ok(ticket,`Missing ticket before ${label} at ${party.id}`);
      assert.equal(ticket.handoff,label);
      const before=read().cleanup;
      const replies=play(owner,ticket.id);
      const after=read().cleanup;
      if(ticket.activityId==="server-delivery-seat-match"){
        assert.equal(after.dishes,before.dishes);
        assert.equal(after.incoming,2*(party===guest?guest.size:guest.size+regular.size));
      }
      if(ticket.activityId==="server-dessert-check-read"){
        assert.equal(before.incoming,2*(party===guest?guest.size+regular.size:regular.size));
        assert.equal(after.incoming,party===guest?2*regular.size:undefined);
        assert.equal(after.dishes,before.dishes+2*party.size);
      }
      if(ticket.activityId==="host-busser-reset-sequence")assert.equal(after.dishes,before.dishes);
      for(const step of replies.slice(0,-1))assert.equal(step.handoff,undefined);
      assert.equal(replies.at(-1).handoff,label);
      if(ticket.activityId==="server-beverage-discovery"){
        assert.ok(!read().tasks.some(t=>t.partyId===party.id && t.id!==extra));
        advance(120_000);
      }
      if(label==="Eating · Check back shortly")advance(120_000);
    }
  }
  // Both parties arrived together. Cook for the second while the first
  // eats, so two slow grill rolls cannot consume the second party's hour.
  for(const party of [guest,regular]){
    serveSteps(party,["Server next","Server next","Browsing the menu","Cook next","Cook next",
      party===guest?"Grill pair":"Chef next","Server next","Eating · Check back shortly","Eating · Clear later"]);
  }
  for(const party of [guest,regular]){
    const clear=db.prepare("SELECT created_at FROM service_tasks WHERE party_id=? AND activity_id='server-dessert-check-read' AND state='dining'").get(party.id);
    advance(clear.created_at-Date.now());
    serveSteps(party,["Server next","Host next",party===guest?"Guest request pending":"Review posted"]);
    if(party===guest){
      assert.equal(reviews(guest),0);
      assert.equal(read().parties.find(x=>x.id===guest.id).servicePhase,"last-request");
      assert.equal(play(owner,extra).at(-1).handoff,undefined);
    }
    assert.equal(reviews(party),1);
    assert.ok(!read().parties.some(x=>x.id===party.id));
  }
});

test("a crew cleaning through month end stays playable. Monthly upkeep and each overtime entry post once on their dates",t=>{
  const {db,id,house,owner,join,read,tick,money,live,post}=kitchen(t,Date.UTC(2027,1,1,3,59,30));
  join(owner,"dishwasher");
  const before=money();
  tick(hour+60000);
  const first=schedule(db,house).recent[0];
  assert.equal(first.source,"crew");
  assert.equal(first.expenses,0);
  const upkeep=db.prepare("SELECT amount_cents cost FROM ledger_entries WHERE category='monthly-upkeep' AND restaurant_id=?").get(house);
  assert(upkeep.cost<0);
  assert.equal(careerStatus(db,owner.characterId).last.closingCents,before+upkeep.cost);
  assert.equal(read().shift.state,"closing");
  live.leave(owner,id);
  tick(25*hour);
  assert.equal(read().shift.state,"closed");
  const second=schedule(db,house).recent[0];
  assert.equal(second.source,"crew");
  assert.ok(first.passive===0 && second.passive===0);
  assert.equal(money(),before+upkeep.cost+second.revenue-second.expenses);
  assert.deepEqual(post(),[{category:"closing-facility",cents:-440},{category:"closing-labor",cents:-57},{category:"closing-relief",cents:-300}]);
});
