import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import {unlinkSync} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";
import test from "node:test";
import {signup} from "../dist/server/auth.js";
import {careerStatus,startOver} from "../dist/server/career.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase,transaction} from "../dist/server/database.js";
import {LiveService} from "../dist/server/live-service.js";
import {restedClaimed,restedXp,rewardTraining,useRestedXp} from "../dist/server/rested-xp.js";
import {train} from "../dist/server/training.js";
import {visualAnswer} from "./visual-inputs.mjs";

const reg=loadContent();
function setup(t){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  const db=createDatabase(":memory:",reg), live=new LiveService(db,reg,1,1);
  t.after(()=>{live.stop();db.close();});
  const venue=db.prepare("SELECT id,region_id FROM restaurants WHERE is_npc=1 AND build_width>0 LIMIT 1").get();
  const open=()=>live.openShift(venue.id,null).id;
  const shift=open();
  function hire(name,role="server"){
    const {account}=signup(db,reg,{username:name,displayName:name,email:name+"@example.invalid",password:randomUUID()});
    db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
      .run(randomUUID(),account.characterId,venue.id,venue.region_id,role,Date.now());
    train(db,reg,account.characterId,{starter:true,points:1,skills:["server-timing-1"],strengths:Array(5).fill("luck")});
    return account;
  }
  const account=hire("Rowan"), id=account.characterId;
  const clockIn=(shiftId=shift)=>live.join(account,shiftId,{kind:"employee",roleId:"server"});
  function exercise(shiftId=shift){
    const request={shiftId,roleId:"server",kind:"order",requestId:randomUUID()};
    const sample=live.practice(account,request);
    const grade=live.practice(account,{...request,example:sample.example,inputs:visualAnswer(sample.challenge),
      tableNumber:Number(sample.challenge.conversation.table.slice(1))});
    live.practice(account,{shiftId,leave:true});
    return grade;
  }
  const balance=()=>db.prepare(`SELECT xp,level,skill_points,(SELECT SUM(xp) FROM role_progress WHERE character_id=?) AS role,
    (SELECT COALESCE(SUM(xp),0) FROM action_progress WHERE character_id=?) AS skill FROM characters WHERE id=?`).get(id,id,id);
  function work(){
    const taskId=live.createTask(shift,"server-contextual-greeting",null,null,{});
    const before=balance();
    let final;
    for(const phase of reg.activityById.get("server-contextual-greeting").phases){
      const command={id:randomUUID(),shiftId:shift,type:"task.action",payload:{taskId,action:phase.actions[0]}};
      final=live.handleCommand(account,command);
      assert.deepEqual(live.handleCommand(account,command),final);
      if(!final.completed)assert.deepEqual(balance(),before);
    }
    assert.equal(final.completed,true);
    const after=balance();
    assert.equal(after.skill-before.skill,10);
    assert.equal(final.personalXp,after.xp-before.xp);
    return {base:after.role-before.role,personal:final.personalXp,car:final.carBonus??0,duty:final.dutyBonus};
  }
  return {db,live,shift,id,account,open,hire,clockIn,exercise,balance,work};
}

test("rested, duty and commute each apply to base XP without multiplying each other",t=>{
  const {db,id,clockIn,exercise,work,balance}=setup(t);
  db.prepare("INSERT INTO personal_vehicles(character_id,sku,selected) VALUES(?,'switchback-rally-hatch-00',1)").run(id);
  assert.equal(clockIn().carXp.percent,8);
  const before=balance();
  assert.equal(exercise().restedGranted,1000);
  assert.deepEqual(balance(),before);
  let remaining=1000,earned=0,commute=0;
  for(let i=0;i<130 && remaining>0;i++){
    const {base,personal,car,duty}=work();
    assert.ok(base>=8 && base<=25);
    const extra=Math.min(base,remaining);
    assert.equal(duty,Math.floor((earned+base)/10)-Math.floor(earned/10));
    assert.equal(personal,base+extra+car+duty);
    remaining-=extra;
    earned+=base;
    commute+=car;
    assert.equal(restedXp(db,id),remaining);
    if(i===0)assert.equal(exercise().restedGranted,0);
  }
  assert.equal(remaining,0);
  assert.equal(commute,Math.floor(earned*8/100));
  assert.equal(balance().xp,before.xp+earned+1000+commute+Math.floor(earned/10));
  assert.ok(balance().skill>=100);
  assert.equal(balance().level,before.level,"XP and unspent points do not add learned ranks");
  assert.equal(balance().skill_points-before.skill_points,Math.floor(balance().xp/1000)-Math.floor(before.xp/1000));
  const after=work();
  assert.equal(after.personal,after.base+after.car+after.duty);
  assert.equal(exercise().restedGranted,0);
});

