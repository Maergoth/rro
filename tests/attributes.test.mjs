import assert from "node:assert/strict";
import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import test from "node:test";
import { attributeBonus, characterAttributes, roleFit } from "../dist/server/attributes.js";
import { signup, addCharacter } from "../dist/server/auth.js";
import { careerStatus, startOver } from "../dist/server/career.js";
import { loadContent } from "../dist/server/content.js";
import { createDatabase } from "../dist/server/database.js";
import { train } from "../dist/server/training.js";

const registry = loadContent();
const ids = registry.content.attributes.map(a => a.id);
const credentials = { username: "starter_stats", email: "stats@example.invalid", displayName: "Alex", password: "Training123!" };
const dishwasher = registry.roleById.get("dishwasher");
const dishBuild = { starter: true, points: 1, strengths: ["stamina", "stamina", "stamina", "dexterity", "dexterity"],
  skills: [dishwasher.skills[4].id] };

function checkValues(db, id, picks = []) {
  const attrs = characterAttributes(db, id);
  assert.deepEqual(attrs.map(a => a.attributeId), ids.toSorted());
  for (const attr of attrs) assert.equal(attr.value, 5 + picks.filter(key => key===attr.attributeId).length, attr.attributeId);
  return attrs;
}

test("new workers start at five, allocate exactly five points and can stack them all on one stat", t => {
  const db = createDatabase(":memory:", registry);
  t.after(() => db.close());
  const {account} = signup(db, registry, credentials);
  const id = account.characterId;
  assert.equal(attributeBonus(dishwasher, checkValues(db, id), {}), 0);
  for (const strengths of [[], Array(4).fill("stamina"), Array(6).fill("stamina"), ["stamina","stamina","stamina","stamina","unknown"]]) {
    assert.throws(() => train(db, registry, id, {...dishBuild, strengths}), {status:400});
    checkValues(db, id);
  }
  train(db, registry, id, dishBuild);
  const attrs = checkValues(db, id, dishBuild.strengths);
  // The same character takes a turn at three stations.
  for (const [key,fit,bonus] of [["dishwasher",6.4,7],["cook",6.2,6],["manager",5.6,3]]) {
    const role = registry.roleById.get(key);
    assert.equal(roleFit(role, attrs), fit);
    assert.equal(attributeBonus(role, attrs, {}), bonus);
  }
  const second = addCharacter(db, registry, account, "Taylor");
  checkValues(db, second.characterId);
  startOver(db, registry, id, { confirm: "START OVER", generation: careerStatus(db, id).generation });
  checkValues(db, id);
  const stacked = Array(5).fill("stamina");
  train(db, registry, id, {...dishBuild, strengths:stacked});
  assert.equal(attributeBonus(dishwasher, checkValues(db, id, stacked), {}), 8);
});

const oldIds = ["stamina","coordination","mechanical","memory","organization","palate","empathy","composure"];
for (const compact of [false,true]) {
  test(`migrate ${compact ? "compact" : "50/75"} roster stats without losing points or skills, even on reopen`, t => {
    const dir=mkdtempSync(join(tmpdir(),"rro-stats-"));
    const path=join(dir,"previous.sqlite");
    let db=createDatabase(path,registry);
    t.after(() => { if (db.isOpen) db.close(); rmSync(dir,{recursive:true,force:true}); });
    const {account} = signup(db,registry,credentials);
    const id=account.characterId;
    const other=addCharacter(db,registry,account,"Taylor").characterId;
    const rookie=addCharacter(db,registry,account,"Parker").characterId;
    train(db,registry,id,dishBuild);
    train(db,registry,other,dishBuild);
    db.prepare("UPDATE skill_unlocks SET ranks=2 WHERE character_id=?").run(other);
    const learned=() => db.prepare("SELECT * FROM skill_unlocks ORDER BY character_id").all();
    const before=learned();
    db.exec("DELETE FROM application_meta WHERE key='universal_attributes'; DELETE FROM character_attributes");
    if (!compact) db.exec("DELETE FROM application_meta WHERE key='compact_attributes'");
    const insert=db.prepare("INSERT INTO character_attributes(character_id,attribute_id,value) VALUES(?,?,?)");
    function oldSheet(worker,values) {
      oldIds.forEach((key,i) => insert.run(worker,key,values[i]));
    }
    if (compact) {
      oldSheet(id,    [6,6,6,5,5,5,6,6]);
      oldSheet(other, [5,5,5,7,6,7,5,5]);
      oldSheet(rookie,[5,5,5,5,5,5,5,5]);
    } else {
      oldSheet(id,    [75,50,50,50,75,50,50,50]);
      oldSheet(other, [50,75,75,50,50,50,50,50]);
      oldSheet(rookie,[75,75,54,61,42,34,45,55]);
    }
    db.prepare("UPDATE character_attributes SET potential=77 WHERE character_id=? AND attribute_id='stamina'").run(id);
    for (let pass=0;pass<2;pass++) {
      db.close();
      db=createDatabase(path,registry);
      const stats=checkValues(db,id,compact ? ["stamina","dexterity","dexterity","charisma","luck"] : ["stamina","intellect"]);
      assert.equal(stats.find(a=>a.attributeId==="stamina").potential,77);
      checkValues(db,other,compact ? Array(5).fill("intellect") : ["dexterity","dexterity"]);
      checkValues(db,rookie);
      assert.deepEqual(learned(),before);
      assert.deepEqual(db.prepare("PRAGMA foreign_key_check").all(),[]);
    }
  });
}

function* allocations(slots,left) {
  if (slots===1) yield [left];
  else for (let i=0;i<=left;i++)
    for (const rest of allocations(slots-1,left-i)) yield [i,...rest];
}

test("every duty uses all five stats and all 126 possible builds use the same weighting with and without gear", () => {
  assert.deepEqual(ids.toSorted(),["charisma","dexterity","intellect","luck","stamina"]);
  const builds=[...allocations(ids.length,5)];
  assert.equal(builds.length,126);
  for (const role of registry.content.roles.filter(r => r.kind==="base")) {
    assert.deepEqual(Object.keys(role.attributeWeights).sort(),ids.toSorted());
    const weights=ids.map(key=>Math.round(role.attributeWeights[key]*100));
    assert.ok(weights.every(weight=>weight>0),role.id);
    assert.equal(weights.reduce((a,b)=>a+b,0),100);
    const ratings=[{}, ...[...registry.roleEquipmentById.values()].map(item=>item.roleStats[role.id]).filter(Boolean)];
    for (const picks of builds) {
      const attrs=ids.map((attributeId,i)=>({attributeId,value:5+picks[i]}));
      const gain=weights.reduce((sum,weight,i)=>sum+weight*5*picks[i],0);
      assert.equal(attributeBonus(role,attrs,{}),Math.floor(gain/100+0.5),role.id);
      for (const gear of ratings) {
        const gearGain=ids.reduce((sum,key,i)=>sum+(gear[key]??0)*weights[i],0);
        assert.equal(attributeBonus(role,attrs,gear),Math.round((gain*5+gearGain)/500),role.id);
      }
    }
  }
});
