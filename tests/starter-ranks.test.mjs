import assert from "node:assert/strict";
import test from "node:test";
import { once } from "node:events";
import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { signup, addCharacter } from "../dist/server/auth.js";
import { startOver } from "../dist/server/career.js";
import { loadContent } from "../dist/server/content.js";
import { createDatabase, transaction } from "../dist/server/database.js";
import { createHttpServer } from "../dist/server/http-server.js";
import { LiveService } from "../dist/server/live-service.js";
import { characterLevel, maxLevel, earn, ranks, skillWeb, specialize } from "../dist/server/mastery.js";
import { train, training } from "../dist/server/training.js";

const reg = loadContent();
const credentials = { username:"starter_ranks", email:"ranks@example.invalid", displayName:"River", password:"Training123!" };
const draft = (...skills) => ({starter:true, points:1, strengths:["intellect","intellect","dexterity","charisma","stamina"], skills});
const pour = "server-timing-1";
const drinks = "server/timing";
const points = (db,id) => db.prepare("SELECT skill_points FROM characters WHERE id=?").get(id).skill_points;

test("character level counts learned ranks across trees, independent of banked points and personal XP", t => {
  const db=createDatabase(":memory:",reg);
  t.after(()=>db.close());
  const {account}=signup(db,reg,credentials),id=account.characterId;
  const other=addCharacter(db,reg,account,"Robin").characterId;
  const level=expected=>{
    assert.equal(characterLevel(db,id),expected);
    assert.equal(db.prepare("SELECT level FROM characters WHERE id=?").get(id).level,expected);
    assert.equal(characterLevel(db,other),1);
  };
  level(1);
  train(db,reg,id,draft(pour));
  db.prepare("UPDATE characters SET xp=999 WHERE id=?").run(id);
  for(let n=0;n<9;n++){
    earn(db,id,"server-pour-setup",false);
    earn(db,id,"cook-knife-prep",false);
  }
  level(1);
  assert.throws(()=>transaction(db,()=>{
    earn(db,id,"server-pour-setup",true);
    level(1);
    throw Error("rollback");
  }),/rollback/);
  level(1);
  earn(db,id,"server-pour-setup",true);
  level(1);
  specialize(db,reg,id,{node:drinks,perk:pour+"~2",level:0});
  level(2);
  earn(db,id,"cook-knife-prep",false);
  level(2);
  db.prepare("UPDATE action_progress SET xp=10000 WHERE character_id=? AND node=?").run(id,drinks);
  level(2);
  assert.equal(skillWeb(db,reg,id).find(n=>n.key===drinks).points,99,"banked points survive");
  const skills=skillWeb(db,reg,id).find(n=>n.key===drinks).perks;
  for(const p of skills.slice(0,12))if(!p.level)specialize(db,reg,id,{node:drinks,perk:p.id,level:0});
  level(12);
  assert.equal(points(db,id),0);
  db.prepare("UPDATE characters SET xp=xp+1 WHERE id=?").run(id);
  level(12);
  assert.equal(points(db,id),1);
  const target=skillWeb(db,reg,id).find(n=>n.key==="server/sales");
  const choice={node:target.key,perk:target.perks[0].id,level:0,useGeneral:true};
  assert.equal(specialize(db,reg,id,choice).skillPoints,0);
  assert.throws(()=>specialize(db,reg,id,choice),/changed/);
  db.prepare("UPDATE action_progress SET xp=xp+100 WHERE character_id=?").run(id);
  assert.equal(points(db,id),0);
  startOver(db,reg,id,{confirm:"START OVER",generation:1});
  assert.equal(points(db,id),1);
  assert.equal(db.prepare("SELECT awarded FROM level_milestones WHERE character_id=?").get(id),undefined);
  level(1);
});

