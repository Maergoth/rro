import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import test from "node:test";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase,transaction} from "../dist/server/database.js";
import {LiveService} from "../dist/server/live-service.js";
import {DEFAULT_RATES} from "../dist/server/payroll.js";
import {drawLoot,earnShiftLoot,rollShiftLoot,lootOffers,decideLoot,gradeChances,rewardProgress} from "../dist/server/shift-loot.js";

const reg=loadContent(), all=reg.content.roleEquipment.items;
const roles=Object.keys(reg.content.roleEquipment.roleSlots);
const roll=(items,quality,percentile,index=0)=>{
  const results=quality===null?[index]:[percentile,index];
  return drawLoot(items,quality,max=>{
    const n=results.shift();
    assert.ok(n>=0 && n<max);
    return n;
  });
};

test("per-hour chances are disjoint and every miss gives a discounted blue for every role",()=>{
  assert.equal(roles.length,7);
  for(const role of roles){
    const items=all.filter(item=>item.allowedRoleIds.includes(role) && item.requiredRoleLevel===1);
    assert.ok(items.filter(item=>!item.restaurantOnly && item.rarity==="blue").length>=2,role);
    for(const [score,purple,orange] of [[0,0,0],[85.9,0,0],[86,1,0],[95,10,0],[96,11,1],[100,15,5],[200,15,5]]){
      const counts={blue:0,purple:0,orange:0};
      for(let i=0;i<100;i++){
        const {item,priceCents,discountPercent}=roll(items,score,i);
        assert.equal(item.restaurantOnly,false);
        ++counts[item.rarity];
        assert.equal(discountPercent,item.rarity==="blue"?25:0);
        assert.equal(priceCents,Math.round(item.priceCents*(100-discountPercent)/100));
        if(item.lootOnly)assert.deepEqual(Object.values(item.roleStats[role]),[item.rarity==="orange"?30:22.5]);
      }
      assert.deepEqual(counts,{blue:100-purple-orange,purple,orange},role+" "+score);
    }
    // Slot zero draws from every eligible shop SKU, never a premium roll.
    for(const [n,stock] of items.filter(i=>!i.restaurantOnly && !i.lootOnly).entries()){
      const offer=roll(items,null,0,n);
      assert.equal(offer.item.id,stock.id);
      assert.equal(offer.discountPercent,stock.rarity==="green"?35:25);
    }
  }
  for(const rarity of ["purple","orange"]){
    const prices=all.filter(i=>i.rarity===rarity).map(i=>i.priceCents);
    assert.ok(Math.min(...prices)<=3000);
    assert.ok(Math.max(...prices)>5000);
  }
  assert.equal(drawLoot([],null),null);
  for (const score of [null,80,100]) assert.equal(drawLoot(all.filter(i=>i.restaurantOnly),score),null);
});

function setup(t) {
  t.mock.timers.enable({apis:["Date"],now:Date.parse("2027-03-12T12:00:00Z")});
  const db=createDatabase(":memory:",reg),live=new LiveService(db,reg,1,1);
  t.after(()=>{live.stop();db.close()});
  const {account}=signup(db,reg,{username:"role_test",email:"role@example.invalid",displayName:"Lee",password:randomUUID()});
  const worker=account.characterId;
  const house=db.prepare("SELECT id,region_id FROM restaurants WHERE is_npc=1 AND build_width>0 LIMIT 1").get();
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
    .run(randomUUID(),worker,house.id,house.region_id,"cook",Date.now());
  const shift=live.openShift(house.id,null,1,3).id;
  const join=()=>live.join(account,shift,{kind:"employee",roleId:"cook"});
  const leave=()=>live.leave(account,shift);
  const offers=()=>lootOffers(db,reg,worker);
  const progress=()=>rewardProgress(db,shift,worker);
  return {db,live,account,worker,shift,join,leave,offers,progress};
}

