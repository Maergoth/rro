import test from "node:test";
import assert from "node:assert/strict";
import {once} from "node:events";
import {mkdtempSync,rmSync} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";
import {loadContent} from "../dist/server/content.js";
import {createDatabase,transaction} from "../dist/server/database.js";
import {signup,login,addCharacter,authenticateToken,selectCharacter} from "../dist/server/auth.js";
import {wallet} from "../dist/server/wallet.js";
import {deviceProfile} from "../dist/server/personal-devices.js";
import {createHttpServer} from "../dist/server/http-server.js";
import {checkout,draftRevision} from "../dist/server/character-checkout.js";
import {LiveService} from "../dist/server/live-service.js";
import {startOver,closeMonths,settleWeeks,careerStatus} from "../dist/server/career.js";
import {personalCosts} from "../dist/server/personal-upkeep.js";
import {worldDate} from "../dist/server/calendar.js";
import {train} from "../dist/server/training.js";
import {buyStartingCar,startingCar,previewCars} from "../dist/server/starting-car.js";
import {styleCatalog} from "../dist/server/style-shop.js";
import {purchaseInventoryItem} from "../dist/server/inventory-service.js";
import {attachRealtime} from "../dist/server/realtime.js";
import {LocalPlayers} from "../dist/server/local-players.js";
import {readNotepad,saveNotepad} from "../dist/server/notepad.js";
import {WorldNotices} from "../dist/server/world-notices.js";
import {WebSocket} from "ws";

const reg=loadContent();
const credentials={username:"account_roster",password:"TestCrew1904!",email:"crew@example.invalid",displayName:"Finley"};
const starter={starter:true,points:1,strengths:["dexterity","dexterity","luck","stamina","intellect"],
  skills:["cook-fundamental-1"]};
const creator={head:2,hair:6,tone:2,beard:0,top:0,apron:2,legs:0,shoes:0,
  primary:"333333",secondary:"222222",hair_primary:"abcdef",hair_secondary:"123456",broad:true,earrings:false,towel:false};

test("account moderation disconnects realtime clients and persists bans across world restarts",async t=>{
  const folder=mkdtempSync(join(tmpdir(),"rro-moderation-")), path=join(folder,"world.sqlite");
  let db=createDatabase(path,reg);
  const live=new LiveService(db,reg,1,1), admin=new LocalPlayers(db,live);
  const server=createHttpServer(db,reg,live), realtime=attachRealtime(server,db,live);
  const sockets=[];
  let closed=false;
  t.after(async()=>{
    for(const socket of sockets)socket.terminate();
    if(!closed){await realtime.close();server.close();live.stop();}
    db.close();rmSync(folder,{recursive:true,force:true});
  });
  server.listen(0,"127.0.0.1"); await once(server,"listening");
  const first=signup(db,reg,credentials), second=login(db,{login:credentials.username,password:credentials.password});
  const note={characterId:first.account.characterId,revision:0,page:0,pages:[[{x:4,y:28,text:"Table 7"}]]};
  const saved=saveNotepad(db,first.account.characterId,note);
  for(const session of [first,second]){
    const socket=new WebSocket("ws://127.0.0.1:"+server.address().port+"/v1/realtime");
    sockets.push(socket);await once(socket,"open");
    const ready=once(socket,"message");socket.send(JSON.stringify({type:"auth",token:session.sessionToken}));
    assert.equal(JSON.parse(String((await ready)[0])).type,"ready");
  }
  const notices=new WorldNotices(live,()=>{});
  const announcementPackets=sockets.map(socket=>once(socket,"message"));
  const announcement=notices.announce({message:"Server-wide test"});
  for(const packet of announcementPackets)assert.deepEqual(JSON.parse(String((await packet)[0])),{type:"world.notices",state:announcement});
  const restartPackets=sockets.map(socket=>once(socket,"message"));
  const restart=notices.schedule({seconds:60,reason:"Test maintenance"});
  for(const packet of restartPackets)assert.equal(JSON.parse(String((await packet)[0])).state.restart.id,restart.restart.id);
  const cancelPackets=sockets.map(socket=>once(socket,"message"));
  notices.cancel();
  for(const packet of cancelPackets)assert.equal(JSON.parse(String((await packet)[0])).state.restart,null);
  const disconnections=sockets.map(socket=>once(socket,"close"));
  admin.action({accountId:first.account.id,action:"ban",reason:"Test ban"});
  for(const disconnect of disconnections){const [code,reason]=await disconnect;assert.equal(code,4401);assert.equal(String(reason),"Account banned");}
  for(const session of [first,second])assert.throws(()=>authenticateToken(db,session.sessionToken),{status:401});
  assert.throws(()=>login(db,{login:credentials.username,password:credentials.password}),{status:403});
  await realtime.close();server.close();live.stop();closed=true;db.close();
  db=createDatabase(path,reg);
  assert.deepEqual(readNotepad(db,first.account.characterId),saved);
  assert.throws(()=>login(db,{login:credentials.username,password:credentials.password}),{status:403});
  new LocalPlayers(db,new LiveService(db,reg,1,1)).action({accountId:first.account.id,action:"unban"});
  assert.equal(login(db,{login:credentials.username,password:credentials.password}).account.id,first.account.id);
});