test("a veteran above fifty migrates to learned levels and can resume without a second milestone grant",t=>{
  const dir=mkdtempSync(join(tmpdir(),"rro-mastery-")),file=join(dir,"prior.sqlite");
  let db=createDatabase(file,reg);
  t.after(()=>{if(db.isOpen)db.close();rmSync(dir,{recursive:true,force:true});});
  const id=signup(db,reg,credentials).account.characterId;
  train(db,reg,id,draft(pour));
  const skills=skillWeb(db,reg,id).flatMap(node=>node.perks).filter(p=>!p.level && p.tier==="passive");
  const learn=db.prepare("INSERT INTO action_perks VALUES(?,?,3)");
  for(const p of skills.slice(0,20))learn.run(id,p.id);
  assert.equal(characterLevel(db,id),61);
  db.prepare("INSERT INTO action_perks VALUES(?,'retired-catalog-skill',3)").run(id);
  db.prepare("UPDATE characters SET level=85,xp=6200 WHERE id=?").run(id);
  db.prepare("DELETE FROM level_milestones WHERE character_id=?").run(id);
  db.prepare("UPDATE characters SET skill_points=7 WHERE id=?").run(id);
  db.exec("DELETE FROM application_meta WHERE key='skill_point_levels'");
  for(let i=0;i<2;i++){
    db.close();
    db=createDatabase(file,reg);
    assert.equal(characterLevel(db,id),61);
    assert.equal(points(db,id),13);
    // A subsequent catalog refresh cannot grant the same points again.
    db.exec("DELETE FROM application_meta WHERE key='skill_point_levels'");
  }
  db.prepare("DELETE FROM action_perks WHERE character_id=? AND perk=?").run(id,skills[0].id);
  assert.equal(characterLevel(db,id),58);
  db.prepare("INSERT INTO action_perks VALUES(?,?,3)").run(id,skills[0].id);
  assert.equal(characterLevel(db,id),61);
  assert.equal(points(db,id),13);
});

test("a single worker can master every single-purchase node using ordinary tasks in all seven roles",t=>{
  const db=createDatabase(":memory:",reg);
  t.after(()=>db.close());
  const id=signup(db,reg,credentials).account.characterId;
  train(db,reg,id,draft(pour));
  let level=1;
  const web=skillWeb(db,reg,id);
  for(const branch of web){
    assert.ok(branch.ids.length,branch.key);
    for(const p of branch.perks){
      assert.equal(p.maxRank,1);
      if(p.level)continue;
      for(let i=0;i<10;i++)assert.equal(earn(db,id,branch.ids[0],false).node,branch.key);
      assert.equal(characterLevel(db,id),level);
      const result=specialize(db,reg,id,{node:branch.key,perk:p.id,level:0});
      assert.equal(result.level,++level);
    }
    assert.throws(()=>specialize(db,reg,id,{node:branch.key,perk:branch.perks[0].id,level:3,useGeneral:true}),{status:409});
  }
  assert.equal(level,maxLevel(reg));
  assert.equal(level,624+70);
  assert.ok(skillWeb(db,reg,id).every(n=>n.perks.every(p=>p.level===p.maxRank)));
  assert.equal(points(db,id),0);
  startOver(db,reg,id,{confirm:"START OVER",generation:1});
  assert.equal(points(db,id),1);
  assert.equal(characterLevel(db,id),1);
});

test("one starter rank is free and the next two ranks accept points from any action", t => {
  const db = createDatabase(":memory:",reg);
  t.after(() => db.close());
  const id = signup(db,reg,credentials).account.characterId;
  const node = () => skillWeb(db,reg,id).find(n => n.key === drinks);
  const traits = () => training(db,reg,id).roles.find(r => r.id === "server");
  const spend = step => specialize(db,reg,id,{node:drinks,perk:pour+"~"+(step+1),level:0});
  assert.equal(points(db,id),1);
  assert.equal(train(db,reg,id,draft(pour)).classLabel,"Server · Drinks");
  assert.equal(points(db,id),0);
  assert.equal(traits().spent,1);
  assert.equal(traits().pourMs,40);
  assert.equal(node().perks.find(p => p.id===pour).level,1);
  assert.ok(skillWeb(db,reg,id).every(n => n.xp===0 && n.points===0));
  assert.throws(() => spend(1), /points/);
  for(let i=0;i<10;i++) earn(db,id,"server-seat-order",false);
  spend(1);
  assert.equal(traits().spent,2);
  assert.equal(traits().pourMs,80);
  assert.throws(() => spend(1), /changed/);
  for(let i=0;i<20;i++) earn(db,id,"server-pour-setup",false);
  assert.equal(node().points,2);
  spend(2);
  assert.equal(ranks(db,id).get(pour),3);
  assert.equal(traits().spent,3);
  assert.equal(traits().pourMs,120);
  assert.throws(() => spend(3), {status:400});
  assert.equal(node().points,1);
  assert.equal(skillWeb(db,reg,id).find(n => n.key==="server/sales").points,1);
  startOver(db,reg,id,{confirm:"START OVER",generation:1});
  assert.equal(points(db,id),1);
  assert.equal(ranks(db,id).size,0);
  assert.equal(node().xp,0);
  assert.equal(training(db,reg,id).starter,true);
});

