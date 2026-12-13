import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import test from "node:test";
import { signup } from "../dist/server/auth.js";
import { closet } from "../dist/server/closet.js";
import { loadContent } from "../dist/server/content.js";
import { createDatabase } from "../dist/server/database.js";
import { gearForAction } from "../dist/server/gear-stats.js";
import { settleHouseStock } from "../dist/server/house-upkeep.js";
import { getInventoryState } from "../dist/server/inventory-service.js";
import { LiveService } from "../dist/server/live-service.js";
import { personalCosts } from "../dist/server/personal-upkeep.js";
import { monthBounds } from "../dist/server/proration.js";

const reg=loadContent();
const nozzle="dish-high-pressure-nozzle", soap="dish-enzymatic-detergent";
const period=2027*12+1; // A 28-day February in New York.
const {start,end}=monthBounds(period);

function setup(t,npc=false) {
  t.mock.timers.enable({apis:["Date"],now:start});
  const db=createDatabase(":memory:",reg);
  const live=new LiveService(db,reg,1,1);
  t.after(()=>{live.stop(); db.close();});
  const house=db.prepare("SELECT id,region_id FROM restaurants WHERE is_npc=1 AND build_width>0 LIMIT 1").get();
  const hire=role=>{
    const {account}=signup(db,reg,{username:"test_"+role,email:role+"@test.invalid",displayName:"Test "+role,password:"Restaurant2026!"});
    db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
      .run(randomUUID(),account.characterId,house.id,house.region_id,role,Date.now());
    return account;
  };
  const owner=hire("owner"),manager=hire("manager"),worker=hire("dishwasher");
  if (!npc) db.prepare("UPDATE restaurants SET is_npc=0,owner_character_id=? WHERE id=?").run(owner.characterId,house.id);
  const shiftId=live.openShift(house.id,null).id;
  const join=(account,roleId)=>live.join(account,shiftId,{kind:"employee",roleId});
  join(manager,"manager");
  join(worker,"dishwasher");
  const act=(account,action="list",itemId=nozzle)=>closet(db,reg,account.characterId,{shiftId,action,itemId});
  const entry=(account,itemId=nozzle)=>act(account).stock.find(item=>item.id===itemId);
  const treasury=()=>db.prepare("SELECT treasury_cents FROM restaurants WHERE id=?").get(house.id).treasury_cents;
  return {db,live,house:house.id,owner,manager,worker,shiftId,act,entry,join,treasury};
}

test("only on-duty management can spend restaurant money and personal items cannot be stocked",t=>{
  const {db,house,owner,manager,worker,act,entry,join,treasury}=setup(t);
  const wallets=()=>[owner,manager,worker].map(account=>getInventoryState(db,account).cashCents);
  const funds=treasury(),cash=wallets();
  assert.equal(act(worker).treasuryCents,null);
  assert.equal(entry(worker).total,0);
  assert.throws(()=>act(owner,"buy"),{status:403}); // off the clock
  assert.throws(()=>act(worker,"buy"),{status:403});
  assert.throws(()=>act(manager,"buy","server-click-pen"),{status:400});
  assert.equal(treasury(),funds);
  join(owner,"server");
  assert.equal(act(owner).manage,true);
  act(owner,"buy");
  act(manager,"buy");
  const price=reg.roleEquipmentById.get(nozzle).priceCents;
  assert.equal(treasury(),funds-2*price);
  assert.equal(entry(worker).available,2);
  assert.deepEqual(wallets(),cash);
  assert.equal(db.prepare("SELECT SUM(amount_cents) AS n FROM ledger_entries WHERE restaurant_id=? AND category='closet-purchase'").get(house).n,-2*price);
  for(const account of [owner,manager,worker]) {
    assert.deepEqual(getInventoryState(db,account).ownedItems,[]);
    assert.equal(personalCosts(db,reg,account.characterId).totalCents,0);
  }
  db.prepare("UPDATE restaurants SET treasury_cents=0 WHERE id=?").run(house);
  assert.throws(()=>act(manager,"buy"),{status:409});
  assert.equal(entry(worker).total,2);
  assert.equal(treasury(),0);
});

