import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import {mkdtempSync,rmSync} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";
import test from "node:test";
import {signup} from "../dist/server/auth.js";
import {characterAttributes,discountPercent} from "../dist/server/attributes.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {getInventoryCatalog,purchaseInventoryItem} from "../dist/server/inventory-service.js";
import {getLayout} from "../dist/server/layout-service.js";
import {catalogSkills,characterLevel,earn,MAX_SKILL_RANK,skillWeb,specialize} from "../dist/server/mastery.js";
import {INPUT_HZ,Movement} from "../dist/server/movement.js";
import {train,training} from "../dist/server/training.js";
import {condition,fatiguePenalty,spend} from "../dist/server/vitals.js";
import {webEffects,webTalents} from "../dist/server/web-talents.js";
import {inspectWorld} from "../dist/server/world-audit.js";

const reg=loadContent();
function worker(t,path=":memory:"){
  const db=createDatabase(path,reg);
  t.after(()=>{if(db.isOpen)db.close();});
  const {account}=signup(db,reg,{username:"talents",displayName:"Remy",email:"web@test.invalid",password:randomUUID()});
  const id=account.characterId;
  train(db,reg,id,{starter:true,points:1,skills:["server-timing-1"],strengths:Array(5).fill("luck")});
  const learn=(node,tier)=>{
    const path=skillWeb(db,reg,id).find(n=>n.key===node).perks;
    const lookup=id=>path.find(p=>p.id===id);
    const target=webTalents[node].find(p=>p.tier===tier).id;
    const missing=[];
    for(let p=lookup(target);p;p=lookup(p.requires))if(!p.level)missing.unshift(p.id);
    for(const perk of missing){
      for(let i=0;i<5;i++)earn(db,id,"bartender-pour",true);
      specialize(db,reg,id,{node,perk,level:0});
    }
  };
  const vitals=()=>condition(db,"shift",id,Date.now());
  return {db,id,account,learn,vitals};
}

test("legacy XP fragments form a single class balance and a cross-role talent persists exactly once",t=>{
  const dir=mkdtempSync(join(tmpdir(),"rro-web-")),path=join(dir,"character.sqlite");
  t.after(()=>rmSync(dir,{recursive:true,force:true}));
  const {db,id}=worker(t,path);
  db.prepare("INSERT INTO action_progress VALUES(?,'bartender/stock',170,1),(?,'bartender/mixing',30,0)").run(id,id);
  db.prepare("INSERT INTO action_perks VALUES(?,'bartender-mixing-1',1)").run(id);
  const choice={node:"chef/leadership",perk:"web-chef-leadership-ornate",level:0};
  const bars=db=>skillWeb(db,reg,id).filter(n=>n.role==="bartender");
  assert.equal(bars(db).length,4);
  assert.ok(bars(db).every(n=>n.xp===200 && n.rank===2 && n.points===1));
  assert.throws(()=>specialize(db,reg,id,{...choice,node:"chef/expo"}),{status:400});
  assert.throws(()=>specialize(db,reg,id,choice),/connected/);
  // An old save may own a deep node without its preceding path.
  const add=db.prepare("INSERT INTO action_perks VALUES(?,?,1)");
  add.run(id,"web-chef-leadership-small");
  assert.throws(()=>specialize(db,reg,id,choice),/connected/);
  assert.ok(bars(db).every(n=>n.points===1));
  add.run(id,"chef-leadership-1");
  add.run(id,"web-chef-leadership-tiny");
  assert.equal(specialize(db,reg,id,choice).level,6);
  assert.equal(training(db,reg,id).roles.find(r=>r.id==="bartender").spent,1);
  assert.equal(training(db,reg,id).roles.find(r=>r.id==="chef").spent,4);
  db.close();
  const resumed=createDatabase(path,reg);
  try{
    assert.ok(bars(resumed).every(n=>n.xp===200 && n.rank===2 && n.points===0));
    assert.equal(webEffects(resumed,id).zen,true);
    for(let i=0;i<10;i++)earn(resumed,id,"bartender-restock",false);
    for(const level of [0,1])assert.throws(()=>specialize(resumed,reg,id,{...choice,level}),{status:409});
    assert.ok(bars(resumed).every(n=>n.points===1));
    assert.equal(characterLevel(resumed,id),6);
    const audit=()=>inspectWorld(resumed,catalogSkills(reg),MAX_SKILL_RANK);
    assert.ok(!audit().includes("progression"));
    resumed.prepare("UPDATE action_perks SET ranks=2 WHERE character_id=? AND perk=?").run(id,choice.perk);
    assert.equal(characterLevel(resumed,id),6,"invalid talent ranks cannot inflate character level");
    assert.ok(audit().includes("progression"));
  }finally{resumed.close();}
});

