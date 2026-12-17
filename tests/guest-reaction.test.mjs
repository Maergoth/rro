import test from "node:test";
import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import {signup} from "../dist/server/auth.js";
import {createDatabase} from "../dist/server/database.js";
import {loadContent} from "../dist/server/content.js";
import {foundRestaurant} from "../dist/server/layout-service.js";
import {setMenu} from "../dist/server/menu.js";
import {visualChallenge,judgeStep} from "../dist/server/visual-tasks.js";
import {newPreferences} from "../dist/server/table-conversation.js";
import {matchPercent} from "../dist/server/work-assessment.js";
import {ServiceAfterPrep} from "./serving.mjs";
import {visualAnswer,pourTime,greetingPicks} from "./visual-inputs.mjs";

const registry=loadContent();

function setup(t){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  const db=createDatabase(":memory:",registry),live=new ServiceAfterPrep(db,registry,10,5,false,true);
  t.after(()=>{live.stop();db.close()});
  const {account}=signup(db,registry,{username:"Waitstaff",email:"order@example.invalid",displayName:"Waitstaff",password:randomUUID()});
  const house=foundRestaurant(db,registry,account,{name:"First Impressions",regionId:"us-mid-atlantic",finance:true}).id;
  setMenu(db,house,account.characterId,{mains:["house"],drinks:["soda","berry"],bulk:false});
  const roll=t.mock.method(Math,"random",()=>.5);
  const shiftId=live.openShift(house,account).id;
  roll.mock.restore();
  live.join(account,shiftId,{kind:"employee",roleId:"server"});
  const partyId=live.createParty(shiftId,"npc",null,2);
  assert.ok(partyId);
  // Fix the drink speaker so that we can distinguish the two diners.
  db.prepare("UPDATE party_orders SET guest_voice=json_set(guest_voice,'$.positions.drink',1) WHERE party_id=?").run(partyId);
  const send=(type,payload)=>live.handleCommand(account,{id:randomUUID(),type,shiftId,payload});
  function play(id,change=input=>input){
    const task=live.snapshot(shiftId).tasks.find(r=>r.partyId===partyId && r.activityId===id);
    assert.ok(task,"missing "+id);
    if(!task.claimedByCharacterId)send("task.claim",{taskId:task.id,visual:true});
    const row=db.prepare("SELECT * FROM service_tasks WHERE id=?").get(task.id);
    const challenge=visualChallenge(row,JSON.parse(row.context_json));
    if(challenge.kind==="pour")t.mock.timers.tick(pourTime(challenge));
    const inputs=change(visualAnswer(challenge),challenge);
    return send("task.action",{taskId:task.id,phase:row.phase_index,inputs});
  }
  assert.equal(play("host-busser-arrival-dialogue").guestMistake,undefined);
  const mood=()=>db.prepare("SELECT satisfaction FROM parties WHERE id=?").get(partyId).satisfaction;
  return {partyId,play,mood};
}

test("guests react to two distinct lines in either order and mixed reactions cancel out",()=>{
  const patterns=new Set();
  for(let i=0;i<128;i++){
    const id="greeting-"+i,guestVoice=newPreferences(id,"T1",["fries"],false);
    const task={id,party_id:id,activity_id:"server-contextual-greeting",owner_role_id:"server",phase_index:0};
    const context={conversation:true,guestVoice,offeredDrinks:["soda"],drinkId:"soda"};
    const trial=visualChallenge(task,context),round=trial.conversation.greeting;
    assert.deepEqual(round,visualChallenge(task,context).conversation.greeting);
    assert.ok(!("intensities" in round));
    assert.equal(round.approaches[guestVoice.favorite].preference,2);
    assert.deepEqual(round.approaches.map(a=>a.preference).sort((a,b)=>a-b),[-2,-1,1,2]);
    patterns.add(round.approaches.map(a=>a.preference).join(","));
    const play=picks=>judgeStep(trial,picks,0,0);
    const best=greetingPicks(round),worst=greetingPicks(round,0);
    assert.deepEqual(play(best),play(trial.sequence));
    assert.ok(play(best).rapport>=65 && play(worst).rapport<=35);
    assert.equal(matchPercent(trial,best,play(best)),100);
    assert.equal(matchPercent(trial,worst,play(worst)),0);
    assert.deepEqual(play(best),play(best.toReversed()));
    for(const yes of best)for(const no of worst) {
      assert.equal(play([yes,no]).rapport,50);
      assert.equal(play([no,yes]).accuracy,50);
    }
    for(const invalid of [[best[0]],[best[0],best[0]],[...best,...worst],[0,0],[0,4],[1.5,3],["unknown",best[1]],null])
      assert.throws(()=>play(invalid),/two different lines/);
  }
  assert.equal(patterns.size,8);
});

test("reading the guest well boosts satisfaction before drinks",t=>{
  const {play,mood}=setup(t);
  const before=mood();
  const tone=play("server-contextual-greeting",(_,trial)=>greetingPicks(trial.conversation.greeting));
  assert.ok(tone.greetingSatisfaction>0);
  assert.equal(mood(),before+tone.greetingSatisfaction-1,"the first visit still costs one point");
  assert.equal(tone.outcome,"They light up.");
});

test("a sour greeting and wrong drink cut to the actual speakers",t=>{
  const {partyId,play,mood}=setup(t);
  const before=mood();
  const tone=play("server-contextual-greeting",(_,trial)=>greetingPicks(trial.conversation.greeting,0));
  assert.equal(tone.success,true,"an awkward welcome still finishes the greeting");
  assert.ok(tone.rapport<=35 && tone.greetingSatisfaction<0);
  assert.equal(mood(),before+tone.greetingSatisfaction-1,"the first visit still costs one point");
  assert.deepEqual(tone.guestMistake,{partyId,seat:1,kind:"greeting"});
  const drink=play("server-contextual-greeting",([choice,detail],trial)=>{
    assert.equal(trial.conversation.rapport,tone.rapport);
    assert.equal(trial.conversation.reaction,"They look away.");
    assert.equal(trial.conversation.speaker.seat,2);
    assert.equal(trial.conversation.choices.length,2);
    return [1-choice,detail,-1];
  });
  assert.deepEqual(drink.guestMistake,{partyId,seat:2,kind:"order"});
});

test("neutral tone, correct recall and successful pour do not trigger a cut, wrong seat does",t=>{
  const {partyId,play}=setup(t);
  const tone=play("server-contextual-greeting",(_,trial)=>greetingPicks(trial.conversation.greeting,50));
  assert.equal(tone.rapport,50);
  assert.equal(tone.greetingSatisfaction,0);
  assert.equal(tone.outcome,"They nod politely.");
  assert.equal(tone.guestMistake,undefined);
  assert.equal(play("server-contextual-greeting").guestMistake,undefined);
  // Soda takes one pour. The berry cooler needs all three layers before
  // a seat handoff exists.
  for(let layer=0; ;layer++){
    assert.ok(layer<3,"The drink should be ready after its last layer");
    const pour=play("server-beverage-discovery");
    assert.equal(pour.guestMistake,undefined);
    assert.equal(pour.success,true);
    if(pour.completed)break;
  }
  const wrong=play("server-delivery-seat-match",seats=>{
    assert.deepEqual(seats,[2]);
    return [1];
  });
  assert.deepEqual(wrong.servingCorrection.seats,[2]);
  assert.deepEqual(wrong.guestMistake,{partyId,seat:2,kind:"seat"});
});
