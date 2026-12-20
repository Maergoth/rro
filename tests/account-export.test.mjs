import test from "node:test";
import assert from "node:assert/strict";
import {once} from "node:events";
import {join} from "node:path";
import {mkdtempSync,rmSync} from "node:fs";
import {tmpdir} from "node:os";
import {loadContent} from "../dist/server/content.js";
import {createDatabase,transaction} from "../dist/server/database.js";
import {addCharacter,login,signup} from "../dist/server/auth.js";
import {LiveService} from "../dist/server/live-service.js";
import {LocalPlayers} from "../dist/server/local-players.js";
import {createHttpServer} from "../dist/server/http-server.js";
import {installAccountExport} from "../dist/server/account-export.js";
import {purchaseInventoryItem} from "../dist/server/inventory-service.js";
import {train} from "../dist/server/training.js";
import {buyStartingCar,startingCar} from "../dist/server/starting-car.js";

const reg=loadContent();
const player={username:"portability",password:"LocalOnly99!",email:"owner@example.invalid",displayName:"Ada"};
const starter={starter:true,points:1,strengths:["dexterity","dexterity","luck","stamina","intellect"],skills:["cook-fundamental-1"]};
async function open(t,file=":memory:"){
  const db=createDatabase(file,reg),live=new LiveService(db,reg,1,1),admin=new LocalPlayers(db,live);
  const server=createHttpServer(db,reg,live);
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  const close=()=>{if(db.isOpen){server.close();live.stop();db.close();}};
  t.after(close);
  const url="http://127.0.0.1:"+server.address().port+"/v1/account/export";
  const request=async(token,body={consent:true},status=200,query="")=>{
    const res=await fetch(url+query,{method:"POST",headers:{"Content-Type":"application/json",Authorization:"Bearer "+token},
      body:JSON.stringify(body)});
    assert.equal(res.status,status);
    assert.equal(res.headers.get("cache-control"),"no-store");
    return res.json();
  };
  const signIn=()=>login(db,{login:player.username,password:player.password}).sessionToken;
  return {db,admin,close,request,signIn};
}

test("only the signed-in account can consent to read its characters, purchases and public moderation record",async t=>{
  const {db,admin,request,signIn}=await open(t);
  const {account,sessionToken}=signup(db,reg,player);
  const second=addCharacter(db,reg,account,"Paolo");
  const other=signup(db,reg,{...player,username:"unrelated",email:"private@example.invalid",displayName:"OffLimits"});
  const trainFirst=id=>train(db,reg,id,starter);
  trainFirst(account.characterId);
  trainFirst(second.characterId);
  const car=startingCar(db,reg,second.characterId).choices[0];
  buyStartingCar(db,reg,second.characterId,car);
  purchaseInventoryItem(db,reg,second,{itemId:"server-click-pen",roleId:"server",quantity:1});
  db.prepare("UPDATE character_inventory_events SET metadata_json=?").run(JSON.stringify({internal:"PrivateData"}));
  db.prepare("INSERT INTO character_notepads(character_id,revision,content_json,updated_at) VALUES(?,1,?,?)")
    .run(account.characterId,JSON.stringify({note:"PrivateDiary"}),Date.now());
  const moderate=(action,reason,accountId=account.id)=>admin.action({accountId,action,reason});
  moderate("kick","ConfidentialAdminNote",other.account.id);
  moderate("kick","ConfidentialAdminNote");
  moderate("ban","Repeated disruption");
  moderate("unban");
  moderate("unban");
  await request("",undefined,401);
  await request(sessionToken,undefined,401);
  const token=signIn();
  await request(token,{},400);
  await request(token,{consent:"true"},400);
  await request(token,{consent:true,accountId:other.account.id},400);
  await request(token,{consent:true,characterId:other.account.characterId},400);
  await request(token,undefined,400,"?account="+other.account.id);
  await request(token,{consent:true,cursor:"x".repeat(300)},413);
  const data=await request(token);
  assert.equal(data.format,"rro.account.v1");
  assert.equal(data.cursor,null);
  assert.equal(data.account.email,player.email);
  assert.equal(data.account.cashCents,db.prepare("SELECT cash_cents FROM account_wallets WHERE account_id=?").get(account.id).cash_cents);
  const {characters,starterSkills,purchases,vehicles,moderation}=data.records;
  assert.deepEqual(characters.map(c=>c.name),["Ada","Paolo"]);
  assert.deepEqual(starterSkills.map(s=>s.skillId),[starter.skills[0],starter.skills[0]]);
  assert.equal(purchases.length,1);
  assert.equal(purchases[0].characterId,second.characterId);
  assert.equal(purchases[0].priceCents,900);
  assert.equal(vehicles[0].sku,car.sku);
  assert.deepEqual(moderation.map(({action,reason})=>[action,reason]),[["kick",null],["ban","Repeated disruption"],["unban",null]]);
  const raw=JSON.stringify(data);
  for(const secret of [token,sessionToken,player.password,"OffLimits",other.account.id,other.account.characterId,
    "private@example.invalid","PrivateData","PrivateDiary","ConfidentialAdminNote","token_hash","password_salt","password_hash",
    ...Object.values(db.prepare("SELECT password_salt,password_hash FROM accounts WHERE id=?").get(account.id))])
    assert(!raw.includes(secret),"private or unrelated field in export");
  await request(signIn(),undefined,429);
});

