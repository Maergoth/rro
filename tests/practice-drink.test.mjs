import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import test from "node:test";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {getLayout} from "../dist/server/layout-service.js";
import {setMenu} from "../dist/server/menu.js";
import {practice} from "../dist/server/practice.js";
import {startDrink} from "../dist/server/drink-service.js";
import {visualChallenge} from "../dist/server/visual-tasks.js";
import {practicePour} from "./visual-inputs.mjs";

const reg=loadContent(),shiftId="practice",kind="pour",roleId="server";
function setup(t,house="rr-bellwether"){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  const db=createDatabase(":memory:",reg);
  t.after(()=>db.close());
  getLayout(db,reg,house,false);
  const id=signup(db,reg,{username:"Drinks",email:"drinks@example.invalid",displayName:"Drinks",password:randomUUID()}).account.characterId;
  db.prepare("UPDATE characters SET xp=5 WHERE id=?").run(id);
  db.prepare("UPDATE restaurants SET owner_character_id=?,is_npc=0 WHERE id=?").run(id,house);
  db.prepare("INSERT INTO service_shifts(id,restaurant_id,state,opened_at,closes_at) VALUES(?,?,'open',?,?)")
    .run(shiftId,house,Date.now(),Date.now()+3600000);
  db.prepare(`INSERT INTO shift_presences(service_shift_id,character_id,kind,role_id,joined_at,last_seen_at)
    VALUES(?,?,'employee','manager',?,?)`).run(shiftId,id,Date.now(),Date.now());
  const menu=(drinks,variations={})=>setMenu(db,house,id,{drinks,variations,mains:["house"],bulk:false});
  const run=body=>practice(db,reg,id,{shiftId,roleId,...body});
  const start=(drinkId,options={})=>run({kind,requestId:randomUUID(),...(drinkId?{drinkId,menuId:"house"}:{}),...options});
  const keep=(sample,inputs=practicePour(sample),options={})=>run({kind,example:sample.example,inputs,...options});
  const live=()=>({
    wallet:db.prepare("SELECT cash_cents,xp,skill_points FROM characters WHERE id=?").get(id),
    funds:db.prepare("SELECT treasury_cents FROM restaurants WHERE id=?").get(house),
    stock:db.prepare("SELECT * FROM bar_stock ORDER BY restaurant_id,item").all(),
    glasses:db.prepare("SELECT * FROM bar_glasses").all(),
    work:db.prepare("SELECT * FROM service_tasks").all(),
    parties:db.prepare("SELECT * FROM parties").all(),
    ledger:db.prepare("SELECT * FROM ledger_entries").all()
  });
  return {db,id,house,menu,run,start,keep,live};
}

test("the full fountain recipe is local until Keep and cannot skip, overlap or replay a tap",t=>{
  const {db,id,house,menu,run,start,keep,live}=setup(t);
  menu(["soda","sunset"],{soda:"ginger-spark"});
  const choices=run({}).menu.drinkChoices;
  assert.equal(choices.find(d=>d.id==="soda").steps,3);
  assert.equal(choices.find(d=>d.id==="sunset").label,"Pineapple sunrise");
  const before=live();
  const requestId=randomUUID(),first=start("soda",{requestId});
  assert.deepEqual(start("soda",{requestId}),first);
  assert.throws(()=>start("soda",{phase:1}),{status:400});
  assert.throws(()=>start("soda",{course:2}),{status:400});
  assert.throws(()=>start("berry"),{status:409});
  const answer=practicePour(first);
  const context=startDrink(db,reg,shiftId,house,"ginger-spark",id);
  for(const [phase_index,part] of answer.entries()){
    const liveStep=visualChallenge({id:first.example,phase_index,activity_id:"server-beverage-discovery",owner_role_id:roleId},context);
    assert.deepEqual(liveStep.sequence,part.inputs);
    assert.equal(first.challenge.tolerance,liveStep.tolerance);
    assert.equal(first.challenge.timeLimitMs,liveStep.timeLimitMs);
  }
  assert.throws(()=>keep(first,answer.slice(1)),/whole drink/);
  assert.throws(()=>keep(first,first.challenge.sequence),/whole drink/);
  assert.throws(()=>keep(first),/elapsed/);
  const short=structuredClone(answer);
  short[2].elapsedMs--;
  assert.throws(()=>keep(first,short),/duration/);
  t.mock.timers.tick(10000);
  const invalid=structuredClone(answer);
  invalid[2].inputs[0]=99;
  assert.throws(()=>keep(first,invalid),/rack/);
  assert.equal(db.prepare("SELECT result_json FROM practice_drills WHERE example=?").get(first.example).result_json,null);
  const wrong=structuredClone(answer);
  wrong[1].inputs[0]=(wrong[1].inputs[0]+1)%3;
  const fail=keep(first,wrong);
  assert.equal(fail.success,false);
  assert.equal(fail.matchPercent,67);
  assert.match(fail.outcome,/Pour 2 .*Wrong bottle/);
  assert.equal(fail.restedGranted,0);
  assert.deepEqual(keep(first),fail);
  const retry=start("soda");
  t.mock.timers.tick(10000);
  const passed=keep(retry);
  assert.equal(passed.matchPercent,100);
  assert.equal(passed.restedGranted,1000);
  assert.deepEqual(keep(retry),passed);
  assert.deepEqual(live(),before);
  const abandoned=start("soda");
  run({leave:true});
  assert.throws(()=>keep(abandoned),{status:409});
});

