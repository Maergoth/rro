import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { once } from "node:events";
import test from "node:test";
import { signup } from "../dist/server/auth.js";
import { loadContent } from "../dist/server/content.js";
import { createDatabase } from "../dist/server/database.js";
import { createHttpServer } from "../dist/server/http-server.js";
import { LiveService } from "../dist/server/live-service.js";
import { practice } from "../dist/server/practice.js";
import { catalog } from "../dist/server/menu-board.js";
import { diningTables } from "../dist/server/floor-visits.js";
import { moveObject, sellObject } from "../dist/server/layout-service.js";
import { train } from "../dist/server/training.js";
import { visualAnswer,greetingPicks,practicePour } from "./visual-inputs.mjs";

const reg=loadContent();
function setup(t) {
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  const db=createDatabase(":memory:",reg);
  const live=new LiveService(db,reg,1,1);
  t.after(()=>{live.stop();db.close();});
  const house=db.prepare("SELECT id,region_id FROM restaurants WHERE is_npc=1 AND build_width>0 LIMIT 1").get();
  // The burner timing assertions use the standard burger and both steaks.
  db.prepare("INSERT INTO restaurant_menus(restaurant_id,mains_json) VALUES(?,?)")
    .run(house.id,'["house","special","tasting"]');
  const shiftId=live.openShift(house.id,null).id;
  const hire=(name,role="server")=>{
    const auth=signup(db,reg,{username:name,email:name+"@example.invalid",displayName:name,password:"Restaurant2026!"});
    const id=auth.account.characterId;
    db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
      .run(randomUUID(),id,house.id,house.region_id,role,Date.now());
    train(db,reg,id,{starter:true,points:1,skills:["server-timing-1"],strengths:Array(5).fill("luck")});
    return auth;
  };
  const auth=hire("Avery"),id=auth.account.characterId;
  const run=body=>practice(db,reg,id,{shiftId,...body});
  const funds=()=>db.prepare("SELECT treasury_cents FROM restaurants WHERE id=?").get(house.id).treasury_cents;
  const personal=()=>db.prepare("SELECT cash_cents,xp,skill_points FROM characters WHERE id=?").get(id);
  const charges=()=>db.prepare("SELECT * FROM ledger_entries WHERE restaurant_id=? AND category='training'").all(house.id);
  const join=()=>live.join(auth.account,shiftId,{kind:"employee",roleId:"server"});
  return {db,live,house:house.id,shiftId,auth,id,run,join,hire,funds,personal,charges};
}

test("host practice requires the best clean table, one menu each and only the empty settings in the tub",t=>{
  const {join,run}=setup(t);
  join();
  const roleId="host-busser";
  const start=kind=>run({roleId,kind,requestId:randomUUID()});
  const grade=({kind,example},inputs)=>run({roleId,kind,example,inputs});
  assert.deepEqual(run({roleId}).kinds,["seat","prebus","reset","restock"]);
  for(const dirty of [false,true]){
    const trial=start("seat"),{seating,sequence}=trial.challenge;
    const wrong=seating.choices.find(t=>dirty?t.dirty:t.capacity>2*Math.ceil(seating.guests/2));
    const result=grade(trial,[wrong.code,...sequence]);
    assert.equal(result.success,false);
    assert.equal(result.restedGranted,0);
    assert.match(result.outcome,dirty?/Dirty/:/larger/);
  }
  const trial=start("seat"),{seating,sequence}=trial.challenge;
  const best=seating.choices.find(t=>!t.dirty && t.capacity===2*Math.ceil(seating.guests/2));
  assert.throws(()=>grade(trial,[best.code,...sequence.map(()=>0)]),/different seat/);
  assert.equal(grade(trial,[best.code,...sequence.reverse()]).restedGranted,1000);
  for(const kind of ["prebus","reset"]){
    const drill=start(kind),{sequence,turnover}=drill.challenge;
    assert.equal(turnover.covers,turnover.guests-Number(kind==="prebus"));
    assert.equal(sequence.length===turnover.covers+1,kind==="prebus");
    const spilled=[...sequence];
    spilled[turnover.covers]=0;
    assert.throws(()=>grade(drill,spilled),/bus tub/);
    assert.equal(grade(drill,sequence).success,true);
  }
});

