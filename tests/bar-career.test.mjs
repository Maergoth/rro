import test from "node:test";
import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import {signup} from "../dist/server/auth.js";
import {drinkBonus,stockEffort} from "../dist/server/bar-skills.js";
import {barRecipe,judgePour} from "../dist/server/bar-stock.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {equipInventoryItem,grantShiftLoot} from "../dist/server/inventory-service.js";
import {LiveService} from "../dist/server/live-service.js";
import {promotion} from "../dist/server/npc-jobs.js";
import {PREP_MS} from "../dist/server/shift-prep.js";
import {lootOffers} from "../dist/server/shift-loot.js";
import {training} from "../dist/server/training.js";

const reg=loadContent(),role="bartender";
function ideal(recipe){
  return {pours:recipe.ingredients.map(i=>({id:i.id,ms:Math.round(i.ml*1000/i.mlPerSec)})),
    garnish:recipe.garnish,blendMs:recipe.blendMs,iceScoops:recipe.iceScoops,shakeStrokes:recipe.shakeStrokes};
}
function worker(t){
  const db=createDatabase(":memory:",reg);
  t.after(()=>db.close());
  const {account}=signup(db,reg,{username:"BarCareer",displayName:"Moe",email:"moe@example.invalid",password:randomUUID()});
  return {db,account,id:account.characterId};
}

test("bar cards use actual quantities and never relax rejection limits",t=>{
  const {db,id}=worker(t);
  const learn=db.prepare("INSERT INTO action_perks VALUES(?,?,3)");
  for(const skill of reg.roleById.get(role).skills){
    assert.equal(skill.rankDescriptions.length,3);
    assert.doesNotMatch(skill.description,/quality|careful|risky|per step/i);
    learn.run(id,skill.id);
  }
  const skill=training(db,reg,id).roles.find(r=>r.id===role);
  assert.equal(skill.pourMs,120);
  assert.equal(skill.resist,30);
  assert.equal(skill.cover,6);
  const b=skill.bar;
  assert.equal(b.blend,330);
  assert.equal(b.refill,9);
  assert.equal(b.pickup,6);
  assert.deepEqual(stockEffort(b,750),{physical:.7,mental:.1,soil:2});
  assert.deepEqual(stockEffort(b,1000),{physical:.25,mental:.1,soil:5});
  const cocktail=barRecipe("island"),input=ideal(cocktail);
  input.blendMs+=330;
  assert.equal(judgePour(cocktail,input,30000).score,94);
  assert.equal(judgePour(cocktail,input,30000,0,b.blend).score,100);
  const rum=input.pours.find(p=>p.id==="rum");
  rum.ms=Math.round(rum.ms*1.2);
  assert.throws(()=>judgePour(cocktail,input,30000,b.pour,b.blend),/Measure again/);
  const wine=barRecipe("red-wine"),pour=ideal(wine);
  pour.pours[0].ms-=120;
  const raw=judgePour(wine,pour,30000),trained=judgePour(wine,pour,30000,b.pour);
  assert.ok(raw.score<100);
  assert.equal(trained.score,100);
  assert.deepEqual(raw.used,trained.used);
  assert.equal(drinkBonus(b,wine,pour,raw,false,false),9);
  const shake=barRecipe("vanilla-shake"),mix=ideal(shake);
  const blended=judgePour(shake,mix,30000);
  assert.equal(drinkBonus(b,shake,mix,blended,true,true)-drinkBonus(b,shake,mix,blended,false,false),9);
});

