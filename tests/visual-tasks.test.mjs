import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import test from "node:test";
import { signup } from "../dist/server/auth.js";
import { loadContent } from "../dist/server/content.js";
import { createDatabase } from "../dist/server/database.js";
import { LiveService } from "../dist/server/live-service.js";
import { challengeKind, judgeStep, phaseCount, visualChallenge } from "../dist/server/visual-tasks.js";
import { panReading } from "../dist/server/pans.js";
import { practice } from "../dist/server/practice.js";
import { visualAnswer as answer,practicePour } from "./visual-inputs.mjs";

const registry = loadContent();
const cleaning = c => ["scrub", "spill"].includes(c.kind);
const reject = (status, fn) => assert.throws(fn, error => error.status === status);
const rival = (intensity = "expert", dimension = "precision") => ({
  schemaVersion: 1, status: "active", challengeId: "special-request", dimension, intensity,
  intensityRank: ["light", "focused", "expert"].indexOf(intensity) + 1, costCents: 800, appliedAt: 1,
  source: {}, target: {}, telegraph: {}, counterplay: {}, rewards: {},
});

test("recipes govern the grill actions and their motor accuracy, including a simpler second course", () => {
  const ticket={id:"grill",activity_id:"cook-heat-control",owner_role_id:"cook",phase_index:0};
  for(const [menuId,course,actions] of [
    ["house",1,["grill"]],["special",1,["grill","baste"]],
    ["tasting",1,["grill","baste","onion"]],["tasting",2,["grill"]],
  ]){
    const meal={menuId,course,drinkId:"soda"};
    assert.equal(phaseCount(ticket,meal),actions.length);
    for(const [phase_index,action] of actions.entries()){
      const c=visualChallenge({...ticket,phase_index},meal);
      assert.equal(c.recipe.action,action);
      const input={grill:90,baste:3,onion:180}[action];
      assert.equal(judgeStep(c,[c.target,input],5000,0).modifier,8);
      if(action==="grill")assert.equal(judgeStep(c,[c.target,0],5000,0).accuracy,100);
      else assert.ok(judgeStep(c,[c.target,0],5000,0).modifier<0);
      reject(400,()=>judgeStep(c,[c.target,action==="baste"?5:181],5000,0));
    }
  }
});

test("the greeting, bar and food tickets use only this table's active options", () => {
  const table={menuId:"tasting",drinkId:"sunset",offeredMains:["house","tasting"],offeredDrinks:["lime","soda","sunset"]};
  const server=(activity,phase_index=0)=>({id:"server",activity_id:"server-"+activity,owner_role_id:"server",phase_index});
  const greeting=server("contextual-greeting"),food=server("seat-order"),bar=server("beverage-discovery");
  assert.equal(phaseCount(greeting,table),1);
  assert.equal(phaseCount(food,table),2);
  assert.equal(phaseCount(food,{...table,practice:true}),3);
  for(const [drinkId,count] of [["soda",1],["lime",2],["sunset",3]]){
    assert.equal(phaseCount(bar,{...table,drinkId}),count);
  }
  assert.equal(phaseCount({...bar,phase_index:2},{...table,drinkId:"lime"}),3,"finish old live saves");
  for(const [task,part,ids] of [[greeting,"drink",table.offeredDrinks],[food,"main",table.offeredMains],
    [server("seat-order",1),"side",table.offeredMains]]){
    const c=visualChallenge(task,table);
    assert.equal(c.recipe.orderPart,part);
    assert.deepEqual(c.recipe.optionIds,ids);
    assert.equal(c.target,ids.length-1);
    assert.equal(judgeStep(c,[c.target],500,0).success,true);
    reject(400,()=>judgeStep(c,[ids.length],500,0));
  }
});

test("live seating accepts any distinct set of actual seats and preserves existing drills",()=>{
  const host={id:"h",owner_role_id:"host-busser",activity_id:"host-busser-arrival-dialogue",phase_index:0};
  const seating={table:"T8",guests:2,capacity:4};
  const board=visualChallenge(host,{seating});
  assert.equal(phaseCount(host,{seating}),1);
  assert.equal(phaseCount(host,{}),3);
  assert.deepEqual(board.seating,seating);
  assert.equal(judgeStep(board,[3,1],1800,0).outcome,"2 seated at T8");
  for(const input of [[0],[1,1],[1,4],[3,1,2]])reject(400,()=>judgeStep(board,input,1800,0));
});

test("after delivery the server tends seats, clears real food and settles the actual check",()=>{
  const meal={menuId:"tasting",course:2,drinkId:"sunset",partySize:3,checkCents:10438,expectation:"high-touch"};
  for(const [suffix,stage] of [["two-bite-check","checkback"],["dessert-check-read","dessert"],["split-payment","payment"]]){
    const task={id:suffix,activity_id:"server-"+suffix,owner_role_id:"server",phase_index:0};
    const c=visualChallenge(task,meal);
    assert.equal(phaseCount(task,meal),1);
    assert.equal(phaseCount(task,{...meal,practice:true}),3);
    assert.equal(phaseCount(task,{menuId:"house"}),3);
    assert.equal(c.service.stage,stage);
    assert.equal(c.recipe.name,"Grilled tomato");
    assert.equal(c.recipe.drink,"Sunset cocktail");
    assert.equal(c.service.main,"Onion steak duo");
    assert.equal(c.service.checkCents,10438);
    assert.equal(c.service.guests,3);
    assert.equal(new Set(c.service.seats).size,2);
    assert.ok(c.service.seats.every(seat=>seat>=1 && seat<=3));
    assert.equal(judgeStep(c,answer(c),3500,0).success,true);
    for(const invalid of [[0],[9,9],[-1,-1]])reject(400,()=>judgeStep(c,invalid,3500,0));
    const bad=answer(c);
    bad[1]=bad[1]===1?0:1;
    const failed=judgeStep(c,bad,3500,0);
    assert.equal(failed.success,false);
    assert.match(failed.outcome,/Seat |glass|drink|receipt/);
    const timed=visualChallenge(task,{...meal,rivalry:rival()});
    assert.equal(judgeStep(timed,answer(timed),timed.timeLimitMs+1,0).outcome,"Time expired");
  }
});

