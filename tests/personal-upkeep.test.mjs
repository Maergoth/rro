import assert from "node:assert/strict";
import {mkdtempSync,rmSync} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";
import test from "node:test";
import {signup} from "../dist/server/auth.js";
import {worldDate} from "../dist/server/calendar.js";
import {careerStatus,closeMonths,startOver} from "../dist/server/career.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase,transaction} from "../dist/server/database.js";
import {equipInventoryItem,purchaseInventoryItem,useInventoryItem} from "../dist/server/inventory-service.js";
import {foundRestaurant} from "../dist/server/layout-service.js";
import {catchUp} from "../dist/server/operations.js";
import {personalUpkeep} from "../dist/server/personal-upkeep.js";
import {buyStartingCar} from "../dist/server/starting-car.js";
import {changeStyle,styleCatalog} from "../dist/server/style-shop.js";
import {garage} from "../dist/server/supplier.js";
import {train} from "../dist/server/training.js";
import {ensureResidence} from "../dist/server/housing.js";

const reg=loadContent();
const car={sku:"boardwalk-surf-wagon-00"};
function buyCityCar(db,account){
  const now=8*21600000;
  const stock=garage(db,reg,account,{action:"view"},now);
  return garage(db,reg,account,{action:"buy",revision:stock.revision,financing:"cash",
    ...stock.offers.find(v=>v.sku==="puddlejumper-city-car-00")},now);
}
const wagonRate=2815,cityRate=4375;
const starter={starter:true,points:1,strengths:["dexterity","dexterity","luck","stamina","intellect"],
  skills:["cook-fundamental-1"]};

function fixture(t,file=false) {
  t.mock.timers.enable({apis:["Date"],now:Date.parse("2027-01-01T05:00:00Z")});
  const dir=file?mkdtempSync(join(tmpdir(),"rro-upkeep-")):null;
  const path=dir?join(dir,"career.sqlite"):":memory:";
  let db=createDatabase(path,reg);
  t.after(()=>{db.close();if(dir)rmSync(dir,{recursive:true,force:true});});
  const {account}=signup(db,reg,{username:"shopper",email:"shopper@example.invalid",displayName:"Scout",password:"Restaurant2026!"});
  const id=account.characterId;
  const info=()=>personalUpkeep(db,reg,id);
  const cash=()=>db.prepare("SELECT cash_cents FROM characters WHERE id=?").get(id).cash_cents;
  const count=()=>db.prepare("SELECT COUNT(*) n FROM personal_statements WHERE character_id=?").get(id).n;
  assert.equal(cash(),500_000);
  assert.deepEqual(info(),{period:worldDate().period,totalCents:0,items:[],last:null});
  train(db,reg,id,starter,"test61");
  buyStartingCar(db,reg,id,car);
  assert.equal(cash(),450_000);
  assert.equal(info().totalCents,wagonRate);
  // These later-career cases cover multiple cars, ownership and months of bills.
  db.prepare("UPDATE characters SET cash_cents=? WHERE id=?").run(750_000,id);
  return {db,account,id,cash,info,count,
    reopen:()=>{db.close();db=createDatabase(path,reg);return db;},
    at:stamp=>{t.mock.timers.setTime(Date.parse(stamp));catchUp(db,reg);}};
}