test("server practice uses a guest's greeting, pad, table number, finish and side before service requests",t=>{
  const {db,join,run,shiftId}=setup(t);
  join();
  const roleId="server",start=kind=>run({roleId,kind,requestId:randomUUID()});
  const grade=({kind,example},inputs,tableNumber)=>run({roleId,kind,example,inputs,tableNumber});
  const count=()=>db.prepare("SELECT COUNT(*) n FROM parties WHERE service_shift_id=?").get(shiftId).n;
  const before=count(),greeting=start("greet");
  const frowns=greetingPicks(greeting.challenge.conversation.greeting,0);
  assert.throws(()=>grade({...greeting,kind:"order"},frowns),{status:409});
  assert.equal(grade(greeting,frowns).restedGranted,0);
  const pad=({challenge:{conversation:c,target,sequence}})=>{
    const main=c.menu.find(row=>row.id===c.ids[target]);
    const side=c.menu.filter(row=>row.category==="sides")[sequence[3]];
    return [main.id,main.modifiers.indexOf(c.modifiers[sequence[1]]??"As served"),-1,side.id,sequence[4]];
  };
  const misplaced=start("order");
  assert.match(grade(misplaced,pad(misplaced),99).outcome,/table number/);
  const mixed=start("order"),line=mixed.challenge.conversation;
  const other=line.menu.find(row=>row.category==="sides" && row.id!==pad(mixed)[3]);
  const wrong=[...pad(mixed).slice(0,3),other.id,other.modifiers.length?0:-1];
  assert.match(grade(mixed,wrong,Number(line.table.slice(1))).outcome,/Guest wanted/);
  const right=start("order");
  t.mock.timers.tick(60000);
  assert.equal(grade(right,pad(right),Number(right.challenge.conversation.table.slice(1))).restedGranted,1000);
  const smiles=start("greet");
  assert.equal(grade(smiles,greetingPicks(smiles.challenge.conversation.greeting)).matchPercent,100);
  for(const kind of ["checkback","payment"]){
    const trial=start(kind),{service,sequence}=trial.challenge;
    if(kind==="checkback")assert.equal(service.seats.length,2);
    else assert.equal(service.checks.length,3);
    const inputs=[...sequence];
    inputs[0]=kind==="checkback"?(inputs[0]+1)%3:2;
    assert.match(grade(trial,inputs).outcome,kind==="checkback"?/asked for/:/Split/);
    const retry=start(kind);
    assert.equal(grade(retry,retry.challenge.sequence).success,true);
  }
  assert.equal(count(),before);
});

test("pickup and split checks freeze the matching drink, side, cover and menu prices without live sales",t=>{
  const {db,join,run,house,funds}=setup(t);
  db.prepare("UPDATE restaurant_menus SET mains_json=?,drinks_json=?,sides_json=?,pricing='premium',board_json=? WHERE restaurant_id=?")
    .run('["house"]','["soda"]','["salad"]','{"variations":{},"prices":{"house":350,"soda":220}}',house);
  join();
  const {demand}=db.prepare("SELECT demand FROM regions g JOIN restaurants r ON r.region_id=g.id WHERE r.id=?").get(house);
  const cash=funds(),roleId="server",kind="tableside";
  const sample=run({kind,roleId,requestId:randomUUID()});
  const [pickup,delivery,bill]=sample.run;
  assert.equal(pickup.recipe.drink,bill.recipe.drink);
  assert.deepEqual(delivery.parts.slice(0,2).map(p=>p.side),["Side salad","Side salad"]);
  const cover=Math.round(1700+11*demand)+300+350;
  assert.deepEqual(bill.service.seatCents.map((n,i)=>n-(delivery.sequence[2]===i+1?220:0)),[cover,cover]);
  db.prepare("UPDATE restaurant_menus SET pricing='value',board_json=NULL WHERE restaurant_id=?").run(house);
  const receipt=run({kind,roleId,example:sample.example,inputs:sample.run.map(visualAnswer)});
  assert.equal(receipt.success,true);
  assert.equal(funds(),cash);
});

test("manager keeps staffing drills and borrows the matching duty's learned scouring rank",t=>{
  const {join,run,db,id}=setup(t);
  join();
  db.prepare("INSERT INTO skill_unlocks(character_id,role_id,skill_id,unlocked_at,ranks) VALUES(?,?,?,?,?)")
    .run(id,"dishwasher","dishwasher-chemistry-1",Date.now(),3);
  const roleId="manager";
  const expected=["staff","dispatch",...["server","cook","chef","host-busser","dishwasher","bartender"].flatMap(roleId=>run({roleId}).kinds)];
  assert.deepEqual(new Set(run({roleId}).kinds),new Set(expected));
  const start=kind=>run({kind,roleId,requestId:randomUUID()});
  const grade=({example,kind},inputs)=>run({kind,roleId,example,inputs});
  const pan=start("pan");
  assert.ok(pan.challenge.stains.pan);
  assert.equal(pan.challenge.scrubRadius,56);
  assert.equal(grade(pan,[]).rewash,true);
  for(const kind of ["pan","staff","dispatch"]){
    const sample=start(kind);
    const result=grade(sample,visualAnswer(sample.challenge));
    assert.equal(result.success,true);
    assert.equal(result.restedGranted,kind==="pan"?1000:0);
  }
});

