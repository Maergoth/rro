import assert from "node:assert/strict";
import {once} from "node:events";
import {mkdtempSync,rmSync} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";
import test from "node:test";
import {addCharacter,signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {createHttpServer} from "../dist/server/http-server.js";
import {LiveService} from "../dist/server/live-service.js";
import {earnShiftLoot,lootOffers,rollShiftLoot} from "../dist/server/shift-loot.js";
import {train} from "../dist/server/training.js";
import {buyStartingCar} from "../dist/server/starting-car.js";
import {worldShop,bidWorldItem,settleAuctions} from "../dist/server/world-shop.js";
import {MAX_LOOT_QUANTITY} from "../dist/server/inventory-service.js";
import {worldDate} from "../dist/server/calendar.js";

const reg=loadContent(),hour=3600000;
const spring=Date.parse("2027-03-14T05:00:00Z"),fall=Date.parse("2027-11-07T04:00:00Z");
function player(db,n=1) {
  return signup(db,reg,{username:"buyer_"+n,email:"shop"+n+"@example.invalid",displayName:"Buyer "+n,password:"BlueDiner1902!"});
}
function setup(t,now=spring) {
  t.mock.timers.enable({apis:["Date"],now});
  const db=createDatabase(":memory:",reg);
  t.after(()=>db.close());
  const {account,sessionToken}=player(db);
  const current=(who=account)=>worldShop(db,reg,who);
  const bid=(id,bidCents,who=account)=>bidWorldItem(db,reg,who,{id,bidCents});
  const money=who=>db.prepare("SELECT cash_cents FROM characters WHERE id=?").get(who.characterId).cash_cents;
  return {db,account,current,bid,money,sessionToken};
}

test("New York midnight rotates all personal purple items at a tenfold minimum, even on a 23-hour day",t=>{
  const {db,current,bid}=setup(t);
  const items=reg.content.roleEquipment.items.filter(i=>i.lootOnly && i.rarity==="purple");
  const seen=new Set(),first=current();
  assert.equal(first.endsAt-spring,23*hour);
  for(const [i] of items.entries()){
    const daily=current();
    assert.equal(daily.serverTime,Date.now());
    assert.equal(daily.item.rarity,"purple");
    assert.equal(daily.item.restaurantOnly,false);
    assert.equal(daily.limit,10);
    assert.equal(daily.bidders,0);
    assert.equal(daily.priceCents,10*daily.item.priceCents);
    assert.equal(daily.monthlyCents,daily.item.monthlyCents);
    assert.equal(daily.item.edition.roleId,daily.roleId);
    assert.deepEqual(new Set(daily.item.allowedRoleIds),new Set(reg.content.roles.filter(r=>r.kind==="base").map(r=>r.id)));
    assert.equal(daily.item.edition.equippedByRole[daily.roleId],0);
    assert.equal(daily.endsAt-Date.now(),(i?24:23)*hour);
    seen.add(daily.item.id);
    t.mock.timers.tick(daily.endsAt-Date.now()-1);
    assert.equal(current().id,daily.id);
    t.mock.timers.tick(1);
    assert.throws(()=>bid(daily.id,daily.priceCents),{status:409});
  }
  assert.deepEqual(seen,new Set(items.map(i=>i.id)));
  assert.equal(current().item.id,first.item.id);
  assert.notEqual(current().id,first.id);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM world_bids").get().n,0);
});

test("one bid per account through a 25-hour day, increases only and no debit before settlement",t=>{
  const {db,account,current,bid,money}=setup(t,fall);
  const other=addCharacter(db,reg,account,"Parker");
  const first=current(),before=money(account),minimum=first.priceCents;
  assert.equal(first.endsAt-fall,25*hour);
  for(const bad of [null,undefined,minimum-100,minimum+1,minimum+.5,String(minimum),NaN,Number.MAX_SAFE_INTEGER+1])
    assert.throws(()=>bid(first.id,bad),{status:400});
  assert.throws(()=>bid(first.id,before+100),{status:409});
  assert.equal(current().bidders,0);
  const placed=bid(first.id,minimum);
  assert.equal(placed.bidders,1);
  assert.equal(placed.bidCents,minimum);
  assert.equal(money(other),before);
  const raised=bid(first.id,minimum+100);
  assert.equal(raised.bidders,1);
  assert.deepEqual(bid(first.id,minimum+100),raised);
  assert.throws(()=>bid(first.id,minimum),{status:409});
  assert.equal(current(other).otherCharacter,true);
  assert.throws(()=>bid(first.id,minimum+200,other),{status:409});
  t.mock.timers.tick(25*hour-1);
  assert.equal(current().bidCents,minimum+100);
  assert.equal(money(account),before);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM character_inventory").get().n,0);
  t.mock.timers.tick(1);
  const next=current(other);
  assert.equal(next.bidders,0);
  assert.equal(next.bidCents,0);
  assert.equal(next.otherCharacter,false);
  assert.deepEqual(next.last,{item:first.item.name,character:"Buyer 1",result:"won",paidCents:minimum+100});
  assert.equal(money(other),before-minimum-100);
  assert.equal(money(account),money(other));
  assert.equal(db.prepare("SELECT character_id FROM character_inventory").get().character_id,account.characterId);
  assert.equal(bid(next.id,next.priceCents,other).bidders,1);
});

test("16 sealed bids award ten copies by price then time, skipping spent balances, full inventories and reset careers",t=>{
  const {db,account,current,bid,money}=setup(t);
  const entrants=[account,...Array.from({length:15},(_,i)=>player(db,i+2).account)];
  const sale=current(),minimum=sale.priceCents;
  const put=(index,premium)=>bid(sale.id,minimum+premium,entrants[index]);
  // A lower opening quote does not buy priority at a later, higher price.
  put(11,100);
  for(let i=10;i>=0;i--)put(i,4000-i*100);
  t.mock.timers.tick(20);
  put(12,500);
  put(13,500);
  put(11,500);
  put(14,500);
  t.mock.timers.tick(5);
  put(12,500); // Retry must preserve the original timestamp and tie-breaker.
  put(15,400);
  assert.equal(current().bidders,16);
  assert.equal(current().limit,10);
  const setFunds=db.prepare("UPDATE characters SET cash_cents=? WHERE id=?");
  setFunds.run(minimum+3999,entrants[0].characterId);
  setFunds.run(minimum+500,entrants[13].characterId);
  db.prepare("INSERT INTO character_inventory VALUES(?,?,?,?,?)").run(entrants[1].characterId,sale.item.id,MAX_LOOT_QUANTITY,1,1);
  db.prepare("UPDATE careers SET generation=generation+1 WHERE character_id=?").run(entrants[2].characterId);
  const before=entrants.map(money);
  const receipts=()=>db.prepare("SELECT COUNT(*) n FROM world_shop_purchases").get().n;
  assert.equal(receipts(),0);
  t.mock.timers.setTime(sale.endsAt);
  settleAuctions(db,reg);
  settleAuctions(db,reg);
  assert.equal(receipts(),10);
  const results=["unfunded","unavailable","unavailable",...Array(8).fill("won"),"outbid","won","won","outbid","outbid"];
  for(const [i,who] of entrants.entries()){
    const {last}=current(who);
    const price=results[i]==="won"?minimum+(i>=11?500:4000-i*100):0;
    assert.equal(last.result,results[i],"bidder "+i);
    assert.equal(last.paidCents,price);
    assert.equal(money(who),before[i]-price);
    const events=db.prepare("SELECT * FROM character_inventory_events WHERE character_id=?").all(who.characterId);
    assert.equal(events.length,Number(price>0));
    if(price){
      assert.equal(events[0].cash_delta_cents,-price);
      assert.equal(events[0].item_id,sale.item.id);
      assert.deepEqual(JSON.parse(events[0].metadata_json),{source:"world",unitPriceCents:price});
    }
  }
  assert.equal(money(entrants[13]),0);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM character_role_loadouts").get().n,0);
});

test("clock-in blocks bidding, failed settlement rolls back the entire award and never consumes a shift reward",t=>{
  const {db,account,current,bid,money}=setup(t);
  const live=new LiveService(db,reg,1,1),worker=account.characterId;
  const house=db.prepare("SELECT id,region_id FROM restaurants WHERE is_npc=1 AND build_width>0 LIMIT 1").get();
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES('job',?,?,?,'server',?)")
    .run(worker,house.id,house.region_id,Date.now());
  const shift=live.openShift(house.id,null).id;
  const daily=current(),before=money(account);
  live.join(account,shift,{kind:"employee",roleId:"server"});
  assert.throws(()=>bid(daily.id,daily.priceCents),/Clock out/);
  earnShiftLoot(db,shift,worker,"server");
  live.leave(account,shift);
  rollShiftLoot(db,reg,shift);
  const earned=lootOffers(db,reg,worker);
  assert.ok(earned.length);
  bid(daily.id,daily.priceCents);
  const runner=player(db,2).account;
  bid(daily.id,daily.priceCents+100,runner);
  db.exec(`CREATE TEMP TRIGGER receipt_failure BEFORE INSERT ON world_shop_purchases
    WHEN (SELECT COUNT(*) FROM world_shop_purchases)=1
    BEGIN SELECT RAISE(ABORT,'failed receipt'); END;`);
  t.mock.timers.setTime(daily.endsAt);
  assert.throws(()=>settleAuctions(db,reg),/failed receipt/);
  assert.equal(money(account),before);
  assert.equal(money(runner),before);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM world_shop_purchases").get().n,0);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM character_inventory").get().n,0);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM world_bids WHERE result='pending'").get().n,2);
  db.exec("DROP TRIGGER receipt_failure");
  assert.equal(current().last.result,"won");
  assert.equal(money(account),before-daily.priceCents);
  assert.deepEqual(lootOffers(db,reg,worker),earned);
});

