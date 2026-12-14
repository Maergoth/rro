import test from "node:test";
import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {LiveService} from "../dist/server/live-service.js";
import {checkCents} from "../dist/server/server-tips.js";
import {diningHandoff} from "../dist/server/dining-visit.js";

const content=loadContent(),region="us-mid-atlantic";
function table(t){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  const db=createDatabase(":memory:",content),live=LiveService.career(db,content);
  t.after(()=>{live.stop();db.close()});
  const {account}=signup(db,content,{username:"Diner",displayName:"Diner",email:"visit@example.invalid",password:randomUUID()});
  const [home,venue]=live.listRestaurants(region).filter(r=>r.isNpc);
  // Pin the bar menu for the exact $10 two-drink receipt.
  db.prepare("INSERT INTO restaurant_menus(restaurant_id,mains_json) VALUES(?,?)")
    .run(venue.id,'["house","special","tasting"]');
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
    .run(randomUUID(),account.characterId,home.id,region,"server",Date.now());
  const shift=live.visitNpc(venue.id,account).id;
  const join=()=>live.join(account,shift,{kind:"guest",partySize:1});
  const {partyId}=join();
  const view=()=>live.view(live.snapshot(shift),account.characterId).visit;
  const order=(options,key=randomUUID(),revision=view().revision)=>live.handleCommand(account,{type:"guest.course",shiftId:shift,id:key,payload:{partyId,revision,...options}});
  const advance=()=>{
    const task=db.prepare("SELECT * FROM service_tasks WHERE party_id=? AND state='open' ORDER BY rowid LIMIT 1").get(partyId);
    assert.ok(task,"expected a real service job");
    db.prepare("UPDATE service_tasks SET state='completed',completed_at=? WHERE id=?").run(Date.now(),task.id);
    live.finishTask(task,content.activityById.get(task.activity_id),null,92,false);
    return task.activity_id;
  };
  return {db,live,account,shift,partyId,view,order,advance,join};
}

test("orders are private, gated by delivered food, and idempotent across retries and reconnects",t=>{
  const {db,live,account,shift,partyId,view,order,advance,join}=table(t);
  const first=view(),drink={course:"drink",id:"berry",priceCents:1};
  assert.equal(first.stage,"seating");
  assert.equal(live.view(live.snapshot(shift),"stranger").visit,undefined);
  assert.throws(()=>order(drink),/Wait/);
  advance();
  assert.throws(()=>order({course:"main",id:"special"}),/Wait/);
  assert.throws(()=>order({...drink,partyId:"other"}),/changed/);
  const key=randomUUID(),revision=view().revision;
  const result=order(drink,key,revision);
  assert.equal(result.costCents,600);
  assert.equal(view().balance,first.balance-600);
  assert.deepEqual(order(drink,key,revision),result);
  assert.throws(()=>order(drink,randomUUID(),revision),/changed/);
  assert.equal(advance(),"server-contextual-greeting");
  assert.equal(advance(),"server-beverage-discovery");
  assert.equal(view().stage,"waiting");
  assert.equal(view().lines[0].delivered,false);
  assert.throws(()=>order({skip:true}),/skipped/);
  live.leave(account,shift,false);
  assert.equal(join().partyId,partyId);
  assert.equal(advance(),"server-delivery-seat-match");
  assert.equal(view().stage,"starter");
  assert.equal(view().lines[0].delivered,true);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM ledger_entries WHERE reference_id=? AND category='meal-order'").get(partyId).n,1);
  order({skip:true});
  assert.equal(view().stage,"main");
  order({course:"drink",id:"orange"});
  advance();advance();advance();
  assert.equal(view().stage,"main");
  assert.equal(view().total,1000);
  order({course:"check"});
  assert.equal(advance(),"server-split-payment");
  assert.equal(view().stage,"paid");
  assert.equal(checkCents(db,partyId),1000);
  assert.throws(()=>order({course:"check"}),/Wait/);
});

test("unaffordable choices never commit. Voluntary departure releases the table and refunds an outstanding order once",t=>{
  const {db,live,account,shift,partyId,view,order,advance}=table(t);
  advance();
  const item={course:"drink",id:"sunset"};
  const balance=value=>db.prepare("UPDATE characters SET cash_cents=? WHERE id=?").run(value,account.characterId);
  balance(42);
  assert.throws(()=>order(item),/enough/);
  assert.equal(view().lines.length,0);
  assert.equal(view().balance,42);
  balance(2000);
  order(item);
  assert.equal(view().balance,800);
  live.leave(account,shift);
  live.leave(account,shift);
  assert.equal(view().balance,2000);
  assert.equal(view().stage,"closed");
  assert.equal(view().lines[0].refunded,true);
  assert.equal(db.prepare("SELECT state FROM parties WHERE id=?").get(partyId).state,"walked-out");
  assert.equal(db.prepare("SELECT 1 FROM service_tasks WHERE party_id=? AND state IN ('claimed','open','dining')").get(partyId),undefined);
});

test("finishing the meal can only bring forward the server visit after six actual minutes",t=>{
  const {db,shift,partyId,view,order,advance,live}=table(t);
  advance();
  db.prepare("UPDATE dining_visits SET stage='eating',lines_json=? WHERE party_id=?")
    .run(JSON.stringify([{course:"main",label:"Burger",priceCents:2400,delivered:true,deliveredAt:Date.now()}]),partyId);
  const id=live.createTask(shift,"server-dessert-check-read",partyId,null,{chainIndex:9,mainServedAt:Date.now()});
  const status=()=>db.prepare("SELECT state FROM service_tasks WHERE id=?").get(id).state;
  assert.equal(status(),"dining");
  const finish=()=>order({course:"finished"});
  t.mock.timers.tick(359999);
  assert.throws(finish,/time to eat/);
  t.mock.timers.tick(1);
  finish();
  assert.equal(status(),"open");
  assert.equal(view().stage,"waiting");
  advance();
  assert.equal(view().stage,"dessert");
});

test("a refill during dinner doesn't bypass eating or swallow a server's dessert visit",t=>{
  const {db,partyId,view,order,advance}=table(t);
  advance();
  const dinner=()=>db.prepare("UPDATE dining_visits SET stage='eating',lines_json=? WHERE party_id=?")
    .run(JSON.stringify([{course:"main",label:"Burger",priceCents:2400,delivered:true,deliveredAt:Date.now()}]),partyId);
  dinner();
  order({course:"drink",id:"lime"});
  advance();advance();advance();
  assert.equal(view().stage,"eating");
  assert.equal(view().total,2600);
  order({course:"drink",id:"berry"});
  advance();advance();
  diningHandoff(db,partyId,"server-dessert-check-read",{});
  assert.equal(view().stage,"waiting");
  advance();
  assert.equal(view().stage,"dessert");
  assert.equal(view().total,3200);
});
