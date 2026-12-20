import assert from "node:assert/strict";
import test from "node:test";
import {DatabaseSync} from "node:sqlite";
import {spawnSync} from "node:child_process";
import {mkdtempSync,rmSync,copyFileSync} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";
import {createDatabase,transaction} from "../dist/server/database.js";
import {migrateWorld,preflightWorld} from "../dist/server/migrations.js";
import {loadContent} from "../dist/server/content.js";
import {catalogSkills,MAX_SKILL_RANK} from "../dist/server/mastery.js";
import {historyFor} from "../dist/server/world-journal.js";
import {auditFile,inspectWorld} from "../dist/server/world-audit.js";
import {signup} from "../dist/server/auth.js";

const registry=loadContent(),skills=catalogSkills(registry);
const check=db=>inspectWorld(db,skills,MAX_SKILL_RANK);
function setup(t){
  const root=mkdtempSync(join(tmpdir(),"alpha2-journal-"));
  const path=join(root,"isolated.sqlite"),db=createDatabase(path,registry);
  t.after(()=>{if(db.isOpen)db.close();rmSync(root,{recursive:true,force:true});});
  const {account}=signup(db,registry,{username:"History",email:"history@example.invalid",displayName:"Player",password:"Testing123!"});
  const venue=db.prepare("SELECT id FROM restaurants LIMIT 1").get().id;
  return {db,account,venue,path,root};
}

test("world history records a committed payment and shift but rolls back the entire failed attempt",t=>{
  const {db,account,venue}=setup(t);
  const pay=()=>{
    db.prepare("UPDATE characters SET cash_cents=cash_cents-123 WHERE id=?").run(account.characterId);
    db.prepare("UPDATE restaurants SET treasury_cents=treasury_cents+123 WHERE id=?").run(venue);
    db.prepare("INSERT INTO service_shifts (id,restaurant_id,state,opened_at,closes_at) VALUES ('meal',?,'open',100,500)").run(venue);
    db.prepare("INSERT INTO ledger_entries VALUES ('receipt',?,?,'meal-order',123,'party','order',201)").run(venue,account.characterId);
    db.exec("UPDATE service_shifts SET state='closed',closed_at=400 WHERE id='meal'");
  };
  const first=historyFor(db,"wallet",account.id).at(-1);
  assert.throws(()=>transaction(db,()=>{pay();throw Error("interrupted")}),/interrupted/);
  assert.equal(historyFor(db,"wallet",account.id,first.seq).length,0);
  assert.equal(historyFor(db,"shift","meal").length,0);
  transaction(db,pay);
  assert.deepEqual(historyFor(db,"wallet",account.id,first.seq).map(r=>r.delta),[-123]);
  assert.equal(historyFor(db,"treasury",venue).at(-1).delta,123);
  assert.deepEqual(historyFor(db,"shift","meal").map(r=>r.reason),["open/open","closed/open"]);
  const [receipt]=historyFor(db,"ledger","receipt");
  assert.equal(receipt.actor,account.characterId);
  assert.equal(receipt.source_id,"order");
  for(const query of ["DELETE FROM world_facts","UPDATE world_facts SET at=0",
    "INSERT OR REPLACE INTO world_facts(seq,at,kind,ref) VALUES(1,1,'bad','bad')"])
    assert.throws(()=>db.exec(query),/append only/);
  assert.deepEqual(check(db),[]);
  db.exec("UPDATE ledger_entries SET amount_cents=1 WHERE id='receipt'");
  assert.ok(check(db).includes("journal"));
  assert.equal(historyFor(db,"ledger","receipt")[0].delta,123);
});

