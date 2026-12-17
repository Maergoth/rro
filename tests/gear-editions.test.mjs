import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import {mkdtempSync,rmSync} from "node:fs";
import {tmpdir} from "node:os";
import {join as joinPath} from "node:path";
import test from "node:test";
import {signup} from "../dist/server/auth.js";
import {worldDate} from "../dist/server/calendar.js";
import {closet} from "../dist/server/closet.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {editionBonus,gearForAction,workTags} from "../dist/server/gear-stats.js";
import {equipInventoryItem,getInventoryCatalog,getInventoryState,grantShiftLoot,unequipInventoryItem} from "../dist/server/inventory-service.js";
import {LiveService} from "../dist/server/live-service.js";
import {ensureLayout} from "../dist/server/layout-service.js";
import {personalCosts} from "../dist/server/personal-upkeep.js";
import {orderProteins} from "../dist/server/protein-stock.js";
import {lootOffers} from "../dist/server/shift-loot.js";
import {migratePersonalGear} from "../dist/server/work-gear.js";
import {worldShop} from "../dist/server/world-shop.js";

const reg=loadContent(),roles=Object.keys(reg.content.roleEquipment.roleSlots);
const all=reg.content.roleEquipment.items.filter(item=>item.edition);
const setFor=theme=>all.find(item=>item.edition.roleId===theme && item.rarity==="purple")
  .edition.members.map(piece=>reg.roleEquipmentById.get(piece.id));
const step={first:true,final:true,controlled:true,success:true,guest:false,rush:true,late:10,pressure:0,timing:-8};
function fixture(t){
  const db=createDatabase(":memory:",reg);
  t.after(()=>db.close());
  const {account}=signup(db,reg,{username:"SetTest",displayName:"Casey",email:"set@test.invalid",password:randomUUID()});
  const id=account.characterId;
  const buy=(item,role="server")=>grantShiftLoot(db,reg,account,item.id,role,0);
  const wear=(item,roleId="server")=>equipInventoryItem(db,reg,account,{roleId,itemId:item.id,
    slotId:item.equipSlots.find(k=>reg.content.roleEquipment.roleSlots[roleId].includes(k))});
  const remove=({roleId,slotId})=>unequipInventoryItem(db,reg,account,{roleId,slotId});
  const status=item=>getInventoryCatalog(db,reg,account).items.find(i=>i.id===item.id).edition;
  const score=(activityId,duty="server",opts={})=>editionBonus(db,reg,id,duty,
    reg.activityById.get(activityId).roleId,{...step,...opts,activityId});
  return {db,account,id,buy,wear,remove,status,score};
}

function house(t,{db,id,account}){
  const live=new LiveService(db,reg,10,5);
  t.after(()=>live.stop());
  const shop={id:"rr-junction"};
  ensureLayout(db,reg,shop.id);
  db.prepare("UPDATE restaurants SET is_npc=0,owner_character_id=?,treasury_cents=900000 WHERE id=?").run(id,shop.id);
  const shiftId=live.openShift(shop.id,null).id;
  const join=roleId=>live.join(account,shiftId,{kind:"employee",roleId});
  const act=(action,item)=>closet(db,reg,id,{action,itemId:item.id,shiftId}).stock.find(row=>row.id===item.id);
  const visible=()=>live.snapshot(shiftId).presences.find(p=>p.characterId===id).equippedItemIds;
  return {act,join,visible,shiftId,live,restaurantId:shop.id};
}