test("a bartender earns promotion credit, character XP and class XP from kept drinks once",t=>{
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  const {db,id,account}=worker(t),live=LiveService.career(db,reg);
  t.after(()=>live.stop());
  const house="rr-harbor-light",job=randomUUID(),party=randomUUID();
  db.prepare(`INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at)
    SELECT ?,?,id,region_id,'bartender',? FROM restaurants WHERE id=?`).run(job,id,Date.now(),house);
  const shift=live.openShift(house,account).id;
  live.join(account,shift,{kind:"employee",roleId:role});
  db.prepare("UPDATE service_shifts SET seating_limit=0 WHERE id=?").run(shift);
  t.mock.timers.tick(PREP_MS);
  live.heartbeat(account,shift);
  live.advancePrep(Date.now());
  db.prepare(`INSERT INTO parties(id,service_shift_id,size,state,service_phase,created_at)
    VALUES(?,?,10,'dining','cook-heat-control',?)`).run(party,shift,Date.now());
  const {layout}=live.view(live.snapshot(shift),id);
  const wellId=layout.objects.find(o=>o.definitionId==="bar-well").id;
  const p=layout.interactionPoints[wellId][0];
  db.prepare("UPDATE shift_presences SET position_x=?,position_y=? WHERE character_id=? AND service_shift_id=?").run(p.x,p.y,id,shift);
  const xp=()=>db.prepare("SELECT xp FROM characters WHERE id=?").get(id).xp;
  const before=xp();
  function pour(seat,ratio=1){
    // Use two draughts to stay within their physical 2 L packs.
    const recipe=barRecipe(seat<=5?"lager":"amber-ale");
    const ticketId=randomUUID();
    db.prepare(`INSERT INTO bar_glasses(id,shift_id,party_id,seat,recipe,price,ordered_at,due_at)
      VALUES(?,?,?,?,?,600,?,?)`).run(ticketId,shift,party,seat,JSON.stringify(recipe),Date.now(),Date.now()+60000);
    const payload={ticketId,wellId,destination:"pass",slot:1,ticketSlot:1,...ideal(recipe)};
    payload.pours[0].ms=Math.round(payload.pours[0].ms*ratio);
    const send=(type,key=randomUUID())=>live.handleCommand(account,{id:key,type,shiftId:shift,payload});
    send("bar.claim");
    assert.throws(()=>send("bar.keep"),/Finish the pour/);
    t.mock.timers.tick(4000);
    const key=randomUUID();
    const receipt=send("bar.keep",key);
    assert.deepEqual(send("bar.keep",key),receipt);
    assert.deepEqual(receipt.growth,{node:"bartender/mixing",role,amount:20,xp:seat*20,
      rank:Math.floor(seat/5),points:Math.floor(seat/5),rankUp:seat%5===0});
    // Free the rail without awarding this mixer any pickup or delivery XP.
    return db.prepare("UPDATE bar_glasses SET status='served',slot=NULL WHERE id=? RETURNING score").get(ticketId).score;
  }
  const first=pour(1,.8);
  const item=reg.roleEquipmentById.get("bartender-aurora-shoes");
  grantShiftLoot(db,reg,account,item.id,role,0);
  equipInventoryItem(db,reg,account,{roleId:role,itemId:item.id,slotId:"bar-attire"});
  const second=pour(2,.8);
  assert.ok(second>first);
  assert.equal(promotion(db,job).quality,Math.floor((first+second)/2));
  for(let seat=3;seat<=8;seat++)pour(seat);
  assert.equal(promotion(db,job).unlocked,false);
  pour(9);
  const review=promotion(db,job);
  assert.ok(review.unlocked && review.xp>=200 && review.quality>=80);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM npc_job_reviews WHERE employment_id=?").get(job).n,9);
  assert.equal(db.prepare("SELECT xp FROM action_progress WHERE character_id=? AND node='bartender/mixing'").get(id).xp,180);
  assert.equal(db.prepare("SELECT xp FROM role_progress WHERE character_id=? AND role_id='bartender'").get(id).xp,review.xp);
  assert.equal(xp()-before,review.xp+Math.floor(review.xp/10));
  assert.equal(db.prepare("SELECT step_count FROM shift_work WHERE shift_id=? AND character_id=?").get(shift,id).step_count,9);
  live.leave(account,shift);
  const offers=lootOffers(db,reg,id);
  assert.equal(offers.length,1);
  assert.equal(offers[0].roleId,role);
  assert.equal(offers[0].kind,"discount");
  assert.equal(offers[0].quality,review.quality);
});