test("chef practice continues the same plate through its real steps and rejects mixing sides for credit",t=>{
  const {join,run,db,house}=setup(t);
  const main=catalog.find(d=>!d.original && d.kind==="main" && d.family!=="Burger").id;
  db.prepare("UPDATE restaurant_menus SET mains_json=? WHERE restaurant_id=?").run(JSON.stringify([main]),house);
  join();
  const roleId="chef",kind="inspect";
  const start=(options={})=>run({kind,roleId,requestId:randomUUID(),...options});
  const grade=sample=>run({kind,roleId,example:sample.example,inputs:visualAnswer(sample.challenge)});
  const dish=run({roleId}).menu.choices.find(item=>item.id===main);
  assert.equal(dish.phaseCounts.inspect,2);
  const first=start({menuId:main,drinkId:"soda",sideId:"fries"});
  assert.equal(grade(first).restedGranted,0);
  const changed=start({menuId:main,drinkId:"soda",sideId:"salad",phase:1});
  assert.equal(grade(changed).restedGranted,0);
  const role=start();
  assert.equal(role.phaseCount,2);
  assert.equal(role.plating.menuId,main);
  assert.ok(role.plating.sideId);
  t.mock.timers.tick(30000);
  assert.equal(grade(role).restedGranted,0);
  const last=start({...role.plating,phase:1});
  t.mock.timers.tick(30000);
  const graded=grade(last);
  assert.equal(graded.restedGranted,1000);
  assert.deepEqual(grade(last),graded);
});

test("tableside practice chains a real pickup, two-seat handoff and split without posting a payment",t=>{
  const {db,join,run,funds,personal,charges,shiftId}=setup(t);
  join();
  const cash=funds(),worker=personal(),entries=charges();
  const start=()=>run({roleId:"server",kind:"tableside",requestId:randomUUID()});
  const submit=(task,inputs)=>run({roleId:"server",kind:"tableside",example:task.example,inputs});
  const example=start();
  const [pickup,delivery,payment]=example.run;
  assert.ok(pickup.balance);
  assert.equal(delivery.recipe.serving.seats.length,2);
  assert.deepEqual(delivery.parts.map(p=>p.kind),["plate","plate","drink"]);
  assert.equal(payment.service.checks.length,2);
  assert.equal(payment.service.seatCents.reduce((s,x)=>s+x,0),payment.service.checkCents);
  assert.throws(()=>submit(example,[visualAnswer(payment)]),/pickup/);
  const failed=example.run.map(visualAnswer);
  failed[2][1]=1-failed[2][1];
  assert.match(submit(example,failed).outcome,/Closing/);
  const retry=start(),answers=retry.run.map(visualAnswer);
  const passed=submit(retry,answers);
  assert.equal(passed.success,true);
  assert.equal(passed.restedGranted,1000);
  assert.deepEqual(submit(retry,answers),passed);
  assert.equal(funds(),cash);
  assert.deepEqual(personal(),worker);
  assert.deepEqual(charges(),entries);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM service_tasks WHERE service_shift_id=? AND activity_id='server-split-payment'").get(shiftId).n,0);
});