test("each copy has one borrower and tools return on a duty change, clock-out or shift close",t=>{
  const {db,live,worker,manager,act,entry,join,shiftId}=setup(t);
  act(manager,"buy");
  act(manager,"buy",soap);
  act(worker,"borrow");
  assert.equal(entry(worker).mine,true);
  assert.equal(entry(manager).available,0);
  assert.throws(()=>act(manager,"borrow"),{status:409});
  assert.throws(()=>act(manager,"return"),{status:409});
  const stats=role=>gearForAction(db,reg,worker.characterId,role,shiftId).stats;
  assert.deepEqual(stats("dishwasher"),reg.roleEquipmentById.get(nozzle).roleStats.dishwasher);
  assert.deepEqual(stats("cook"),{});
  assert.deepEqual(gearForAction(db,reg,worker.characterId,"dishwasher").stats,{});
  assert.deepEqual(live.snapshot(shiftId).presences.find(p=>p.characterId===worker.characterId).equippedItemIds,[nozzle]);
  act(manager,"borrow",soap);
  assert.throws(()=>act(worker,"borrow",soap),{status:409});
  assert.equal(entry(worker).mine,true); // A failed swap keeps the worker's tool.
  act(manager,"return",soap);
  act(worker,"borrow",soap);
  assert.equal(entry(manager).available,1);
  join(worker,"cook");
  assert.equal(entry(manager,soap).available,1);
  act(worker,"borrow");
  live.leave(worker,shiftId);
  assert.equal(entry(manager).available,1);
  assert.throws(()=>act(worker),{status:403});
  act(manager,"borrow");
  db.prepare("UPDATE service_shifts SET state='closed' WHERE id=?").run(shiftId);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM house_stock WHERE borrower IS NOT NULL").get().n,0);
  assert.throws(()=>act(manager),{status:403});
});

test("the restaurant pays only for time owned, with no extra charges for loans",t=>{
  const {db,house,manager,worker,act,treasury}=setup(t);
  // Isolate the closet from this map's prebuilt furniture and land.
  db.exec("SAVEPOINT before_closet");
  const baseline=settleHouseStock(db,reg,house,period,end);
  db.exec("ROLLBACK TO before_closet; RELEASE before_closet");
  t.mock.timers.tick((end-start)/2);
  act(manager,"buy");
  act(manager,"buy");
  act(worker,"borrow");
  act(worker,"return");
  act(manager,"borrow");
  const assets=db.prepare("SELECT * FROM house_assets WHERE restaurant_id=? AND source='house_stock'").all(house);
  assert.equal(assets.length,2);
  assert.ok(assets.every(asset=>asset.acquired_at===Date.now() && asset.released_at===null && asset.sku===nozzle));
  const cash=treasury();
  t.mock.timers.tick((end-start)/2);
  const billed=settleHouseStock(db,reg,house,period,end);
  assert.equal(billed-baseline,reg.roleEquipmentById.get(nozzle).monthlyCents); // two half months
  assert.equal(treasury(),cash-billed);
  assert.equal(personalCosts(db,reg,manager.characterId,period).totalCents,0);
  assert.equal(personalCosts(db,reg,worker.characterId,period).totalCents,0);
});

test("NPC closets seed durable tools once, excluding personal gear and consumables",t=>{
  const {act,entry,worker,manager}=setup(t,true);
  assert.equal(entry(worker).available,1);
  assert.equal(entry(manager).total,1);
  assert.equal(entry(worker,soap).total,0);
  assert.equal(entry(worker,"high-tide-tool").total,0);
  assert.throws(()=>act(worker,"buy","high-tide-tool"),{status:403});
  act(manager,"buy","high-tide-tool");
  assert.equal(entry(worker,"high-tide-tool").available,1);
  assert.equal(entry(worker,"server-palate-mints"),undefined);
  act(worker,"borrow");
  assert.equal(entry(manager).available,0);
});