test("account signup defers naming to character creation and stores salted password hashes",t=>{
  const db=createDatabase(":memory:",reg);t.after(()=>db.close());
  const {displayName,...details}=credentials;
  const first=signup(db,reg,details), second=signup(db,reg,{...details,username:"other_signup",email:"second@example.invalid"});
  assert.equal(first.account.displayName,"");
  const a=db.prepare("SELECT password_hash,password_salt FROM accounts WHERE id=?").get(first.account.id);
  const b=db.prepare("SELECT password_hash,password_salt FROM accounts WHERE id=?").get(second.account.id);
  assert.notEqual(a.password_hash,details.password);assert.notEqual(a.password_hash,b.password_hash);assert.notEqual(a.password_salt,b.password_salt);
  assert.throws(()=>train(db,reg,first.account.characterId,starter),{status:409});
  checkout(db,reg,first.account,first.sessionToken,{revision:draftRevision(db,first.account.characterId),name:"New Chef",training:starter,creator,changes:[],enterWorld:true},()=>{});
  assert.equal(db.prepare("SELECT name FROM characters WHERE id=?").get(first.account.characterId).name,"New Chef");
  assert.equal(wallet(db,first.account.characterId).cashCents,reg.startingCashCents);
});
function money(db,account,amount) {
  const shared=db.prepare("SELECT cash_cents FROM account_wallets WHERE account_id=?").get(account.id).cash_cents;
  assert.equal(shared,amount);
  const workers=db.prepare("SELECT id,cash_cents FROM characters WHERE account_id=?").all(account.id);
  assert.ok(workers.length);
  for(const c of workers){
    assert.equal(c.cash_cents,shared);
    assert.deepEqual(wallet(db,c.id),{sharedCents:shared,cashCents:shared});
  }
}