test("bar drills use the real pour, garnish and blender rules without charging stock or sending a glass",t=>{
  const {db,join,run,funds}=setup(t);
  join();
  const roleId="bartender",cash=funds();
  const stock=()=>db.prepare("SELECT * FROM bar_stock ORDER BY restaurant_id,item").all();
  const before=stock();
  assert.deepEqual(run({roleId}).kinds,["draw","mix","blend"]);
  assert.ok(run({roleId:"manager"}).kinds.includes("blend"));
  assert.throws(()=>run({roleId:"server",kind:"mix",requestId:randomUUID()}),{status:400});
  for(const kind of ["draw","mix","blend"]){
    const drill={roleId,kind,requestId:randomUUID()};
    const sample=run(drill),recipe=sample.challenge.recipe;
    assert.equal(sample.challenge.kind,kind);
    assert.equal(recipe.ingredients.length===1,kind==="draw");
    assert.equal(recipe.blendMs>0,kind==="blend");
    assert.deepEqual(run(drill),sample);
    const pours=recipe.ingredients.map(i=>({id:i.id,ms:Math.round(i.ml*1000/i.mlPerSec)}));
    const ticket={roleId,kind,example:sample.example,inputs:{pours,garnish:recipe.garnish,blendMs:recipe.blendMs,iceScoops:recipe.iceScoops,shakeStrokes:recipe.shakeStrokes}};
    assert.throws(()=>run(ticket),{status:409});
    t.mock.timers.tick(20_000);
    const first=pours[0].ms;
    pours[0].ms=1;
    assert.throws(()=>run(ticket),{status:409});
    pours[0].ms=first;
    const grade=run(ticket);
    assert.equal(grade.matchPercent,100);
    assert.equal(grade.success,true);
    assert.equal(grade.restedGranted,kind==="draw"?1000:0);
    assert.deepEqual(run(ticket),grade);
  }
  assert.equal(funds(),cash);
  assert.deepEqual(stock(),before);
  assert.equal(db.prepare("SELECT count(*) AS n FROM bar_glasses").get().n,0);
  assert.equal(run({leave:true}).left,true);
});

test("preview uses no seat, drills share one real table with no guests, bills, loot or XP",t=>{
  const {db,live,shiftId,run,join,funds,personal,charges,house,id}=setup(t);
  join();
  const snapshot=()=>live.snapshot(shiftId);
  const seated=()=>snapshot().trainingTables.map(t=>({...t}));
  const before=snapshot();
  const wallet=personal(),cash=funds();
  const list=run({});
  assert.equal(list.restaurantId,house);
  assert.equal(list.tableLabel,null);
  assert.equal("costs" in list,false);
  assert.ok(list.menu.mains.length && list.menu.drinks.length);
  for(const role of reg.content.roles.filter(r=>r.kind==="base")){
    const {kinds}=run({roleId:role.id});
    assert.ok(kinds.length>0);
  }
  assert.deepEqual(seated(),[]);
  assert.equal(funds(),cash);
  assert.equal(charges().length,0);
  const request={roleId:"cook",kind:"sear",menuId:"house",drinkId:"soda",requestId:randomUUID(),costCents:1000};
  const start=run(request);
  for(const field of ["costCents","laborCents","suppliesCents"])assert.equal(field in start,false);
  assert.equal(run({}).tableLabel,start.tableLabel);
  assert.ok(diningTables(before.layout,reg.furnitureById).some(t=>t.tableObjectId===start.tableObjectId));
  assert.ok(!before.parties.some(p=>p.tableObjectId===start.tableObjectId || p.tableLabel===start.tableLabel));
  const occupied=[{characterId:id,displayName:"Avery",tableObjectId:start.tableObjectId,tableLabel:start.tableLabel}];
  assert.deepEqual(seated(),occupied);
  assert.equal(funds(),cash);
  const check={...request,example:start.example,started:start.started-5000,inputs:[0,90]};
  assert.throws(()=>run(check),{status:409});
  run({...request,example:start.example,startCooking:true});
  t.mock.timers.tick(Math.ceil(start.challenge.target*start.panScale));
  assert.deepEqual(run(request),start);
  assert.throws(()=>run({...request,kind:"prep"}),{status:409});
  const judged=run(check);
  assert.equal(judged.success,true);
  assert.deepEqual(run(check),judged);
  assert.deepEqual(run(request),start);
  assert.deepEqual(personal(),wallet);
  const another=run({kind:"rack",roleId:"dishwasher",requestId:randomUUID()});
  assert.notEqual(another.example,start.example);
  assert.equal(another.tableObjectId,start.tableObjectId);
  assert.deepEqual(seated(),occupied);
  assert.deepEqual(snapshot().parties,before.parties);
  assert.deepEqual(snapshot().tasks.map(t=>t.id),before.tasks.map(t=>t.id));
  assert.equal(funds(),cash);
  assert.equal(charges().length,0);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM shift_loot WHERE character_id=?").get(id).n,0);
  assert.deepEqual(run({leave:true}),{left:true});
  assert.deepEqual(seated(),[]);
  assert.deepEqual(run({leave:true}),{left:true});
  assert.throws(()=>run(request),{status:409});
  assert.throws(()=>run(check),{status:409});
  const restarted=run({...request,requestId:randomUUID()});
  assert.equal(restarted.tableObjectId,start.tableObjectId);
  assert.throws(()=>run(check),{status:409});
});

