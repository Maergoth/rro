import test from "node:test";
import assert from "node:assert/strict";
import {signup} from "../dist/server/auth.js";
import {createDatabase} from "../dist/server/database.js";
import {loadContent} from "../dist/server/content.js";
import {LiveService} from "../dist/server/live-service.js";
import {frontage,supplier} from "../dist/server/supplier.js";
import {serviceTablets,TABLET_SKU,TABLET_MONTHLY,TABLET_PRICE} from "../dist/server/pos.js";
import {catchUp} from "../dist/server/operations.js";

const reg=loadContent();
const HOUR=3600000;

test("before opening only the owner buys instantly, then the computer follows attendance and duty at that venue",t=>{
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,1,18,16)});
  const db=createDatabase(":memory:",reg),live=new LiveService(db,reg,1,1);
  t.after(()=>{live.stop();db.close();});
  const [owner,lead,server]=["owner","lead","server"].map(name=>
    signup(db,reg,{username:"buyer_"+name,displayName:name,email:name+"@example.invalid",password:"Supply!1234"}).account);
  const [shop,other,npc]=db.prepare("SELECT id,region_id FROM restaurants WHERE is_npc=1 LIMIT 3").all();
  for(const house of [shop,other])db.prepare("UPDATE restaurants SET is_npc=0,owner_character_id=?,treasury_cents=500000 WHERE id=?")
    .run(owner.characterId,house.id);
  const order=(who,action="view",sku="",house=shop,extra={})=>supplier(db,reg,who,{restaurantId:house.id,action,sku,...extra});
  const reject=(fn,status=403)=>assert.throws(fn,e=>e.status===status);
  reject(()=>order(owner,"view","",npc));
  reject(()=>order(lead,"buy","open-sign-00"));
  const first=order(owner,"buy","open-sign-00");
  assert.equal(first.initialSetup,true);
  assert.equal(first.shippingMs,0);
  assert.equal(frontage(db,shop.id).sign,"open-sign-00");
  for(const [worker,job] of [[lead,"manager"],[server,"server"]]){
    db.prepare("INSERT INTO employments (id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES (?,?,?,?,?,?)")
      .run("hire_"+job,worker.characterId,shop.id,shop.region_id,job,Date.now());
  }
  const shift=live.openShift(shop.id,owner,3,2);
  const clockIn=(who,roleId)=>live.join(who,shift.id,{kind:"employee",roleId});
  reject(()=>order(owner)); // Opening a shift isn't clocking in.
  clockIn(owner,"cook");
  clockIn(lead,"manager");
  clockIn(server,"server");
  assert.equal(order(owner).initialSetup,false);
  assert.equal(order(lead).cash,first.cash);
  reject(()=>order(lead,"view","",other));
  reject(()=>order(server,"buy","open-sign-10",shop,{role:"manager"}));
  reject(()=>order(owner,"buy","open-sign-10",shop,{initialSetup:true}),409);
  const placed=order(lead,"buy","open-sign-10",shop,{priceCents:1,shippingMs:0});
  const cost=reg.supplies.flatMap(item=>item.variants).find(v=>v.key==="open-sign-10").priceCents;
  assert.equal(placed.cash,first.cash-cost);
  assert.equal(placed.shippingMs,HOUR);
  assert.equal(placed.items.find(i=>i.sku==="open-sign-10").arrivesAt,Date.now()+HOUR);
  reject(()=>order(owner,"buy","open-sign-10"),409);
  assert.equal(order(owner).cash,placed.cash);
  t.mock.timers.tick(HOUR-1);
  reject(()=>order(owner,"select","open-sign-10"),409);
  assert.equal(frontage(db,shop.id).sign,"open-sign-00");
  t.mock.timers.tick(1);
  assert.equal(order(owner).items.find(i=>i.sku==="open-sign-10").arrivesAt,null);
  assert.equal(frontage(db,shop.id).sign,"open-sign-00");
  assert.equal(order(owner,"select","open-sign-10").cash,placed.cash);
  assert.equal(frontage(db,shop.id).sign,"open-sign-10");
  assert.equal(order(lead).pos.canBuy,false);
  reject(()=>order(lead,"buyTablets"));
  const quote=order(owner).pos;
  assert.ok(quote.canBuy && !quote.tablets);
  const terminalIds=live.snapshot(shift.id).layout.pos.terminalIds;
  assert.ok(terminalIds.length);
  const kit=order(owner,"buyTablets","",shop,{priceCents:1});
  assert.equal(kit.cash,placed.cash-quote.priceCents);
  assert.ok(kit.pos.tablets && !kit.pos.canBuy);
  assert.ok(live.snapshot(shift.id).layout.pos.tablets);
  assert.deepEqual(live.snapshot(shift.id).layout.pos.terminalIds,terminalIds);
  reject(()=>order(lead,"disableTablets"));
  assert.equal(order(owner,"disableTablets").pos.autoRenew,false);
  assert.equal(live.snapshot(shift.id).layout.pos.autoRenew,false);
  assert.equal(order(owner,"enableTablets").pos.autoRenew,true);
  assert.equal(live.snapshot(shift.id).layout.pos.autoRenew,true);
  assert.equal(order(owner,"view","",other).pos.tablets,false);
  reject(()=>order(owner,"buyTablets"),409);
  assert.equal(order(owner).cash,kit.cash);
  clockIn(lead,"dishwasher");
  reject(()=>order(lead));
  live.leave(owner,shift.id);
  reject(()=>order(owner));
  clockIn(owner,"cook");
  t.mock.timers.tick(HOUR);
  reject(()=>order(owner));
  db.prepare("UPDATE service_shifts SET state='closed' WHERE id=?").run(shift.id);
  reject(()=>order(owner,"buy","string-mop-00",shop,{initialSetup:true}));
});