test("generic activities without a recipe have three distinct server-generated steps", () => {
  const kinds = new Set();
  for (const activity of registry.content.activities) {
    const task = { id: activity.id, activity_id: activity.id, owner_role_id: activity.roleId };
    const expected = challengeKind(task);
    kinds.add(expected);
    const targets = new Set();
    assert.equal(activity.phases.length, 3);
    for (const phase_index of [0, 1, 2]) {
      const ticket = { ...task, phase_index };
      const c = visualChallenge(ticket, {});
      assert.doesNotMatch(c.assist, /^Owner · /);
      assert.equal(c.timeLimitMs, 0);
      assert.equal(c.kind, expected);
      assert.deepEqual(c, visualChallenge(ticket, {}));
      assert.ok(Number.isInteger(c.seed) && c.seed >= 0 && c.seed < 1000000);
      assert.ok([0,1,2].includes(c.variant));
      assert.ok(c.assist.length);
      targets.add(c.target);
      if (["pour","sear"].includes(expected)) {
        assert.ok(c.target >= 950 && c.target <= 2100);
        assert.equal(c.tolerance, 230);
        assert.equal(judgeStep(c, [c.target+c.tolerance], 3000, 0).success, true);
        assert.equal(judgeStep(c, [c.target+c.tolerance+1], 3000, 0).success, false);
        reject(400, () => judgeStep(c, [5001], 8000, 0));
      } else if (cleaning(c)) {
        assert.equal(c.tolerance,0);
        assert.equal(c.scrubRadius,32);
        assert.ok(c.sequence.length>=100 && c.sequence.length<=315);
        assert.equal(new Set(c.sequence).size,c.sequence.length);
        assert.ok(c.sequence.every(p=>Number.isInteger(p) && Math.hypot(p%512-230,Math.floor(p/512)-220)<=145));
        reject(400,()=>judgeStep(c,[c.sequence[0]],3000,0));
        assert.equal(judgeStep(c,c.sequence.toReversed(),3000,0).success,true);
      } else if (expected==="prep") {
        assert.equal(c.tolerance,18);
        assert.equal(c.sequence.length,6);
        assert.equal(c.ingredients.length,3);
        assert.ok(c.ingredients.every(i=>Number.isInteger(i) && i>=0 && i<5));
        assert.ok(c.sequence.every(p=>Number.isInteger(p) && p>=0 && p%1024<960 && p<440*1024));
        reject(400,()=>judgeStep(c,c.ingredients,3000,0));
        reject(400,()=>judgeStep(c,c.sequence,3000,0));
        assert.equal(judgeStep(c,answer(c).fill(0),3000,0).success,false);
      } else if (expected==="inspect" || expected==="tray") {
        assert.equal(c.tolerance,60);
        assert.equal(c.sequence.length,1);
        assert.equal(c.parts.length,1);
        assert.equal(c.parts[0].kind,(expected==="inspect"?["main","side","garnish"]:["plate","drink","plate"])[phase_index]);
        assert.equal(judgeStep(c,[0],3000,0).success,false);
      } else if (expected==="restock") {
        assert.deepEqual(c.sequence.toSorted(),[0,1,2]);
        assert.equal(judgeStep(c,c.sequence,3000,0).outcome,"Dispensers refilled");
        reject(409,()=>judgeStep(c,c.sequence.toReversed(),3000,0));
      } else if (["rack","trash"].includes(expected)) {
        assert.equal(c.sequence.length,3);
        assert.ok(new Set(c.sequence).size>=2);
        assert.ok(c.sequence.every(i=>Number.isInteger(i) && i>=0 && i<3));
        assert.equal(judgeStep(c,c.sequence,3000,0).outcome,"All sorted");
        const wrong=c.sequence.with(0,(c.sequence[0]+1)%3);
        assert.equal(judgeStep(c,wrong,3000,0).outcome,"2 of 3 sorted correctly");
        reject(400,()=>judgeStep(c,[c.target],3000,0));
        reject(400,()=>judgeStep(c,[1,2,3],3000,0));
      } else if (["dispatch","reset"].includes(expected)) {
        assert.equal(c.tolerance, 0);
        assert.ok((expected==="reset" ? [4,5] : [3]).includes(c.sequence.length));
        assert.equal(new Set(c.sequence).size, c.sequence.length);
        assert.ok(c.sequence.every(index => Number.isInteger(index) && index >= 0 && index <= 4));
        assert.equal(judgeStep(c, c.sequence.map(() => 0), 3000, 0).success, false);
        reject(400, () => judgeStep(c, c.sequence.map(() => 5), 3000, 0));
      } else {
        assert.equal(c.tolerance, 0);
        assert.equal(c.sequence.length, 0);
        assert.ok([0,1,2].includes(c.target));
        assert.equal(judgeStep(c, [(c.target + 1) % 3], 3000, 0).modifier, -40);
        reject(400, () => judgeStep(c, [3], 3000, 0));
      }
      assert.equal(judgeStep(c, answer(c), cleaning(c)?0:3000, 0).modifier, 8);
      for (const bad of [undefined, null, "1", [], [...answer(c), 1], ...[-1,0.5,"1",null,true].map(value => answer(c).map(() => value))]) {
        reject(400, () => judgeStep(c, bad, 3000, 0));
      }
    }
    assert.equal(targets.size, 3);
  }
  assert.deepEqual(kinds, new Set(["pour","sear","tray","prep","dispatch","scrub","spill","trash","maintenance","reset","inspect","rack","seat","staff","order","restock"]));
});