test("monthly receipt includes stored styles and gear, carried accessories, stacks and both cars once",t=>{
  const {db,account,id,cash,info,count,at}=fixture(t);
  ensureResidence(db,id,Date.now());
  for(const item of [...styleCatalog,...reg.content.roleEquipment.items])
    assert.equal(item.monthlyCents,Math.round(item.priceCents/(item.id==="top-2"?100:50)),item.id);
  const shop=(action,itemId)=>transaction(db,()=>changeStyle(db,id,{action,itemId}));
  for(const itemId of ["top-1","shoes-1","towel","timer"])shop("buy",itemId);
  db.prepare("INSERT INTO style_items(character_id,item_id,price_cents) VALUES(?,'hair-23',15000)").run(id);
  shop("equip","timer");
  const pen={itemId:"server-click-pen",roleId:"server"};
  const mints={itemId:"server-palate-mints",roleId:"server",quantity:3};
  purchaseInventoryItem(db,reg,account,pen);
  purchaseInventoryItem(db,reg,account,mints);
  equipInventoryItem(db,reg,account,{...pen,slotId:"server-order"});
  buyCityCar(db,account);
  const before=cash(),bill=info();
  assert.deepEqual(Object.fromEntries(bill.items.map(item=>[item.id,item.monthlyCents])),{
    "top-1":190,"shoes-1":150,towel:60,timer:108,[pen.itemId]:18,[mints.itemId]:21,
    [car.sku]:wagonRate,"puddlejumper-city-car-00":cityRate});
  const full=wagonRate+cityRate+547;
  assert.equal(bill.totalCents,full);
  at("2027-02-01T04:59:59Z");
  assert.equal(cash(),before);
  assert.equal(count(),0);
  at("2027-02-01T05:00:00Z");
  assert.equal(cash(),before-full);
  assert.deepEqual(info().last,{period:bill.period,billedCents:full,paidCents:full,shortfallCents:0,
    closingCents:before-full,items:bill.items});
  useInventoryItem(db,reg,account,mints);
  assert.deepEqual(info().last.items,bill.items);
  assert.equal(info().totalCents,full-21);
  at("2027-04-01T04:00:00Z"); // April midnight in daylight time
  assert.equal(cash(),before-full-2*(full-21));
  assert.equal(count(),3);
  assert.equal(info().last.period,bill.period+2);
  assert.equal(careerStatus(db,id).last.closingCents,cash());
});

test("existing starter quotes and legacy garage rates survive migration, month close and reopen",t=>{
  const {db,id,cash,account,info,at,reopen}=fixture(t,true);
  buyCityCar(db,account);
  const before=cash();
  // Simulate the old schema and the original 13-year-old Boardwalk's terms.
  db.prepare("UPDATE starting_car_terms SET age_years=13,monthly_cents=15300 WHERE character_id=?").run(id);
  db.exec("ALTER TABLE personal_vehicles DROP COLUMN monthly_cents; ALTER TABLE personal_vehicles DROP COLUMN paint_seed");
  const current=reopen();
  const locked=info();
  const items=garage(current,reg,account,{action:"view"}).items;
  assert.equal(items.find(v=>v.sku===car.sku).monthlyCents,15300);
  assert.equal(items.find(v=>v.sku==="puddlejumper-city-car-00").monthlyCents,1650);
  assert.equal(locked.items.find(v=>v.id===car.sku).monthlyCents,15300);
  assert.equal(locked.items.find(v=>v.id==="puddlejumper-city-car-00").monthlyCents,1650);
  assert.equal(locked.totalCents,16950);
  assert.equal(cash(),before);
  at("2027-02-01T05:00:00Z");
  const next=reopen();
  const colors=rows=>rows.map(v=>[v.sku,v.paintSeed]).sort();
  assert.ok(items.every(v=>v.paintSeed>0));
  assert.deepEqual(colors(garage(next,reg,account,{action:"view"}).items),colors(items));
  assert.equal(info().totalCents,16950);
  assert.equal(info().last.paidCents,16950);
  assert.equal(cash(),before-16950);
});

test("a legacy personal trip pays the promised split once, freeing the old reservation",t=>{
  const {db,id,cash,reopen}=fixture(t,true);
  const venue=db.prepare("SELECT id,treasury_cents FROM restaurants LIMIT 1").get();
  const before=cash();
  db.prepare("INSERT INTO personal_trips VALUES (?,?,?,?,?,?,?)").run(id,venue.id,car.sku,"lunch",Date.now()+120000,1890,810);
  db.prepare("INSERT INTO parking_reservations VALUES (?,?,?)").run(venue.id,0,"driver:"+id);
  db.prepare("UPDATE personal_vehicles SET parked_at=? WHERE character_id=?").run(venue.id,id);
  for(let i=0;i<2;i++){
    const current=reopen();
    assert.equal(cash(),before+1890);
    assert.equal(current.prepare("SELECT treasury_cents FROM restaurants WHERE id=?").get(venue.id).treasury_cents,venue.treasury_cents+810);
    assert.equal(current.prepare("SELECT 1 FROM personal_trips WHERE character_id=?").get(id),undefined);
    assert.equal(current.prepare("SELECT 1 FROM parking_reservations WHERE occupant=?").get("driver:"+id),undefined);
    assert.equal(current.prepare("SELECT parked_at FROM personal_vehicles WHERE character_id=?").get(id).parked_at,null);
  }
});