test("every pair of each purple set activates once, including the single loaned tool on another duty",t=>{
  const worker=fixture(t);
  const {buy,wear,remove,score,status,db,id}=worker;
  const {act,join,visible,shiftId}=house(t,worker);
  assert.equal(all.length,40);
  assert.equal(new Set(all.filter(i=>i.rarity==="purple").map(i=>i.edition.setName)).size,8);
  for(const [index,role] of roles.entries()){
    const set=setFor(role),duty=roles[(index+1)%roles.length];
    join(duty);
    assert.equal(set.length,4);
    assert.deepEqual(set.map(i=>i.edition.slotLabel),["Shirt","Shoes","Emblem","House tool"]);
    const tool=set[3];
    assert.deepEqual(tool.allowedRoleIds,[role]);
    assert.equal(tool.restaurantOnly,true);
    assert.equal(tool.lootOnly,false);
    const {generalEffect,roleEffect}=set[0].edition;
    const job=reg.content.activities.find(a=>workTags(a.id).includes(roleEffect.trigger) &&
      (generalEffect.trigger==="rush" || workTags(a.id).includes(generalEffect.trigger)));
    assert.ok(job);
    const points=()=>score(job.id,duty,{rush:true});
    for(const piece of set){
      if(piece===tool)act("buy",tool);
      else buy(piece,duty);
      assert.equal(piece.edition.required,2);
      assert.deepEqual(piece.edition.members.map(member=>member.id),set.map(i=>i.id));
    }
    assert.equal(points(),0);
    const borrowed=act("borrow",tool);
    assert.equal(borrowed.setPieces,1);
    assert.equal(borrowed.setActive,false);
    assert.equal(points(),0);
    assert.deepEqual(gearForAction(db,reg,id,role,shiftId,duty).stats,tool.roleStats[role]);
    assert.deepEqual(gearForAction(db,reg,id,duty,shiftId,duty).stats,{});
    act("return",tool);
    for(let i=0;i<3;i++){
      const one=wear(set[i],duty);
      assert.equal(points(),0);
      for(let j=i+1;j<3;j++){
        const two=wear(set[j],duty);
        assert.equal(points(),5);
        remove(two);
      }
      const loan=act("borrow",tool);
      assert.equal(loan.setPieces,2);
      assert.equal(loan.setActive,true);
      assert.equal(points(),5);
      assert.equal(editionBonus(db,reg,id,duty,role,{...step,activityId:job.id},"other-shift"),0);
      assert.equal(status(set[i]).equippedByRole[duty],2);
      act("return",tool);
      assert.equal(points(),0);
      remove(one);
    }
    const worn=set.slice(0,3).map(piece=>wear(piece,duty));
    act("borrow",tool);
    assert.deepEqual(visible(),set.map(piece=>piece.id).sort());
    assert.equal(points(),5,"four pieces never double the effect");
    const state=status(set[0]);
    assert.equal(state.equippedByRole[duty],4);
    assert.equal(state.specialtyActiveByRole[duty],true);
    assert.equal(state.activeByRole[role],false);
    act("return",tool);
    assert.equal(status(set[0]).equippedByRole[duty],3);
    remove(worn.pop());
    assert.equal(points(),5);
    worn.forEach(remove);
  }
});

test("spares, alternate outfits and stale ownership never supply a second piece",t=>{
  const {db,id,buy,wear,status,score}=fixture(t);
  const [shirt,shoes]=setFor("cook");
  buy(shirt);buy(shirt);buy(shoes);
  wear(shirt);wear(shoes,"chef");
  assert.equal(score("cook-knife-prep"),0);
  assert.equal(score("cook-knife-prep","chef"),0);
  assert.equal(status(shirt).equippedByRole.server,1);
  wear(shoes);
  migratePersonalGear(db,reg);
  assert.equal(score("cook-knife-prep"),5);
  assert.equal(score("chef-plate-inspection"),3);
  assert.equal(score("server-contextual-greeting"),0);
  assert.deepEqual(gearForAction(db,reg,id,"cook",undefined,"server").stats,{dexterity:22.5,stamina:22.5});
  db.prepare("DELETE FROM character_inventory WHERE character_id=? AND item_id=?").run(id,shoes.id);
  assert.equal(score("cook-knife-prep"),0);
  assert.equal(status(shirt).activeByRole.server,false);
});

test("a loan works on a covered dish ticket, belongs to one worker and stops on duty change",t=>{
  const worker=fixture(t),{db,account,buy,wear,score,id}=worker;
  const {join,act,visible,shiftId,live}=house(t,worker);
  const [shirt,,,tool]=setFor("dishwasher");
  buy(shirt);wear(shirt);
  join("server");
  const personal=personalCosts(db,reg,id);
  act("buy",tool);
  act("borrow",tool);
  assert.deepEqual(personalCosts(db,reg,id),personal);
  assert.deepEqual(getInventoryState(db,account).ownedItems.map(i=>i.itemId),[shirt.id]);
  assert.deepEqual(getInventoryState(db,account).borrowedTool,{roleId:"server",itemId:tool.id});
  assert.equal(tool.taskLabel,"Washing dishes");
  assert.equal(tool.edition.special,"+3 points per step for cleaning and clearing dishes");
  assert.equal(tool.edition.specialty,"+2 points per step for washing and racking dishes");
  assert.equal(score("server-contextual-greeting"),0);
  assert.equal(score("dishwasher-clean-inspection","server",{context:{surface:"restroom"}}),3);
  assert.deepEqual(gearForAction(db,reg,id,"dishwasher",shiftId,"server","dishwasher-clean-distribution").stats,
    {dexterity:22.5},"the shirt works at the clean shelves, the sprayer does not");
  db.prepare("UPDATE service_shifts SET service_mode='open' WHERE id=?").run(shiftId);
  const taskId=live.createTask(shiftId,"dishwasher-rack-geometry",null,null,{});
  const task=live.snapshot(shiftId).tasks.find(t=>t.id===taskId);
  const result=live.handleCommand(account,{id:randomUUID(),type:"task.action",shiftId,
    payload:{taskId,action:task.phase.actions[0]}});
  assert.equal(result.edition,5);
  assert.deepEqual(result.gearStats,{dexterity:45});
  join("cook");
  assert.equal(getInventoryState(db,account).borrowedTool,undefined);
  assert.equal(act("list",tool).available,1);
  assert.deepEqual(visible(),[]);
  assert.equal(score("dishwasher-rack-geometry"),0);
});