test("old saves retain shift rewards and pending bids settle once across restarts",t=>{
  t.mock.timers.enable({apis:["Date"],now:spring});
  const dir=mkdtempSync(join(tmpdir(),"rro-market-")),path=join(dir,"stock.sqlite");
  let db=createDatabase(path,reg);
  t.after(()=>{if(db.isOpen)db.close();rmSync(dir,{recursive:true,force:true})});
  const {account}=player(db);
  const house=db.prepare("SELECT id FROM restaurants WHERE is_npc=1 AND build_width>0 LIMIT 1").get();
  const shift=new LiveService(db,reg,1,1).openShift(house.id,null).id;
  earnShiftLoot(db,shift,account.characterId,"server");
  rollShiftLoot(db,reg,shift);
  const [prior]=lootOffers(db,reg,account.characterId);
  db.exec(`DROP TABLE world_bids;
    DROP TABLE world_shop_purchases;
    DROP TABLE world_shop_days;
    DROP TABLE shift_work;
    ALTER TABLE shift_loot RENAME TO new_loot;
    CREATE TABLE shift_loot AS SELECT shift_id,character_id,role_id,offer_id,item_id,
      price_cents,discount_percent,state FROM new_loot;
    DROP TABLE new_loot;
    CREATE UNIQUE INDEX one_open_loot_offer ON shift_loot(character_id) WHERE state='open';`);
  db.close();
  db=createDatabase(path,reg);
  const [saved]=lootOffers(db,reg,account.characterId);
  assert.equal(saved.hour,0);
  assert.equal(saved.id,prior.id);
  assert.equal(saved.priceCents,prior.priceCents);
  const sale=worldShop(db,reg,account);
  const claim={id:sale.id,bidCents:sale.priceCents+100};
  bidWorldItem(db,reg,account,claim);
  db.close();db=createDatabase(path,reg);
  assert.equal(bidWorldItem(db,reg,account,claim).bidders,1);
  db.close();
  t.mock.timers.setTime(sale.endsAt+48*hour);
  for(let i=0;i<2;i++){
    db=createDatabase(path,reg);
    const live=new LiveService(db,reg,1,1);
    live.updateCalendar();
    const next=worldShop(db,reg,account);
    assert.equal(next.last.paidCents,claim.bidCents);
    assert.equal(next.cashCents,sale.cashCents-claim.bidCents);
    assert.equal(db.prepare("SELECT COUNT(*) n FROM world_shop_purchases").get().n,1);
    assert.equal(db.prepare("SELECT quantity FROM character_inventory WHERE item_id=?").get(sale.item.id).quantity,1);
    assert.deepEqual(lootOffers(db,reg,account.characterId),[saved]);
    assert.deepEqual(db.prepare("PRAGMA foreign_key_check").all(),[]);
    db.close();
  }
});

