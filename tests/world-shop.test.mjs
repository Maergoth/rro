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
import {furnishings,storageLimit} from "../dist/server/home-layout.js";
import {changeHousing,ensureResidence,housing} from "../dist/server/housing.js";
import {MAX_LOOT_QUANTITY} from "../dist/server/inventory-service.js";
import {auctionWindow,worldDate} from "../dist/server/calendar.js";

const reg=loadContent(),hour=3600000;
const spring=Date.parse("2027-03-14T05:00:00Z"),fall=Date.parse("2027-11-07T05:00:00Z");
function unlock(db,who) {
  db.prepare("INSERT INTO action_progress(character_id,node,xp,spent) VALUES(?,'cook/fundamentals',200,2)").run(who.characterId);
  db.prepare("INSERT INTO action_perks VALUES(?,'cook-fundamental-2',2)").run(who.characterId);
}
function player(db,n=1) {
  const user=signup(db,reg,{username:"buyer_"+n,email:"shop"+n+"@example.invalid",displayName:"Buyer "+n,password:"BlueDiner1902!"});
  unlock(db,user.account);
  return user;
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

test("eight-hour rounds rotate all personal purple items at a tenfold minimum across the spring clock change",t=>{
  const {db,current,bid}=setup(t);
  const items=reg.content.roleEquipment.items.filter(i=>i.lootOnly && i.rarity==="purple");
  const seen=new Set(),first=current();
  assert.equal(first.endsAt-spring,8*hour);
  for(const [i] of items.entries()){
    const daily=current();
    assert.equal(daily.serverTime,Date.now());
    assert.equal(daily.item.rarity,"purple");
    assert.equal(daily.item.restaurantOnly,false);
    assert.equal(daily.limit,2);
    assert.equal(daily.bidders,0);
    assert.equal(daily.priceCents,10*daily.item.priceCents);
    assert.equal(daily.monthlyCents,daily.item.monthlyCents);
    assert.equal(daily.item.edition.roleId,daily.roleId);
    assert.deepEqual(new Set(daily.item.allowedRoleIds),new Set(reg.content.roles.filter(r=>r.kind==="base").map(r=>r.id)));
    assert.equal(daily.item.edition.equippedByRole[daily.roleId],0);
    assert.equal(daily.endsAt,spring+(i+1)*8*hour);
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

test("one bid per account per round across the fall clock change, increases only and no debit before settlement",t=>{
  const {db,account,current,bid,money}=setup(t,fall);
  const other=addCharacter(db,reg,account,"Parker");
  unlock(db,other);
  const first=current(),before=money(account),minimum=first.priceCents;
  assert.equal(first.endsAt-fall,8*hour);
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
  t.mock.timers.tick(8*hour-1);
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

test("live service settles three rounds in 24 hours without a shop visit and rejects stale bids",t=>{
  const {db,account,current,bid,money}=setup(t);
  const live=new LiveService(db,reg,1,1);
  t.after(()=>live.stop());
  let balance=money(account);
  live.updateCalendar();
  for(let i=1;i<=3;i++){
    const sale=current();
    assert.equal(sale.endsAt,spring+i*8*hour);
    assert.equal(sale.bidders,0);
    assert.equal(sale.bidCents,0);
    bid(sale.id,sale.priceCents);
    t.mock.timers.setTime(sale.endsAt-1);
    live.updateCalendar();
    assert.equal(money(account),balance);
    t.mock.timers.tick(1);
    live.updateCalendar();
    balance-=sale.priceCents;
    assert.equal(money(account),balance);
    assert.throws(()=>bid(sale.id,sale.priceCents+100),{status:409});
    assert.equal(current().last.item,sale.item.name);
  }
  assert.equal(db.prepare("SELECT COUNT(*) n FROM world_shop_purchases").get().n,3);
});

test("two highest eligible bids win by price then time, skipping spent balances, full inventories and reset careers",t=>{
  const {db,account,current,bid,money}=setup(t);
  const entrants=[account,...Array.from({length:7},(_,i)=>player(db,i+2).account)];
  const sale=current(),minimum=sale.priceCents;
  const put=(index,premium)=>bid(sale.id,minimum+premium,entrants[index]);
  // A lower opening quote does not buy priority at a later, higher price.
  put(4,100);
  for(let i=3;i>=0;i--)put(i,4000-i*100);
  t.mock.timers.tick(20);
  put(5,500);
  put(6,500);
  put(4,500);
  t.mock.timers.tick(5);
  put(5,500); // Retry must preserve the original timestamp and tie-breaker.
  put(7,400);
  assert.equal(current().bidders,8);
  assert.equal(current().limit,2);
  const setFunds=db.prepare("UPDATE characters SET cash_cents=? WHERE id=?");
  setFunds.run(minimum+3999,entrants[0].characterId);
  setFunds.run(minimum+500,entrants[5].characterId);
  db.prepare("INSERT INTO character_inventory VALUES(?,?,?,?,?)").run(entrants[1].characterId,sale.item.id,MAX_LOOT_QUANTITY,1,1);
  db.prepare("UPDATE careers SET generation=generation+1 WHERE character_id=?").run(entrants[2].characterId);
  const before=entrants.map(money);
  const receipts=()=>db.prepare("SELECT COUNT(*) n FROM world_shop_purchases").get().n;
  assert.equal(receipts(),0);
  t.mock.timers.setTime(sale.endsAt);
  settleAuctions(db,reg);
  settleAuctions(db,reg);
  assert.equal(receipts(),2);
  const results=["unfunded","unavailable","unavailable","won","outbid","won","outbid","outbid"];
  for(const [i,who] of entrants.entries()){
    const {last}=current(who);
    const price=results[i]==="won"?minimum+(i===5?500:3700):0;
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
  assert.equal(money(entrants[5]),0);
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

test("upgrading carries forward live daily bids, preserves older receipts and settles each account once",t=>{
  t.mock.timers.enable({apis:["Date"],now:spring+11*hour});
  const dir=mkdtempSync(join(tmpdir(),"rro-auction-")),path=join(dir,"world.sqlite");
  let db=createDatabase(path,reg);
  t.after(()=>{if(db.isOpen)db.close();rmSync(dir,{recursive:true,force:true})});
  const [a,b,c]=[1,2,3].map(n=>player(db,n).account);
  const day=worldDate().ordinal;
  const [old,item]=reg.content.roleEquipment.items.filter(i=>i.lootOnly && i.rarity==="purple" && !i.restaurantOnly);
  const price=item.priceCents*10;
  const offer=db.prepare("INSERT INTO world_shop_days VALUES(?,?,?,10)");
  offer.run(day-1,old.id,old.priceCents*10);
  offer.run(day,item.id,price);
  const enter=db.prepare("INSERT INTO world_bids VALUES(?,?,?,1,?,?,?)");
  enter.run(day-1,a.id,a.characterId,old.priceCents*10,spring-hour,"won");
  db.prepare("INSERT INTO world_shop_purchases VALUES(?,?,?,?)").run(day-1,a.id,a.characterId,spring);
  for(const who of [a,b,c])enter.run(day,who.id,who.characterId,price,spring+hour,"pending");
  // A legacy bidder below the new minimum level can still receive a prior bid.
  db.prepare("DELETE FROM action_progress WHERE character_id=?").run(a.characterId);
  db.prepare("DELETE FROM action_perks WHERE character_id=?").run(a.characterId);
  for(let attempt=0;attempt<2;attempt++){
    db.close();db=createDatabase(path,reg);
    const active=worldShop(db,reg,a);
    assert.equal(active.endsAt,spring+16*hour);
    assert.equal(active.item.id,item.id);
    assert.equal(active.bidCents,price);
    assert.equal(active.bidders,3);
    assert.equal(active.limit,2);
    assert.equal(active.last.item,old.name);
    assert.equal(active.level,1);
    assert.throws(()=>bidWorldItem(db,reg,a,{id:active.id,bidCents:price+100}),{status:403});
    assert.deepEqual(db.prepare("PRAGMA foreign_key_check").all(),[]);
  }
  t.mock.timers.setTime(spring+16*hour);
  for(const [index,who] of [a,b,c].entries()){
    const next=worldShop(db,reg,who);
    assert.equal(next.bidCents,0);
    assert.equal(next.bidders,0);
    assert.equal(next.last.item,item.name);
    assert.equal(next.last.result,index<2?"won":"outbid");
  }
  assert.equal(db.prepare("SELECT COUNT(*) n FROM world_shop_purchases").get().n,3);
  assert.equal(db.prepare("SELECT purchased_at FROM world_shop_purchases WHERE day=?").get(day-1).purchased_at,spring);
});

test("prior direct-sale receipts reduce the current supply and orange listings retire at the next round",t=>{
  const {db,account,current,bid}=setup(t);
  const {round}=auctionWindow();
  const orange=reg.content.roleEquipment.items.find(i=>i.rarity==="orange" && i.lootOnly);
  const purple=reg.content.roleEquipment.items.find(i=>i.rarity==="purple" && i.lootOnly);
  const sale=db.prepare("INSERT INTO world_shop_days VALUES(?,?,?,?)");
  sale.run(round,orange.id,orange.priceCents,2);
  assert.equal(current(),null);
  assert.throws(()=>bid("old",100),{status:409});
  t.mock.timers.tick(8*hour);
  sale.run(round+1,purple.id,purple.priceCents,2);
  db.prepare("INSERT INTO world_shop_purchases VALUES(?,?,?,?)").run(round+1,account.id,account.characterId,Date.now());
  const old=current();
  assert.equal(old.limit,1);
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
    db.prepare("DELETE FROM action_perks WHERE character_id=?").run(account.characterId);
    train(db,reg,account.characterId,{starter:true,points:1,strengths:["dexterity","dexterity","luck","stamina","intellect"],
      skills:["cook-fundamental-1"]});
    buyStartingCar(db,reg,account.characterId,{bike:true});
  }
  db.prepare("UPDATE action_progress SET xp=99,spent=0 WHERE character_id=?").run(other.account.characterId);
  db.prepare("INSERT INTO action_perks VALUES(?,'cook-fundamental-2',1)").run(buyer.account.characterId);
  const preview=await request(other);
  assert.equal(preview.item.id,daily.item.id);
  assert.equal(preview.levelRequired,2);
  assert.equal(preview.level,1);
  assert.equal(daily.level,2);
  await request(other,{...payload,level:2},403);
  assert.equal((await request(buyer)).bidders,0);
  await request(buyer,{id:daily.id,priceCents:1},400);
  const buyerBalance=(await request(buyer)).cashCents;
  assert.equal(buyerBalance,daily.cashCents);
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

test("four furniture lots rotate all purple sets and loose fixtures alongside gear on the same eight-hour clock",t=>{
  const {current,bid}=setup(t);
  const sets=["royale","glacier","solstice","fixtures"];
  const first=current(),seen=new Map(sets.map(set=>[set,new Set()]));
  const expected=furnishings.filter(f=>f.auctionOnly);
  const size=set=>expected.filter(f=>(f.collection||"fixtures")===set).length;
  const rounds=Math.max(...sets.map(size));
  assert.ok(rounds>1);
  for(let i=0;i<=rounds;i++){
    const board=current();
    assert.equal(board.priceCents,board.item.priceCents*10);
    assert.equal(board.endsAt,spring+(i+1)*8*hour);
    assert.equal(new Set([board.id,...board.furniture.map(l=>l.id)]).size,5);
    assert.deepEqual(board.furniture.map(l=>l.lotId),sets);
    for(const [index,lot] of board.furniture.entries()){
      const set=lot.lotId,items=seen.get(set);
      assert.equal(lot.item.collection,set==="fixtures"?"":set);
      assert.equal(lot.item.rarity,"purple");
      assert.ok(lot.item.auctionOnly);
      assert.equal(lot.priceCents,lot.item.priceCents);
      assert.equal(lot.limit,2);
      assert.equal(lot.endsAt,board.endsAt);
      assert.equal(lot.serverTime,Date.now());
      assert.equal(lot.setSize,size(set));
      if(i<lot.setSize){
        assert.ok(!items.has(lot.item.id));
        items.add(lot.item.id);
      }else if(i===lot.setSize){
        assert.equal(lot.item.id,first.furniture[index].item.id);
        assert.notEqual(lot.id,first.furniture[index].id);
      }
    }
    t.mock.timers.setTime(board.endsAt-1);
    assert.deepEqual(current().furniture.map(l=>l.id),board.furniture.map(l=>l.id));
    t.mock.timers.tick(1);
    assert.throws(()=>bid(board.furniture[0].id,board.furniture[0].priceCents),{status:409});
  }
  assert.deepEqual(new Set([...seen.values()].flatMap(s=>[...s])),new Set(expected.map(f=>f.id)));
});

test("furniture bids are sealed per account and lot, and a failed delivery rolls back the batch before replay",t=>{
  const {db,account,current,bid,money}=setup(t);
  const alt=addCharacter(db,reg,account,"Parker"),rival=player(db,2).account;
  const [a,,,b]=current().furniture,before=money(account);
  assert.throws(()=>bid(a.id,a.priceCents,alt),{status:403});
  unlock(db,alt);
  for(const bad of [a.priceCents-100,a.priceCents+1,String(a.priceCents)])
    assert.throws(()=>bid(a.id,bad),{status:400});
  assert.throws(()=>bid(a.id,before+100),{status:409});
  const hidden=current(rival).furniture[0];
  const initial=bid(a.id,a.priceCents);
  assert.equal(initial.bidders,0);
  assert.equal(initial.furniture[0].bidders,1);
  assert.deepEqual(current(rival).furniture[0],{...hidden,bidders:1});
  assert.equal(current(alt).furniture[0].otherCharacter,true);
  assert.throws(()=>bid(a.id,a.priceCents+200,alt),{status:409});
  const raised=bid(a.id,a.priceCents+100);
  assert.deepEqual(bid(a.id,a.priceCents+100),raised);
  assert.throws(()=>bid(a.id,a.priceCents),{status:409});
  bid(b.id,b.priceCents,alt);
  assert.equal(current().furniture[3].otherCharacter,true);
  assert.equal(money(account),before);
  assert.equal(housing(db,account.characterId).inventory.length,0);
  db.exec(`CREATE TEMP TRIGGER failed_delivery BEFORE INSERT ON housing_receipts
    WHEN (SELECT COUNT(*) FROM housing_receipts)=1
    BEGIN SELECT RAISE(ABORT,'failed delivery'); END;`);
  t.mock.timers.setTime(a.endsAt);
  assert.throws(()=>settleAuctions(db,reg),/failed delivery/);
  assert.equal(money(account),before);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM housing_receipts").get().n,0);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM furniture_bids WHERE result='pending'").get().n,2);
  db.exec("DROP TRIGGER failed_delivery");
  settleAuctions(db,reg);
  settleAuctions(db,reg);
  assert.equal(money(alt),before-a.priceCents-100-b.priceCents);
  const board=current();
  assert.equal(board.last,null);
  assert.deepEqual(board.furniture[0].last,{item:a.item.name,character:"Buyer 1",result:"won",paidCents:a.priceCents+100});
  assert.deepEqual(board.furniture[3].last,{item:b.item.name,character:"Parker",result:"won",paidCents:b.priceCents});
  assert.ok(current(rival).furniture.every(l=>!l.last));
  for(const [who,lot] of [[account,a],[alt,b]]){
    const home=housing(db,who.characterId);
    assert.deepEqual(home.inventory.map(i=>i.definitionId),[lot.item.id]);
    assert.equal(home.history.length,1);
  }
});

test("furniture awards skip spent gear money, full homes and prior careers before resolving price and time ties",t=>{
  const {db,account,current,bid,money}=setup(t);
  const entrants=[account,...Array.from({length:6},(_,i)=>player(db,i+2).account)];
  const gear=current(),lot=gear.furniture[0],minimum=lot.priceCents;
  const put=(i,premium)=>bid(lot.id,minimum+premium,entrants[i]);
  bid(gear.id,gear.priceCents);
  put(0,4000);
  put(1,3000);
  put(2,2500);
  put(6,100);
  t.mock.timers.tick(10);
  put(4,500);
  put(5,500);
  put(6,500); // The raise rejoins the queue behind both same-millisecond bids.
  t.mock.timers.tick(10);
  put(3,2000);
  put(4,500); // A retry must keep its place.
  assert.equal(current().furniture[0].bidders,7);
  const setFunds=db.prepare("UPDATE characters SET cash_cents=? WHERE id=?");
  setFunds.run(gear.priceCents+minimum+3999,account.characterId);
  setFunds.run(minimum+500,entrants[4].characterId);
  const full=entrants[1].characterId;
  ensureResidence(db,full,Date.now());
  const packed=Array.from({length:storageLimit},(_,i)=>({id:"piece-"+i,definitionId:"chair"}));
  db.prepare("UPDATE player_housing SET storage_json=? WHERE character_id=?").run(JSON.stringify(packed),full);
  assert.equal(current(entrants[1]).furniture[0].storageFree,0);
  assert.throws(()=>put(1,3100),/storage/);
  db.prepare("UPDATE careers SET generation=generation+1 WHERE character_id=?").run(entrants[2].characterId);
  const before=entrants.map(money);
  t.mock.timers.setTime(lot.endsAt);
  settleAuctions(db,reg);
  assert.equal(current().last.paidCents,gear.priceCents);
  assert.equal(db.prepare("SELECT quantity FROM character_inventory WHERE character_id=? AND item_id=?")
    .get(account.characterId,gear.item.id).quantity,1);
  const results=["unfunded","unavailable","unavailable","won","won","outbid","outbid"];
  for(const [i,who] of entrants.entries()){
    const last=current(who).furniture[0].last;
    const paid=i===3?minimum+2000:i===4?minimum+500:0;
    assert.equal(last.result,results[i],"bidder "+i);
    assert.equal(last.paidCents,paid);
    assert.equal(money(who),before[i]-paid-(i===0?gear.priceCents:0));
    const inventory=housing(db,who.characterId).inventory;
    if(i===1)assert.deepEqual(inventory,packed);
    else assert.deepEqual(inventory.map(o=>o.definitionId),paid?[lot.item.id]:[]);
  }
  assert.equal(money(entrants[4]),0);
});

test("furniture deliveries survive a family move, invalidate stale saves and use owned serials at no extra cost",t=>{
  const {db,account,current,bid,money}=setup(t);
  const id=account.characterId,regionId="us-mid-atlantic";
  db.prepare("DELETE FROM action_perks WHERE character_id=?").run(id);
  train(db,reg,id,{starter:true,points:1,strengths:["dexterity","dexterity","luck","stamina","intellect"],
    skills:["cook-fundamental-1"]});
  buyStartingCar(db,reg,id,{bike:true});
  db.prepare("INSERT INTO action_perks VALUES(?,'cook-fundamental-2',1)").run(id);
  ensureResidence(db,id,Date.now(),regionId);
  const state=()=>housing(db,id);
  const win=()=>{
    const lot=current().furniture[0];
    bid(lot.id,lot.priceCents);
    t.mock.timers.setTime(lot.endsAt);
    settleAuctions(db,reg);
    return lot;
  };
  const family=state();
  assert.equal(family.home.tenure,"family");
  assert.ok(family.home.layout.objects.length>0);
  assert.equal(current().furniture[0].storageFree,storageLimit);
  const first=win(),delivered=state(),[piece]=delivered.inventory;
  assert.equal(delivered.version,family.version+1);
  assert.equal(piece.definitionId,first.item.id);
  assert.equal(delivered.history[0].amountCents,-first.priceCents);
  assert.deepEqual(delivered.home.layout,family.home.layout);
  const rent=version=>changeHousing(db,id,{version,regionId,action:"rent",listingId:"loft"});
  assert.throws(()=>rent(family.version),{status:409});
  const rental=rent(delivered.version);
  assert.deepEqual(rental.inventory,[piece]);
  assert.deepEqual(rental.home.layout.objects,[]);
  const save=(prior,objects)=>changeHousing(db,id,{version:prior.version,regionId,action:"save",
    layout:{...prior.home.layout,objects},expectedCents:0});
  const second=win(),updated=state(),balance=money(account);
  assert.equal(updated.version,rental.version+1);
  assert.equal(balance,rental.cashCents-second.priceCents);
  assert.throws(()=>save(rental,[]),{status:409});
  const position={...piece,x:0,y:0,rotation:0};
  assert.throws(()=>save(updated,[{...position,id:"new-forged",auctionOnly:false,priceCents:0}]),/world auction/);
  assert.throws(()=>save(updated,[{...position,definitionId:second.item.id}]),/not in your collection/);
  assert.deepEqual(state(),updated);
  const placed=save(updated,[position]);
  assert.deepEqual(placed.home.layout.objects,[position]);
  assert.deepEqual(placed.inventory.map(o=>o.definitionId),[second.item.id]);
  const stored=save(placed,[]);
  assert.ok(stored.inventory.some(o=>o.id===piece.id));
  const again=save(stored,[{...position,rotation:90}]);
  assert.equal(again.home.layout.objects[0].id,piece.id);
  assert.equal(money(account),balance);
  t.mock.timers.setTime(first.endsAt+(first.setSize-1)*8*hour);
  const returning=current().furniture[0];
  assert.equal(returning.item.id,first.item.id);
  assert.equal(returning.ownedQuantity,1);
  assert.equal(returning.collected,2);
  assert.equal(returning.storageFree,storageLimit-2);
});
