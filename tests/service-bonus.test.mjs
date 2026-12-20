import assert from "node:assert/strict";
import test from "node:test";
import {mkdtempSync,rmSync} from "node:fs";
import {join} from "node:path";
import {tmpdir} from "node:os";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase,transaction} from "../dist/server/database.js";
import {dailyShares,trading,settleDaily,bonusHistory} from "../dist/server/service-bonus.js";
import {diningBuff,diningXp,rewardVisit} from "../dist/server/dining-xp.js";
import {midnight,worldDate} from "../dist/server/calendar.js";

const reg=loadContent(), H=3600000;
const account=db=>signup(db,reg,{username:"bonus_test",email:"river@example.invalid",displayName:"River",password:"Training123!"}).account.characterId;
const hours=(a,b,slots=10,npcStaff=true)=>({shift:"day",from:a*H,to:b*H,slots,npcStaff});
const work=(a,b)=>({...hours(a,b),worker:"staff"});

test("only actual open time counts, one worker and nine NPCs for two hours",()=>{
  for(const [n,base] of [[0,0],[.5,5000],[6,60000],[10,100000],[14,100000]]){
    const open=[hours(0,n),hours(n/2,n)];
    const {shares,totalMs,pool}=dailyShares(open,[work(0,2),work(1,2)]);
    assert.equal(pool,base);
    assert.equal(totalMs,10*H*Math.min(n,2));
    assert.equal(shares[0]?.cents??0,base/10);
    assert.equal(dailyShares(open,[]).shares.length,0);
  }
  assert.equal(dailyShares([hours(0,4,2),hours(5,7,2)],[work(0,6)],2,2).shares[0].cents,22500);
  assert.equal(dailyShares([hours(0,10,1)],[work(9.99,10)]).shares[0].cents,100);
  const group=dailyShares([hours(0,14,1)],Array.from({length:17},(_,i)=>({...work(i/2,12),worker:String(i)})));
  assert.ok(group.shares.reduce((s,w)=>s+w.cents,0)<=100000);
});

test("vacancies, covered handoffs and distinct employees use only their overlap with open doors",()=>{
  for(const slots of [1,10,20]){
    assert.equal(dailyShares([hours(0,6,slots,false)],[work(0,6)]).shares[0].cents,60000);
    assert.equal(dailyShares([hours(0,6,slots,true)],[work(0,6)]).shares[0].cents,60000/slots);
  }
  const open=[hours(0,2,10,false),hours(3,4,10,true)];
  const relief={...work(1,4),worker:"other"};
  const {pool,totalMs,shares}=dailyShares(open,[work(-1,5),work(2,5),relief,relief]);
  assert.equal(pool,30000);
  assert.equal(totalMs,13*H); // 1 solo + 2 together + 2 backed by 8 NPCs
  assert.deepEqual(shares,[{worker:"staff",ms:3*H,cents:6923},{worker:"other",ms:2*H,cents:4615}]);
  assert.deepEqual(dailyShares(open,[work(2,3)]).shares,[]);
  assert.equal(dailyShares([hours(0,6,10,false)],[work(5.5,6)]).shares[0].cents,5000);
});

test("a paid shift spanning midnight settles once per day across rollback, restart and repetition",t=>{
  const dir=mkdtempSync(join(tmpdir(),"rro-bonus-")),file=join(dir,"test.sqlite");
  let db=createDatabase(file,reg);
  t.after(()=>{db.close();rmSync(dir,{recursive:true,force:true})});
  const id=account(db),day=worldDate().ordinal,time=midnight(day+1);
  const house=db.prepare("SELECT id FROM restaurants LIMIT 1").get().id;
  db.prepare("INSERT INTO service_shifts(id,restaurant_id,state,opened_at,closes_at) VALUES('day',?,'open',?,?)").run(house,time-H,time+H);
  trading(db,"day",true,time-H);
  trading(db,"day",false,time-H/2);
  trading(db,"day",true,time-H/4);
  db.prepare("INSERT INTO staff_intervals VALUES ('day',?,?,?)").run(id,time-2*H,time+2*H);
  for(const at of [time-10,time+10])db.prepare(`INSERT INTO service_tasks(id,service_shift_id,activity_id,owner_role_id,lane,priority,state,created_at,due_at,updated_at,completed_at)
    VALUES(?,'day','server-split-payment','server','room',1,'completed',?,?,?,?)`).run("bill"+at,at,at,at,at);
  const cash=()=>db.prepare("SELECT cash_cents FROM characters WHERE id=?").get(id).cash_cents;
  const before=cash();
  assert.throws(()=>transaction(db,()=>{settleDaily(db,time);throw Error("cancel")}),/cancel/);
  assert.equal(cash(),before);
  settleDaily(db,time);
  assert.equal(cash(),before+7500);
  db.close();
  db=createDatabase(file,reg);
  for(const at of [time,midnight(day+2),midnight(day+2)])settleDaily(db,at);
  assert.deepEqual(bonusHistory(db,id).map(r=>r.gross),[10000,7500]);
  assert.equal(cash(),before+17500);
});

test("dining XP excludes refunds, repeat receipts and your own restaurant, tracks fractions and expires",t=>{
  const db=createDatabase(":memory:",reg);
  t.after(()=>db.close());
  const character=account(db),house=db.prepare("SELECT id FROM restaurants LIMIT 1").get().id;
  const visit=(partyId,priceCents,at,refunded=false)=>rewardVisit(db,{character,house,partyId,lines:[{course:"main",priceCents,delivered:true,refunded}]},at);
  for(const [party,amount] of [["a",4000],["b",4000],["c",3000],["d",3000],["e",2500]])
    db.prepare("INSERT INTO ledger_entries VALUES(?,?,?,'meal-order',?,'party',?,0)").run(party,house,character,-amount,party);
  visit("missing",4000,0);
  visit("e",3000,0);
  visit("a",4000,0,true);
  assert.equal(diningBuff(db,character,1),null);
  visit("b",4000,10);
  visit("b",4000,1000);
  visit("c",3000,1000);
  assert.deepEqual(diningBuff(db,character,1000),{percent:15,until:H+10});
  assert.equal(diningXp(db,character,5,H)+diningXp(db,character,15,H),3);
  assert.equal(diningXp(db,character,100,H+10),0);
  visit("c",3000,H+11);
  assert.equal(diningBuff(db,character,H+11),null);
  visit("e",2500,H+12);
  visit("b",4000,H+13);
  assert.deepEqual(diningBuff(db,character,H+14),{percent:10,until:H*2+12});
  db.prepare("UPDATE restaurants SET owner_character_id=? WHERE id=?").run(character,house);
  visit("d",3000,H*2+13);
  assert.equal(diningBuff(db,character,H*2+14),null);
});
