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
import {worldShop,buyWorldItem} from "../dist/server/world-shop.js";

const reg=loadContent(),hour=3600000;
const spring=Date.parse("2027-03-14T05:00:00Z"),fall=Date.parse("2027-11-07T04:00:00Z");
function player(db,n=1) {
  return signup(db,reg,{username:"buyer_"+n,email:"shop"+n+"@example.invalid",displayName:"Buyer "+n,password:"BlueDiner1902!"});
}
function setup(t,now=spring) {
  t.mock.timers.enable({apis:["Date"],now});
  const db=createDatabase(":memory:",reg);
  t.after(()=>db.close());
  const {account}=player(db);
  const current=()=>worldShop(db,reg,account);
  const buy=(id,who=account)=>buyWorldItem(db,reg,who,{id});
  const money=who=>db.prepare("SELECT cash_cents FROM characters WHERE id=?").get(who.characterId).cash_cents;
  return {db,account,current,buy,money};
}

test("the whole world rotates once at New York midnight through every exclusive, including the short spring day",t=>{
  const {db,account,current,buy}=setup(t);
  const items=reg.content.roleEquipment.items.filter(i=>i.lootOnly);
  const seen=new Set(),first=current();
  assert.equal(first.endsAt-spring,23*hour);
  for(const [i] of items.entries()){
    const daily=current();
    assert.equal(daily.serverTime,Date.now());
    assert.ok(["purple","orange"].includes(daily.item.rarity));
    assert.equal(daily.limit,daily.item.rarity==="purple"?10:3);
    assert.equal(daily.remaining,daily.limit);
    assert.equal(daily.priceCents,daily.item.priceCents);
    assert.equal(daily.monthlyCents,daily.item.monthlyCents??0);
    assert.equal(daily.item.edition.roleId,daily.roleId);
    assert.equal(daily.item.allowedRoleIds.length,7);
    assert.equal(daily.item.edition.equippedByRole[daily.roleId],0);
    assert.equal(daily.endsAt-Date.now(),(i?24:23)*hour);
    seen.add(daily.item.id);
    t.mock.timers.tick(daily.endsAt-Date.now()-1);
    assert.equal(current().id,daily.id);
    t.mock.timers.tick(1);
    if(daily.item.rarity==="orange")assert.equal(current().item.rarity,"purple");
    assert.notEqual(current().roleId,daily.roleId);
    assert.throws(()=>buy(daily.id),{status:409});
  }
  assert.deepEqual(seen,new Set(items.map(i=>i.id)));
  assert.equal(current().item.id,first.item.id);
  assert.notEqual(current().id,first.id);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM world_shop_purchases WHERE account_id=?").get(account.id).n,0);
});

test("a 25-hour fall day has one account purchase across characters and a fresh limit tomorrow",t=>{
  const {db,account,current,buy,money}=setup(t,fall);
  const other=addCharacter(db,reg,account,"Parker");
  const first=current(),before=money(account);
  assert.equal(first.endsAt-fall,25*hour);
  assert.deepEqual(worldShop(db,reg,other),first);
  const receipt=buy(first.id);
  assert.equal(receipt.cashCents,before-first.priceCents);
  assert.equal(money(other),receipt.cashCents);
  assert.equal(receipt.worldShop.ownedQuantity,1);
  assert.equal(receipt.worldShop.remaining,first.limit-1);
  assert.deepEqual(buy(first.id),receipt);
  t.mock.timers.tick(24*hour);
  assert.equal(worldShop(db,reg,other).purchased,true);
  assert.equal(worldShop(db,reg,other).ownedQuantity,0);
  assert.throws(()=>buy(first.id,other),{status:409});
  t.mock.timers.tick(hour);
  const second=current();
  assert.equal(second.purchased,false);
  assert.equal(second.remaining,second.limit);
  assert.equal(buy(second.id,other).cashCents,before-first.priceCents-second.priceCents);
});