test("prep measures line accuracy and coverage independently, allowing either direction and overshoot",()=>{
  const pack=(x,y=220)=>y*1024+x;
  const centers=[160,480,800];
  const horizontal={kind:"prep",sequence:centers.flatMap(x=>[pack(x-90),pack(x+90)]),timeLimitMs:0,tolerance:18};
  const cut=(half=90,offset=0,middle=offset)=>centers.flatMap(x=>[pack(x-half,220+offset),pack(x,220+middle),pack(x+half,220+offset)]);
  const grade=(points,resist=0)=>judgeStep(horizontal,points,1000,resist);
  const exact=grade(cut());
  assert.equal(exact.success,true);
  assert.equal(exact.accuracy,100);
  assert.equal(exact.coverage,100);
  assert.deepEqual(grade(cut(-90)),exact);
  assert.deepEqual(grade(cut(150)),exact);
  const near=grade(cut(90,18));
  assert.ok(near.success && near.modifier<exact.modifier);
  assert.equal(near.accuracy,60);
  assert.equal(near.coverage,100);
  assert.equal(grade(cut(90,19)).success,false);
  const short=grade(cut(45));
  assert.equal(short.success,false);
  assert.equal(short.accuracy,100);
  assert.equal(short.coverage,50);
  assert.equal(grade(cut(72)).success,true);
  assert.equal(grade(cut(71)).success,false);
  const trace=curve=>centers.flatMap(x=>Array.from({length:33},(_,i)=>
    pack(x+Math.round((i-16)*6),220+Math.round(curve(i)))));
  const bowed=grade(trace(i=>10*Math.sin(Math.PI*i/32)));
  const scribble=grade(trace(i=>35*Math.sin(Math.PI*i/4)));
  assert.ok(bowed.success && bowed.accuracy>90);
  assert.equal(scribble.success,false);
  assert.equal(scribble.accuracy,0);
  assert.ok(scribble.modifier<=-50);
  assert.equal(grade(trace(i=>i%2===0?6:-6)).success,false);
  assert.deepEqual(grade(trace(()=>0)),exact);
  const zigzag=cut();
  zigzag[1]=pack(160,290);
  assert.equal(grade(zigzag).success,false);
  assert.equal(grade(zigzag,100).modifier,Math.floor(grade(zigzag).modifier/2));
  assert.equal(grade(zigzag,100).softened,true);
  zigzag[1]=pack(40);
  assert.equal(grade(zigzag).success,false);
  for(const invalid of [960,1023,440*1024,1.5,null,"10"]){
    const points=cut();
    points[0]=invalid;
    reject(400,()=>grade(points));
  }
});

test("each dish directs one to three cuts through its actual ingredients",()=>{
  const task={id:"prep",activity_id:"cook-knife-prep",owner_role_id:"cook",phase_index:0};
  for(const [menuId,ingredients] of [["house",[0]],["special",[0,1]],["tasting",[2,3,1]]]){
    const order=visualChallenge(task,{menuId});
    assert.deepEqual(order.ingredients,ingredients);
    const inputs=answer(order);
    assert.equal(inputs.length,ingredients.length*3);
    assert.equal(judgeStep(order,inputs,1500,0).accuracy,100);
    if(ingredients.length>1)
      assert.equal(judgeStep(order,inputs.slice(3).concat(inputs.slice(0,3)),1500,0).success,false);
    for(let i=0;i<ingredients.length;i++){
      const start=order.sequence[2*i],end=order.sequence[2*i+1];
      assert.equal((start+end)/2,220*1024+480+320*(i-(ingredients.length-1)/2));
    }
  }
});

test("plating and tray drops match the ordered components in position and quantity",()=>{
  const meal={menuId:"tasting",drinkId:"berry",quantity:2,includeDrink:false};
  const plate=visualChallenge({id:"pass",owner_role_id:"chef",activity_id:"chef-plate-inspection",phase_index:1},meal);
  assert.deepEqual(plate.parts.map(p=>p.label),["Seasonal vegetables","Seasonal vegetables"]);
  const grade=positions=>judgeStep(plate,positions,1000,0);
  const exact=grade(plate.sequence);
  assert.equal(exact.modifier,8);
  assert.equal(exact.coverage,100);
  assert.equal(exact.accuracy,100);
  assert.equal(grade(plate.sequence.map(p=>p+60)).success,true);
  const partial=grade([plate.sequence[0]+61,plate.sequence[1]]);
  assert.equal(partial.coverage,50);
  assert.equal(partial.success,false);
  assert.equal(grade(plate.sequence.toReversed()).coverage,0);
  for(const invalid of [[0],[0,960],[0,440*1024],[0,0,0]])reject(400,()=>grade(invalid));
  const tray=ctx=>visualChallenge({id:"serve",owner_role_id:"server",activity_id:"server-delivery-seat-match",phase_index:1},ctx);
  assert.equal(tray(meal).parts[0].kind,"tray");
  assert.equal(tray({...meal,includeDrink:true}).parts[0].label,"Berry cooler");
  assert.equal(tray({...meal,includeDrink:true,course:2}).parts[0].kind,"tray");
  assert.equal(tray({...meal,includeDrink:true,reorderStage:"deliver"}).parts[0].kind,"tray");
});

test("rivals time ordinary games but cannot put a deadline on cleaning", () => {
  for (const activity of registry.content.activities) {
    for (const phase_index of [0, 1, 2]) {
      const task = { id: activity.id, activity_id: activity.id, owner_role_id: activity.roleId, phase_index };
      const ordinary = visualChallenge(task, {});
      for (const [level, limit] of [["light", 9000], ["focused", 7000], ["expert", 5000]]) {
        const challenge = visualChallenge(task, { rivalry: rival(level) });
        if (cleaning(challenge) || challenge.kind==="restock") {
          assert.deepEqual(challenge,ordinary);
          assert.equal(judgeStep(challenge,answer(challenge),600000,0).success,true);
          continue;
        }
        assert.equal(challenge.timeLimitMs, limit);
        assert.match(challenge.assist, /per step/);
        const inputs = answer(ordinary);
        assert.deepEqual(judgeStep(challenge, inputs, 3000, 0), judgeStep(ordinary, inputs, 3000, 0));
        assert.deepEqual(judgeStep(challenge, inputs, limit, 0), judgeStep(ordinary, inputs, limit, 0));
        const late = judgeStep(challenge, inputs, limit + 1, 0);
        assert.equal(late.success, false);
        assert.ok(late.modifier < 0);
        assert.match(late.outcome, /Time expired/);
        reject(400, () => judgeStep(challenge, [], limit + 1, 0));
      }
    }
  }
});