for(const recursive of [0,1])test("workers share even the last cent, recursive_triggers="+recursive,t=>{
  const db=createDatabase(":memory:",reg);
  t.after(()=>db.close());
  db.exec("PRAGMA recursive_triggers="+recursive);
  const {account}=signup(db,reg,credentials);
  const first=account.characterId;
  const other=signup(db,reg,{...credentials,username:"separate",email:"other@example.invalid"}).account;
  const second=addCharacter(db,reg,account,"Jess").characterId;
  const change=(id,cents)=>db.prepare("UPDATE characters SET cash_cents=cash_cents+? WHERE id=?").run(cents,id);
  function funds(amount){
    money(db,account,amount);
    money(db,other,reg.startingCashCents);
  }
  assert.ok(!db.prepare("SELECT 1 FROM pragma_table_info('characters') WHERE name='personal_cents'").get());
  funds(500_000);
  change(second,-435_000);
  funds(65_000);
  assert.throws(()=>change(second,-65_001),/Invalid shared balance/);
  assert.throws(()=>db.prepare("UPDATE account_wallets SET cash_cents=-1 WHERE account_id=?").run(account.id),/Invalid shared balance/);
  funds(65_000);
  change(first,25_000);
  funds(90_000);
  change(second,10_000);
  funds(100_000);
  change(first,-99_999);
  funds(1);
  db.prepare("UPDATE account_wallets SET cash_cents=1234 WHERE account_id=?").run(account.id);
  funds(1234);
  change(second,-1234);
  funds(0);
  const day=worldDate().ordinal;
  db.prepare("UPDATE account_wallets SET empty_since=? WHERE account_id=?").run(day-98,account.id);
  settleWeeks(db);
  for(const id of [first,second])assert.equal(careerStatus(db,id).streak,12);
  assert.throws(()=>transaction(db,()=>{
    change(first,1);
    assert.equal(careerStatus(db,second).streak,0);
    throw Error("cancelled deposit");
  }),/cancelled deposit/);
  assert.equal(careerStatus(db,second).streak,12);
  change(second,1);
  funds(1);
  assert.equal(careerStatus(db,first).streak,0);
  assert.equal(careerStatus(db,first).accountCents,1);
});

test("upgrading per-worker clocks keeps only the time all reserves were empty",t=>{
  const dir=mkdtempSync(join(tmpdir(),"rro-weeks-")),file=join(dir,"legacy.sqlite");
  let db=createDatabase(file,reg);
  t.after(()=>{if(db.isOpen)db.close();rmSync(dir,{recursive:true,force:true})});
  const {account,sessionToken}=signup(db,reg,credentials);
  const second=addCharacter(db,reg,account,"Jo");
  const day=worldDate().ordinal;
  for(const who of [account,second])
    db.prepare("UPDATE characters SET cash_cents=0 WHERE id=?").run(who.characterId);
  db.exec(`DROP TRIGGER account_funds_changed;
    ALTER TABLE account_wallets DROP COLUMN empty_since;
    ALTER TABLE account_wallets DROP COLUMN broke_weeks;
    ALTER TABLE careers ADD COLUMN wallet_empty_since INTEGER;
    ALTER TABLE careers ADD COLUMN treasury_empty_since INTEGER;
    ALTER TABLE careers ADD COLUMN broke_weeks INTEGER NOT NULL DEFAULT 11;
    DELETE FROM application_meta WHERE key='account_solvency_since'`);
  db.prepare("UPDATE careers SET wallet_empty_since=CASE WHEN character_id=? THEN ? ELSE ? END")
    .run(account.characterId,day-80,day-23);
  for(let pass=0;pass<2;pass++){
    db.close();
    db=createDatabase(file,reg);
    settleWeeks(db);
    assert.equal(authenticateToken(db,sessionToken).characterId,account.characterId);
    for(const who of [account,second]){
      const status=careerStatus(db,who.characterId);
      assert.equal(status.streak,3);
      assert.equal(status.accountCents,0);
    }
    if(pass===0)db.prepare("UPDATE careers SET wallet_empty_since=NULL,broke_weeks=0").run();
  }
});

