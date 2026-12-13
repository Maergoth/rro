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

const reg=loadContent();
const car={sku:"switchback-rally-hatch-00"};
const starter={starter:true,points:5,strengths:["memory","empathy"],
  skills:["cook-fundamental-1","server-fundamental-1","server-fundamental-2","cook-fundamental-2","owner-fundamental-1"]};

function fixture(t,file=false) {
  t.mock.timers.enable({apis:["Date"],now:Date.parse("2027-01-31T17:00:00Z")});
  const dir=file?mkdtempSync(join(tmpdir(),"rro-upkeep-")):null;
  const path=dir?join(dir,"career.sqlite"):":memory:";
  let db=createDatabase(path,reg);
  t.after(()=>{db.close();if(dir)rmSync(dir,{recursive:true,force:true});});
  const {account}=signup(db,reg,{username:"shopper",email:"shopper@example.invalid",displayName:"Scout",password:"Restaurant2026!"});
  const id=account.characterId;
  const info=()=>personalUpkeep(db,reg,id);
  const cash=()=>db.prepare("SELECT cash_cents FROM characters WHERE id=?").get(id).cash_cents;
  const count=()=>db.prepare("SELECT COUNT(*) n FROM personal_statements WHERE character_id=?").get(id).n;
  assert.equal(cash(),1_000_000);
  assert.deepEqual(info(),{period:worldDate().period,totalCents:0,items:[],last:null});
  train(db,reg,id,starter,"test61"); // Fixed lot containing the six-year-old Switchback.
  buyStartingCar(db,reg,id,car);
  assert.equal(info().totalCents,7600);
  return {db,account,id,cash,info,count,
    reopen:()=>{db.close();db=createDatabase(path,reg);return db;},
    at:stamp=>{t.mock.timers.setTime(Date.parse(stamp));catchUp(db,reg);}};
}

test("monthly receipt includes stored styles and gear, carried accessories, stacks and both cars once",t=>{
  const {db,account,id,cash,info,count,at}=fixture(t);
  for(const item of [...styleCatalog,...reg.content.roleEquipment.items])
    assert.equal(item.monthlyCents,Math.round(item.priceCents/50),item.id);
  const shop=(action,itemId)=>transaction(db,()=>changeStyle(db,id,{action,itemId}));
  for(const itemId of ["top-1","shoes-1","towel","timer"])shop("buy",itemId);
  db.prepare("INSERT INTO style_items(character_id,item_id,price_cents) VALUES(?,'hair-23',15000)").run(id);
  shop("equip","timer");
  const pen={itemId:"server-click-pen",roleId:"server"};
  const mints={itemId:"server-palate-mints",roleId:"server",quantity:3};
  purchaseInventoryItem(db,reg,account,pen);
  purchaseInventoryItem(db,reg,account,mints);
  equipInventoryItem(db,reg,account,{...pen,slotId:"server-order"});
  garage(db,reg,account,{action:"buy",sku:"puddlejumper-city-car-00"});
  const before=cash(),bill=info();
  assert.deepEqual(Object.fromEntries(bill.items.map(item=>[item.id,item.monthlyCents])),{
    "top-1":190,"shoes-1":150,towel:60,timer:108,[pen.itemId]:18,[mints.itemId]:21,
    [car.sku]:7600,"puddlejumper-city-car-00":1650});
  assert.equal(bill.totalCents,9797);
  at("2027-02-01T04:59:59Z");
  assert.equal(cash(),before);
  assert.equal(count(),0);
  at("2027-02-01T05:00:00Z");
  assert.equal(cash(),before-9797);
  assert.deepEqual(info().last,{period:bill.period,billedCents:9797,paidCents:9797,shortfallCents:0,
    closingCents:before-9797,items:bill.items});
  useInventoryItem(db,reg,account,mints);
  assert.deepEqual(info().last.items,bill.items);
  assert.equal(info().totalCents,9776);
  at("2027-04-01T04:00:00Z"); // April midnight in daylight time
  assert.equal(cash(),before-9797-2*9776);
  assert.equal(count(),3);
  assert.equal(info().last.period,bill.period+2);
  assert.equal(careerStatus(db,id).last.closingCents,cash());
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
  assert.equal(cash(),before-15200);
  const receipt=info().last;
  const resumed=reopen();
  at("2027-06-03T17:00:00Z");
  assert.deepEqual(info().last,receipt);
  assert.equal(cash(),before-15200);
  startOver(resumed,reg,id,{generation:1,confirm:"START OVER"});
  assert.equal(cash(),1_000_000);
  assert.deepEqual(info(),{period:worldDate().period,totalCents:0,items:[],last:null});
  at("2027-07-01T17:00:00Z");
  assert.equal(info().last.paidCents,0);
  assert.equal(cash(),1_000_000);
});

test("capped personal upkeep does not debit the owner's treasury or count as business failure",t=>{
  const {db,account,id,cash,info}=fixture(t);
  const house=foundRestaurant(db,reg,account,{name:"Cedar House",regionId:"us-mid-atlantic",site:69,finance:true}).id;
  const treasury=()=>db.prepare("SELECT treasury_cents FROM restaurants WHERE id=?").get(house).treasury_cents;
  const before=treasury();
  db.prepare("UPDATE characters SET cash_cents=100 WHERE id=?").run(id);
  closeMonths(db,reg,Date.parse("2027-02-01T05:00:00Z"));
  assert.equal(cash(),0);
  assert.equal(info().last.paidCents,100);
  assert.equal(info().last.shortfallCents,7500);
  assert.equal(treasury(),before);
  assert.equal(careerStatus(db,id).streak,0);
  assert.equal(careerStatus(db,id).last.closingCents,before);
  db.prepare("UPDATE characters SET cash_cents=20000 WHERE id=?").run(id);
  closeMonths(db,reg,Date.parse("2027-04-01T04:00:00Z"));
  assert.equal(cash(),20000-2*7600);
  assert.equal(treasury(),before);
});

test("employee solvency uses the post-upkeep balance, and a failed close rolls back all debits",t=>{
  const {db,id,cash,info,count}=fixture(t);
  db.prepare("UPDATE characters SET cash_cents=7600 WHERE id=?").run(id);
  db.exec("CREATE TRIGGER abort_close BEFORE INSERT ON career_statements BEGIN SELECT RAISE(ABORT,'interrupted'); END;");
  const close=()=>closeMonths(db,reg,Date.parse("2027-02-01T05:00:00Z"));
  assert.throws(close,/interrupted/);
  assert.equal(info().last,null);
  assert.equal(cash(),7600);
  db.exec("DROP TRIGGER abort_close");
  close();
  close();
  assert.equal(cash(),0);
  assert.equal(count(),1);
  assert.equal(careerStatus(db,id).streak,1);
});

test("walking is free and an unresolved transport choice reserves no cash",t=>{
  const {db,id,cash,info,at}=fixture(t);
  startOver(db,reg,id,{generation:1,confirm:"START OVER"});
  db.prepare("INSERT INTO style_items(character_id,item_id,price_cents) VALUES(?,'towel',0)").run(id);
  db.prepare("UPDATE characters SET cash_cents=180010 WHERE id=?").run(id);
  train(db,reg,id,starter);
  at("2027-02-01T05:00:00Z");
  assert.equal(info().last.paidCents,60);
  assert.equal(cash(),179950);
  buyStartingCar(db,reg,id,{walk:true});
  assert.equal(cash(),179950);
  assert.equal(info().totalCents,60);
});
