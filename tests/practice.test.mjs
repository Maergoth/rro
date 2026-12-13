import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { once } from "node:events";
import test from "node:test";
import { signup } from "../dist/server/auth.js";
import { loadContent } from "../dist/server/content.js";
import { createDatabase } from "../dist/server/database.js";
import { createHttpServer } from "../dist/server/http-server.js";
import { LiveService } from "../dist/server/live-service.js";
import { practice } from "../dist/server/practice.js";
import { train } from "../dist/server/training.js";

const reg=loadContent();
function setup(t) {
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  const db=createDatabase(":memory:",reg);
  const live=new LiveService(db,reg,1,1);
  t.after(()=>{live.stop();db.close();});
  const house=db.prepare("SELECT id,region_id FROM restaurants WHERE is_npc=1 AND build_width>0 LIMIT 1").get();
  const shiftId=live.openShift(house.id,null).id;
  const hire=(name)=>{
    const auth=signup(db,reg,{username:name,email:name+"@example.invalid",displayName:name,password:"Restaurant2026!"});
    const id=auth.account.characterId;
    db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
      .run(randomUUID(),id,house.id,house.region_id,"server",Date.now());
    train(db,reg,id,{starter:true,points:1,skills:["server-timing-1"],strengths:Array(5).fill("luck")});
    return auth;
  };
  const auth=hire("Avery"),id=auth.account.characterId;
  const run=body=>practice(db,reg,id,{shiftId,...body});
  const funds=()=>db.prepare("SELECT treasury_cents FROM restaurants WHERE id=?").get(house.id).treasury_cents;
  const personal=()=>db.prepare("SELECT cash_cents,xp,skill_points FROM characters WHERE id=?").get(id);
  const charges=()=>db.prepare("SELECT * FROM ledger_entries WHERE restaurant_id=? AND category='training'").all(house.id);
  const join=()=>live.join(auth.account,shiftId,{kind:"employee",roleId:"server"});
  return {db,live,house:house.id,shiftId,auth,id,run,join,hire,funds,personal,charges};
}

test("staff can preview all drill costs for free, then the restaurant pays once per intentional start",t=>{
  const {run,join,funds,personal,charges,house,id}=setup(t);
  join();
  const wallet=personal(),cash=funds();
  const list=run({});
  assert.equal(list.restaurantId,house);
  assert.ok(list.menu.mains.length && list.menu.drinks.length);
  for(const role of reg.content.roles.filter(r=>r.kind==="base")){
    const {kinds}=run({roleId:role.id});
    assert.ok(kinds.length>0);
    for(const kind of kinds)assert.ok(Number.isInteger(list.costs[kind]) && list.costs[kind]>0);
  }
  assert.equal(funds(),cash);
  assert.equal(charges().length,0);
  const request={roleId:"cook",kind:"sear",requestId:randomUUID(),costCents:0};
  const start=run(request);
  assert.equal(start.costCents,list.costs.sear);
  assert.equal(start.costCents,start.laborCents+start.suppliesCents);
  assert.ok(start.laborCents>0 && start.suppliesCents>0);
  assert.equal(funds(),cash-start.costCents);
  const check={...request,example:start.example,started:start.started-5000,inputs:[start.challenge.target]};
  assert.throws(()=>run(check),{status:400}); // A forged start time cannot make a hold valid.
  t.mock.timers.tick(2500);
  assert.deepEqual(run(request),start);
  assert.throws(()=>run({...request,kind:"prep"}),{status:409});
  const judged=run(check);
  assert.equal(judged.success,true);
  assert.deepEqual(run(check),judged);
  assert.deepEqual(run(request),start);
  assert.deepEqual(personal(),wallet);
  assert.equal(funds(),cash-start.costCents);
  const ledger=charges();
  assert.equal(ledger.length,1);
  assert.equal(ledger[0].amount_cents,-start.costCents);
  assert.equal(ledger[0].reference_id,start.example);
  assert.equal(ledger[0].character_id,id);
  const another=run({...request,requestId:randomUUID()});
  assert.notEqual(another.example,start.example);
  assert.equal(funds(),cash-2*start.costCents);
});

