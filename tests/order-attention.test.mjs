import assert from "node:assert/strict";
import test from "node:test";
import {applyPreferences,eyeContactBonus,newPreferences} from "../dist/server/table-conversation.js";
import {visualChallenge,judgeStep,phaseCount} from "../dist/server/visual-tasks.js";
import {orderLine} from "../dist/server/pos-history.js";
import {nextOrderStep} from "../dist/server/reorders.js";

function request(){
  const task={owner_role_id:"server",activity_id:"server-seat-order",party_id:"visiting",id:"guest",phase_index:0};
  const guest=newPreferences(task.party_id,"T5",["salad","fries"],false,1);
  guest.side="salad";
  guest.npcChoice={course:"main",slot:"house",id:"house",temperature:"medium",temperatureLabel:"Medium",
    modifiers:["no-tomato"],modifierLabels:["No tomato"],sideSlot:"salad",side:"salad",
    sideModifiers:["side-ranch"],sideModifierLabels:["Ranch on the side"],modifierCents:50};
  const ctx={menuId:"house",quantity:1,offeredMains:["house","special"],offeredDrinks:["soda"]};
  applyPreferences(ctx,task.activity_id,JSON.stringify(guest),task.party_id,true);
  return {task,ctx,challenge:visualChallenge(task,ctx)};
}

test("one guest can ask for changes to both the entrée and its included side in one sentence",()=>{
  const {task,ctx,challenge}=request();
  const speech=challenge.conversation;
  assert.equal(phaseCount(task,ctx),1);
  assert.match(speech.line,/medium, no tomato.*side salad, ranch on the side/i);
  const entree=speech.menu.find(row=>row.id==="house");
  const salad=speech.menu.find(row=>row.id==="salad");
  const main=["house",entree.modifiers.indexOf("Medium, No tomato"),-1];
  const grade=change=>judgeStep(challenge,[...main,"salad",change],speech.readMs,0);
  assert.equal(grade(salad.modifiers.indexOf("Ranch on the side")).success,true);
  assert.equal(grade(0).success,false);
  assert.throws(()=>judgeStep(challenge,main,speech.readMs,0),/side/);
  const receipt=orderLine(challenge,ctx);
  assert.equal(receipt.modifier,"Medium, No tomato · Side salad · Ranch on the side");
  assert.equal(receipt.quantity,1);
  assert.equal(receipt.totalCents,50);
});

test("only time on the original spoken request counts and the bonus cannot exceed ten percent",()=>{
  const {conversation:line}=request().challenge;
  const duration=line.readMs;
  assert.equal(eyeContactBonus(line,duration,Math.round(duration/2)),5);
  assert.equal(eyeContactBonus(line,2*duration,2*duration),10);
  for(const invalid of [null,undefined,-1,0,"500",NaN,Infinity,2.4])
    assert.equal(eyeContactBonus(line,invalid,duration),0);
  for(const extra of [{part:"tone"},{line:""},{seen:true}])
    assert.equal(eyeContactBonus({...line,...extra},duration,duration),0);
});

test("extra courses keep the guest's frozen menu from call through delivery",()=>{
  const board={variations:{house:"salmon"},prices:{house:950}};
  let step={menuId:"house",quantity:1,unitCents:950,board};
  for(const stage of ["prep","cook","inspect","deliver"]){
    step=nextOrderStep(step,stage);
    assert.deepEqual(step.board,board);
    assert.equal(step.unitCents,950);
  }
});