test("legacy direct-sale receipts reduce today's supply and orange listings retire at midnight",t=>{
  const {db,account,current,bid}=setup(t);
  const day=worldDate().ordinal;
  const orange=reg.content.roleEquipment.items.find(i=>i.rarity==="orange" && i.lootOnly);
  const purple=reg.content.roleEquipment.items.find(i=>i.rarity==="purple" && i.lootOnly);
  const sale=db.prepare("INSERT INTO world_shop_days VALUES(?,?,?,?)");
  sale.run(day,orange.id,orange.priceCents,3);
  assert.equal(current(),null);
  assert.throws(()=>bid("old",100),{status:409});
  t.mock.timers.tick(23*hour);
  sale.run(day+1,purple.id,purple.priceCents,10);
  db.prepare("INSERT INTO world_shop_purchases VALUES(?,?,?,?)").run(day+1,account.id,account.characterId,Date.now());
  const old=current();
  assert.equal(old.limit,9);
  assert.equal(old.priceCents,purple.priceCents*10);
  assert.equal(old.purchased,true);
  assert.throws(()=>bid(old.id,old.priceCents),{status:409});
  assert.equal(current(player(db,2).account).purchased,false);
});

test("HTTP bids use the authenticated character and reveal only that account's bid and receipt",async t=>{
  const {db,account,sessionToken}=setup(t);
  const buyer={account,sessionToken},other=player(db,2);
  const live=new LiveService(db,reg,1,1),server=createHttpServer(db,reg,live);
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  t.after(()=>server.close());
  const url="http://127.0.0.1:"+server.address().port+"/v1/";
  const path="character/world-shop";
  async function request(who,body,status=200,route=path) {
    const res=await fetch(url+route,{method:body?"POST":"GET",body:body?JSON.stringify(body):undefined,
      headers:{authorization:"Bearer "+who?.sessionToken,"content-type":"application/json"}});
    const data=await res.json();
    assert.equal(res.status,status,JSON.stringify(data.error));
    return data;
  }
  const daily=await request(buyer);
  const payload={id:daily.id,bidCents:daily.priceCents+7300,itemId:"changed",quantity:10,priceCents:1,
    characterId:other.account.characterId,accountId:other.account.id};
  await request(null,payload,401);
  await request(buyer,payload,409);
  for(const {account} of [buyer,other]){
    train(db,reg,account.characterId,{starter:true,points:1,strengths:["dexterity","dexterity","luck","stamina","intellect"],
      skills:["cook-fundamental-1"]});
    buyStartingCar(db,reg,account.characterId,{bike:true});
  }
  await request(buyer,{id:daily.id,priceCents:1},400);
  const buyerBalance=(await request(buyer)).cashCents;
  assert.equal(buyerBalance,daily.cashCents-100_000);
  const beforeBid=await request(other);
  const replies=await Promise.all([request(buyer,payload),request(buyer,payload)]);
  assert.deepEqual(replies[0],replies[1]);
  const hidden=await request(other);
  assert.equal(hidden.bidCents,0);
  assert.equal(hidden.bidders,1);
  assert.equal(hidden.otherCharacter,false);
  assert.equal(hidden.last,null);
  assert.deepEqual((await request(other,null,200,"bootstrap")).worldShop,hidden);
  assert.deepEqual(hidden,{...beforeBid,bidders:1});
  t.mock.timers.setTime(daily.endsAt);
  await request(buyer,payload,409);
  const receipt=await request(buyer,null,200,"bootstrap");
  assert.equal(receipt.worldShop.last.paidCents,payload.bidCents);
  assert.equal(receipt.inventory.cashCents,buyerBalance-payload.bidCents);
  assert.deepEqual(receipt.inventory.ownedItems.map(i=>[i.itemId,i.quantity]),[[daily.item.id,1]]);
  assert.equal((await request(other)).last,null);
});