test("inspection opens a separate read-only snapshot and finds broken progression, layout and inventory",async t=>{
  const {db,account,venue,path}=setup(t);
  const inspect=async()=> (await auditFile(path,skills,MAX_SKILL_RANK)).issues;
  assert.deepEqual(await inspect(),[]);
  db.exec("PRAGMA ignore_check_constraints=ON");
  db.prepare("INSERT INTO character_inventory VALUES (?,'bad',-1,1,1)").run(account.characterId);
  db.prepare("INSERT INTO object_instances (id,restaurant_id,definition_id,grid_x,grid_y,placed_at,updated_at) VALUES ('bad',?,'prep',-1,0,1,1)").run(venue);
  db.prepare("UPDATE characters SET level=901 WHERE id=?").run(account.characterId);
  const issues=await inspect();
  for(const name of ["inventory","layout","progression"])assert.ok(issues.includes(name),name);
  assert.equal(db.prepare("SELECT level FROM characters WHERE id=?").get(account.characterId).level,901);
  db.exec("PRAGMA foreign_keys=OFF; DELETE FROM accounts");
  assert.ok(check(db).includes("references"));
});

test("read-only operator reports reject missing, old and damaged worlds and page without repeating facts",t=>{
  const {db,root,path,account}=setup(t);
  const run=(...args)=>spawnSync(process.execPath,["tools/world-audit.mjs",...args],{encoding:"utf8"});
  assert.equal(run(join(root,"absent")).status,2);
  assert.equal(run(path,"wallet",account.id,"-1").status,2);
  const bump=db.prepare("UPDATE account_wallets SET cash_cents=cash_cents+1 WHERE account_id=?");
  transaction(db,()=>{for(let i=0;i<201;i++)bump.run(account.id);});
  const first=JSON.parse(run(path,"wallet",account.id).stdout);
  assert.equal(first.records.length,200);
  const second=JSON.parse(run(path,"wallet",account.id,String(first.after)).stdout);
  assert.equal(second.records.length,2);
  assert.ok(second.records[0].seq>first.after);
  assert.equal(second.after,null);
  db.exec("UPDATE characters SET level=901");
  const dirty=run(path);
  assert.equal(dirty.status,1);
  assert.deepEqual(JSON.parse(dirty.stdout).issues,["progression"]);
  db.exec("DROP TRIGGER fact_wallet_open");
  assert.equal(run(path).status,2);
  assert.equal(run(path,"wallet",account.id).status,2);
});

test("failed revision and dependent steps roll back together. A repaired migration runs once",t=>{
  const db=new DatabaseSync(":memory:");
  t.after(()=>db.close());
  const steps=[{revision:1,id:"first",install:db=>db.exec("CREATE TABLE once_only(x)"),verify:()=>{}},
    {revision:2,id:"second",install:db=>db.exec("INSERT INTO once_only VALUES(1)"),verify:()=>{throw Error("bad precondition")}}];
  assert.throws(()=>migrateWorld(db,steps),/bad precondition/);
  assert.equal(db.prepare("PRAGMA user_version").get().user_version,0);
  assert.throws(()=>db.prepare("SELECT * FROM once_only"),/no such table/);
  steps[1].verify=()=>{};
  migrateWorld(db,steps);
  migrateWorld(db,steps);
  assert.equal(db.prepare("SELECT count(*) n FROM once_only").get().n,1);
  db.exec("DELETE FROM world_migrations WHERE revision=1");
  assert.throws(()=>preflightWorld(db,steps),/incomplete/);
});

test("a newer or damaged world is refused before any bootstrap writes. An offline backup reopens with no duplicate facts",t=>{
  const {db,path,root,account}=setup(t);
  const copy=join(root,"backup.sqlite");
  const count=historyFor(db,"wallet",account.id).length;
  db.close();
  copyFileSync(path,copy);
  const newer=new DatabaseSync(path);
  newer.exec("PRAGMA user_version=999; DROP TABLE commerce_orders");
  newer.close();
  assert.throws(()=>createDatabase(path,registry),/Unsupported world revision/);
  const read=new DatabaseSync(path);
  assert.equal(read.prepare("SELECT name FROM sqlite_schema WHERE name='commerce_orders'").get(),undefined);
  read.close();
  const restored=createDatabase(copy,registry);
  assert.equal(historyFor(restored,"wallet",account.id).length,count);
  assert.deepEqual(check(restored),[]);
  restored.exec("DROP TRIGGER fact_wallet_open");
  restored.close();
  assert.throws(()=>createDatabase(copy,registry),/Missing journal trigger/);
});