test("each duty offers four roots and creation accepts only one passive rank", t => {
  const db = createDatabase(":memory:",reg);
  t.after(() => db.close());
  const account = signup(db,reg,credentials).account;
  const id = account.characterId;
  for(const role of reg.content.roles.filter(r => r.kind==="base")) {
    for(const [i,skill] of role.skills.entries()) {
      if([0,4,12,20].includes(i)) continue;
      assert.throws(() => train(db,reg,id,draft(skill.id)), /first passive/);
    }
    for(const a of [0,4,12,20]) {
      const alt = addCharacter(db,reg,account,role.id+" "+a);
      const skill = role.skills[a].id;
      const profile = train(db,reg,alt.characterId,draft(skill));
      const traits = profile.roles.find(r => r.id===role.id);
      assert.equal(traits.label,role.label);
      assert.doesNotMatch(profile.classLabel,/^Owner( · |$)/);
      assert.equal(traits.spent,1);
      assert.equal(traits.branch==="",a===0);
      assert.deepEqual(ranks(db,alt.characterId),new Map([[skill,1]]));
    }
  }
  for(const skills of [[],[pour,pour],[pour,"cook-stations-1"],["floater"],["unknown"]])
    assert.throws(() => train(db,reg,id,draft(...skills)), {status:400});
  for(const old of [2,5]) assert.throws(() => train(db,reg,id,{...draft(pour),points:old}), {status:409});
  assert.equal(points(db,id),1);
  assert.equal(ranks(db,id).size,0);
  assert.equal(training(db,reg,id).starter,true);
  const profile = train(db,reg,id,draft("cook-fundamental-1"));
  assert.equal(profile.classLabel,"Cook");
  assert.equal(db.prepare("SELECT role_id FROM style_profiles WHERE character_id=?").get(id).role_id,"cook");
  assert.deepEqual(profile.roles.filter(r=>r.spent).map(r=>r.spent),[1]);
});

test("older saves keep five purchased passives and earned ranks while unused budgets shrink to one", t => {
  const dir = mkdtempSync(join(tmpdir(),"rro-starter-"));
  const path = join(dir,"legacy.sqlite");
  let db = createDatabase(path,reg);
  t.after(() => { if(db.isOpen) db.close(); rmSync(dir,{recursive:true,force:true}); });
  const account = signup(db,reg,credentials).account;
  const veteran = account.characterId;
  const rookie = addCharacter(db,reg,account,"Robin").characterId;
  train(db,reg,veteran,draft(pour));
  for(const name of db.prepare("SELECT name FROM sqlite_temp_schema WHERE type='trigger' AND name LIKE '%_level_%'").all())
    db.exec("DROP TRIGGER "+name.name);
  db.exec("DROP TRIGGER level_rewards; ALTER TABLE skill_unlocks DROP COLUMN ranks; DELETE FROM application_meta WHERE key='single_starter_skill'");
  for(const skill of ["server-fundamental-1","server-fundamental-2","server-timing-2","server-sales-1"])
    db.prepare("INSERT INTO skill_unlocks(character_id,role_id,skill_id,unlocked_at) VALUES(?,'server',?,?)").run(veteran,skill,Date.now());
  db.prepare("INSERT INTO action_progress VALUES(?,?,210,1)").run(veteran,drinks);
  db.prepare("INSERT INTO action_perks VALUES(?,?,1)").run(veteran,pour);
  db.prepare("UPDATE characters SET skill_points=5 WHERE id=?").run(rookie);
  db.exec("UPDATE characters SET level=40; DELETE FROM application_meta WHERE key='skill_point_levels'");
  for(let pass=0;pass<2;pass++) {
    db.close();
    db = createDatabase(path,reg);
    assert.equal(points(db,veteran),0);
    assert.equal(db.prepare("SELECT level FROM characters WHERE id=?").get(veteran).level,6);
    assert.equal(db.prepare("SELECT level FROM characters WHERE id=?").get(rookie).level,1);
    assert.equal(ranks(db,veteran).size,5);
    assert.equal(ranks(db,veteran).get(pour),2);
    assert.equal(training(db,reg,veteran).roles.find(r => r.id==="server").spent,6);
    assert.equal(skillWeb(db,reg,veteran).find(n=>n.key===drinks).points,1);
    assert.equal(points(db,rookie),1);
    assert.equal(training(db,reg,rookie).starter,true);
  }
  train(db,reg,rookie,draft(pour));
  assert.equal(ranks(db,rookie).get(pour),1);
});

