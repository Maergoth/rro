import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import test from "node:test";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {train} from "../dist/server/training.js";
import {buyStartingCar} from "../dist/server/starting-car.js";
import {manageInventory,personalInventory} from "../dist/server/personal-inventory.js";
import {changeStyle} from "../dist/server/style-shop.js";

const reg=loadContent();
function fixture(t){
  const db=createDatabase(":memory:",reg);
  t.after(()=>db.close());
  const {account}=signup(db,reg,{username:"gear_bag",displayName:"Reese",email:"gear@example.invalid",password:randomUUID()+"AA9!"});
  const id=account.characterId;
  train(db,reg,id,{starter:true,points:1,skills:["server-timing-1"],strengths:Array(5).fill("dexterity")});
  buyStartingCar(db,reg,id,{bike:true});
  const read=()=>personalInventory(db,account);
  const apply=(action,itemId,options={})=>manageInventory(db,reg,account,{revision:read().draftRevision,action,itemId,...options});
  const grant=(itemId,count=1)=>db.prepare("INSERT INTO character_inventory VALUES(?,?,?,0,0)").run(id,itemId,count);
  const buy=itemId=>changeStyle(db,id,{action:"buy",itemId});
  return {read,apply,grant,buy};
}

test("personal grid persists free placement, keeps wear separate and rejects stale or overlapping moves",t=>{
  const {read,apply,buy}=fixture(t);
  for(const id of ["towel","lucky-coin","socks"])buy(id);
  const start=read();
  assert.equal(start.styleShop.catalog,undefined);
  const first=apply("equip","towel",{x:2,y:1});
  assert.throws(()=>apply("equip","lucky-coin",{x:0,y:0,revision:start.draftRevision}),/changed/);
  assert.throws(()=>apply("equip","lucky-coin",{x:3,y:2}),/fit/);
  assert.throws(()=>apply("equip","towel",{x:3,y:0}),/fit/);
  assert.throws(()=>apply("equip","socks",{x:1,y:1}),/own slot/);
  assert.throws(()=>apply("equip","top-1"),/wardrobe/);
  assert.throws(()=>apply("buy","socks"),/inventory action/);
  assert.deepEqual(read(),first);
  apply("equip","lucky-coin",{x:0,y:0});
  apply("equip","towel",{x:1,y:0});
  const next=apply("equip","socks");
  assert.deepEqual(next.styleShop.carried,[{itemId:"lucky-coin",x:0,y:0},{itemId:"towel",x:1,y:0}]);
  assert.ok(next.appearance.accessories.includes("socks"));
  assert.deepEqual(apply("unequip","towel").styleShop.carried,[{itemId:"lucky-coin",x:0,y:0}]);
  assert.equal(read().cashCents,start.cashCents);
});

test("single-action equipment swaps roll back in full and use exactly one boost per receipt",t=>{
  const {read,apply,grant}=fixture(t);
  const pen="server-click-pen",replacement="owner-tasting-notebook",mints="server-palate-mints";
  const slot={roleId:"server",slotId:"server-order"};
  grant(pen);
  const saved=apply("equip",pen,slot);
  assert.throws(()=>apply("unequip",replacement,slot),/changed/);
  assert.throws(()=>apply("equip",replacement,{...slot,replaceId:pen}),/Purchase/);
  assert.deepEqual(read(),saved);
  grant(replacement);
  assert.equal(apply("equip",replacement,{...slot,replaceId:pen}).loadouts[0].itemId,replacement);
  assert.deepEqual(apply("unequip",replacement,slot).loadouts,[]);
  grant(mints,2);
  const order={roleId:"server",expectedQuantity:2,revision:read().draftRevision,quantity:2};
  const used=apply("use",mints,order);
  assert.equal(used.ownedItems.find(x=>x.itemId===mints).quantity,1);
  assert.equal(used.queuedBoosts[0].quantity,1);
  assert.throws(()=>apply("use",mints,order),/changed/);
  assert.throws(()=>apply("use",mints,{...order,revision:used.draftRevision}),/changed/);
  assert.deepEqual(read(),used);
});