test("pool old reserves once, preserve broke weeks and never duplicate mirrored money",t=>{
  const dir=mkdtempSync(join(tmpdir(),"rro-wallet-")),path=join(dir,"legacy.sqlite");
  let db=createDatabase(path,reg);
  t.after(()=>{if(db.isOpen)db.close();rmSync(dir,{recursive:true,force:true});});
  const {account,sessionToken}=signup(db,reg,credentials);
  const second=addCharacter(db,reg,account,"Jess");
  addCharacter(db,reg,account,"Jo");
  const broke=signup(db,reg,{...credentials,username:"broke",email:"zero@example.invalid"}).account;
  const saved=signup(db,reg,{...credentials,username:"saved",email:"saved@example.invalid"}).account;
  db.prepare("UPDATE characters SET cash_cents=0 WHERE id=?").run(broke.characterId);
  db.prepare("UPDATE account_wallets SET empty_since=?,broke_weeks=12 WHERE account_id=?").run(worldDate().ordinal-90,broke.id);
  db.exec(`DROP TRIGGER account_funds_changed;
    DROP TRIGGER roster_wallet_required;
    DROP TRIGGER roster_cash_changed;
    DROP TRIGGER wallet_cash_changed;
    ALTER TABLE characters ADD COLUMN personal_cents INTEGER NOT NULL DEFAULT 0
      CHECK(typeof(personal_cents)='integer' AND personal_cents BETWEEN 0 AND 100000);`);
  db.prepare("UPDATE account_wallets SET cash_cents=CASE WHEN account_id=? THEN 20000 ELSE 0 END").run(account.id);
  db.prepare(`UPDATE characters SET personal_cents=CASE id WHEN ? THEN 100000 WHEN ? THEN 45612 WHEN ? THEN 1 ELSE 0 END`)
    .run(account.characterId,second.characterId,saved.characterId);
  db.exec(`UPDATE characters SET cash_cents=personal_cents+(
      SELECT cash_cents FROM account_wallets w WHERE w.account_id=characters.account_id);
    CREATE TRIGGER roster_reserve_guard BEFORE UPDATE OF personal_cents ON characters
      BEGIN SELECT RAISE(ABORT,'Old guard'); END;
    CREATE TRIGGER wallet_cash_changed AFTER UPDATE OF cash_cents ON account_wallets
      BEGIN UPDATE characters SET cash_cents=personal_cents+NEW.cash_cents WHERE account_id=NEW.account_id; END;`);
  for(let i=0;i<3;i++){
    db.close();
    db=createDatabase(path,reg);
    assert.deepEqual(authenticateToken(db,sessionToken),account);
    assert.ok(!db.prepare("SELECT 1 FROM pragma_table_info('characters') WHERE name='personal_cents'").get());
    money(db,account,165_612);
    money(db,saved,1);
    money(db,broke,0);
    assert.equal(careerStatus(db,broke.characterId).streak,12);
    assert.equal(careerStatus(db,saved.characterId).streak,0);
    assert.deepEqual(db.prepare("PRAGMA foreign_key_check").all(),[]);
    // Simulate a pre-wallet roster on the last load. Every character
    // already mirrors the full balance.
    if(i===1)db.prepare("DELETE FROM account_wallets WHERE account_id=?").run(account.id);
  }
});

test("omitting a paid handset grants the basic phone without touching the shared wallet",t=>{
  const db=createDatabase(":memory:",reg);
  t.after(()=>db.close());
  const {account,sessionToken}=signup(db,reg,credentials);
  const id=account.characterId;
  checkout(db,reg,account,sessionToken,{revision:draftRevision(db,id),training:starter,
    creator,enterWorld:true,changes:[]},()=>{});
  assert.equal(deviceProfile(db,id).phoneModel,"basic");
  assert.equal(wallet(db,id).cashCents,reg.startingCashCents);
});

test("a starter phone upgrade is optional, priced after training and rolls back with the character",t=>{
  const db=createDatabase(":memory:",reg);
  t.after(()=>db.close());
  const {account,sessionToken}=signup(db,reg,credentials);
  const id=account.characterId;
  const body={revision:draftRevision(db,id),training:{...starter,strengths:["charisma",...starter.strengths.slice(1)]},
    creator,enterWorld:true,changes:[]};
  const offer={model:"tide",price:19502};
  const save=(device,apply=()=>{})=>checkout(db,reg,account,sessionToken,{...body,device},apply);
  assert.throws(()=>save({...offer,model:"unknown"}),{status:400});
  assert.throws(()=>save({...offer,price:1}),{status:409});
  db.prepare("UPDATE characters SET cash_cents=? WHERE id=?").run(offer.price-1,id);
  assert.throws(()=>save(offer),{status:409});
  money(db,account,offer.price-1);
  db.prepare("UPDATE characters SET cash_cents=? WHERE id=?").run(reg.startingCashCents,id);
  assert.throws(()=>save(offer,()=>{throw Error("cancel")}),/cancel/);
  assert.equal(wallet(db,id).cashCents,reg.startingCashCents);
  assert.equal(deviceProfile(db,id).phone,false);
  save(offer);
  assert.equal(deviceProfile(db,id).phoneModel,"tide");
  assert.throws(()=>save(offer),{status:409});
  assert.equal(wallet(db,id).cashCents,reg.startingCashCents-offer.price);
});

