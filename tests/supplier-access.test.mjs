import test from "node:test";
import assert from "node:assert/strict";
import {signup} from "../dist/server/auth.js";
import {createDatabase} from "../dist/server/database.js";
import {loadContent} from "../dist/server/content.js";
import {LiveService} from "../dist/server/live-service.js";
import {frontage,supplier} from "../dist/server/supplier.js";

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