test("order prices tighten NPC and rival timers and narrow only hold accuracy", () => {
  for (const activity of registry.content.activities) {
    const task = { id: activity.id, activity_id: activity.id, owner_role_id: activity.roleId, phase_index: 0 };
    const ordinary = visualChallenge(task, {});
    const hold = ["pour", "sear"].includes(ordinary.kind);
    for (const [orderCents, tier] of [[0,0], [500,0], [799,0], [800,1], [1200,1], [1799,1], [1800,2], [2500,2]]) {
      const npc = visualChallenge(task, { orderCents });
      if (cleaning(ordinary) || ordinary.kind==="restock") {
        assert.deepEqual(npc,ordinary);
        assert.deepEqual(visualChallenge(task,{orderCents,rivalry:rival()}),ordinary);
        continue;
      }
      assert.equal(npc.timeLimitMs, tier ? 11000 - 750 * tier : 0);
      assert.equal(npc.tolerance, ordinary.tolerance - (hold ? tier * 15 : 0));
      const paid = visualChallenge(task, { orderCents, rivalry: rival() });
      assert.equal(paid.timeLimitMs, 5000 - 750 * tier);
      assert.equal(paid.tolerance, npc.tolerance - (hold ? 60 : 0));
      const timed = visualChallenge(task, { orderCents, rivalry: rival("focused", "timing-window") });
      assert.equal(timed.timeLimitMs, 7000 - 750 * tier);
      assert.equal(timed.tolerance, npc.tolerance);
    }
  }
});

test("sponge coverage is radial and unordered, with a continuous speed bonus and no failure cutoff", () => {
  const point=(x,y)=>y*512+x;
  const ticket={id:"marks",owner_role_id:"dishwasher",activity_id:"dishwasher-soil-treatment",phase_index:0};
  const base=visualChallenge(ticket,{});
  for (const rank of [0,1,2,3]) {
    const c=visualChallenge(ticket,{visualScrubRank:rank});
    assert.deepEqual(c.sequence,base.sequence);
    const r=32+8*rank;
    assert.equal(c.scrubRadius,r);
    const sample=point(230,220);
    const marks={...c,sequence:[point(230-r,220),point(230+r,220),point(230,220+r)]};
    assert.equal(judgeStep(marks,[sample],1500,0).modifier,4);
    reject(400,()=>judgeStep(marks,[point(231,220)],0,100));
    reject(400,()=>judgeStep(marks,[point(230,219)],0,0));
    const offset={...c,sequence:[point(230+r,221)]};
    reject(400,()=>judgeStep(offset,[sample],0,0));
    for (const bad of [point(460,0),point(511,439),point(0,440),-1,null,true,0.5]) {
      reject(400,()=>judgeStep(marks,[sample,bad],0,0));
    }
    // A fully covered plate remains a success even after several minutes.
    const work=Math.ceil(c.sequence.length/9)*500;
    for (const [elapsed,modifier] of [[0,8],[work/3,6],[work,4],[3*work,2],[600000,0]]) {
      const result=judgeStep(c,c.sequence,elapsed,100);
      assert.equal(result.success,true);
      assert.equal(result.softened,false);
      assert.equal(result.modifier,modifier);
    }
  }
});

function crew(t, timed = true) {
  t.mock.timers.enable({ apis: ["Date"], now: Date.UTC(2027,0,3,18) });
  const db = createDatabase(":memory:", registry);
  const live = new LiveService(db, registry, 10, 5, false, timed);
  t.after(() => { live.stop(); db.close(); });
  live.ensureNpcShifts();
  const shift = live.listShifts()[0];
  const hire = (username, roleId) => {
    const { account } = signup(db, registry, { username, email: username+"@test.invalid", displayName: username, password: randomUUID() });
    db.prepare(`INSERT INTO employments (id,character_id,restaurant_id,region_id,role_id,hired_at)
      SELECT ?,?,id,region_id,?,? FROM restaurants WHERE id=?`).run(randomUUID(), account.characterId, roleId, Date.now(), shift.restaurantId);
    live.join(account, shift.id, { kind: "employee", roleId });
    return account;
  };
  const worker = hire("Avery", "server");
  const send = (type, payload, who=worker, id=randomUUID()) => live.handleCommand(who, { id, type, shiftId: shift.id, payload });
  const ticket = activity => live.createTask(shift.id, activity, null, null, {}, 1000);
  const read = id => live.snapshot(shift.id).tasks.find(task => task.id === id);
  const claim = (taskId, who) => send("task.claim", { taskId, visual: true }, who);
  return { db, live, shift, hire, worker, send, ticket, read, claim };
}

function learn(db, worker, role, skill, ranks = 1) {
  db.prepare("INSERT INTO skill_unlocks(character_id,role_id,skill_id,unlocked_at,ranks) VALUES(?,?,?,?,?)")
    .run(worker.characterId, role, role+"-"+skill, Date.now(), ranks);
}

test("legacy alternate actions use normal input scoring with no random critical",t=>{
  const {db,ticket,claim,read,send,worker}=crew(t);
  let chance=.5;
  t.mock.method(Math,"random",()=>chance);
  function play(risky,roll){
    const taskId=ticket("server-menu-interview");
    const {challenge}=claim(taskId);
    const action=read(taskId).phase.actions[Number(risky)];
    const payload={taskId,phase:0,inputs:answer(challenge),action};
    chance=roll;
    const key=randomUUID(),result=send("task.action",payload,worker,key);
    chance=1-roll;
    assert.deepEqual(send("task.action",payload,worker,key),result);
    const entry=JSON.parse(db.prepare("SELECT history_json FROM service_tasks WHERE id=?").get(taskId).history_json)[0];
    assert.equal(entry.critical,result.critical);
    assert.equal(entry.score,result.score);
    assert.ok(entry.visual.success && result.success);
    send("task.release",{taskId});
    return result;
  }
  const normal=play(false,.01);
  assert.equal(normal.critical,undefined);
  const same=play(true,.30);
  assert.equal(same.critical,undefined);
  assert.equal(same.score,normal.score);
  const high=play(true,.14999),low=play(true,.15);
  for (const result of [high,low]) {
    assert.equal(result.critical,undefined);
    assert.equal(result.score,normal.score);
  }
});