test("large exports page without duplicates, bind each checkpoint to the signed-in session and expire",async t=>{
  const {db,request,signIn}=await open(t);
  const {account,sessionToken}=signup(db,reg,player);
  const other=signup(db,reg,{...player,username:"other",email:"other@example.invalid"});
  transaction(db,()=>{
    const add=db.prepare(`INSERT INTO character_inventory_events(id,character_id,item_id,role_id,action,quantity_delta,cash_delta_cents,created_at)
      VALUES(?,?,?,'server','purchase',1,-100,?)`);
    for(let i=0;i<660;i++)add.run("event-"+i,account.characterId,"gear-"+i,Date.now());
    add.run("excluded",other.account.characterId,"secret",Date.now());
  });
  const ids=[],sibling=signIn();
  let page=await request(sessionToken),pages=0;
  for(;;){
    pages++;
    assert(pages<8);
    assert(Object.values(page.records).reduce((n,list)=>n+list.length,0)<=256);
    ids.push(...(page.records.purchases??[]).map(p=>p.itemId));
    if(!page.cursor)break;
    const next={consent:true,cursor:page.cursor};
    await request(sibling,next,409);
    await request(other.sessionToken,next,409);
    page=await request(sessionToken,next);
    await request(sessionToken,next,409);
  }
  assert.equal(pages,3);
  assert.deepEqual(ids,Array.from({length:660},(_,i)=>"gear-"+i));
  db.prepare("UPDATE account_exports SET started_at=started_at-61000 WHERE account_id=?").run(account.id);
  const {cursor}=await request(sessionToken);
  db.prepare("UPDATE account_exports SET started_at=started_at-900001 WHERE account_id=?").run(account.id);
  await request(sessionToken,{consent:true,cursor},409);
});

test("legacy ban migration, unban and cooldown survive reopening the world",async t=>{
  const folder=mkdtempSync(join(tmpdir(),"rro-private-")),file=join(folder,"save.sqlite");
  let current;
  t.after(()=>{current?.close();rmSync(folder,{recursive:true,force:true});});
  const first=await open(t,file);
  current=first;
  const {account}=signup(first.db,reg,player);
  first.db.prepare("INSERT INTO account_bans VALUES(?,?,?)").run(account.id,"Legacy ban",Date.now());
  installAccountExport(first.db);
  installAccountExport(first.db);
  assert.throws(()=>transaction(first.db,()=>{
    first.admin.action({accountId:account.id,action:"unban"});
    throw Error("rollback");
  }),/rollback/);
  assert.throws(()=>first.signIn(),{status:403});
  first.admin.action({accountId:account.id,action:"unban"});
  const data=await first.request(first.signIn());
  assert.deepEqual(data.records.moderation.map(m=>m.action),["ban","unban"]);
  first.close();
  const second=await open(t,file);
  current=second;
  await second.request(second.signIn(),undefined,429);
  assert.equal(second.db.prepare("SELECT COUNT(*) n FROM moderation_events").get().n,2);
});