test("hot drink variations keep their own heat, pump, tamp or immersion controls across menu edits",t=>{
  const {menu,start,keep,run}=setup(t);
  for(const recipe of ["black-tea","mint-tea","coffee","espresso"]){
    menu(["berry"],{berry:recipe});
    const entry=run({}).menu.drinkChoices.find(d=>d.id==="berry");
    assert.equal(entry.station,"brewer");
    assert.equal(entry.steps,3);
    const sample=start(null,{roleId:"manager"});
    const {brew}=sample.challenge;
    const answer=practicePour(sample);
    assert.equal(sample.drink.more.length,0);
    assert.equal(answer[0].inputs.length,4);
    const bad=structuredClone(answer);
    if(brew.method==="tea"){
      bad[0].elapsedMs-=brew.steepMs;
      assert.throws(()=>keep(sample,bad,{roleId:"manager"}),/elapsed/);
      bad[0].inputs[2]=10;
    }else bad[0].inputs[2]=100;
    t.mock.timers.tick(6000);
    const grade=keep(sample,bad,{roleId:"manager"});
    assert.equal(grade.success,false);
    assert.ok(grade.matchPercent<100);
    assert.match(grade.outcome,/weak|overpacked/);
    const retry=start("berry");
    menu(["soda"]);
    t.mock.timers.tick(6000);
    assert.equal(keep(retry).matchPercent,100);
    assert.throws(()=>start("berry"),{status:409});
  }
});

test("the chosen bar recipe uses an isolated training well and follows equipment availability",t=>{
  const {db,house,menu,start,keep,run,live}=setup(t,"rr-harbor-light");
  menu(["soda","berry","lime","sunset"],{berry:"banana-shake"});
  const before=live();
  const choices=run({}).menu.drinkChoices;
  assert.equal(choices.find(d=>d.id==="berry").station,"well");
  assert.equal(choices.find(d=>d.id==="berry").steps,5);
  assert.equal(start().drink.slot,"soda");
  for(const slot of ["berry","lime","sunset"]){
    const sample=start(slot);
    assert.equal(sample.drink.well.id,slot==="berry"?"banana-shake":slot);
    assert.throws(()=>keep(sample,[{inputs:sample.challenge.sequence,elapsedMs:3000}]),/drink first/);
    const mix=practicePour(sample);
    if(mix.iceScoops)assert.throws(()=>keep(sample,{...mix,iceScoops:0}),/ice on the ticket/);
    if(mix.shakeStrokes)assert.throws(()=>keep(sample,{...mix,shakeStrokes:0}),/Finish shaking/);
    assert.throws(()=>keep(sample),/Finish the pour/);
    t.mock.timers.tick(18000);
    assert.equal(keep(sample).matchPercent,100);
  }
  assert.deepEqual(live(),before);
  db.prepare("UPDATE object_instances SET state='broken',wear=100 WHERE restaurant_id=? AND definition_id='bar-well'").run(house);
  assert.equal(start("lime").drink.more.length,1);
  assert.equal(run({}).menu.variations.sunset,"sunrise");
});
