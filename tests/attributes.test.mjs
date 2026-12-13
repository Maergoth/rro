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
const dishBuild = { starter: true, points: 1, strengths: ["stamina", "stamina", "stamina", "organization", "organization"],
  skills: [dishwasher.skills[4].id] };

function checkValues(db, id, picks = []) {
  const attrs = characterAttributes(db, id);
  assert.equal(attrs.length, ids.length);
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
  assert.equal(attributeBonus(dishwasher, attrs, {}), 7); // Stamina 8, Organization 7, 6.5 before rounding.
  assert.equal(roleFit(dishwasher, attrs), 6.3);
  assert.equal(roleFit(registry.roleById.get("cook"), attrs), 5.8);
  assert.equal(roleFit(registry.roleById.get("manager"), attrs), 5.9);
  const second = addCharacter(db, registry, account, "Taylor");
  checkValues(db, second.characterId);
  startOver(db, registry, id, { confirm: "START OVER", generation: careerStatus(db, id).generation });
  checkValues(db, id);
  const stacked = Array(5).fill("stamina");
  train(db, registry, id, {...dishBuild, strengths:stacked});
  assert.equal(attributeBonus(dishwasher, checkValues(db, id, stacked), {}), 8);
});

test("old saves preserve chosen strengths, discard random rolls and migrate once across the roster", t => {
  const dir = mkdtempSync(join(tmpdir(), "rro-stats-"));
  const path = join(dir, "previous.sqlite");
  let db = createDatabase(path, registry);
  t.after(() => { if (db.isOpen) db.close(); rmSync(dir, {recursive:true, force:true}); });
  const {account} = signup(db, registry, credentials);
  const id = account.characterId;
  train(db, registry, id, dishBuild);
  const untrained = addCharacter(db, registry, account, "Taylor").characterId;
  db.exec("DELETE FROM application_meta WHERE key='compact_attributes'");
  db.prepare("UPDATE character_attributes SET value=CASE WHEN value>5 THEN 75 ELSE 50 END WHERE character_id=?").run(id);
  db.prepare("UPDATE character_attributes SET value=CASE WHEN attribute_id IN ('stamina','memory') THEN 75 ELSE 38 END WHERE character_id=?")
    .run(untrained);
  for (let pass=0; pass<2; pass++) {
    db.close();
    db = createDatabase(path, registry);
    checkValues(db, id, ["stamina","organization"]);
    checkValues(db, untrained);
    assert.equal(db.prepare("SELECT count(*) AS n FROM skill_unlocks WHERE character_id=?").get(id).n, 1);
  }
});

test("legacy strength pairs preserve previous action totals with and without gear", () => {
  for (const role of registry.content.roles.filter(r => r.kind === "base")) {
    const weights = ids.map(id => Math.round((role.attributeWeights[id] ?? 0) * 100));
    const total = weights.reduce((a,b) => a + b, 0);
    const ratings = [{}, ...[...registry.roleEquipmentById.values()].map(item => item.roleStats[role.id]).filter(Boolean)];
    for (let a=0; a<ids.length; a++) for (let b=a+1; b<ids.length; b++) {
      const attrs = ids.map((attributeId,i) => ({ attributeId, value: i===a || i===b ? 6 : 5 }));
      const preview = Math.floor(5 * (weights[a]+weights[b]) / total + 0.5);
      assert.equal(attributeBonus(role, attrs, {}), preview, role.id);
      for (const gear of ratings) {
        const legacy = ids.reduce((sum,key,i) => sum + ((i===a || i===b ? 75 : 50) + (gear[key] ?? 0)) * weights[i], 0);
        const oldBonus = Math.round((legacy - 55 * total) / (5 * total));
        const bonus = attributeBonus(role, attrs, gear);
        assert.equal(87 + bonus, 88 + oldBonus, role.id);
        assert.equal(42 + bonus, 43 + oldBonus, role.id);
      }
    }
  }
});
