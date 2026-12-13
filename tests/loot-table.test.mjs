import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import test from "node:test";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase,transaction} from "../dist/server/database.js";
import {LiveService} from "../dist/server/live-service.js";
import {drawLoot,earnShiftLoot,rollShiftLoot,pendingLoot,decideLoot} from "../dist/server/shift-loot.js";

const reg=loadContent(), all=reg.content.roleEquipment.items;
const roles=Object.keys(reg.content.roleEquipment.roleSlots);
const roll=(items,percentile,index=0)=>{
  const results=[percentile,index];
  return drawLoot(items,max=>{
    const n=results.shift();
    assert.ok(n>=0 && n<max);
    return n;
  });
};

test("every starting duty has 55 green, 30 blue, 12 purple and 3 orange rolls per 100, independent of pool size",()=>{
  assert.equal(roles.length,7);
  for(const role of roles){
    const items=all.filter(item=>item.allowedRoleIds.includes(role) && item.requiredRoleLevel===1);
    const counts={};
    for(let i=0;i<100;i++){
      const {item,priceCents,discountPercent}=roll(items,i);
      counts[item.rarity]=(counts[item.rarity]??0)+1;
      assert.equal(item.lootOnly, i>=85);
      assert.equal(discountPercent,i<55?35:i<85?25:0);
      assert.equal(priceCents,Math.round(item.priceCents*(100-discountPercent)/100));
      if(item.lootOnly)assert.deepEqual(Object.values(item.roleStats[role]),[i>=97?30:22]);
    }
    assert.deepEqual(counts,{green:55,blue:30,purple:12,orange:3},role);
    const blues=items.filter(x=>x.rarity==="blue");
    assert.equal(roll(items,84,blues.length-1).item.id,blues.at(-1).id);
    assert.equal(roll(items.filter(i=>!i.lootOnly),99).item.lootOnly,false);
  }
  for(const rarity of ["purple","orange"]){
    const prices=all.filter(i=>i.rarity===rarity).map(i=>i.priceCents);
    assert.ok(Math.min(...prices)<=3000,"affordable "+rarity);
    assert.ok(Math.max(...prices)>5000,"higher priced "+rarity);
  }
  assert.equal(drawLoot([]),null);
});

test("rolls exclude full stacks, use only the server quote and leave a maxed inventory intact",t=>{
  const db=createDatabase(":memory:",reg),live=new LiveService(db,reg,1,1);
  t.after(()=>{live.stop();db.close()});
  const {account}=signup(db,reg,{username:"role_test",email:"role@example.invalid",displayName:"Lee",password:randomUUID()});
  const worker=account.characterId;
  const houses=db.prepare("SELECT id FROM restaurants WHERE is_npc=1 AND build_width>0 LIMIT 2").all();
  const shift=live.openShift(houses[0].id,null).id;
  const item=all.find(i=>i.allowedRoleIds.includes("cook") && i.rarity==="orange");
  const add=db.prepare("INSERT INTO character_inventory(character_id,item_id,quantity,acquired_at,updated_at) VALUES(?,?,?,?,?)");
  for(const i of all)if(i!==item)add.run(worker,i.id,i.stackLimit,Date.now(),Date.now());
  const close=id=>transaction(db,()=>{
    earnShiftLoot(db,id,worker,"cook");
    rollShiftLoot(db,reg,id);
  });
  close(shift);
  const offer=pendingLoot(db,reg,worker);
  assert.equal(offer.item.id,item.id);
  assert.equal(offer.monthlyCents,item.monthlyCents);
  const result=decideLoot(db,reg,account,{action:"buy",id:offer.id,priceCents:1,itemId:"something-else",quantity:90});
  assert.equal(result.cashCents,reg.startingCashCents-item.priceCents);
  assert.equal(result.inventory.ownedItems.find(row=>row.itemId===item.id).quantity,1);
  close(live.openShift(houses[1].id,null).id);
  assert.equal(pendingLoot(db,reg,worker),null);
  assert.equal(db.prepare("SELECT count(*) n FROM shift_loot WHERE state='expired'").get().n,1);
});