test("the server judges expensive orders by its clock and starts a fresh timer on the next step", t => {
  const { db, ticket, claim, send, read } = crew(t);
  const taskId = ticket("server-menu-interview");
  db.prepare("UPDATE service_tasks SET context_json = ? WHERE id = ?").run(JSON.stringify({ orderCents: 2500, rivalry: rival() }), taskId);
  const { challenge } = claim(taskId);
  assert.equal(challenge.timeLimitMs, 3500);
  t.mock.timers.tick(3501);
  assert.equal(read(taskId).elapsedMs, 3501);
  assert.deepEqual(claim(taskId).challenge, challenge);
  const late = send("task.action", { taskId, phase: 0, inputs: answer(challenge), elapsed: 1, elapsedMs: 1, success: true });
  assert.equal(late.success, false);
  assert.equal(late.challengeModifier, -40);
  assert.match(late.outcome, /Time expired/);
  const next = read(taskId);
  assert.equal(next.elapsedMs, 0);
  t.mock.timers.tick(3500);
  const good = send("task.action", { taskId, phase: 1, inputs: answer(next.challenge) });
  assert.equal(good.success, true);
  assert.equal(good.challengeModifier, 8);
});

test("an expert duel leaves enough time for every real-time steak stage",t=>{
  const {db,ticket,claim,send,read}=crew(t);
  const taskId=ticket("cook-heat-control");
  db.prepare("UPDATE service_tasks SET context_json=? WHERE id=?")
    .run(JSON.stringify({menuId:"tasting",orderCents:2500,rivalry:rival()}),taskId);
  claim(taskId);
  for(let phase=0;phase<3;phase++){
    const {challenge}=read(taskId);
    const {panScale}=send("kitchen.start",{taskId,phase});
    const elapsed=Math.ceil(challenge.target*panScale);
    assert.ok(elapsed<challenge.timeLimitMs);
    if(phase>0){
      assert.equal(elapsed,phase===1?60_000:90_000);
      reject(400,()=>judgeStep(challenge,answer(challenge),0,0));
    }
    t.mock.timers.tick(elapsed);
    const result=send("kitchen.turn",{taskId,phase,rotation:answer(challenge)[1]});
    assert.equal(result.challengeModifier,8);
    assert.equal(result.completed,phase===2);
  }
});

test("a pour needs an explicit start, validates elapsed time and accepts each phase once", t => {
  const { worker, send, ticket, read, claim } = crew(t, false);
  const taskId = ticket("server-pour-setup");
  const open = read(taskId);
  assert.equal(open.challengeKind, "pour");
  assert.equal(open.challenge, undefined);
  reject(409, () => send("task.action", { taskId, phase: 0, inputs: [1000], action: open.phase.actions[0] }));
  reject(400, () => send("task.claim", { taskId, visual: "true" }));
  const { challenge } = claim(taskId);
  assert.deepEqual(read(taskId).challenge, challenge);
  const payload = { taskId, phase: 0, inputs: [challenge.target] };
  reject(409, () => send("task.claim", { taskId }));
  reject(409, () => send("task.action", { ...payload, visual: false }));
  reject(409, () => send("task.action", { ...payload, phase: 2 }));
  reject(400, () => send("task.action", { taskId, phase: 0, action: open.phase.actions[0] }));
  reject(400, () => send("task.action", payload));
  assert.equal(read(taskId).actionCount, 0);
  t.mock.timers.tick(challenge.target);
  assert.deepEqual(claim(taskId).challenge, challenge);
  const first = send("task.action", payload, worker, "one");
  assert.equal(first.success, true);
  assert.equal(first.score, send("task.action", payload, worker, "one").score);
  assert.equal(read(taskId).actionCount, 1);
  reject(409, () => send("task.action", payload));
  const second = read(taskId);
  assert.notEqual(second.challenge.target, challenge.target);
  assert.equal(second.timing, undefined);
  const miss = send("task.action", { taskId, phase: 1, inputs: [0], success: true, score: 100 });
  assert.equal(miss.success, false);
  assert.ok(miss.score < first.score);
  const third = read(taskId);
  t.mock.timers.tick(third.challenge.target);
  const last = send("task.action", { taskId, phase: 2, inputs: answer(third.challenge) });
  assert.equal(last.completed, true);
  assert.equal(last.growth.node, "server/timing");
  assert.equal(read(taskId), undefined);
});

test("a missed sear can be followed immediately by a floor check and a greeting", t=>{
  const {live,shift,worker,send,ticket,claim,read}=crew(t);
  const taskId=ticket("cook-heat-control");
  const {challenge}=claim(taskId);
  send("kitchen.start",{taskId,phase:0});
  t.mock.timers.tick(challenge.target);
  const miss=send("kitchen.turn",{taskId,phase:0,inputs:[0]});
  assert.equal(miss.success,false);
  assert.equal(read(taskId).phaseIndex,1);
  assert.throws(()=>send("task.claim",{taskId:"missing",visual:true}),/not found/);
  assert.equal(read(taskId).claimedByCharacterId,worker.characterId);
  const party=live.createParty(shift.id,"npc",null,1);
  const next=live.createTask(shift.id,"server-contextual-greeting",party,null,{});
  send("floor.check",{spotId:party});
  assert.ok(claim(next).claimed);
  assert.equal(read(taskId).state,"open");
  assert.equal(read(taskId).phaseIndex,1);
  assert.equal(read(taskId).scoreTotal,miss.score);
  assert.equal(read(next).claimedByCharacterId,worker.characterId);
});

test("release preserves prior work, prevents takeover and cannot downgrade a visual ticket", t => {
  const { send, hire, ticket, read, claim, worker, live, shift } = crew(t);
  const other = hire("Rowan", "server");
  const taskId = ticket("server-tray-route");
  const another = ticket("server-seat-order");
  const first = claim(taskId);
  reject(400, () => send("task.claim", { taskId:another, visual:"true" }));
  assert.equal(read(taskId).claimedByCharacterId,worker.characterId);
  reject(409, () => claim(taskId, other));
  reject(409, () => send("task.release", { taskId }, other));
  reject(409, () => send("task.action", { taskId, phase: 0, inputs: answer(first.challenge) }, other));
  const step = send("task.action", { taskId, phase: 0, inputs: answer(first.challenge) });
  const next = read(taskId).challenge;
  assert.equal(claim(another).claimed,true);
  assert.equal(send("task.release",{taskId:another}).released,true);
  const open = read(taskId);
  assert.equal(open.state, "open");
  assert.equal(open.claimedByCharacterId, null);
  assert.equal(open.phaseIndex, 1);
  assert.equal(open.scoreTotal, step.score);
  assert.equal(open.challenge, undefined);
  reject(409, () => send("task.action", { taskId, phase: 1, inputs: answer(next) }));
  reject(409, () => send("task.claim", { taskId, visual: false }, other));
  assert.deepEqual(claim(taskId, other).challenge, next);
  assert.equal(send("task.action", { taskId, phase: 1, inputs: [1] }, other).success, false);
  live.leave(other, shift.id);
  assert.equal(read(taskId).state, "open");
  assert.equal(claim(taskId, worker).phaseIndex, 2);
  const final = read(taskId);
  reject(400, () => send("task.action", { taskId, phase: 2, action: final.phase.actions[1] }));
  const end = send("task.action", { taskId, phase: 2, action: final.phase.actions[1], inputs: answer(final.challenge) });
  assert.equal(end.completed, true);
  assert.equal(end.success,true);
});

