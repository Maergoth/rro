import test from "node:test";
import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { signup } from "../dist/server/auth.js";
import { loadContent } from "../dist/server/content.js";
import { createDatabase, transaction } from "../dist/server/database.js";
import { LiveService } from "../dist/server/live-service.js";
import { jobReview } from "../dist/server/npc-jobs.js";
import { commuteBonus } from "../dist/server/commute-xp.js";

const HOUR=3600000;
const model="switchback-rally-hatch-00"; // +8% personal XP in the first hour.
function setup(t) {
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,0,7,15)});
  const reg=loadContent(),db=createDatabase(":memory:",reg),live=new LiveService(db,reg,1,1);
  t.after(()=>{live.stop();db.close();});
  const {account}=signup(db,reg,{username:"carhours",email:"bonus@example.invalid",displayName:"River",password:"Studio!234"});
  const id=account.characterId, venue=db.prepare("SELECT id,region_id FROM restaurants WHERE is_npc=1 LIMIT 1").get();
  db.prepare("INSERT INTO employments (id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES (?,?,?,?,?,?)")
    .run(randomUUID(),id,venue.id,venue.region_id,"server",Date.now());
  const shift=live.openShift(venue.id,null,1,4).id;
  const select=(sku=model)=>{
    db.prepare("UPDATE personal_vehicles SET selected=0 WHERE character_id=?").run(id);
    db.prepare("INSERT INTO personal_vehicles (character_id,sku,selected) VALUES (?,?,1)").run(id,sku);
  };
  const join=(roleId="server")=>live.join(account,shift,{kind:"employee",roleId,carXp:99});
  const pay=()=>db.prepare("SELECT xp,level,cash_cents AS cash,(SELECT SUM(xp) FROM role_progress WHERE character_id=c.id) AS roleXp FROM characters c WHERE id=?").get(id);
  function complete(){
    const key=live.createTask(shift,"server-contextual-greeting",null,null,{});
    const task=live.snapshot(shift).tasks.find(o=>o.id===key);
    assert.ok(task);
    const before=pay();
    let result;
    for (const phase of reg.activityById.get(task.activityId).phases) {
      const command={id:randomUUID(),type:"task.action",shiftId:shift,payload:{taskId:task.id,action:phase.actions[0],carBonus:99}};
      result=live.handleCommand(account,command);
      assert.deepEqual(live.handleCommand(account,command),result);
      if(!result.completed)assert.deepEqual(pay(),before);
    }
    assert.ok(result.completed);
    const after=pay(), base=after.roleXp-before.roleXp;
    assert.ok(base>0);
    assert.equal(after.xp-before.xp,base+(result.carBonus??0)+result.dutyBonus);
    return {base,bonus:result.carBonus??0,duty:result.dutyBonus};
  }
  return {db,live,id,account,shift,join,select,pay,complete};
}

test("car XP starts on the worker's first clock-in, carries fractions and expires at one real hour",t=>{
  const {db,id,join,select,pay,complete,shift}=setup(t);
  select();
  t.mock.timers.tick(HOUR+1000); // The NPC restaurant has been open longer than an hour.
  const receipt={percent:8,until:Date.now()+HOUR};
  const arrival=join();
  assert.deepEqual(arrival.carXp,receipt);
  assert.equal(arrival.snapshot.vitals.physical,100);
  db.prepare("UPDATE characters SET xp=995 WHERE id=?").run(id);
  const first=complete();
  assert.equal(first.duty,Math.floor(first.base/10));
  assert.equal(first.bonus,Math.floor(first.base*.08));
  assert.ok(pay().xp>=1000);
  assert.equal(pay().level,1,"personal XP and commute bonuses do not unlock skill points");
  t.mock.timers.tick(HOUR-1);
  select("vesper-wedge-supercar-00");
  // Qualify for a different job without restarting the worker's commute clock.
  assert.equal(jobReview(db,shift,id,randomUUID(),"server",200,90,Date.now()),true);
  assert.deepEqual(join("manager").carXp,receipt);
  const second=complete();
  assert.equal(second.duty,0,"a Manager covering a Server ticket keeps commute XP only");
  assert.equal(first.bonus+second.bonus,Math.floor((first.base+second.base)*8/100));
  const before=db.prepare("SELECT remainder FROM shift_commutes WHERE shift_id=? AND character_id=?").get(shift,id).remainder;
  assert.equal(before,((first.base+second.base)*8)%100);
  t.mock.timers.tick(1);
  assert.equal(join().carXp,null);
  assert.equal(complete().bonus,0);
});

test("biking costs 15 physical health once, with no XP bonus even after switching to a car mid-shift",t=>{
  const {join,select,complete}=setup(t);
  const arrival=join();
  assert.equal(arrival.carXp,null);
  assert.equal(arrival.snapshot.vitals.physical,85);
  assert.equal(arrival.snapshot.vitals.mental,100);
  assert.equal(join().snapshot.vitals.physical,85);
  select();
  const rejoin=join();
  assert.equal(rejoin.carXp,null);
  assert.equal(rejoin.snapshot.vitals.physical,85);
  assert.equal(complete().bonus,0);
});

test("commute accounting is private, rolls back with task settlement, and cannot award XP before clock-in",t=>{
  const {db,select,id,join,shift,live}=setup(t);
  select();
  join();
  assert.ok(!("carXp" in live.snapshot(shift)));
  const bonus=(earned,when=Date.now())=>commuteBonus(db,shift,id,earned,when);
  assert.equal(bonus(100,Date.now()-1),0);
  assert.throws(()=>transaction(db,()=>{assert.equal(bonus(12),0);throw Error("rollback");}),/rollback/);
  assert.equal(bonus(1),0);
  assert.equal(bonus(12),1);
  assert.equal(bonus(87),7);
});