test("the first character is free and additional characters pay once on successful checkout",t=>{
  const db=createDatabase(":memory:",reg);
  t.after(()=>db.close());
  const {account,sessionToken}=signup(db,reg,credentials);
  const save=body=>checkout(db,reg,account,sessionToken,body,()=>{});
  const revision=()=>draftRevision(db,account.characterId);
  const wagon=previewCars(db,reg,account.characterId).find(car=>car.sku==="boardwalk-surf-wagon-00");
  assert.ok(wagon);
  db.prepare("UPDATE characters SET cash_cents=? WHERE id=?").run(wagon.priceCents,account.characterId);
  const first={revision:revision(),training:starter,creator,finishSetup:true,changes:[],
    car:{sku:"boardwalk-surf-wagon-00"},creationFeeCents:0};
  const pen={kind:"purchase",itemId:"server-click-pen",roleId:"server"};
  assert.throws(()=>save({...first,changes:[pen]}),{status:409},"the wagon uses the full starting balance");
  money(db,account,wagon.priceCents);
  assert.equal(db.prepare("SELECT 1 FROM starting_builds WHERE character_id=?").get(account.characterId),undefined);
  save(first);
  money(db,account,0);
  assert.throws(()=>save(first),{status:409});
  save({revision:revision(),changes:[],creator});
  money(db,account,0);
  const next={...first,newCharacter:true,name:"Jess",revision:revision(),car:{bike:true}};
  db.prepare("UPDATE characters SET cash_cents=99999 WHERE id=?").run(account.characterId);
  assert.throws(()=>save(next),/\$1,000/);
  money(db,account,99_999);
  assert.equal(db.prepare("SELECT COUNT(*) AS n FROM characters WHERE account_id=?").get(account.id).n,1);
  db.prepare("UPDATE characters SET cash_cents=100000 WHERE id=?").run(account.characterId);
  assert.throws(()=>save({...next,changes:[pen]}),{status:409},"the fee leaves no cash for a pen");
  money(db,account,100_000);
  save(next);
  assert.equal(db.prepare("SELECT COUNT(*) AS n FROM characters WHERE account_id=?").get(account.id).n,2);
  money(db,account,0);
  assert.equal(careerStatus(db,account.characterId).accountCents,0);
  assert.equal(wallet(db,authenticateToken(db,sessionToken).characterId).cashCents,0);
});

test("the free signup slot cannot transfer through a reset or deletion",t=>{
  const db=createDatabase(":memory:",reg);
  t.after(()=>db.close());
  const {account}=signup(db,reg,credentials);
  const second=addCharacter(db,reg,account,"Jess");
  const bike=id=>{
    train(db,reg,id,starter);
    buyStartingCar(db,reg,id,{bike:true});
  };
  startOver(db,reg,second.characterId,{confirm:"START OVER",generation:1});
  bike(second.characterId);
  money(db,account,400_000);
  bike(account.characterId);
  money(db,account,400_000);
  startOver(db,reg,second.characterId,{confirm:"START OVER",generation:2});
  bike(second.characterId);
  money(db,account,400_000);
  const third=addCharacter(db,reg,second,"Casey");
  db.prepare("DELETE FROM characters WHERE account_id=? AND id<>?").run(account.id,third.characterId);
  bike(third.characterId);
  money(db,third,300_000);
});