function grill(t){
  const env=setup(t);
  env.join();
  const role={kind:"sear",roleId:"cook"};
  const offer=(menuId="house",phase=0,course=menuId==="tasting"?2:1)=>env.run({...role,menuId,phase,course,drinkId:"soda",requestId:randomUUID()});
  const start=sample=>env.run({...role,example:sample.example,startCooking:true});
  const finish=(sample,rotation=visualAnswer(sample.challenge)[1])=>env.run({
    ...role,example:sample.example,inputs:[0,rotation],started:0,panScale:1,heatedMs:999999
  });
  const duration=sample=>Math.ceil(sample.panScale*sample.challenge.target);
  return {...env,offer,start,finish,duration};
}

test("a practice baste inherits its own cut while a standalone lesson begins cooked",t=>{
  const {offer,start,finish,duration}=grill(t);
  const example=offer("special",1);
  assert.equal(example.challenge.startTempF,145);
  const cut=offer("special");
  start(cut);
  t.mock.timers.tick(Math.round(duration(cut)*.98));
  const result=finish(cut);
  assert.equal(result.success,true);
  const follow=offer("special",1);
  assert.ok(follow.challenge.startTempF<145);
  assert.equal(follow.challenge.startTempF,result.grillCarry.temperatureF);
  assert.equal(follow.challenge.recipe.searedMarks,"crosshatch");
  assert.equal(offer("house").challenge.startTempF,undefined);
});

test("a role grill retry keeps its cut, earns one-step credit and cannot change another request",t=>{
  const {run,offer,start,finish,duration}=grill(t);
  const body={kind:"sear",roleId:"cook",practiceMainId:"special",requestId:randomUUID()};
  const first=run(body);
  assert.equal(first.challenge.recipe.id,"special");
  assert.equal(first.phaseCount,1);
  assert.equal(offer("special").phaseCount,2);
  assert.deepEqual(run(body),first);
  assert.throws(()=>run({...body,practiceMainId:"house"}),{status:409});
  assert.throws(()=>run({...body,practiceMainId:"not-in-stock"}),{status:400});
  assert.throws(()=>run({...body,menuId:"house",drinkId:"soda"}),{status:400});
  start(first);
  assert.equal(finish(first).success,false);
  const again=run({...body,requestId:randomUUID()});
  assert.notEqual(again.example,first.example);
  assert.equal(again.challenge.recipe.id,"special");
  assert.equal(start(again).heatedMs,0);
  t.mock.timers.tick(duration(again));
  assert.equal(finish(again).restedGranted,1000);
});

test("training heat starts explicitly, never restarts and runs independently on three practice burners",t=>{
  const {offer,start,finish,run,live,shiftId,duration}=grill(t);
  const kitchen=()=>live.snapshot(shiftId).kitchen;
  const before=kitchen();
  const [burger,steak,duo,waiting]=[offer(),offer("special"),offer("tasting"),offer()];
  assert.equal(run({}).practiceBurners,3);
  assert.throws(()=>finish(burger),{status:409});
  t.mock.timers.tick(24000); // Time spent reading the recipe is free.
  for(const pan of [burger,steak,duo]){
    assert.deepEqual(start(pan),{example:pan.example,panScale:pan.panScale,heatedMs:0});
    assert.equal(duration(pan),pan===duo?420_000:480_000);
    assert.equal(pan.challenge.timeLimitMs,0);
  }
  assert.throws(()=>start(waiting),{status:409,message:/practice burners/});
  assert.deepEqual(kitchen(),before);
  t.mock.timers.tick(duration(duo));
  assert.equal(start(burger).heatedMs,duration(duo));
  assert.equal(finish(duo).success,true);
  start(waiting);
  t.mock.timers.tick(duration(steak)-duration(duo));
  assert.equal(finish(steak).matchPercent,100);
  t.mock.timers.tick(duration(burger)-duration(steak));
  const pass=finish(burger);
  assert.equal(pass.success,true);
  assert.equal(pass.restedGranted,1000);
  assert.deepEqual(finish(burger,0),pass);
  assert.throws(()=>start(burger),{status:409});
  assert.equal(finish(waiting).success,false);
  assert.deepEqual(kitchen(),before);
});

