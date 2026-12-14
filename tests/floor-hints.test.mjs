import assert from "node:assert/strict";
import test from "node:test";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {forObserver} from "../dist/server/perception.js";

test("only the employee who learned a floor skill sees its floating label",t=>{
  const registry=loadContent(),db=createDatabase(":memory:",registry);
  t.after(()=>db.close());
  const worker=username=>signup(db,registry,{username,displayName:username,email:username+"@example.invalid",password:"Restaurant2026!"}).account.characterId;
  const a=worker("roomscan"),b=worker("intake");
  const state={serverTime:0,parties:[],tasks:[],cleanup:{dishes:3,trash:7},
    presences:[a,b].map(characterId=>({characterId,kind:"employee",roleId:"server"}))};
  const view=(id,s=state)=>forObserver(db,s,id);
  assert.equal(view(a).floorHints,undefined);
  assert.equal(view(b).cleanup.dishes,3);
  db.prepare("INSERT INTO skill_unlocks(character_id,role_id,skill_id,unlocked_at) VALUES(?,?,?,0)").run(b,"dishwasher","dishwasher-flow-1");
  assert.deepEqual(view(b).floorHints,{dishes:true,trash:false,faults:false,incidents:false});
  assert.equal(view(a,view(b)).floorHints,undefined);
  for(const perk of ["host-busser-support-1","dishwasher-chemistry-3","dishwasher-reliability-3"]){
    db.prepare("INSERT INTO action_perks VALUES(?,?,1)").run(a,perk);
  }
  assert.deepEqual(view(a).floorHints,{dishes:false,trash:true,faults:true,incidents:true});
  assert.equal(view(b).floorHints.incidents,false);
  assert.equal(state.floorHints,undefined);
  state.presences[0].kind="guest";
  assert.equal(view(a).floorHints,undefined);
});