test("two-point saves preserve stacked starter ranks and previous stat choices", t => {
  const dir=mkdtempSync(join(tmpdir(),"rro-two-point-"));
  const path=join(dir,"previous.sqlite");
  let db=createDatabase(path,reg);
  t.after(() => { if(db.isOpen) db.close(); rmSync(dir,{recursive:true,force:true}); });
  const {account}=signup(db,reg,credentials);
  const id=account.characterId;
  const rookie=addCharacter(db,reg,account,"Robin").characterId;
  train(db,reg,id,draft(pour));
  db.exec("DELETE FROM application_meta WHERE key='single_starter_skill'; INSERT INTO application_meta VALUES('starter_ranks','1')");
  db.prepare("UPDATE characters SET skill_points=2 WHERE id=?").run(rookie);
  db.prepare("UPDATE skill_unlocks SET ranks=2 WHERE character_id=?").run(id);
  db.prepare("UPDATE character_attributes SET value=5+(attribute_id IN ('intellect','charisma')) WHERE character_id=?").run(id);
  db.close();
  db=createDatabase(path,reg);
  assert.equal(points(db,rookie),1);
  assert.equal(training(db,reg,rookie).starter,true);
  assert.equal(points(db,id),0);
  assert.equal(ranks(db,id).get(pour),2);
  assert.equal(training(db,reg,id).roles.find(r=>r.id==="server").spent,2);
  assert.equal(db.prepare("SELECT SUM(value-5) AS total FROM character_attributes WHERE character_id=?").get(id).total,2);
  for(let i=0;i<10;i++) earn(db,id,"server-pour-setup",false);
  specialize(db,reg,id,{node:drinks,perk:pour+"~3",level:0});
  assert.equal(ranks(db,id).get(pour),3);
});

test("the retired unlock route cannot bypass either budget, and bootstrap returns the starter rank", async t => {
  const db=createDatabase(":memory:",reg), live=new LiveService(db,reg,1,1);
  const {account,sessionToken}=signup(db,reg,credentials);
  const server=createHttpServer(db,reg,live);
  t.after(() => { server.close();live.stop();db.close(); });
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  const request = async (path,body) => fetch("http://127.0.0.1:"+server.address().port+"/v1/"+path,{
    method:body?"POST":"GET", headers:{authorization:"Bearer "+sessionToken,"content-type":"application/json"},body:JSON.stringify(body)
  });
  const unlock = () => request("character/skills/unlock",{roleId:"server",skillId:pour});
  assert.equal((await unlock()).status,409);
  assert.equal(points(db,account.characterId),1);
  assert.equal((await request("character/train",draft(pour))).status,200);
  assert.equal((await unlock()).status,409);
  const {character}=await (await request("bootstrap")).json();
  assert.equal(character.skillPoints,0);
  assert.equal(character.level,1);
  for(let i=0;i<5;i++)earn(db,account.characterId,"server-pour-setup",true);
  assert.equal((await (await request("bootstrap")).json()).character.level,1);
  assert.equal((await request("character/specialize",{node:drinks,perk:pour,level:1})).status,409);
  assert.equal((await request("character/specialize",{node:drinks,perk:pour+"~3",level:0})).status,409);
  assert.equal((await request("character/specialize",{node:drinks,perk:pour+"~2",level:0})).status,200);
  assert.equal((await (await request("bootstrap")).json()).character.level,2);
  assert.equal((await (await request("characters")).json()).characters[0].level,2);
  assert.deepEqual(character.unlockedSkills.map(s=>[s.skillId,s.ranks]),[[pour,1]]);
  assert.equal(character.attributes.find(a=>a.attributeId==="intellect").value,7);
  assert.equal(character.attributes.reduce((total,a)=>total+a.value-5,0),5);
  // Two simultaneous purchases compete for one point from mixed bar work.
  for(const job of ["pour","blend","pickup","blend","pour"])earn(db,account.characterId,"bartender-"+job,true);
  const buy=(node,perk)=>request("character/specialize",{node,perk,level:0});
  assert.equal((await buy("chef/leadership","web-chef-leadership-ornate")).status,409);
  const replies=await Promise.all([buy("manager/fundamentals","manager-fundamental-1"),buy("chef/leadership","chef-leadership-1")]);
  assert.deepEqual(replies.map(r=>r.status).sort(),[200,409]);
  const learned=await replies.find(r=>r.ok).json();
  assert.equal(learned.level,3);
  assert.equal(learned.levelCap,maxLevel(reg));
  assert.equal(learned.skillPoints,0);
  assert.ok(learned.web.every(n=>n.points===0));
  assert.equal(learned.training.roles.find(r=>r.id==="bartender").spent,0);
  const saved=(await (await request("bootstrap")).json()).character;
  for(const field of ["web","level","training","attributes","webEffects"])assert.deepEqual(learned[field],saved[field],field);
});