test("a legacy save starts in the migration month and relaunch cannot repeat a charge",t=>{
  const {db,id,info,cash,count,at,reopen}=fixture(t,true);
  const before=cash();
  db.prepare("DELETE FROM application_meta WHERE key='personal_upkeep_since'").run();
  t.mock.timers.setTime(Date.parse("2027-04-13T17:00:00Z"));
  reopen();
  at("2027-04-13T17:00:00Z");
  assert.equal(count(),0);
  assert.equal(cash(),before);
  at("2027-06-02T17:00:00Z");
  assert.equal(count(),2);
  assert.equal(cash(),before-2*wagonRate);
  const receipt=info().last;
  const resumed=reopen();
  at("2027-06-03T17:00:00Z");
  assert.deepEqual(info().last,receipt);
  assert.equal(cash(),before-2*wagonRate);
  startOver(resumed,reg,id,{generation:1,confirm:"START OVER"});
  assert.equal(cash(),reg.startingCashCents);
  assert.deepEqual(info(),{period:worldDate().period,totalCents:0,items:[],last:null});
  at("2027-07-01T17:00:00Z");
  assert.equal(info().last.paidCents,0);
  assert.equal(cash(),reg.startingCashCents);
});

test("capped personal upkeep does not debit the owner's treasury or count as business failure",t=>{
  const {db,account,id,cash,info}=fixture(t);
  const house=foundRestaurant(db,reg,account,{name:"Cedar House",regionId:"us-mid-atlantic",finance:true}).id;
  const treasury=()=>db.prepare("SELECT treasury_cents FROM restaurants WHERE id=?").get(house).treasury_cents;
  const before=treasury();
  db.prepare("UPDATE characters SET cash_cents=100 WHERE id=?").run(id);
  closeMonths(db,reg,Date.parse("2027-02-01T05:00:00Z"));
  assert.equal(cash(),0);
  assert.equal(info().last.paidCents,100);
  assert.equal(info().last.shortfallCents,wagonRate-100);
  const houseBalance=()=>before+db.prepare("SELECT coalesce(sum(amount_cents),0) billed FROM ledger_entries WHERE restaurant_id=? AND category='monthly-upkeep'").get(house).billed;
  assert.ok(houseBalance()<before);
  assert.equal(treasury(),houseBalance());
  assert.equal(careerStatus(db,id).streak,0);
  assert.equal(careerStatus(db,id).last.closingCents,houseBalance());
  db.prepare("UPDATE characters SET cash_cents=80000 WHERE id=?").run(id);
  closeMonths(db,reg,Date.parse("2027-04-01T04:00:00Z"));
  assert.equal(cash(),80000-2*wagonRate);
  assert.equal(treasury(),houseBalance());
});

test("employee solvency uses the post-upkeep balance, and a failed close rolls back all debits",t=>{
  const {db,id,cash,info,count}=fixture(t);
  db.prepare("UPDATE characters SET cash_cents=? WHERE id=?").run(wagonRate,id);
  db.exec("CREATE TRIGGER abort_close BEFORE INSERT ON career_statements BEGIN SELECT RAISE(ABORT,'interrupted'); END;");
  const close=()=>closeMonths(db,reg,Date.parse("2027-02-01T05:00:00Z"));
  assert.throws(close,/interrupted/);
  assert.equal(info().last,null);
  assert.equal(cash(),wagonRate);
  db.exec("DROP TRIGGER abort_close");
  close();
  close();
  assert.equal(cash(),0);
  assert.equal(count(),1);
  // Reaching zero on this receipt starts the timer, without a retroactive week.
  assert.equal(careerStatus(db,id).streak,0);
});

test("a used bike is free and an unresolved transport choice reserves no cash",t=>{
  const {db,id,cash,info,at}=fixture(t);
  startOver(db,reg,id,{generation:1,confirm:"START OVER"});
  db.prepare("INSERT INTO style_items(character_id,item_id,price_cents) VALUES(?,'towel',0)").run(id);
  db.prepare("UPDATE characters SET cash_cents=180010 WHERE id=?").run(id);
  train(db,reg,id,starter);
  at("2027-02-01T05:00:00Z");
  assert.equal(info().last.paidCents,60);
  assert.equal(cash(),179950);
  buyStartingCar(db,reg,id,{bike:true});
  assert.equal(cash(),179950);
  assert.equal(info().totalCents,60);
});