test("technique and server heat decide every stage even if another recipe is offered while cooking",t=>{
  const {offer,start,finish,run,duration}=grill(t);
  const play=(pan,turn)=>{
    start(pan);
    t.mock.timers.tick(duration(pan));
    return finish(pan,turn);
  };
  const tooEarly=offer("tasting",2);
  assert.equal(play(tooEarly).restedGranted,0);
  const early=offer("tasting");
  start(early);
  const forged=run({example:early.example,kind:"sear",roleId:"cook",inputs:visualAnswer(early.challenge),heatedMs:11000});
  assert.equal(forged.success,false);
  assert.equal(forged.matchPercent,0);
  assert.equal(play(offer("tasting"),78).success,true);
  assert.equal(play(offer("tasting")).success,true);
  assert.equal(play(offer("tasting",1),2).success,false);
  assert.equal(play(offer("tasting",2)).restedGranted,0);
  const butter=offer("tasting",1);
  start(butter);
  offer("special");
  t.mock.timers.tick(duration(butter));
  assert.throws(()=>finish(butter,8),{status:400});
  assert.equal(finish(butter,3).success,true);
  const onions=offer("tasting",2);
  start(onions);
  t.mock.timers.tick(duration(onions));
  const short=finish(onions,154);
  assert.equal(short.success,false);
  assert.equal(short.restedGranted,0);
  assert.equal(play(offer("tasting",2),180).restedGranted,1000);
});

test("burnt food frees space, cannot grant XP and cancellation removes only this worker's pans",t=>{
  const {db,house,live,auth,hire,shiftId,run,offer,start,finish,duration}=grill(t);
  db.prepare("UPDATE object_instances SET definition_id='plancha-commercial' WHERE definition_id='range' AND restaurant_id=?").run(house);
  assert.equal(run({}).practiceBurners,2);
  const one=offer(),two=offer(),three=offer();
  start(one);start(two);
  assert.throws(()=>start(three),{status:409});
  // A tenth-second recipe time can put the burn threshold between two
  // whole server milliseconds. The burner frees on the first tick across it.
  const burnAt=Math.ceil((one.challenge.target+one.challenge.tolerance+300)*one.panScale);
  t.mock.timers.tick(burnAt-1);
  assert.throws(()=>start(three),{status:409});
  t.mock.timers.tick(1);
  assert.equal(start(three).heatedMs,0);
  const burnt=finish(one);
  assert.equal(burnt.outcome,"Burnt");
  assert.equal(burnt.success,false);
  assert.equal(burnt.restedGranted,0);
  const worker=hire("Brandt","cook").account;
  live.join(worker,shiftId,{kind:"employee",roleId:"cook"});
  const other=body=>practice(db,reg,worker.characterId,{shiftId,kind:"sear",roleId:"cook",...body});
  assert.throws(()=>other({example:three.example,startCooking:true}),{status:404});
  const otherPan=other({requestId:randomUUID()});
  other({example:otherPan.example,startCooking:true});
  const pending=offer();
  assert.deepEqual(run({cancelCooking:true}),{cancelled:true});
  assert.deepEqual(run({cancelCooking:true}),{cancelled:true});
  assert.throws(()=>start(pending),{status:409});
  assert.throws(()=>finish(three),{status:409});
  assert.equal(other({example:otherPan.example,startCooking:true}).heatedMs,0);
  assert.equal(run({}).tableLabel,one.tableLabel);
  start(offer());
  live.leave(auth.account,shiftId,false);
  assert.deepEqual(db.prepare("SELECT example FROM practice_pans").all().map(r=>r.example),[otherPan.example]);
  other({leave:true});
  assert.equal(db.prepare("SELECT COUNT(*) n FROM practice_pans").get().n,0);
});