test("unfinished plates cannot advance, slow cleaning has no lateness penalty, and NPCs finish only outstanding phases", t => {
  const { db, live, shift, send, ticket, claim, read } = crew(t);
  const taskId = ticket("dishwasher-soil-treatment");
  db.prepare("UPDATE service_tasks SET due_at=? WHERE id=?").run(Date.now()-60000,taskId);
  reject(409,()=>send("task.claim",{taskId}));
  reject(409,()=>send("task.action",{taskId,phase:0,action:read(taskId).phase.actions[0]}));
  const { challenge } = claim(taskId);
  assert.equal(read(taskId).dueAt,undefined);
  assert.equal(read(taskId).elapsedMs,undefined);
  t.mock.timers.tick(Math.ceil(challenge.sequence.length/9)*500);
  reject(400,()=>send("task.action",{taskId,phase:0,inputs:[challenge.target]}));
  assert.equal(read(taskId).actionCount,0);
  const first = send("task.action", { taskId, phase: 0, inputs: answer(challenge), elapsed: 1 });
  assert.equal(first.success, true);
  assert.equal(first.challengeModifier,4);
  assert.equal(first.score,87+4+first.attributeBonus+first.furnitureModifier+first.accessoryBonus+
    first.proficiency-first.rolePenalty-first.pressure);
  send("task.release", { taskId });
  live.simulateNpc(shift.id);
  const task = db.prepare("SELECT * FROM service_tasks WHERE id=?").get(taskId);
  assert.equal(task.state, "completed");
  const history = JSON.parse(task.history_json);
  assert.equal(history.length, 3);
  assert.equal(history[0].score, first.score);
  assert.ok(history[1].npc && history[2].npc);
  assert.equal(task.score_total, history.reduce((sum, step) => sum + step.score, 0));
});

test("using a perk before Start reserves the ticket and the same worker can start it visually", t => {
  const { worker, db, ticket, send, read, claim } = crew(t);
  const taskId = ticket("cook-heat-control");
  db.prepare("INSERT INTO action_perks VALUES(?,?,1)").run(worker.characterId, "steady-heat");
  send("task.perk", { taskId, perk: "steady-heat" });
  const reserved = read(taskId);
  assert.equal(reserved.claimedByCharacterId, worker.characterId);
  assert.equal(reserved.challenge, undefined);
  assert.equal(reserved.actionCount, 0);
  assert.equal(claim(taskId).challenge.kind, "sear");
  assert.equal(read(taskId).context.ability, "steady-heat");
  reject(409, () => send("task.action", { taskId, phase: 0, inputs: [0] }));
  send("kitchen.start", { taskId, phase: 0 });
  const miss = send("kitchen.turn", { taskId, phase: 0 });
  assert.equal(miss.success, false);
  assert.equal(miss.proficiency, 22);
});

test("levels and unrelated skills leave challenge windows and miss chances unchanged", t => {
  const { worker, db, ticket, claim, send } = crew(t);
  const ids = ["cook-heat-control","server-pour-setup","server-menu-interview","dishwasher-soil-treatment"].map(ticket);
  for (const id of ids) {
    db.prepare("UPDATE service_tasks SET context_json=? WHERE id=?").run(JSON.stringify({ orderCents: 1200 }), id);
  }
  const challenges = () => ids.map(taskId => {
    const { challenge } = claim(taskId);
    send("task.release", { taskId });
    return challenge;
  });
  const baseline = challenges();
  db.prepare("UPDATE role_progress SET level=50 WHERE character_id=?").run(worker.characterId);
  assert.deepEqual(challenges(), baseline);
  learn(db, worker, "cook", "fundamental-1");
  learn(db, worker, "server", "sales-1");
  learn(db, worker, "dishwasher", "flow-1");
  assert.deepEqual(challenges(), baseline);
});