test("legacy account and character migrate without losing sessions, funds, skill rows, wardrobe or ownership", t=>{
  const dir=mkdtempSync(join(tmpdir(),"rro-roster-")),path=join(dir,"legacy.sqlite");
  let db=createDatabase(path,reg);
  t.after(()=>{if(db.isOpen)db.close();rmSync(dir,{recursive:true,force:true});});
  const {account,sessionToken}=signup(db,reg,credentials);
  const id=account.characterId;
  db.prepare("UPDATE characters SET creator_json=?,cash_cents=345612,xp=512 WHERE id=?").run(JSON.stringify(creator),id);
  db.prepare("INSERT INTO style_items(character_id,item_id,price_cents,slot,x,y) VALUES(?,'towel',100,'towel',2,0)").run(id);
  const house=db.prepare("SELECT id FROM restaurants ORDER BY id LIMIT 1").get().id;
  db.prepare("UPDATE restaurants SET owner_character_id=? WHERE id=?").run(id,house);
  // Recreate the old inline UNIQUE constraint and session format on a real save.
  // This fixture predates world revisions as well as shared wallets.
  for(const row of db.prepare("SELECT name FROM sqlite_schema WHERE type='trigger' AND name GLOB 'fact_*'").all())
    db.exec(`DROP TRIGGER "${row.name}"`);
  db.exec("DROP TABLE world_facts; DROP TABLE world_migrations; PRAGMA user_version=0;");
  const schema=db.prepare("SELECT sql FROM sqlite_schema WHERE type='table' AND name='characters'").get().sql;
  db.exec(`PRAGMA foreign_keys=OFF;
    DROP TRIGGER roster_wallet_required;
    DROP TRIGGER roster_cash_changed;
    DROP TRIGGER action_level_insert;
    DROP TRIGGER action_level_update;
    DROP TRIGGER action_level_delete;
    DROP TRIGGER starter_level_insert;
    DROP TRIGGER starter_level_update;
    DROP TRIGGER starter_level_delete;
    DROP TABLE account_wallets;
    DROP TABLE pending_character_fees;
    ALTER TABLE sessions DROP COLUMN character_id;
    ${schema.replace("TABLE characters","TABLE legacy").replace("account_id TEXT NOT NULL REFERENCES","account_id TEXT NOT NULL UNIQUE REFERENCES")};
    INSERT INTO legacy SELECT * FROM characters;
    DROP TABLE characters;
    ALTER TABLE legacy RENAME TO characters;`);
  db.close();
  db=createDatabase(path,reg);
  assert.deepEqual(authenticateToken(db,sessionToken),account);
  assert.equal(db.prepare("PRAGMA foreign_keys").get().foreign_keys,1);
  assert.equal(db.prepare("SELECT owner_character_id FROM restaurants WHERE id=?").get(house).owner_character_id,id);
  assert.equal(db.prepare("SELECT item_id FROM style_items WHERE character_id=?").get(id).item_id,"towel");
  const worker=db.prepare("SELECT creator_json,xp FROM characters WHERE id=?").get(id);
  assert.deepEqual(JSON.parse(worker.creator_json),creator);
  assert.equal(worker.xp,512);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM character_attributes WHERE character_id=?").get(id).n,reg.content.attributes.length);
  const second=addCharacter(db,reg,account,"Casey");
  selectCharacter(db,account,sessionToken,second.characterId);
  money(db,account,345612);
  db.close();
  db=createDatabase(path,reg);
  assert.deepEqual(authenticateToken(db,sessionToken),second);
  assert.deepEqual(db.prepare("PRAGMA foreign_key_check").all(),[]);
  money(db,account,345612);
  train(db,reg,second.characterId,starter);
  buyStartingCar(db,reg,second.characterId,{bike:true});
  money(db,account,245612);
});