test("clock-in and rejected payments preserve supply, purchase retries do not consume earned offers",t=>{
  const {db,account,current,buy,money}=setup(t);
  const live=new LiveService(db,reg,1,1),worker=account.characterId;
  const house=db.prepare("SELECT id,region_id FROM restaurants WHERE is_npc=1 AND build_width>0 LIMIT 1").get();
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES('job',?,?,?,'server',?)")
    .run(worker,house.id,house.region_id,Date.now());
  const shift=live.openShift(house.id,null).id;
  const daily=current(),before=money(account);
  live.join(account,shift,{kind:"employee",roleId:"server"});
  assert.throws(()=>buy(daily.id),/Clock out/);
  earnShiftLoot(db,shift,worker,"server");
  live.leave(account,shift);
  rollShiftLoot(db,reg,shift);
  const earned=lootOffers(db,reg,worker);
  assert.ok(earned.length);
  assert.throws(()=>buy(""),{status:400});
  const funds=db.prepare("UPDATE characters SET cash_cents=? WHERE id=?");
  funds.run(daily.priceCents-1,worker);
  assert.throws(()=>buy(daily.id),{status:409});
  assert.equal(money(account),daily.priceCents-1);
  funds.run(before,worker);
  db.exec(`CREATE TEMP TRIGGER receipt_failure BEFORE INSERT ON world_shop_purchases
    BEGIN SELECT RAISE(ABORT,'failed receipt'); END;`);
  assert.throws(()=>buy(daily.id),/failed receipt/);
  db.exec("DROP TRIGGER receipt_failure");
  assert.equal(money(account),before);
  assert.deepEqual(current(),daily);
  const receipt=buy(daily.id);
  assert.deepEqual(buy(daily.id),receipt);
  assert.deepEqual(lootOffers(db,reg,worker),earned);
  const events=db.prepare("SELECT metadata_json,cash_delta_cents FROM character_inventory_events WHERE character_id=?").all(worker);
  assert.equal(events.length,1);
  assert.equal(JSON.parse(events[0].metadata_json).source,"world");
  assert.equal(events[0].cash_delta_cents,-daily.priceCents);
});

test("an existing one-offer world upgrades without consuming the saved reward and retains world receipts on restart",t=>{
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
  db.exec(`DROP TABLE world_shop_purchases;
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
  const offer=worldShop(db,reg,account);
  const paid=buyWorldItem(db,reg,account,{id:offer.id});
  db.close();
  db=createDatabase(path,reg);
  const retry=buyWorldItem(db,reg,account,{id:offer.id});
  assert.deepEqual(retry.inventory,paid.inventory);
  assert.equal(retry.worldShop.remaining,offer.limit-1);
  assert.equal(retry.worldShop.purchased,true);
  assert.equal(worldShop(db,reg,player(db,2).account).remaining,offer.limit-1);
  assert.deepEqual(lootOffers(db,reg,account.characterId),[saved]);
  assert.deepEqual(db.prepare("PRAGMA foreign_key_check").all(),[]);
});

test("simultaneous HTTP buyers compete for the last orange copy and the winner can retry after sellout",async t=>{
  const {db,current}=setup(t);
  for(let day=0;day<4 && current().item.rarity!=="orange";day++)t.mock.timers.tick(current().endsAt-Date.now());
  const live=new LiveService(db,reg,1,1),server=createHttpServer(db,reg,live);
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  t.after(()=>server.close());
  const url="http://127.0.0.1:"+server.address().port+"/v1/";
  const buyers=Array.from({length:5},(_,i)=>player(db,i+2));
  for(const {account} of buyers){
    train(db,reg,account.characterId,{starter:true,points:1,strengths:["dexterity","dexterity","luck","stamina","intellect"],
      skills:["cook-fundamental-1"]});
    buyStartingCar(db,reg,account.characterId,{walk:true});
  }
  async function request(who,path,body) {
    const res=await fetch(url+path,{method:body?"POST":"GET",body:JSON.stringify(body),
      headers:{authorization:"Bearer "+who.sessionToken,"content-type":"application/json"}});
    return {status:res.status,data:await res.json()};
  }
  const path="character/world-shop";
  const {data:daily}=await request(buyers[0],path);
  assert.equal(daily.limit,3);
  assert.deepEqual((await request(buyers[1],"bootstrap")).data.worldShop,daily);
  const buy=buyer=>request(buyer,path,{id:daily.id,itemId:"changed",quantity:10,priceCents:1});
  const results=await Promise.all(buyers.map(buy));
  assert.deepEqual(results.map(r=>r.status).sort(),[200,200,200,409,409]);
  const index=results.findIndex(r=>r.status===200);
  const retry=await buy(buyers[index]);
  assert.equal(retry.status,200);
  assert.equal(retry.data.worldShop.remaining,0);
  assert.equal(retry.data.cashCents,reg.startingCashCents-daily.priceCents);
  assert.deepEqual(retry.data.inventory.ownedItems.map(i=>[i.itemId,i.quantity]),[[daily.item.id,1]]);
  assert.equal(db.prepare("SELECT SUM(quantity) n FROM character_inventory WHERE item_id=?").get(daily.item.id).n,3);
  assert.equal(current().remaining,0);
});
