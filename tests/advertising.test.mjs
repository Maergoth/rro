import assert from "node:assert/strict";
import test from "node:test";
import {authenticateSession,signup} from "../dist/server/auth.js";
import {companyComputer} from "../dist/server/company-computer.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {markWorkPoints} from "../dist/server/floor-work.js";
import {getLayout} from "../dist/server/layout-service.js";
import {LiveService} from "../dist/server/live-service.js";

const reg=loadContent(),password="Office!123";
function setup(t,now=Date.UTC(2027,2,3,18)){
  // The spring clock change makes March 743 hours. With this start time a
  // $250 to $500 increase costs one cent less than rounding the difference.
  t.mock.timers.enable({apis:["Date"],now});
  const db=createDatabase(":memory:",reg),live=new LiveService(db,reg,1,1);
  t.after(()=>{live.stop();db.close()});
  const player=name=>authenticateSession(db,signup(db,reg,{
    username:name,displayName:name,email:name+"@example.invalid",password:"Supply!1234"
  }).sessionToken);
  const owner=player("owner");
  const {id,region_id}=db.prepare("SELECT id,region_id FROM restaurants WHERE is_npc=1 AND build_width=40 LIMIT 1").get();
  const plan=getLayout(db,reg,id,false);
  db.prepare("UPDATE restaurants SET is_npc=0,owner_character_id=?,treasury_cents=5000000 WHERE id=?").run(owner.account.characterId,id);
  const pc=({account,sessionId},action="view",fields={})=>
    companyComputer(db,reg,live,account,sessionId,{restaurantId:id,action,...fields});
  const spend=(who,revision,monthlyCents)=>pc(who,"setAdvertising",{revision,monthlyCents});
  const invite=()=>{
    const worker=player("employee"),character=worker.account.characterId;
    db.prepare("INSERT INTO employments (id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES ('hire',?,?,?,'server',?)")
      .run(character,id,region_id,Date.now());
    const shift=live.openShift(id,owner.account,2,2);
    live.join(worker.account,shift.id,{kind:"employee",roleId:"server"});
    markWorkPoints(plan,reg);
    const move=definition=>{
      const point=plan.objects.filter(o=>o.definitionId===definition).flatMap(o=>plan.interactionPoints[o.id]??[])[0];
      assert.ok(point,definition);
      db.prepare("UPDATE shift_presences SET position_x=?,position_y=? WHERE character_id=?").run(point.x,point.y,character);
    };
    const role=value=>db.prepare("UPDATE shift_presences SET role_id=? WHERE character_id=?").run(value,character);
    move("office-desk");
    return {worker,move,role,leave:()=>live.leave(worker.account,shift.id)};
  };
  return {db,id,owner,pc,spend,invite};
}

const receipts=state=>state.ledger.filter(row=>row.category==="advertising").map(row=>row.amountCents);

test("the owner prepays advertising increases once, with rounded proration and no refund on a scheduled cut",async t=>{
  const {owner,pc,spend}=setup(t);
  const opening=await pc(owner),offer=opening.advertising;
  assert.equal(offer.canEdit,true);
  assert.equal(offer.monthlyCents,0);
  assert.equal(offer.activeCents,0);
  assert.equal(offer.boostPercent,0);
  assert.equal(offer.maximumCents,150000);
  assert.equal(offer.stepCents,5000);
  assert.equal(offer.renewAt,Date.UTC(2027,3,1,4));
  const remaining=(offer.renewAt-Date.now())/(offer.renewAt-Date.UTC(2027,2,1,5));
  assert.equal(offer.remainingFraction,remaining);
  const charge=amount=>Math.round(amount*remaining);
  const attempts=await Promise.allSettled([spend(owner,offer.revision,25000),spend(owner,offer.revision,25000)]);
  assert.deepEqual(attempts.map(a=>a.status).sort(),["fulfilled","rejected"]);
  assert.equal(attempts.find(a=>a.status==="rejected").reason.status,409);
  const initial=attempts.find(a=>a.status==="fulfilled").value;
  assert.notEqual(initial.advertising.revision,offer.revision);
  assert.equal(initial.advertising.boostPercent,13.3);
  assert.equal(initial.advertising.paused,false);
  assert.equal(initial.summary.treasuryCents,opening.summary.treasuryCents-charge(25000));
  assert.deepEqual(receipts(initial),[-charge(25000)]);
  const raised=await spend(owner,initial.advertising.revision,50000);
  assert.equal(raised.advertising.boostPercent,20);
  assert.equal(raised.advertising.activeCents,50000);
  assert.equal(raised.summary.treasuryCents,opening.summary.treasuryCents-charge(50000));
  assert.deepEqual(receipts(raised),[charge(25000)-charge(50000),-charge(25000)]);
  const reduced=await spend(owner,raised.advertising.revision,0);
  assert.equal(reduced.advertising.monthlyCents,0);
  assert.equal(reduced.advertising.activeCents,50000);
  assert.equal(reduced.advertising.boostPercent,20);
  assert.equal(reduced.summary.treasuryCents,raised.summary.treasuryCents);
  assert.deepEqual(receipts(reduced),receipts(raised));
  const restored=await spend(owner,reduced.advertising.revision,25000);
  assert.equal(restored.advertising.monthlyCents,25000);
  assert.equal(restored.advertising.activeCents,50000);
  assert.deepEqual(receipts(restored),receipts(raised));
  // The earlier $500 plan still covers the rest of this month. Reprice
  // both ends of the upgrade at the instant it is accepted.
  t.mock.timers.tick(86400000);
  const later=(offer.renewAt-Date.now())/(offer.renewAt-Date.UTC(2027,2,1,5));
  const increase=Math.round(150000*later)-Math.round(50000*later);
  const top=await spend(owner,restored.advertising.revision,150000);
  assert.equal(top.advertising.boostPercent,30);
  assert.equal(top.advertising.activeCents,150000);
  assert.equal(top.summary.treasuryCents,raised.summary.treasuryCents-increase);
  assert.deepEqual(receipts(top),[-increase,...receipts(raised)]);
  assert.deepEqual((await pc(owner)).advertising,top.advertising);
});