test("one restaurant timer serves all shifts without using anyone's inventory or loan slot",t=>{
  const {db,live,house,manager,worker,owner,join,act,treasury,shiftId}=setup(t);
  const timer=act(worker).eggTimer;
  const kitchen=()=>live.snapshot(shiftId).kitchen;
  assert.equal(kitchen().timerSource,null);
  assert.equal(act(worker).timerSource,null);
  assert.equal(timer.priceCents,5900);
  assert.equal(timer.monthlyCents,118);
  assert.equal(act(worker).stock.some(i=>i.id===timer.id),false);
  assert.throws(()=>act(owner,"timer"),{status:403});
  assert.throws(()=>act(worker,"timer"),{status:403});
  join(owner,"server");
  act(manager,"buy");
  act(owner,"borrow");
  const funds=treasury();
  const personal=()=>getInventoryState(db,owner);
  const before=personal();
  assert.equal(act(owner,"timer").timerSource,"house");
  assert.equal(kitchen().timerSource,"house");
  assert.equal(act(manager).timerSource,"house");
  assert.equal(act(owner).stock.find(i=>i.id===nozzle).mine,true);
  assert.deepEqual(personal(),before);
  assert.throws(()=>act(manager,"timer"),{status:409});
  assert.throws(()=>act(manager,"buy",timer.id),{status:409});
  assert.throws(()=>act(worker,"borrow",timer.id),{status:400});
  assert.throws(()=>act(worker,"return",timer.id),{status:400});
  assert.equal(treasury(),funds-timer.priceCents);
  const copies=db.prepare("SELECT * FROM house_stock WHERE item_id=? AND restaurant_id=?").all(timer.id,house);
  assert.equal(copies.length,1);
  assert.equal(copies[0].borrower,null);
  assert.equal(copies[0].shift_id,null);
  const ledger=db.prepare("SELECT * FROM ledger_entries WHERE reference_id=?").all(copies[0].id);
  assert.equal(ledger.length,1);
  assert.equal(ledger[0].amount_cents,-timer.priceCents);
  assert.equal(db.prepare("SELECT sku FROM house_assets WHERE source='house_stock' AND unit=?").get(copies[0].id).sku,timer.id);
  db.prepare("UPDATE service_shifts SET state='closed' WHERE id=?").run(shiftId);
  const next=live.openShift(house,null).id;
  assert.notEqual(next,shiftId);
  assert.equal(live.snapshot(next).kitchen.timerSource,"house");
});

test("working premium and iconic grills include the alarm, with a purchased timer retained as backup",t=>{
  const {db,live,house,manager,act,treasury,shiftId}=setup(t);
  const change=db.prepare("UPDATE object_instances SET definition_id=?,state=?,wear=? WHERE id=?");
  const range=db.prepare("SELECT id FROM object_instances WHERE restaurant_id=? AND definition_id='range'").get(house).id;
  const source=()=>live.snapshot(shiftId).kitchen.timerSource;
  const start=treasury();
  for(const sku of ["six-burner-range","craftsman-restaurant-range","precision-restaurant-range","hospitality-plancha-griddle"]){
    change.run(sku,"placed",0,range);
    assert.equal(source(),"built-in");
    assert.equal(act(manager).timerSource,"built-in");
    assert.throws(()=>act(manager,"timer"),{status:409});
    change.run(sku,"broken",0,range);
    assert.equal(source(),null);
    change.run(sku,"placed",100,range);
    assert.equal(source(),null);
  }
  change.run("plancha-commercial","placed",0,range);
  assert.equal(source(),null);
  assert.equal(treasury(),start);
  db.prepare("UPDATE restaurants SET treasury_cents=0 WHERE id=?").run(house);
  assert.throws(()=>act(manager,"timer"),{status:409});
  assert.equal(source(),null);
  db.prepare("UPDATE restaurants SET treasury_cents=? WHERE id=?").run(start,house);
  act(manager,"timer");
  change.run("six-burner-range","placed",0,range);
  assert.equal(source(),"built-in");
  change.run("six-burner-range","broken",100,range);
  assert.equal(source(),"house");
});