test("pour and scrub ranks follow the worker from preview to practice to a live handoff", t => {
  const { db, worker, live, shift, hire, ticket, claim, read, send } = crew(t);
  const other = hire("Rowan", "server");
  learn(db, worker, "server", "timing-1", 2);
  learn(db, worker, "dishwasher", "chemistry-1", 3);
  const preview = (id, person) => live.view(live.snapshot(shift.id), person.characterId).tasks.find(t => t.id === id);
  for (const [kind,roleId,activity,base,extra] of [
    ["pour","server","pour-setup",230,80],
    ["scrub","dishwasher","soil-treatment",32,24],
    ["spill","dishwasher","breakage-containment",32,24],
  ]) {
    const pour = kind === "pour";
    const field = pour ? "tolerance" : "scrubRadius";
    const drill = { kind, roleId, shiftId:shift.id, ...(pour ? {menuId:"house",drinkId:"orange"} : {}) };
    const startDrill = () => practice(db, registry, worker.characterId, {...drill,requestId:randomUUID()});
    const sample=startDrill();
    const { example, started, challenge } = sample;
    const inputsAt = (c, offset) => pour ? [...(c.mix?[c.sequence[0]]:[]),c.target+c.tolerance+offset] : offset ? [c.target] : c.sequence;
    assert.equal(challenge[field], base+extra);
    t.mock.timers.tick(pour ? 6000 : Math.ceil(challenge.sequence.length/9)*500);
    const check = inputs => practice(db, registry, worker.characterId, {...drill, example, started,
      inputs:pour?practicePour(sample,inputs):inputs});
    if (kind==="spill") reject(400,()=>check(inputsAt(challenge,1)));
    assert.equal(check(inputsAt(challenge,0)).modifier, pour ? 8 : 4);
    if (kind==="scrub") {
      const retry=startDrill();
      const partial=practice(db,registry,worker.characterId,{...drill,example:retry.example,inputs:inputsAt(retry.challenge,1)});
      assert.equal(partial.rewash,true);
      assert.ok(partial.residueHp>0 && partial.modifier<0 && !partial.success);
    }
    if (pour) {
      const retry = startDrill();
      t.mock.timers.tick(6000);
      assert.ok(practice(db,registry,worker.characterId,{...drill,example:retry.example,
        inputs:practicePour(retry,inputsAt(retry.challenge,1))}).modifier<0);
    }
    practice(db,registry,worker.characterId,{shiftId:shift.id,leave:true});

    const taskId = ticket(roleId+"-"+activity);
    if (pour) db.prepare("UPDATE service_tasks SET context_json=? WHERE id=?")
      .run(JSON.stringify({ orderCents: 1800, rivalry:rival() }),taskId);
    const normal = pour ? base-60-30 : base;
    const ready = preview(taskId,worker);
    assert.ok(ready.steps.every(s => s.challenge[field]===normal+extra));
    assert.equal(preview(taskId,other).steps[0].challenge[field],normal);
    const start = claim(taskId).challenge;
    assert.deepEqual(start,ready.steps[0].challenge);
    assert.equal(start.timeLimitMs, pour ? 3500 : 0);
    assert.deepEqual(read(taskId).challenge,start);
    if (!pour) {
      db.prepare(`UPDATE service_tasks SET context_json=json_set(
        json_remove(context_json,'$.visualScrubRank'),'$.visualScrubMs',400) WHERE id=?`).run(taskId);
      assert.deepEqual(read(taskId).challenge,start); // Recalculate from the worker's learned ranks.
    }
    t.mock.timers.tick(pour ? 3000 : Math.ceil(start.sequence.length/9)*500);
    assert.equal(send("task.action",{taskId,phase:0,inputs:inputsAt(start,0)}).challengeModifier,pour ? 8 : 4);
    send("task.release",{taskId});
    const next = claim(taskId,other).challenge;
    assert.equal(next[field],normal);
    assert.equal(next.target,ready.steps[1].challenge.target);
    t.mock.timers.tick(pour ? 3000 : 30000);
    const act = offset=>send("task.action",{taskId,phase:1,inputs:inputsAt(next,offset)},other);
    if (pour) assert.ok(act(1).challengeModifier<0);
    else {
      reject(400,()=>act(1));
      assert.equal(act(0).success,true);
    }
    send("task.release",{taskId},other);
    assert.deepEqual(claim(taskId).challenge,ready.steps[2].challenge);
    send("task.release",{taskId});
  }
});

test("an older claimed ticket replaces global protection with actual perks without resetting the clock", t => {
  const { db, worker, ticket, claim, read, send } = crew(t);
  learn(db,worker,"server","timing-1");
  const taskId = ticket("server-pour-setup");
  const original = claim(taskId).challenge;
  db.prepare("UPDATE service_tasks SET context_json=? WHERE id=?")
    .run(JSON.stringify({visual:true,visualStartedAt:Date.now(),visualMastery:16,visualResist:100}),taskId);
  t.mock.timers.tick(3000);
  const current = read(taskId);
  assert.deepEqual(current.challenge,original);
  assert.equal(current.elapsedMs,3000);
  assert.equal(current.challenge.tolerance,270);
  assert.doesNotMatch(current.challenge.assist,/halve a miss/);
  assert.equal(send("task.action",{taskId,phase:0,inputs:[0]}).softened,false);
});

test("opener, finish and correct apply per rank to the matching role and step", t => {
  const { db, worker, ticket, read, send, claim } = crew(t);
  learn(db,worker,"cook","fundamental-1",2);
  learn(db,worker,"dishwasher","reliability-1",3);
  learn(db,worker,"manager","flow-1",2);
  for (const [activity,expected] of [
    ["cook-product-rotation",[4,0,0]],
    ["dishwasher-intake-triage",[0,0,6]],
    ["manager-close-control",[2,0,2]],
    ["server-menu-interview",[0,0,0]],
  ]) {
    const taskId = ticket(activity);
    claim(taskId);
    for (const phase of [0,1,2]) {
      const challenge=read(taskId).challenge;
      const inputs = answer(challenge).slice();
      if (phase===1) {
        if(challenge.kind==="prep")inputs.fill(0);
        else inputs[0]=(inputs[0]+1)%(challenge.sequence.length && !["rack","trash"].includes(challenge.kind)?5:3);
      }
      const result = send("task.action",{taskId,phase,inputs});
      assert.equal(result.success,phase!==1);
      assert.equal(result.proficiency,expected[phase],activity+" step "+phase);
    }
  }
});

test("only safety ranks for the ticket's role can halve a miss, even when covering another duty", t => {
  const { worker, db, ticket, claim, send } = crew(t); // On duty as Server
  const safety = registry.roleById.get("cook").skills.find(skill => skill.id === "cook-mise-5");
  assert.equal(safety.effect.type, "safety");
  const cook = ticket("cook-heat-control");
  const pour = ticket("server-pour-setup");
  const inspect = taskId => {
    const { challenge } = claim(taskId);
    send("task.release", { taskId });
    return challenge;
  };
  const raw = inspect(cook);
  const ordinaryPour = inspect(pour);
  for (const rank of [1,2,3]) {
    db.prepare("INSERT INTO action_perks VALUES(?,?,?) ON CONFLICT(character_id,perk) DO UPDATE SET ranks=excluded.ranks")
      .run(worker.characterId, safety.id, rank);
    assert.deepEqual(inspect(cook), { ...raw, assist: raw.assist + ` · ${rank*10}% chance to halve a miss` });
    assert.deepEqual(inspect(pour), ordinaryPour);
  }
  // Exercise both outcomes deterministically without rolling actual 10–30% odds.
  const miss = judgeStep(raw, [0], 2500, 0);
  const softened = judgeStep(raw, [0], 2500, 100);
  assert.equal(softened.softened, true);
  assert.equal(softened.modifier, Math.floor(miss.modifier / 2));
});