test("remaining XP and claim state stay private, survive a reconnect, refill later and reset on a fresh career",t=>{
  const {db,live,id,account,shift,hire,clockIn,exercise,open,work}=setup(t);
  clockIn();
  const other=hire("Mira","cook");
  live.join(other,shift,{kind:"employee",roleId:"cook"});
  exercise();
  const {base,personal,duty}=work();
  assert.equal(duty,Math.floor(base/10));
  assert.equal(personal,base*2+duty);
  const shared=live.snapshot(shift);
  const mine=live.view(shared,id),theirs=live.view(shared,other.characterId);
  assert.equal(mine.restedXp,1000-base);
  assert.equal(mine.restedClaimed,true);
  assert.equal(theirs.restedXp,0);
  assert.equal(theirs.restedClaimed,false);
  assert.ok(!("restedXp" in shared) && !("restedClaimed" in shared));
  assert.ok(!("restedXp" in live.view(shared,"visitor")));
  live.leave(account,shift,false);
  assert.equal(clockIn().snapshot.restedXp,1000-base);
  assert.equal(exercise().restedGranted,0);
  live.leave(other,shift);
  live.leave(account,shift);
  db.prepare("UPDATE service_shifts SET state='closed',closed_at=? WHERE id=?").run(Date.now(),shift);
  const next=open();
  assert.notEqual(next,shift);
  assert.equal(clockIn(next).snapshot.restedXp,1000-base);
  assert.equal(exercise(next).restedGranted,base);
  assert.equal(restedXp(db,id),1000);
  assert.ok(db.prepare("SELECT 1 FROM duty_xp WHERE character_id=?").get(id));
  live.leave(account,next);
  startOver(db,reg,id,{confirm:"START OVER",generation:careerStatus(db,id).generation});
  assert.equal(restedXp(db,id),0);
  assert.equal(db.prepare("SELECT 1 FROM duty_xp WHERE character_id=?").get(id),undefined);
  assert.equal(restedClaimed(db,id,shift),false);
  assert.equal(restedClaimed(db,id,next),false);
});

test("a full pool also uses the shift refill and a rolled-back ticket spends nothing",t=>{
  const {db,id,clockIn,exercise}=setup(t);
  clockIn();
  db.prepare("INSERT INTO rested_xp VALUES(?,1000)").run(id);
  const fill=exercise();
  assert.equal(fill.restedGranted,0);
  assert.equal(fill.restedClaimed,true);
  assert.throws(()=>transaction(db,()=>{useRestedXp(db,id,17);throw Error("rollback");}),/rollback/);
  assert.equal(restedXp(db,id),1000);
  assert.equal(useRestedXp(db,id,999),999);
  assert.equal(exercise().restedGranted,0);
  assert.equal(useRestedXp(db,id,20),1);
  assert.equal(useRestedXp(db,id,20),0);
});

test("upgrading an old 100 XP bank preserves balances and claims but allows future 1,000 XP fills",t=>{
  const file=join(tmpdir(),"rro-rest-"+randomUUID()+".sqlite");
  let db=createDatabase(file,reg);
  t.after(()=>{if(db.isOpen)db.close();unlinkSync(file);});
  const id=signup(db,reg,{username:"Milo",displayName:"Milo",email:"milo@example.invalid",password:randomUUID()}).account.characterId;
  const house=db.prepare("SELECT id FROM restaurants LIMIT 1").get().id;
  for(const shift of ["old","next"])db.prepare(`INSERT INTO service_shifts(id,restaurant_id,state,opened_at,closes_at)
    VALUES(?,?,'closed',1,2)`).run(shift,house);
  db.exec(`DROP TABLE rested_xp;
    CREATE TABLE rested_xp(character_id TEXT PRIMARY KEY REFERENCES characters(id) ON DELETE CASCADE,
      remaining INTEGER NOT NULL CHECK(remaining BETWEEN 0 AND 100));`);
  db.prepare("INSERT INTO rested_xp VALUES(?,63)").run(id);
  db.prepare("INSERT INTO training_rewards VALUES(?,'old')").run(id);
  db.close();
  db=createDatabase(file,reg);
  assert.equal(restedXp(db,id),63);
  assert.equal(rewardTraining(db,id,"old"),0);
  assert.equal(rewardTraining(db,id,"next"),937);
  assert.equal(restedXp(db,id),1000);
  assert.throws(()=>db.prepare("UPDATE rested_xp SET remaining=1001 WHERE character_id=?").run(id),/CHECK/);
  db.close();
  db=createDatabase(file,reg);
  assert.equal(restedXp(db,id),1000);
  assert.equal(restedClaimed(db,id,"next"),true);
});