test("advertising validates slider increments and revision, and stops at the treasury balance",async t=>{
  const {db,id,owner,pc,spend}=setup(t);
  const {advertising}=await pc(owner);
  for(const amount of [undefined,null,true,"5000",-5000,1,4999,5000.5,155000]){
    await assert.rejects(spend(owner,advertising.revision,amount),{status:400});
  }
  await assert.rejects(spend(owner,undefined,5000),{status:409});
  await assert.rejects(spend(owner,[advertising.revision],5000),{status:409});
  const cost=Math.round(5000*advertising.remainingFraction);
  const funds=db.prepare("UPDATE restaurants SET treasury_cents=? WHERE id=?");
  funds.run(cost-1,id);
  await assert.rejects(pc(owner,"setAdvertising",{revision:advertising.revision,monthlyCents:5000,
    costCents:0,remainingFraction:0,boostPercent:99}),{status:409});
  const denied=await pc(owner);
  assert.deepEqual(denied.advertising,advertising);
  assert.deepEqual(receipts(denied),[]);
  assert.equal(denied.summary.treasuryCents,cost-1);
  funds.run(cost,id);
  const paid=await spend(owner,advertising.revision,5000);
  assert.equal(paid.summary.treasuryCents,0);
  assert.equal(paid.advertising.boostPercent,3.6);
  assert.deepEqual(receipts(paid),[-cost]);
});

test("an increase in the final millisecond of a month still costs one cent",async t=>{
  const {owner,pc,spend}=setup(t,Date.UTC(2027,3,1,4)-1);
  const opening=await pc(owner);
  assert.equal(opening.advertising.renewAt,Date.now()+1);
  assert.equal(Math.round(5000*opening.advertising.remainingFraction),0);
  const paid=await spend(owner,opening.advertising.revision,5000);
  assert.deepEqual(receipts(paid),[-1]);
  assert.equal(paid.summary.treasuryCents,opening.summary.treasuryCents-1);
});

test("only an unlocked, on-duty manager with purchasing access can spend for the owner",async t=>{
  const {db,id,owner,pc,spend,invite}=setup(t);
  const opening=await pc(owner,"setPassword",{password,grants:["purchasing"]});
  const {worker,role,move,leave}=invite();
  const {revision}=opening.advertising;
  const denied=()=>assert.rejects(spend(worker,revision,50000),{status:403});
  assert.equal((await pc(worker)).advertising,undefined);
  await denied();
  const server=await pc(worker,"unlock",{password});
  assert.deepEqual(server.permissions,["purchasing"]);
  assert.equal(server.advertising,undefined);
  await denied();
  role("manager");
  await pc(owner,"setGrants",{grants:["equipment"]});
  assert.equal((await pc(worker)).advertising,undefined);
  await denied();
  const restricted=await pc(worker,"unlock",{password});
  assert.equal(restricted.advertising.canEdit,false);
  await assert.rejects(pc(worker,"setAdvertising",{revision,monthlyCents:50000,owner:true,permissions:["purchasing"]}),{status:403});
  await pc(owner,"setGrants",{grants:["purchasing"]});
  await denied();
  const allowed=await pc(worker,"unlock",{password});
  assert.equal(allowed.advertising.canEdit,true);
  assert.equal(allowed.advertising.revision,revision);
  move("range");
  await denied();
  move("manager-console");
  assert.deepEqual(receipts(await pc(owner)),[]);
  const changed=await spend(worker,revision,50000);
  assert.equal(changed.ledger,undefined);
  assert.equal(changed.advertising.activeCents,50000);
  await assert.rejects(spend(owner,revision,100000),{status:409});
  const confirmed=await pc(owner);
  const cost=Math.round(50000*allowed.advertising.remainingFraction);
  assert.deepEqual(receipts(confirmed),[-cost]);
  assert.equal(confirmed.summary.treasuryCents,allowed.summary.treasuryCents-cost);
  assert.equal(confirmed.advertising.revision,changed.advertising.revision);
  await pc(worker,"lock");
  await assert.rejects(spend(worker,changed.advertising.revision,0),{status:403});
  db.prepare("UPDATE restaurants SET is_npc=1,owner_character_id=NULL WHERE id=?").run(id);
  const npc=await pc(worker);
  assert.ok(npc.npc&&npc.unlocked);
  assert.equal(npc.advertising,undefined);
  await assert.rejects(spend(worker,changed.advertising.revision,0),{status:403});
  leave();
  await assert.rejects(pc(worker),{status:403});
  await assert.rejects(spend(worker,changed.advertising.revision,0),{status:403});
});