test("score all steps, include burns, exclude time away and award each new hour independently",t=>{
  const {db,account,worker,shift,join,leave,offers,progress}=setup(t);
  const advance=minutes=>t.mock.timers.tick(minutes*60000);
  join();
  earnShiftLoot(db,shift,worker,"cook","cook",99);
  earnShiftLoot(db,shift,worker,"cook","cook",94);
  assert.deepEqual(progress(),{...gradeChances(96),quality:96,basis:"quality",hours:0,tables:0,tipCents:0,wagesCents:0});
  advance(30);leave();
  const first=offers()[0];
  assert.equal(first.kind,"discount");
  assert.equal(first.wagesCents,DEFAULT_RATES.cook/2);
  assert.equal(first.item.lootOnly,false);
  assert.equal(offers().length,1);
  advance(15);join();advance(29);
  assert.equal(progress().hours,0);
  advance(1);
  assert.equal(progress().hours,1);
  assert.equal(progress().wagesCents,DEFAULT_RATES.cook);
  earnShiftLoot(db,shift,worker,"cook","cook",5,true);
  assert.equal(progress().quality,66);
  leave();
  assert.equal(offers()[0].id,first.id);
  assert.equal(offers()[1].item.rarity,"blue");
  assert.equal(offers()[1].discountPercent,25);
  const pass=decideLoot(db,reg,account,{action:"pass",id:first.id});
  assert.deepEqual(pass.lootOffers,offers());
  const second=offers()[0];
  join();advance(60);leave();
  assert.deepEqual(offers().map(o=>o.hour),[1,2]);
  assert.equal(offers()[0].id,second.id);
  const again=transaction(db,()=>{rollShiftLoot(db,reg,shift);return offers()});
  assert.deepEqual(again,offers());
  assert.equal(again.length,2);
  assert.notEqual(again[1].id,second.id);
});

test("two working hours yield two blue opportunities plus the guaranteed discount, even on already-owned items",t=>{
  const {db,account,worker,shift,join,leave,offers}=setup(t);
  join();
  earnShiftLoot(db,shift,worker,"cook","cook",85);
  for(const item of all.filter(i=>i.allowedRoleIds.includes("cook")))
    db.prepare("INSERT INTO character_inventory(character_id,item_id,quantity,acquired_at,updated_at) VALUES(?,?,?,?,?)")
      .run(worker,item.id,item.stackLimit,Date.now(),Date.now());
  t.mock.timers.tick(7200000);
  leave();
  const [sale,first,second]=offers();
  assert.equal(sale.hour,0);
  assert.equal(sale.kind,"discount");
  assert.deepEqual([first,second].map(i=>i.item.rarity),["blue","blue"]);
  let cash=reg.startingCashCents+2*DEFAULT_RATES.cook;
  for(const offer of [second,first,sale]){
    const shown=offers().find(i=>i.id===offer.id);
    assert.ok(shown.ownedQuantity>=1);
    const choose=()=>decideLoot(db,reg,account,{id:offer.id,action:"buy",priceCents:1,quantity:100});
    const res=choose();
    cash-=shown.priceCents;
    assert.equal(res.cashCents,cash);
    assert.equal(res.inventory.ownedItems.find(i=>i.itemId===offer.item.id).quantity,shown.ownedQuantity+1);
    assert.deepEqual(choose(),res);
  }
  assert.deepEqual(offers(),[]);
});

test("a worker who joins just after opening still earns the hour at scheduled close",t=>{
  const {db,worker,shift,join,progress}=setup(t);
  const end=db.prepare("SELECT closes_at AS t FROM service_shifts WHERE id=?").get(shift).t;
  t.mock.timers.tick(25000);join();
  earnShiftLoot(db,shift,worker,"cook","cook",90);
  t.mock.timers.tick(end-Date.now()-1000);
  assert.equal(progress().hours,2);
  t.mock.timers.tick(1000);
  assert.equal(progress().hours,3);
});