test("off-duty, visiting, closing and expired shifts cannot start or submit drills",t=>{
  const {db,live,shiftId,auth,run,join,hire,charges}=setup(t);
  const request={kind:"scrub",roleId:"dishwasher",requestId:randomUUID()};
  assert.throws(()=>run({}),{status:403});
  assert.throws(()=>run(request),{status:403});
  live.join(auth.account,shiftId,{kind:"guest"});
  assert.throws(()=>run(request),{status:403});
  join();
  const other=hire("Rowan","cook").account;
  live.join(other,shiftId,{kind:"employee",roleId:"cook"});
  const sample=run(request);
  const submit={shiftId,roleId:request.roleId,kind:request.kind,example:sample.example,inputs:sample.challenge.sequence};
  assert.throws(()=>practice(db,reg,other.characterId,submit),{status:404});
  assert.throws(()=>run({...request,restaurantId:"foreign"}),{status:403});
  assert.throws(()=>run({...submit,kind:"rack"}),{status:409});
  live.leave(auth.account,shiftId);
  assert.deepEqual(live.snapshot(shiftId).trainingTables,[]);
  assert.deepEqual(run({leave:true}),{left:true});
  assert.throws(()=>run(submit),{status:403});
  join();
  run({...request,requestId:randomUUID()});
  for(const state of ["closing","crew-call","closed"]){
    db.prepare("UPDATE service_shifts SET state=? WHERE id=?").run(state,shiftId);
    assert.equal(db.prepare("SELECT COUNT(*) n FROM training_tables").get().n,0);
    assert.throws(()=>run(submit),{status:403});
    assert.throws(()=>run(request),{status:403});
  }
  db.prepare("UPDATE service_shifts SET state='open',closes_at=? WHERE id=?").run(Date.now(),shiftId);
  assert.throws(()=>run(request),{status:403});
  assert.equal(charges().length,0);
});

test("failed starts leave no seat or sample and a broke restaurant still allows practice",t=>{
  const {db,run,house,join,funds,charges}=setup(t);
  join();
  const request={kind:"order",roleId:"server",requestId:randomUUID()};
  const cash=funds();
  assert.throws(()=>run({...request,requestId:undefined}),{status:400});
  assert.throws(()=>run({...request,menuId:"unavailable",drinkId:"lime"}),{status:409});
  assert.throws(()=>run({...request,phase:4}),{status:400});
  assert.equal(funds(),cash);
  db.exec("CREATE TEMP TRIGGER reject_drill BEFORE INSERT ON practice_drills BEGIN SELECT RAISE(ABORT,'failed sample'); END");
  assert.throws(()=>run(request),/failed sample/);
  db.exec("DROP TRIGGER reject_drill");
  assert.equal(funds(),cash);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM training_tables").get().n,0);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM practice_drills").get().n,0);
  db.prepare("UPDATE restaurants SET treasury_cents=0 WHERE id=?").run(house);
  assert.ok(run(request).tableLabel);
  assert.equal(funds(),0);
  assert.equal(charges().length,0);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM practice_drills").get().n,1);
});

test("trainees never share seats with diners or each other and a full dining room refuses new training",t=>{
  const {db,live,house,shiftId,auth,run,join,hire}=setup(t);
  join();
  const coworker=hire("River","cook").account;
  live.join(coworker,shiftId,{kind:"employee",roleId:"cook"});
  const snap=()=>live.snapshot(shiftId);
  const count=diningTables(snap().layout,reg.furnitureById).length;
  const request=()=>({shiftId,roleId:"cook",kind:"prep",requestId:randomUUID()});
  const first=run(request());
  const second=practice(db,reg,coworker.characterId,request());
  assert.notEqual(first.tableObjectId,second.tableObjectId);
  assert.notEqual(first.tableLabel,second.tableLabel);
  db.prepare("UPDATE restaurants SET owner_character_id=? WHERE id=?").run(auth.account.characterId,house);
  assert.throws(()=>moveObject(db,reg,auth.account,house,second.tableObjectId,{x:1,y:1}),/training to end/);
  assert.throws(()=>sellObject(db,reg,auth.account,house,first.tableObjectId),/training to end/);
  const add=()=>live.createParty(shiftId,"npc",null,1,0);
  for(let n=snap().parties.length;n<count-2;n++)assert.ok(add());
  assert.equal(add(),null);
  const occupied=[...snap().parties,...snap().trainingTables];
  assert.equal(new Set(occupied.map(row=>row.tableObjectId)).size,count);
  assert.equal(new Set(occupied.map(row=>row.tableLabel)).size,count);
  assert.equal(run(request()).tableObjectId,first.tableObjectId);
  run({leave:true});
  const guest=add();
  assert.equal(snap().parties.find(p=>p.id===guest).tableObjectId,first.tableObjectId);
  assert.throws(()=>run(request()),{status:409,message:/No free table/});
  assert.equal(snap().trainingTables.length,1);
  live.leave(coworker,shiftId,false); // WebSocket disconnect path.
  assert.equal(snap().trainingTables.length,0);
  assert.equal(run(request()).tableObjectId,second.tableObjectId);
  live.join(auth.account,shiftId,{kind:"employee",roleId:"chef"});
  assert.deepEqual(snap().trainingTables,[]);
});