test("the borrowed turner and one personal piece also apply to prep before doors open",t=>{
  const worker=fixture(t),{db,account,buy,wear,id}=worker;
  const {join,act,shiftId,live,restaurantId}=house(t,worker);
  const [,,emblem,tool]=setFor("cook");
  buy(emblem);wear(emblem);
  join("server");
  orderProteins(db,restaurantId,id,{requestId:randomUUID(),items:[{protein:"steak",whole:2}]});
  act("buy",tool);
  const cut=()=>live.handleCommand(account,{id:randomUUID(),shiftId,type:"kitchen.portion",
    payload:{runId:randomUUID(),protein:"steak",inputs:[176,400,600,800].map(x=>[x,x,x])}});
  const bare=cut();
  act("borrow",tool);
  const covered=cut();
  assert.equal(covered.edition,5);
  assert.equal(covered.quality,bare.quality+5);
  assert.equal(covered.dutyBonus,0);
});

test("old notebooks and pens retain their set, proration and offers without granting personal tools",t=>{
  const dir=mkdtempSync(joinPath(tmpdir(),"rro-set-upgrade-")),path=joinPath(dir,"test.sqlite");
  let db=createDatabase(path,reg);
  t.after(()=>{if(db.isOpen)db.close();rmSync(dir,{recursive:true,force:true});});
  const {account}=signup(db,reg,{username:"save_upgrade",email:"upgrade@test.invalid",displayName:"Ella",password:randomUUID()});
  const id=account.characterId,day=worldDate().ordinal;
  const shop=db.prepare("SELECT id FROM restaurants WHERE is_npc=1 AND build_width>0 LIMIT 1").get();
  const shift=new LiveService(db,reg,1,1).openShift(shop.id,null).id;
  const old="dishwasher-high-tide-pen",book="dish-tide-hook";
  const [shirt,,emblem]=setFor("dishwasher");
  const before=getInventoryState(db,account).cashCents;
  db.exec("DELETE FROM application_meta WHERE key='house_sets_v1'");
  const put=db.prepare("INSERT INTO character_inventory VALUES(?,?,?,?,?)");
  put.run(id,old,2,40,41);put.run(id,book,1,30,30);put.run(id,emblem.id,1,50,50);
  const wear=db.prepare("INSERT INTO character_role_loadouts VALUES(?,'dishwasher',?,?,50)");
  wear.run(id,"dish-utility",book);wear.run(id,"dish-wash",old);
  db.prepare("INSERT INTO world_shop_days VALUES(?,?,1600,10)").run(day,old);
  db.prepare(`INSERT INTO shift_loot(shift_id,character_id,role_id,hour,offer_id,item_id,price_cents,discount_percent,state)
    VALUES(?,?,'dishwasher',1,'earned',?,2900,0,'open')`).run(shift,id,book);
  for(let attempt=0;attempt<2;attempt++){
    db.close();db=createDatabase(path,reg);
    assert.deepEqual(db.prepare("PRAGMA foreign_key_check").all(),[]);
    const saved=getInventoryState(db,account);
    assert.equal(saved.cashCents,before);
    assert.equal(saved.ownedItems.length,2);
    assert.equal(saved.ownedItems.find(i=>i.itemId===emblem.id).quantity,3);
    assert.equal(saved.ownedItems.find(i=>i.itemId===emblem.id).acquiredAt,40);
    assert.equal(saved.ownedItems.find(i=>i.itemId===shirt.id).quantity,1);
    assert.equal(personalCosts(db,reg,id).totalCents,shirt.monthlyCents+3*emblem.monthlyCents);
    assert.deepEqual(saved.loadouts.map(l=>l.itemId).sort(),[shirt.id,emblem.id].sort());
    const daily=worldShop(db,reg,account);
    assert.equal(daily.item.id,emblem.id);
    assert.equal(daily.priceCents,10*emblem.priceCents);
    assert.equal(daily.item.edition.equippedByRole.dishwasher,2);
    const [quote]=lootOffers(db,reg,id);
    assert.equal(quote.item.id,shirt.id);
    assert.equal(quote.priceCents,Math.min(2900,shirt.priceCents));
  }
});