test("tiny attributes and small movement bonuses affect a working character immediately",t=>{
  const {db,id,learn,vitals}=worker(t);
  const stats=()=>Object.fromEntries(characterAttributes(db,id).map(a=>[a.attributeId,a]));
  assert.equal(vitals().physicalMax,100);
  assert.equal(vitals().speed,1);
  learn("manager/fundamentals","tiny");
  assert.equal(training(db,reg,id).classLabel,"Manager");
  assert.equal(stats().stamina.value,5.1);
  assert.equal(stats().stamina.webBonus,.1);
  assert.equal(vitals().physicalMax,101);
  learn("manager/flow","tiny");
  assert.equal(vitals().mentalMax,101);
  learn("manager/fundamentals","small");
  assert.equal(vitals().physicalMax,111);
  assert.equal(vitals().speed,1.01);
  learn("manager/people","tiny");
  assert.equal(stats().dexterity.value,5.1);
  assert.ok(Math.abs(vitals().speed-1.003*1.01)<1e-9);
});

test("Lovable lowers the quoted and paid price once, rejecting stale quotes and duplicate purchases",t=>{
  const {db,id,account,learn}=worker(t);
  const pen=()=>getInventoryCatalog(db,reg,account).items.find(item=>item.id==="server-click-pen");
  const wallet=()=>db.prepare("SELECT cash_cents FROM characters WHERE id=?").get(id).cash_cents;
  const buy=expectedPriceCents=>purchaseInventoryItem(db,reg,account,{
    itemId:"server-click-pen",roleId:"server",quantity:1,expectedPriceCents,expectedQuantity:0
  });
  const before=wallet(),price=pen().priceCents;
  learn("server/timing","large");
  assert.equal(discountPercent(db,id),5);
  assert.equal(webEffects(db,id).tips,5);
  const quote=pen().priceCents;
  assert.equal(quote,Math.round(price*.95));
  assert.throws(()=>buy(price),{status:409});
  assert.equal(buy(quote).totalCostCents,quote);
  assert.throws(()=>buy(quote),{status:409});
  assert.equal(wallet(),before-quote);
});

test("ornate talents apply drawbacks to the same balances as their bonuses",t=>{
  const {db,id,learn,vitals}=worker(t);
  learn("server/recovery","ornate");
  assert.equal(webEffects(db,id).tips,25);
  assert.equal(vitals().mentalMax,80);
  learn("manager/compliance","ornate");
  assert.equal(discountPercent(db,id),10);
  assert.equal(webEffects(db,id).tips,25+2-15); // Good company leads to Lean operation.
  learn("cook/tempo","ornate");
  // The path to Showstopper also adds +0.1 stamina and Long stride.
  assert.equal(vitals().physicalMax,101+10-25);
  assert.equal(vitals().speed,1.13);
  learn("dishwasher/reliability","ornate");
  assert.equal(vitals().physicalMax,101+10-25+60);
  assert.equal(vitals().speed,1.07);
});

test("Zen prevents task damage and sprint drain while keeping its movement penalty",t=>{
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,0,7,15)});
  const {db,id,learn,vitals}=worker(t);
  const house=db.prepare("SELECT id FROM restaurants WHERE is_npc=1 AND build_width>0 ORDER BY id LIMIT 1").get().id;
  const room=getLayout(db,reg,house,false).walkIn,x=room.x+room.width/2,y=room.y+room.height/2;
  db.prepare("INSERT INTO service_shifts(id,restaurant_id,state,opened_at,closes_at) VALUES('shift',?,'open',?,?)")
    .run(house,Date.now(),Date.now()+3600000);
  db.prepare(`INSERT INTO shift_presences(service_shift_id,character_id,kind,role_id,position_x,position_y,joined_at,last_seen_at)
    VALUES('shift',?,'employee','server',?,?,?,?)`).run(id,x,y,Date.now(),Date.now());
  spend(db,"shift",id,Date.now(),5,10);
  assert.equal(vitals().physical,95);
  assert.equal(vitals().mental,90);
  learn("chef/leadership","ornate");
  spend(db,"shift",id,Date.now(),200,200);
  assert.equal(vitals().physical,95);
  assert.equal(vitals().mental,90);
  assert.equal(vitals().exhausted,false);
  const speed=1.003*.91; // +0.1 dexterity and Quick step on the way to Zen.
  assert.ok(Math.abs(vitals().speed-speed)<1e-8);
  assert.equal(fatiguePenalty({...vitals(),physical:1,mental:1},{physical:4,mental:4}),0);
  const actor=db.prepare("SELECT * FROM shift_presences WHERE service_shift_id='shift' AND character_id=?").get(id);
  const motion=new Movement(db,reg);
  t.mock.timers.tick(500);
  const moved=motion.apply(actor,house,{seq:10,runs:[[1,0,10,true]]});
  assert.ok(Math.abs(moved.x-x-reg.walkCellsPerSecond*speed*1.55*10/INPUT_HZ)<1e-8);
  assert.ok(vitals().physical>=95);
  assert.equal(vitals().mental,90);
});