test("a worker must leave training for live work and cannot train with a pan on the heat",t=>{
  const {live,shiftId,auth,run,join}=setup(t);
  join();
  const start=()=>run({roleId:"server",kind:"order",requestId:randomUUID()});
  const taskId=live.createTask(shiftId,"cook-heat-control",null,null,{},999);
  const send=type=>live.handleCommand(auth.account,{id:randomUUID(),type,shiftId,payload:{taskId,phase:0,visual:true}});
  start();
  for(const type of ["task.claim","task.action","task.perk","floor.check","manager.recover"])
    assert.throws(()=>send(type),{status:409,message:/Stand up/});
  run({leave:true});
  send("task.claim");
  assert.throws(start,{status:409,message:/release your live work/});
  send("task.release");
  start();
  run({leave:true});
  send("task.claim");
  send("kitchen.start");
  send("kitchen.leave");
  assert.throws(start,{status:409,message:/pans/});
  assert.deepEqual(live.snapshot(shiftId).trainingTables,[]);
});

test("a menu drill banks rested XP for a full passing sequence and allows missed stage retries",t=>{
  const {run,join,personal}=setup(t);
  join();
  const before=personal();
  const request={roleId:"server",kind:"order",menuId:"house",drinkId:"soda"};
  const start=(phase,overrides={})=>run({...request,phase,requestId:randomUUID(),...overrides});
  const grade=(sample,miss=false)=>run({...request,example:sample.example,
    inputs:[miss?(sample.challenge.target+1)%3:sample.challenge.target]});
  const noGrant=verdict=>{
    assert.equal(verdict.restedGranted,0);
    assert.equal(verdict.restedXp,0);
    assert.equal(verdict.restedClaimed,false);
  };
  noGrant(grade(start(2)));
  noGrant(grade(start(0)));
  noGrant(grade(start(2)));
  noGrant(grade(start(1,{menuId:"tasting"})));
  noGrant(grade(start(2)));
  const fail=grade(start(1),true);
  assert.equal(fail.success,false);
  noGrant(fail);
  noGrant(grade(start(1)));
  run({leave:true});
  noGrant(grade(start(2)));
  noGrant(grade(start(0)));
  noGrant(grade(start(1),true));
  noGrant(grade(start(1)));
  const last=start(2);
  assert.equal(last.phaseCount,3);
  const pass=grade(last);
  assert.equal(pass.restedGranted,1000);
  assert.equal(pass.restedClaimed,true);
  assert.equal(pass.restedXp,1000);
  assert.deepEqual(grade(last),pass);
  assert.equal(run({}).restedClaimed,true);
  assert.equal(run({}).restedXp,1000);
  assert.equal(grade(start(2)).restedGranted,0);
  assert.deepEqual(personal(),before);
});

test("the authenticated practice endpoint verifies shift membership and deduplicates simultaneous starts",async t=>{
  const {db,live,auth,shiftId,join,charges}=setup(t);
  const server=createHttpServer(db,reg,live);
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  try{
    const body={shiftId,roleId:"server",kind:"pour",requestId:randomUUID()};
    const post=(token=auth.sessionToken,payload=body)=>fetch("http://127.0.0.1:"+server.address().port+"/v1/character/practice",{
      method:"POST",headers:{authorization:"Bearer "+token,"content-type":"application/json"},body:JSON.stringify(payload),
    });
    assert.equal((await post("other")).status,401);
    assert.equal((await post()).status,403);
    join();
    const changes=[];
    live.on("snapshot",(shift,state)=>{if(shift===shiftId)changes.push(state.trainingTables.length);});
    const [a,b]=await Promise.all([post(),post()]);
    assert.equal(a.status,200);
    assert.equal(b.status,200);
    const sample=await a.json();
    assert.deepEqual(sample,await b.json());
    assert.equal(sample.phaseCount,1); // All pours are kept together.
    assert.equal(sample.restedClaimed,false);
    t.mock.timers.tick(15000);
    const grade={...body,example:sample.example,inputs:practicePour(sample)};
    const pass=await (await post(auth.sessionToken,grade)).json();
    assert.equal(pass.restedGranted,1000);
    assert.equal(pass.restedClaimed,true);
    assert.deepEqual(await (await post(auth.sessionToken,grade)).json(),pass);
    assert.equal(charges().length,0);
    assert.equal(db.prepare("SELECT COUNT(*) n FROM training_tables").get().n,1);
    assert.deepEqual(await (await post(auth.sessionToken,{shiftId,leave:true})).json(),{left:true});
    assert.deepEqual(changes,[1,1,0]); // Only reserve, first reward and release broadcast.
  }finally{server.close();}
});
