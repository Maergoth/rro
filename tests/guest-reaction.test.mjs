import test from "node:test";
import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import {signup} from "../dist/server/auth.js";
import {createDatabase} from "../dist/server/database.js";
import {loadContent} from "../dist/server/content.js";
import {foundRestaurant} from "../dist/server/layout-service.js";
import {setMenu} from "../dist/server/menu.js";
import {visualChallenge} from "../dist/server/visual-tasks.js";
import {ServiceAfterPrep} from "./serving.mjs";
import {visualAnswer} from "./visual-inputs.mjs";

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
    if(challenge.kind==="pour")t.mock.timers.tick(challenge.target);
    const inputs=change(visualAnswer(challenge),challenge);
    return send("task.action",{taskId:task.id,phase:row.phase_index,inputs});
  }
  assert.equal(play("host-busser-arrival-dialogue").guestMistake,undefined);
  return {partyId,play};
}

test("a sour greeting and wrong drink cut to the actual speakers",t=>{
  const {partyId,play}=setup(t);
  const tone=play("server-contextual-greeting",([choice])=>[(choice+2)%4,-1,-1]);
  assert.deepEqual(tone.guestMistake,{partyId,seat:1,kind:"greeting"});
  const drink=play("server-contextual-greeting",([choice],trial)=>{
    assert.equal(trial.conversation.speaker.seat,2);
    assert.equal(trial.conversation.choices.length,2);
    return [1-choice,-1,-1];
  });
  assert.deepEqual(drink.guestMistake,{partyId,seat:2,kind:"order"});
});

test("neutral tone, correct recall and successful pour do not trigger a cut, wrong seat does",t=>{
  const {partyId,play}=setup(t);
  const tone=play("server-contextual-greeting",([choice])=>[(choice+1)%4,-1,-1]);
  assert.equal(tone.outcome,"They nod politely.");
  assert.equal(tone.guestMistake,undefined);
  assert.equal(play("server-contextual-greeting").guestMistake,undefined);
  assert.equal(play("server-beverage-discovery").guestMistake,undefined);
  const wrong=play("server-delivery-seat-match",seats=>{
    assert.deepEqual(seats,[2]);
    return [1];
  });
  assert.deepEqual(wrong.servingCorrection.seats,[2]);
  assert.deepEqual(wrong.guestMistake,{partyId,seat:2,kind:"seat"});
});