test("orange effects work alone on their activity tags regardless of job or points",t=>{
  const {buy,wear,remove,status,score}=fixture(t);
  const orange=all.filter(item=>item.rarity==="orange");
  assert.equal(orange.length,8);
  for(const item of orange){
    const duty=item.edition.roleId==="cook"?"manager":"cook";
    buy(item,duty);
    const worn=wear(item,duty);
    const card=status(item);
    assert.equal(card.setId,null);
    assert.equal(card.required,1);
    assert.deepEqual(card.members.map(m=>m.id),[item.id]);
    assert.equal(card.activeByRole[duty],true);
    assert.equal(card.specialtyActiveByRole[duty],true);
    const jobs=reg.content.activities.filter(a=>workTags(a.id).includes(card.roleEffect.trigger));
    assert.ok(jobs.some(a=>a.roleId!==item.edition.roleId));
    for(const job of jobs){
      const other=score(job.id,duty);
      assert.ok(other>=3 && other<=7);
      assert.equal(score(job.id,item.edition.roleId),0);
    }
    remove(worn);
  }
  const laces=orange.find(i=>i.id==="manager-clear-channel");
  wear(laces);
  assert.equal(score("cook-knife-prep","server",{timing:-1}),0);
  assert.equal(score("chef-ticket-rail","server",{timing:-1}),4);
  assert.equal(score("cook-knife-prep","server",{timing:0}),0);
  assert.equal(score("chef-ticket-rail","server",{timing:-10}),7);
});

test("two pairs can stack but the quality increase stops at eight",t=>{
  const worker=fixture(t);
  const {buy,wear,score}=worker;
  const {join,act}=house(t,worker);
  const pieces=[...setFor("chef").slice(0,2),setFor("dishwasher")[2]];
  for(const item of pieces){buy(item);wear(item);}
  join("server");
  const tool=setFor("dishwasher")[3];
  act("buy",tool);
  act("borrow",tool);
  assert.equal(score("dishwasher-rack-geometry"),8);
  assert.equal(score("dishwasher-rack-geometry","server",{first:false}),8);
  assert.equal(score("host-busser-reset-sequence"),6);
  assert.equal(score("server-delivery-seat-match","server",{context:{drinkOnly:true}}),0);
});

test("a Server covering a kitchen ticket receives the equipped orange effect in score and history",t=>{
  const {db,id,account,buy,wear}=fixture(t);
  const shoes=reg.roleEquipmentById.get("cook-pulse-timer");
  buy(shoes);wear(shoes);
  const live=new LiveService(db,reg,10,5);
  t.after(()=>live.stop());
  live.ensureNpcShifts();
  const shift=live.listShifts()[0];
  db.prepare(`INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at)
    SELECT ?,?,id,region_id,'server',? FROM restaurants WHERE id=?`).run(randomUUID(),id,Date.now(),shift.restaurantId);
  live.join(account,shift.id,{kind:"employee",roleId:"server"});
  const play=activity=>{
    const taskId=live.createTask(shift.id,activity,null,null,{});
    const task=live.snapshot(shift.id).tasks.find(r=>r.id===taskId);
    const action=task.phase.actions[0];
    const result=live.handleCommand(account,{id:randomUUID(),type:"task.action",shiftId:shift.id,payload:{taskId,action}});
    const entry=JSON.parse(db.prepare("SELECT history_json FROM service_tasks WHERE id=?").get(taskId).history_json)[0];
    assert.equal(entry.edition,result.edition);
    assert.equal(entry.dutyRoleId,"server");
    assert.deepEqual(result.gearStats,{luck:30});
    return result;
  };
  const covered=play("cook-knife-prep");
  assert.equal(covered.edition,3);
  assert.equal(covered.score,87+covered.edition+covered.attributeBonus+covered.proficiency+
    covered.furnitureModifier+covered.accessoryBonus-covered.rolePenalty-covered.pressure);
  assert.equal(play("server-contextual-greeting").edition,0);
});

test("the World shop shows the viewer's loadout without modifying shared definitions",t=>{
  const {db,account,buy,wear}=fixture(t);
  const current=worldShop(db,reg,account).item;
  for(const {id} of current.edition.members.slice(0,current.edition.required)){
    const item=reg.roleEquipmentById.get(id);
    buy(item);wear(item);
  }
  assert.equal(worldShop(db,reg,account).item.edition.activeByRole.server,true);
  assert.equal(reg.roleEquipmentById.get(current.id).edition.activeByRole,undefined);
  assert.equal(current.edition.activeByRole.server,false);
});