test("off-duty, visiting, closing and expired shifts cannot start or submit drills",t=>{
  const {db,live,shiftId,auth,run,join,hire,charges}=setup(t);
  const request={kind:"scrub",roleId:"dishwasher",requestId:randomUUID()};
  assert.throws(()=>run({}),{status:403});
  assert.throws(()=>run(request),{status:403});
  live.join(auth.account,shiftId,{kind:"guest"});
  assert.throws(()=>run(request),{status:403});
  join();
  const other=hire("Rowan").account;
  live.join(other,shiftId,{kind:"employee",roleId:"cook"});
  const sample=run(request);
  const submit={shiftId,roleId:request.roleId,kind:request.kind,example:sample.example,inputs:sample.challenge.sequence};
  assert.throws(()=>practice(db,reg,other.characterId,submit),{status:404});
  assert.throws(()=>run({...request,restaurantId:"foreign"}),{status:403});
  assert.throws(()=>run({...submit,kind:"rack"}),{status:409});
  live.leave(auth.account,shiftId);
  assert.throws(()=>run(submit),{status:403});
  join();
  for(const state of ["closing","crew-call","closed"]){
    db.prepare("UPDATE service_shifts SET state=? WHERE id=?").run(state,shiftId);
    assert.throws(()=>run(submit),{status:403});
    assert.throws(()=>run(request),{status:403});
  }
  db.prepare("UPDATE service_shifts SET state='open',closes_at=? WHERE id=?").run(Date.now(),shiftId);
  assert.throws(()=>run(request),{status:403});
  assert.equal(charges().length,1);
});

test("failed starts leave neither a charge nor a sample, even after a ledger failure",t=>{
  const {db,run,house,join,funds,charges}=setup(t);
  join();
  const request={kind:"order",roleId:"server",requestId:randomUUID()};
  const cash=funds();
  assert.throws(()=>run({...request,requestId:undefined}),{status:400});
  assert.throws(()=>run({...request,menuId:"unavailable",drinkId:"lime"}),{status:409});
  assert.throws(()=>run({...request,phase:4}),{status:400});
  assert.equal(funds(),cash);
  db.exec("CREATE TEMP TRIGGER reject_drill BEFORE INSERT ON ledger_entries BEGIN SELECT RAISE(ABORT,'refused charge'); END");
  assert.throws(()=>run(request),/refused charge/);
  db.exec("DROP TRIGGER reject_drill");
  assert.equal(funds(),cash);
  db.prepare("UPDATE restaurants SET treasury_cents=0 WHERE id=?").run(house);
  assert.throws(()=>run(request),{status:409});
  assert.equal(funds(),0);
  assert.equal(charges().length,0);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM practice_drills").get().n,0);
});

test("the authenticated practice endpoint verifies shift membership and deduplicates simultaneous starts",async t=>{
  const {db,live,auth,shiftId,join,charges}=setup(t);
  const server=createHttpServer(db,reg,live);
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  try{
    const body={shiftId,roleId:"server",kind:"pour",requestId:randomUUID()};
    const post=(token=auth.sessionToken)=>fetch("http://127.0.0.1:"+server.address().port+"/v1/character/practice",{
      method:"POST",headers:{authorization:"Bearer "+token,"content-type":"application/json"},body:JSON.stringify(body),
    });
    assert.equal((await post("other")).status,401);
    assert.equal((await post()).status,403);
    join();
    const [a,b]=await Promise.all([post(),post()]);
    assert.equal(a.status,200);
    assert.equal(b.status,200);
    assert.deepEqual(await a.json(),await b.json());
    assert.equal(charges().length,1);
  }finally{server.close();}
});
