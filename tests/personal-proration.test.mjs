import assert from "node:assert/strict";
import test from "node:test";
import {signup} from "../dist/server/auth.js";
import {worldDate} from "../dist/server/calendar.js";
import {closeMonths,startOver} from "../dist/server/career.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase,transaction} from "../dist/server/database.js";
import {purchaseInventoryItem,useInventoryItem} from "../dist/server/inventory-service.js";
import {personalUpkeep} from "../dist/server/personal-upkeep.js";
import {monthBounds,prorate} from "../dist/server/proration.js";

const reg=loadContent();
const febStart=Date.parse("2027-02-01T05:00:00Z"),day=86_400_000;
function fixture(t) {
  t.mock.timers.enable({apis:["Date"],now:febStart});
  const db=createDatabase(":memory:",reg);
  t.after(()=>db.close());
  const {account}=signup(db,reg,{username:"receipts",email:"receipts@example.invalid",displayName:"Jess",password:"Kitchen2027!"});
  const id=account.characterId;
  return {
    db,account,id,at:d=>t.mock.timers.setTime(febStart+d*day),
    bill:()=>personalUpkeep(db,reg,id),
    wallet:()=>db.prepare("SELECT cash_cents FROM characters WHERE id=?").get(id).cash_cents,
  };
}

test("proration follows New York midnights, leap days and both daylight saving transitions",()=>{
  for(const [date,hours] of [["2028-02-01T05:00:00Z",29*24],["2027-03-01T05:00:00Z",31*24-1],["2027-11-01T04:00:00Z",30*24+1]]) {
    const start=Date.parse(date),period=worldDate(start).period,end=start+hours*3_600_000;
    assert.deepEqual(monthBounds(period),{start,end});
    assert.equal(prorate(101,period,start+(end-start)/2),51);
    assert.equal(prorate(101,period,start-day,end+day),101);
    assert.equal(prorate(101,period,end),0);
    assert.equal(prorate(101,period,start-day,start),0);
  }
});

test("stack purchases and partial and full use accrue only for time owned, even with zero stock at close",t=>{
  const {db,account,at,wallet,bill}=fixture(t);
  const mint={itemId:"server-palate-mints",roleId:"server"};
  const buy=quantity=>purchaseInventoryItem(db,reg,account,{...mint,quantity});
  const use=quantity=>useInventoryItem(db,reg,account,{...mint,quantity});
  buy(2);
  at(7); buy(1);
  at(14); use(2);
  at(21); use(1);
  // At seven cents per copy, 2, 3, 1, 0 units over four equal periods
  // produce 10.5 cents of exposure. Round once for the entire stack.
  assert.equal(bill().totalCents,0);
  assert.equal(bill().projectedCents,11);
  const cash=wallet();
  at(28); closeMonths(db,reg); closeMonths(db,reg);
  assert.equal(wallet(),cash-11);
  assert.equal(bill().last.billedCents,11);
  assert.equal(bill().last.items[0].quantity,3);
  at(59); closeMonths(db,reg);
  assert.equal(bill().last.billedCents,0);
  assert.equal(wallet(),cash-11);
});

test("a half month charges parked cars, worn and stored items once, with atomic rollback and no carryover on reset",t=>{
  const {db,id,at,wallet,bill}=fixture(t);
  const style=item=>db.prepare("INSERT INTO style_items(character_id,item_id,price_cents) VALUES(?,?,0)").run(id,item);
  at(14);
  assert.throws(()=>transaction(db,()=>{style("nose-ring");throw Error("cancel");}),/cancel/);
  style("towel");
  style("shoes-1");
  db.prepare("UPDATE style_items SET x=0,y=0,slot='towel' WHERE character_id=? AND item_id='towel'").run(id);
  db.prepare("INSERT INTO personal_vehicles(character_id,sku,monthly_cents) VALUES(?,'puddlejumper-city-car-00',5000)").run(id);
  db.prepare("UPDATE personal_vehicles SET selected=1 WHERE character_id=?").run(id);
  assert.equal(bill().totalCents,5210);
  assert.equal(bill().projectedCents,2605);
  at(28); style("nose-ring"); // Bought at March midnight, before catch-up.
  const cash=wallet();
  at(59); closeMonths(db,reg);
  assert.equal(wallet(),cash-2605-5258);
  assert.deepEqual(db.prepare("SELECT billed_cents FROM personal_statements ORDER BY period").all().map(row=>row.billed_cents),[2605,5258]);
  startOver(db,reg,id,{confirm:"START OVER",generation:1});
  assert.equal(bill().totalCents,0);
  assert.equal(bill().last,null);
  at(90); closeMonths(db,reg);
  assert.equal(bill().last.paidCents,0);
});