test("handheld POS renews once a month, stops at insufficient funds and restarts without rebuying hardware",t=>{
  const jan=Date.UTC(2027,0,31,18),feb=Date.UTC(2027,1,28,5),mar=Date.UTC(2027,2,31,4);
  t.mock.timers.enable({apis:["Date"],now:jan});
  const db=createDatabase(":memory:",reg);
  t.after(()=>db.close());
  const {account}=signup(db,reg,{username:"pos_owner",displayName:"Owner",email:"owner@example.invalid",password:"Supply!1234"});
  const [{id},{id:legacy}]=db.prepare("SELECT id FROM restaurants WHERE is_npc=1 LIMIT 2").all();
  db.prepare("UPDATE restaurants SET is_npc=0,owner_character_id=?,treasury_cents=? WHERE id IN (?,?)")
    .run(account.characterId,TABLET_PRICE+TABLET_MONTHLY,id,legacy);
  const command=(action)=>supplier(db,reg,account,{restaurantId:id,action});
  assert.equal(command("buyTablets").pos.renewsAt,feb);
  db.prepare("INSERT INTO restaurant_supplies(restaurant_id,sku) VALUES(?,?)").run(legacy,TABLET_SKU);
  const previous=serviceTablets(db,legacy);
  assert.ok(previous.tablets && !previous.autoRenew && previous.renewsAt===feb);
  t.mock.timers.tick(feb-jan-1);
  assert.equal(command("view").cash,TABLET_MONTHLY);
  t.mock.timers.tick(1);
  // Exercise one calendar boundary without unrelated trading days.
  db.prepare("UPDATE application_meta SET value=? WHERE key='accounting_day'").run(String(Date.UTC(2027,1,28)/86400000));
  catchUp(db,reg);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM ledger_entries WHERE category='handheld-pos-renewal'").get().n,1);
  assert.equal(command("view").pos.renewsAt,mar);
  assert.equal(command("view").cash,0);
  assert.equal(serviceTablets(db,legacy).tablets,false);
  t.mock.timers.tick(mar-feb);
  const expired=command("view");
  assert.ok(!expired.pos.tablets && !expired.pos.autoRenew && expired.pos.owned);
  assert.throws(()=>command("renewTablets"),e=>e.status===409);
  db.prepare("UPDATE restaurants SET treasury_cents=? WHERE id=?").run(TABLET_MONTHLY,id);
  assert.equal(command("view").pos.tablets,false);
  const resumed=command("renewTablets");
  assert.equal(resumed.pos.renewalDate,"2027-04-30");
  assert.equal(resumed.cash,0);
  assert.throws(()=>command("renewTablets"),e=>e.status===409);
  assert.equal(command("disableTablets").pos.tablets,true);
  t.mock.timers.tick(resumed.pos.renewsAt-mar);
  assert.equal(command("view").pos.tablets,false);
});