test("sensing checks are per pan, stable on polling, and do not gate hands-on readings",()=>{
  const base={kind:"sear",target:1500,tolerance:230,timeLimitMs:0};
  for (const [senseRank,threshold] of [[0,0],[1,45],[2,75],[3,100]]) {
    for (const senseRoll of [0,44,45,74,75,99]) {
      const challenge={...base,senseRank,senseRoll};
      for (let tick=0;tick<3;tick++) {
        assert.equal(panReading(challenge,0,12000+tick,false),senseRoll<threshold?"Ready to finish":"");
        assert.equal(panReading(challenge,0,12000+tick,true),"Ready to finish");
      }
    }
  }
});

test("rotation cannot change a sear score or rescue a badly timed finish",()=>{
  const ticket={kind:"sear",target:1500,tolerance:230,sequence:[],timeLimitMs:0};
  const grade=(rotation,duration=1500)=>judgeStep(ticket,[duration,rotation],2000,0);
  assert.equal(grade(90).modifier,8);
  for(const angle of [0,45,97,120])assert.deepEqual(grade(angle),grade(90));
  assert.equal(grade(90,1900).success,false);
  for(const bad of [-1,NaN,181,3.14])reject(400,()=>grade(bad));
});

test("an attended sear uses the server clock, validates the phase and normalizes a legacy button",t=>{
  const {ticket,claim,read,send,db}=crew(t);
  const taskId=ticket("cook-heat-control");
  const payload={taskId,phase:0};
  reject(409,()=>send("kitchen.start",payload));
  const {challenge}=claim(taskId);
  const forged={...payload,inputs:[challenge.target],panAt:0,panScale:1,elapsedMs:9999};
  reject(409,()=>send("task.action",forged));
  reject(409,()=>send("kitchen.start",{...payload,phase:1}));
  const {panScale}=send("kitchen.start",forged);
  assert.equal(panScale,8);
  t.mock.timers.tick(challenge.target);
  reject(409,()=>send("kitchen.leave",{...payload,phase:1}));
  reject(409,()=>send("kitchen.turn",{...payload,phase:1}));
  reject(400,()=>send("kitchen.turn",{...payload,action:"invented"}));
  const miss=send("kitchen.turn",forged);
  assert.equal(miss.success,false);
  assert.match(miss.outcome,/Too pale/);
  const next=read(taskId);
  assert.equal(next.phaseIndex,1);
  assert.equal(next.state,"claimed");
  const second={taskId,phase:1};
  send("kitchen.start",second);
  t.mock.timers.tick(next.challenge.target*panScale);
  const hit=send("kitchen.turn",{...second,action:next.phase.actions[1]});
  assert.equal(hit.success,true);
  const history=JSON.parse(db.prepare("SELECT history_json FROM service_tasks WHERE id=?").get(taskId).history_json);
  assert.equal(history[1].controlled,true);
  assert.equal(history[1].action,next.phase.actions[0]);
});

test("a busy cook and an idle grill both burn food, without stealing the current activity or duplicating misses",t=>{
  const {db,live,worker,shift,hire,ticket,claim,send,read}=crew(t);
  const other=hire("Parker","cook");
  const view=who=>live.view(live.snapshot(shift.id),who.characterId);
  const hot=[];
  for (let i=0;i<2;i++) {
    const taskId=ticket("cook-heat-control");
    claim(taskId);
    send("kitchen.start",{taskId,phase:0});
    send("kitchen.leave",{taskId,phase:0});
    hot.push(taskId);
  }
  const working=ticket("dishwasher-soil-treatment");
  claim(working);
  const attended=ticket("cook-heat-control");
  claim(attended,other);
  send("kitchen.start",{taskId:attended,phase:0},other);
  t.mock.timers.tick(25000);
  live.tick();
  live.tick();
  assert.equal(read(working).claimedByCharacterId,worker.characterId);
  assert.deepEqual(view(worker).panNotices.map(n=>n.taskId).sort(),hot.toSorted());
  assert.equal(view(other).panNotices.length,1);
  assert.equal(view(other).panNotice.taskId,attended);
  assert.equal(view(other).panNotice.outcome,"Burnt");
  for (const taskId of [...hot,attended]) {
    const reopened=read(taskId);
    assert.equal(reopened.state,"open");
    assert.equal(reopened.phaseIndex,1);
    assert.equal(reopened.scoreTotal,5);
    assert.equal(reopened.context.panAt,undefined);
    const history=JSON.parse(db.prepare("SELECT history_json FROM service_tasks WHERE id=?").get(taskId).history_json);
    assert.equal(history.length,1);
    assert.equal(history[0].visual.outcome,"Burnt");
    assert.equal(history[0].visual.success,false);
    reject(409,()=>send("kitchen.turn",{taskId,phase:0}));
  }
  t.mock.timers.tick(7000);
  assert.equal(view(worker).panNotice,undefined);
  assert.equal(view(other).panNotices,undefined);
});

test("a rival's deadline runs from claim even when the cook delays the start and walks away",t=>{
  const {db,live,shift,worker,ticket,claim,read,send}=crew(t);
  const taskId=ticket("cook-heat-control");
  db.prepare("UPDATE service_tasks SET context_json=? WHERE id=?")
    .run(JSON.stringify({orderCents:2500,rivalry:rival()}),taskId);
  const {challenge}=claim(taskId);
  assert.equal(challenge.timeLimitMs,3500);
  t.mock.timers.tick(1000);
  const step={taskId,phase:0};
  const {panScale}=send("kitchen.start",step);
  assert.ok(challenge.target*panScale<challenge.timeLimitMs);
  send("kitchen.leave",step);
  t.mock.timers.tick(2500);
  live.tick();
  assert.equal(read(taskId).phaseIndex,0);
  t.mock.timers.tick(1);
  // The command is checked even in between simulation ticks.
  reject(409,()=>send("kitchen.turn",{...step,inputs:[challenge.target]}));
  const failure=live.view(live.snapshot(shift.id),worker.characterId).panNotice;
  assert.match(failure.message,/Time expired/);
  assert.equal(failure.outcome,"Time expired");
  assert.equal(read(taskId).scoreTotal,5);
  assert.equal(read(taskId).phaseIndex,1);
  const next=claim(taskId).challenge;
  const nextStep={taskId,phase:1};
  const fresh=send("kitchen.start",nextStep);
  t.mock.timers.tick(Math.ceil(next.target*fresh.panScale));
  assert.ok(send("kitchen.turn",nextStep).success);
});
