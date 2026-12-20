import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import test from "node:test";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase,transaction} from "../dist/server/database.js";
import {dutyBonus} from "../dist/server/duty-xp.js";
import {LiveService} from "../dist/server/live-service.js";
import {jobReview} from "../dist/server/npc-jobs.js";
import {orderProteins} from "../dist/server/protein-stock.js";
import {batchChallenge} from "../dist/server/visual-tasks.js";
import {visualAnswer} from "./visual-inputs.mjs";

const reg=loadContent();
function crew(t,owned=false){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  const db=createDatabase(":memory:",reg),live=new LiveService(db,reg,1,1);
  t.after(()=>{live.stop();db.close();});
  const venue=db.prepare("SELECT id,region_id FROM restaurants WHERE is_npc=1 AND build_width>0 ORDER BY id LIMIT 1").get();
  function hire(name){
    const {account}=signup(db,reg,{username:name,displayName:name,email:name+"@test.invalid",password:randomUUID()});
    db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
      .run(randomUUID(),account.characterId,venue.id,venue.region_id,"server",Date.now());
    return account;
  }
  const cook=hire("JoCook"),server=hire("PatServer");
  if(owned)db.prepare("UPDATE restaurants SET owner_character_id=?,is_npc=0,treasury_cents=100000 WHERE id=?")
    .run(server.characterId,venue.id);
  const open=()=>live.openShift(venue.id,owned?server:null).id;
  const shiftId=open();
  if(!owned){
    live.join(cook,shiftId,{kind:"employee",roleId:"server"});
    assert.equal(jobReview(db,shiftId,cook.characterId,randomUUID(),"server",200,90,Date.now()),true);
  }
  live.join(cook,shiftId,{kind:"employee",roleId:"cook"});
  live.join(server,shiftId,{kind:"employee",roleId:"server"});
  const carry=who=>db.prepare("SELECT tenths FROM duty_xp WHERE character_id=?").get(who.characterId)?.tenths??0;
  return {db,live,cook,server,venue,open,shiftId,carry,hire};
}

test("duty uses the clocked job, carries fractions across jobs and shifts and rolls back with a ticket",t=>{
  const {db,live,cook,server,hire,open,shiftId,carry}=crew(t);
  const guest=hire("VisitingSam");
  live.join(guest,shiftId,{kind:"guest",partySize:1});
  const bonus=(who,job,xp,shift=shiftId)=>dutyBonus(db,shift,who.characterId,job,xp);
  assert.equal(bonus(guest,"server",20),0);
  assert.equal(bonus(cook,"server",15),0,"the hiring role does not override the clock-in choice");
  for(const amount of [0,-1,2.5,NaN])assert.equal(bonus(cook,"cook",amount),0);
  assert.equal(bonus(cook,"cook",18),1);
  assert.equal(carry(cook),8);
  assert.equal(bonus(server,"server",12),1);
  assert.equal(carry(server),2);
  assert.throws(()=>transaction(db,()=>{assert.equal(bonus(cook,"cook",14),2);throw Error("undo");}),/undo/);
  assert.equal(carry(cook),8);
  live.leave(cook,shiftId);
  assert.equal(bonus(cook,"cook",12),0);
  live.closeShift(shiftId);
  const next=open();
  live.join(cook,next,{kind:"employee",roleId:"server"});
  assert.equal(bonus(cook,"cook",22,next),0);
  assert.equal(bonus(cook,"server",12,next),2);
  assert.equal(carry(cook),0);
  assert.equal(carry(server),2);
});

test("real batches award personal XP for quality plus Cook duty, once per run, without multiplying skill XP",t=>{
  const {db,live,cook,server,venue,shiftId,carry}=crew(t,true);
  orderProteins(db,venue.id,server.characterId,{requestId:randomUUID(),items:[
    {protein:"steak",whole:3},{ingredient:"tomato",whole:2},
  ]});
  assert.equal(live.snapshot(shiftId).shift.serviceMode,"prep");
  const tally=who=>db.prepare(`SELECT xp,level,
    (SELECT COALESCE(SUM(xp),0) FROM role_progress WHERE character_id=c.id) AS role,
    (SELECT COALESCE(SUM(xp),0) FROM action_progress WHERE character_id=c.id) AS skill
    FROM characters c WHERE c.id=?`).get(who.characterId);
  function batch(who,fields){
    const before=tally(who);
    const command={id:randomUUID(),shiftId,type:fields.ingredient?"kitchen.prep":"kitchen.portion",
      payload:{...fields,roleId:"cook",personalXp:100,dutyBonus:100,runId:randomUUID()}};
    const result=live.handleCommand(who,command);
    assert.deepEqual(live.handleCommand(who,command),result);
    assert.deepEqual(live.handleCommand(who,{...command,id:randomUUID()}),result);
    const after=tally(who);
    assert.equal(after.xp-before.xp,result.personalXp);
    assert.equal(after.skill-before.skill,10);
    assert.equal(after.role,before.role);
    return result;
  }
  db.prepare("UPDATE characters SET xp=989 WHERE id=?").run(cook.characterId);
  db.prepare("INSERT INTO action_progress(character_id,node,xp) VALUES(?,'cook/mise',80)").run(cook.characterId);
  const steak={protein:"steak",inputs:[200,400,600,800].map(x=>[x,x,x])};
  const tomato={ingredient:"tomato",inputs:visualAnswer(batchChallenge(shiftId,"Tomato"))};
  for(const fields of [steak,tomato]){
    const match=batch(cook,fields),cover=batch(server,fields);
    assert.deepEqual([match.personalXp,match.dutyBonus],[11,1]);
    assert.deepEqual([cover.personalXp,cover.dutyBonus],[10,0]);
    assert.equal(tally(cook).skill,fields===steak?90:100);
    assert.equal(tally(cook).level,1,"the earned prep point is still unspent");
    assert.equal(tally(server).level,1);
  }
  const rough=batch(cook,{...steak,inputs:[176,400,600,800].map(x=>[x,x,x])});
  const base=Math.round(rough.quality/10);
  assert.ok(base>0 && base<10);
  assert.equal(rough.personalXp,base);
  assert.equal(rough.dutyBonus,0);
  assert.equal(carry(cook),base);
  assert.equal(carry(server),0);
  live.declareTraining(server,{shiftId});
  assert.equal(dutyBonus(db,shiftId,cook.characterId,"cook",20),0);
  assert.equal(carry(cook),base);
});