test("roster checkout is atomic, binds only this session and rejects another account's character",async t=>{
  const db=createDatabase(":memory:",reg), live=new LiveService(db,reg,1,1);
  const server=createHttpServer(db,reg,live);
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  t.after(()=>{server.close();live.stop();db.close()});
  const first=signup(db,reg,credentials);
  const parallel=login(db,{login:credentials.username,password:credentials.password});
  const other=signup(db,reg,{...credentials,username:"someone",email:"other@example.invalid"});
  async function request(path,body,status=200,token=first.sessionToken) {
    const res=await fetch("http://127.0.0.1:"+server.address().port+"/v1/"+path,{method:body?"POST":"GET",
      headers:{authorization:"Bearer "+token,"content-type":"application/json"},body:JSON.stringify(body)});
    const value=await res.json();
    assert.equal(res.status,status,path+" "+value.error?.message);
    return value;
  }
  const before=await request("characters");
  assert.equal(before.characters.length,1);
  assert.equal(before.selectedId,first.account.characterId);
  assert.equal(before.cashCents,reg.startingCashCents);
  assert.equal(before.sharedCents,before.cashCents);
  assert.ok(!("personalCents" in before.characters[0]));
  assert.equal(before.characters[0].cashCents,reg.startingCashCents);
  assert.equal(before.newCharacterFeeCents,100_000);
  const revision=(await request("bootstrap")).character.draftRevision;
  const item=styleCatalog.find(i=>i.id==="towel");
  const draft={newCharacter:true,revision,training:starter,creator,name:"Sean",finishSetup:true,
    changes:[{kind:"style",action:"buy",itemId:item.id}],car:{bike:true}};
  await request("character/checkout",{...draft,creator:{...creator,hair:90}},400);
  assert.deepEqual(await request("characters"),before);
  await request("character/checkout",draft);
  const after=await request("characters");
  assert.equal(after.characters.length,2);
  assert.equal(after.cashCents,before.cashCents-100_000-item.priceCents);
  const current=(await request("bootstrap")).character;
  for(const row of after.characters){
    assert.ok(!("personalCents" in row));
    assert.equal(row.sharedCents,after.sharedCents);
    assert.equal(row.cashCents,after.sharedCents);
    assert.ok("streak" in row && "balance" in row);
  }
  assert.equal(current.cashCents,after.characters[1].cashCents);
  assert.equal(current.sharedCents,after.sharedCents);
  assert.ok(!("personalCents" in current));
  assert.equal(after.selectedId,after.characters[1].id);
  assert.equal(after.characters[1].name,"Sean");
  assert.equal(after.characters[0].upkeepCents,0);
  assert.equal(after.characters[1].upkeepCents,item.monthlyCents,"an unequipped purchase still counts");
  assert.equal((await request("bootstrap")).character.personalUpkeep.totalCents,after.characters[1].upkeepCents);
  assert.deepEqual(after.characters[1].appearance.creator,creator);
  assert.equal(after.characters[1].starter,false);
  assert.equal(after.characters[0].starter,true);
  assert.equal((await request("characters",undefined,200,parallel.sessionToken)).selectedId,first.account.characterId);
  await request("character/checkout",draft,409);
  await request("characters/select",{id:other.account.characterId},404);
  assert.deepEqual(await request("characters"),after);
  assert.deepEqual(await request("characters/select",{id:first.account.characterId}),{ok:true});
  assert.equal((await request("bootstrap")).character.id,first.account.characterId);
  await request("auth/logout",{});
  await request("characters",undefined,401);
  assert.throws(()=>selectCharacter(db,first.account,first.sessionToken,after.selectedId),{status:401});
  assert.deepEqual(authenticateToken(db,parallel.sessionToken),first.account);
  money(db,other.account,reg.startingCashCents);
});

