import test from "node:test";
import assert from "node:assert/strict";
import {once} from "node:events";
import {mkdtempSync,rmSync} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";
import {loadContent} from "../dist/server/content.js";
import {createDatabase,transaction} from "../dist/server/database.js";
import {signup,login,addCharacter,authenticateToken,selectCharacter} from "../dist/server/auth.js";
import {createHttpServer} from "../dist/server/http-server.js";
import {checkout,draftRevision} from "../dist/server/character-checkout.js";
import {LiveService} from "../dist/server/live-service.js";
import {startOver,closeMonths} from "../dist/server/career.js";
import {personalCosts} from "../dist/server/personal-upkeep.js";
import {worldDate} from "../dist/server/calendar.js";
import {train} from "../dist/server/training.js";
import {buyStartingCar,startingCar} from "../dist/server/starting-car.js";
import {styleCatalog} from "../dist/server/style-shop.js";
import {purchaseInventoryItem} from "../dist/server/inventory-service.js";
import {attachRealtime} from "../dist/server/realtime.js";
import {WebSocket} from "ws";

const reg=loadContent();
const credentials={username:"account_roster",password:"TestCrew1904!",email:"crew@example.invalid",displayName:"Finley"};
const starter={starter:true,points:1,strengths:["dexterity","dexterity","luck","stamina","intellect"],
  skills:["cook-fundamental-1"]};
const creator={head:2,hair:6,tone:2,beard:0,top:0,apron:2,legs:0,shoes:0,
  primary:"333333",secondary:"222222",hair_primary:"abcdef",hair_secondary:"123456",broad:true,earrings:false,towel:false};
function money(db,account,amount) {
  assert.equal(db.prepare("SELECT cash_cents FROM account_wallets WHERE account_id=?").get(account.id).cash_cents,amount);
  assert.deepEqual(db.prepare("SELECT DISTINCT cash_cents FROM characters WHERE account_id=?").all(account.id).map(c=>c.cash_cents),[amount]);
}

test("a creation fee is charged once at checkout, rolled back on failure and never charged on edits",t=>{
  const db=createDatabase(":memory:",reg);
  t.after(()=>db.close());
  const {account,sessionToken}=signup(db,reg,credentials);
  const save=body=>checkout(db,reg,account,sessionToken,body,()=>{});
  const revision=()=>draftRevision(db,account.characterId);
  const first={revision:revision(),training:starter,creator,finishSetup:true,changes:[],
    car:{sku:"puddlejumper-city-car-00"},creationFeeCents:0};
  const pen={kind:"purchase",itemId:"server-click-pen",roleId:"server"};
  assert.throws(()=>save({...first,changes:[pen]}),{status:409},"car plus fee leaves no cash for a pen");
  money(db,account,500_000);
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
  save(next);
  assert.equal(db.prepare("SELECT COUNT(*) AS n FROM characters WHERE account_id=?").get(account.id).n,2);
  money(db,account,0);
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
  const schema=db.prepare("SELECT sql FROM sqlite_schema WHERE type='table' AND name='characters'").get().sql;
  db.exec(`PRAGMA foreign_keys=OFF;
    DROP TRIGGER roster_wallet_required;
    DROP TRIGGER roster_cash_changed;
    DROP TABLE account_wallets;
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

test("one wallet pays both workers' personal costs monthly, receives wages and survives individual resets",t=>{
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
  money(db,first,reg.startingCashCents+earnings-2*100_000-cars);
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
  const balances=db.prepare("SELECT DISTINCT closing_cents FROM career_statements WHERE period=?").all(feb);
  assert.deepEqual(balances.map(r=>r.closing_cents),[initial+1250-2*bill]);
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
