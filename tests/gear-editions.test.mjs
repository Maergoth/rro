import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import test from "node:test";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {editionBonus,gearForAction,workTags} from "../dist/server/gear-stats.js";
import {equipInventoryItem,getInventoryCatalog,grantShiftLoot,unequipInventoryItem} from "../dist/server/inventory-service.js";
import {LiveService} from "../dist/server/live-service.js";
import {migratePersonalGear} from "../dist/server/work-gear.js";
import {worldShop} from "../dist/server/world-shop.js";

const reg=loadContent(),roles=Object.keys(reg.content.roleEquipment.roleSlots);
const all=reg.content.roleEquipment.items.filter(item=>item.edition);
const setFor=theme=>all.filter(item=>item.edition.roleId===theme && item.rarity==="purple");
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

test("every pair of each purple set activates once in a different duty's outfit",t=>{
  const {buy,wear,remove,score,status}=fixture(t);
  assert.equal(all.length,35);
  assert.equal(new Set(all.filter(i=>i.rarity==="purple").map(i=>i.edition.setName)).size,7);
  for(const [index,role] of roles.entries()){
    const set=setFor(role),duty=roles[(index+1)%roles.length];
    assert.equal(set.length,4);
    assert.deepEqual(set.map(i=>i.edition.slotLabel).sort(),["Keepsake","Notebook","Pen","Shoes"]);
    const {generalEffect,roleEffect}=set[0].edition;
    const job=reg.content.activities.find(a=>workTags(a.id).includes(roleEffect.trigger));
    assert.ok(job);
    const points=()=>score(job.id,duty,{guest:generalEffect.trigger==="guest"});
    for(const piece of set){
      buy(piece,duty);
      assert.equal(piece.edition.required,2);
      assert.deepEqual(piece.edition.members.map(member=>member.id),set.map(i=>i.id));
    }
    assert.equal(points(),0);
    for(let i=0;i<4;i++){
      const one=wear(set[i],duty);
      assert.equal(points(),0);
      for(let j=i+1;j<4;j++){
        const two=wear(set[j],duty);
        assert.equal(points(),5);
        remove(two);
      }
      remove(one);
    }
    const worn=set.map(piece=>wear(piece,duty));
    assert.equal(points(),5,"four pieces never double the effect");
    const state=status(set[0]);
    assert.equal(state.equippedByRole[duty],4);
    assert.equal(state.specialtyActiveByRole[duty],true);
    assert.equal(state.activeByRole[role],false);
    remove(worn.pop());
    assert.equal(points(),5);
    worn.forEach(remove);
  }
});

test("spares, alternate outfits and stale ownership never supply a second piece",t=>{
  const {db,id,buy,wear,status,score}=fixture(t);
  const [book,pen]=setFor("cook");
  buy(book);buy(book);buy(pen);
  wear(book);wear(pen,"chef");
  assert.equal(score("cook-knife-prep"),0);
  assert.equal(score("cook-knife-prep","chef"),0);
  assert.equal(status(book).equippedByRole.server,1);
  wear(pen);
  migratePersonalGear(db,reg);
  assert.equal(score("cook-knife-prep"),5);
  assert.equal(score("chef-plate-inspection"),5);
  assert.equal(score("server-contextual-greeting"),3);
  assert.deepEqual(gearForAction(db,reg,id,"cook",undefined,"server").stats,{dexterity:22,intellect:22});
  db.prepare("DELETE FROM character_inventory WHERE character_id=? AND item_id=?").run(id,pen.id);
  assert.equal(score("cook-knife-prep"),0);
  assert.equal(status(book).activeByRole.server,false);
});

test("orange effects work alone on their activity tags regardless of job or points",t=>{
  const {buy,wear,remove,status,score}=fixture(t);
  const orange=all.filter(item=>item.rarity==="orange");
  assert.equal(orange.length,7);
  for(const item of orange){
    const duty=item.edition.roleId==="cook"?"owner":"cook";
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
  assert.equal(score("cook-knife-prep","server",{timing:-1}),1);
  assert.equal(score("cook-knife-prep","server",{timing:0}),0);
  assert.equal(score("chef-ticket-rail","server",{timing:-10}),7);
});

test("two pairs can stack but the quality increase stops at eight",t=>{
  const {buy,wear,score}=fixture(t);
  const pieces=[...setFor("chef").slice(0,2),...setFor("dishwasher").slice(2)];
  for(const item of pieces){buy(item);wear(item);}
  assert.equal(score("dishwasher-rack-geometry"),8);
  assert.equal(score("dishwasher-rack-geometry","server",{first:false}),7);
  assert.equal(score("host-busser-reset-sequence"),8);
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