test("shared money pays both workers' monthly costs, receives earnings and survives individual resets",t=>{
  t.mock.timers.enable({apis:["Date"],now:Date.parse("2027-01-01T05:00:00Z")});
  const db=createDatabase(":memory:",reg);
  t.after(()=>db.close());
  const {account:first}=signup(db,reg,credentials);
  money(db,first,500_000);
  const second=addCharacter(db,reg,first,"Casey");
  money(db,first,500_000);
  db.exec("PRAGMA recursive_triggers=ON");
  // Both workers have saved wages for a second car and two months of upkeep.
  const earnings=800_000;
  db.prepare("UPDATE characters SET cash_cents=cash_cents+? WHERE id=?").run(earnings,first.characterId);
  const pair=[first,second];
  let cars=0;
  for(const [i,who] of pair.entries()){
    train(db,reg,who.characterId,starter);
    const car=startingCar(db,reg,who.characterId).choices[i];
    buyStartingCar(db,reg,who.characterId,car);
    cars+=car.priceCents;
  }
  money(db,first,reg.startingCashCents+earnings-100_000-cars);
  purchaseInventoryItem(db,reg,second,{itemId:"server-click-pen",roleId:"server",quantity:1});
  const initial=db.prepare("SELECT cash_cents FROM characters WHERE id=?").get(second.characterId).cash_cents;
  money(db,first,initial);
  db.prepare("UPDATE characters SET cash_cents=cash_cents+1250,xp=xp+10 WHERE id=?").run(first.characterId);
  money(db,first,initial+1250);
  assert.equal(db.prepare("SELECT xp FROM characters WHERE id=?").get(second.characterId).xp,0);
  const bill=pair.reduce((sum,p)=>sum+personalCosts(db,reg,p.characterId).totalCents,0);
  const close=()=>closeMonths(db,reg,Date.parse("2027-03-02T15:00:00Z"));
  close();close();
  money(db,first,initial+1250-2*bill);
  assert.equal(db.prepare("SELECT count(*) n FROM personal_statements").get().n,4);
  const feb=worldDate(Date.parse("2027-02-15T15:00:00Z")).period;
  for(const who of pair){
    const closing=db.prepare("SELECT closing_cents FROM career_statements WHERE period=? AND character_id=?").get(feb,who.characterId);
    assert.equal(closing.closing_cents,wallet(db,who.characterId).cashCents);
  }
  assert.throws(()=>transaction(db,()=>{
    addCharacter(db,reg,second,"Cancel");
    db.prepare("UPDATE characters SET cash_cents=0 WHERE id=?").run(first.characterId);
    throw Error("discard");
  }),/discard/);
  assert.equal(db.prepare("SELECT count(*) n FROM characters").get().n,2);
  for(const who of pair)startOver(db,reg,who.characterId,{confirm:"START OVER",generation:1});
  money(db,first,initial+1250-2*bill);
});

test("active shifts lock both character choices and a switch invalidates an old socket",async t=>{
  const db=createDatabase(":memory:",reg),live=new LiveService(db,reg,1,1);
  const server=createHttpServer(db,reg,live), realtime=attachRealtime(server,db,live);
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  const {account,sessionToken}=signup(db,reg,credentials);
  const other=addCharacter(db,reg,account,"Kai");
  const socket=new WebSocket("ws://127.0.0.1:"+server.address().port+"/v1/realtime");
  t.after(async()=>{socket.terminate();await realtime.close();server.close();live.stop();db.close()});
  await once(socket,"open");
  async function send(payload){
    const pending=once(socket,"message");
    socket.send(JSON.stringify(payload));
    return JSON.parse(String((await pending)[0]));
  }
  assert.equal((await send({type:"auth",token:sessionToken})).type,"ready");
  const house=db.prepare("SELECT id FROM restaurants WHERE is_npc=1 AND build_width>0 LIMIT 1").get().id;
  const shift=live.openShift(house,null);
  for(const worker of [account,other]){
    db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) SELECT ?,?,id,region_id,'chef',? FROM restaurants WHERE id=?")
      .run("staff-"+worker.characterId,worker.characterId,Date.now(),house);
    live.join(worker,shift.id,{kind:"employee",roleId:"chef"});
    assert.throws(()=>selectCharacter(db,account,sessionToken,other.characterId),{status:409});
    assert.deepEqual(authenticateToken(db,sessionToken),account);
    live.leave(worker,shift.id);
  }
  selectCharacter(db,account,sessionToken,other.characterId);
  live.join(account,shift.id,{kind:"employee",roleId:"chef"});
  const response=await send({type:"subscribe",shiftId:shift.id});
  assert.equal(response.error.status,401);
  assert.deepEqual(authenticateToken(db,sessionToken),other);
});
